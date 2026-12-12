// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {SICEscrowV04} from "../contracts/SICEscrowV04.sol";

contract BlocklistableMockUSDC is ERC20 {
    mapping(address => bool) public isBlocklisted;
    constructor() ERC20("USD Coin", "USDC") {}
    function decimals() public pure override returns (uint8) { return 6; }
    function mint(address to, uint256 amount) external { _mint(to, amount); }
    function setBlocklisted(address account, bool blocked) external { isBlocklisted[account] = blocked; }
    function _update(address from, address to, uint256 value) internal override {
        require(!isBlocklisted[from] && !isBlocklisted[to], "USDC: blocklisted");
        super._update(from, to, value);
    }
}

contract SICEscrowV04Test is Test {
    BlocklistableMockUSDC internal usdc;
    SICEscrowV04 internal escrow;
    address internal feeRecipient = makeAddr("feeRecipient");
    address internal defaultArbiter = makeAddr("defaultArbiter");
    address internal customArbiter = makeAddr("customArbiter");
    address internal poster = makeAddr("poster");
    uint256 internal workerPk = 0xA11CE;
    address internal worker;
    address internal worker2 = makeAddr("worker2");
    address internal alternate = makeAddr("alternate");
    address internal relayer = makeAddr("relayer");
    bytes32 internal constant SPEC = keccak256("spec-v04");
    bytes32 internal constant RESULT = keccak256("result-v04");
    bytes32 internal constant REASON = keccak256("dispute-reason");

    function setUp() public {
        worker = vm.addr(workerPk);
        usdc = new BlocklistableMockUSDC();
        escrow = new SICEscrowV04(address(usdc), feeRecipient, defaultArbiter, 50, uint64(3 days), false);
        usdc.mint(poster, 1_000e6);
        vm.prank(poster);
        usdc.approve(address(escrow), type(uint256).max);
    }

    function test_AcceptAndPullClaim_1USDC() public {
        vm.prank(poster);
        uint256 id = escrow.postAndAssign(1e6, uint64(block.timestamp + 1 days), SPEC, worker, address(0));
        vm.prank(worker);
        escrow.submitResult(id, RESULT);
        vm.prank(poster);
        escrow.acceptTask(id);
        assertEq(escrow.claimable(worker), 995_000);
        assertEq(escrow.claimable(feeRecipient), 5_000);
        vm.prank(worker);
        escrow.claim(worker, 995_000);
        vm.prank(feeRecipient);
        escrow.claim(feeRecipient, 5_000);
        assertEq(escrow.claimableTotal(), 0);
    }

    function test_BlocklistedFeeRecipient_AndWorkerClaimFor() public {
        usdc.setBlocklisted(feeRecipient, true);
        vm.prank(poster);
        uint256 id = escrow.postAndAssign(100e6, uint64(block.timestamp + 1 days), SPEC, worker, address(0));
        vm.prank(worker);
        escrow.submitResult(id, RESULT);
        usdc.setBlocklisted(worker, true);
        vm.warp(block.timestamp + 3 days + 1);
        escrow.finalizeTask(id);

        uint64 expiry = uint64(block.timestamp + 1 hours);
        bytes32 digest = escrow.claimDigest(worker, alternate, 99_500_000, expiry);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(workerPk, digest);
        vm.prank(relayer);
        escrow.claimFor(worker, alternate, 99_500_000, expiry, abi.encodePacked(r, s, v));
        assertEq(usdc.balanceOf(alternate), 99_500_000);

        vm.prank(feeRecipient);
        escrow.claim(alternate, 500_000);
        assertEq(usdc.balanceOf(alternate), 100_000_000);
    }

    function test_PerTaskArbiter_AndBountyFlows() public {
        vm.prank(poster);
        uint256 id1 = escrow.postAndAssign(20e6, uint64(block.timestamp + 1 days), SPEC, worker, customArbiter);
        vm.prank(worker);
        escrow.submitResult(id1, RESULT);
        vm.prank(poster);
        escrow.disputeTask(id1, REASON);
        vm.prank(customArbiter);
        escrow.resolveDispute(id1, 0);
        assertEq(escrow.claimable(poster), 20e6);

        uint64 dl = uint64(block.timestamp + 1 days);
        vm.prank(poster);
        uint256 id2 = escrow.postBounty(15e6, dl, SPEC, address(0));
        vm.prank(worker);
        escrow.submitProposal(id2, keccak256("p1"));
        vm.prank(worker2);
        escrow.submitProposal(id2, keccak256("p2"));
        vm.prank(poster);
        escrow.selectSubmission(id2, worker2);
        vm.warp(block.timestamp + 3 days + 1);
        escrow.finalizeTask(id2);
        assertEq(escrow.claimable(worker2), 14_925_000);
    }
}
