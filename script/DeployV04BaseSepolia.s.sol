// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Script} from "forge-std/Script.sol";
import {console2} from "forge-std/console2.sol";
import {MockUSDC} from "../src/MockUSDC.sol";
import {SICEscrowV04} from "../contracts/SICEscrowV04.sol";

contract DeployV04BaseSepolia is Script {
    uint256 internal constant BASE_SEPOLIA = 84532;
    address internal constant BASE_MAINNET_USDC = 0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913;

    function run() external {
        require(block.chainid == BASE_SEPOLIA, "DeployV04BaseSepolia: Base Sepolia (84532) only");
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerKey);
        address treasury = vm.envOr("FEE_RECIPIENT", deployer);
        address arbiter = vm.envOr("ARBITER", deployer);
        address usdcAddr = vm.envOr("USDC_ADDRESS", address(0));
        require(usdcAddr != BASE_MAINNET_USDC, "Refusing Base mainnet USDC on Sepolia");

        vm.startBroadcast(deployerKey);
        if (usdcAddr == address(0)) {
            MockUSDC mock = new MockUSDC();
            mock.mint(deployer, 1_000e6);
            usdcAddr = address(mock);
        }
        SICEscrowV04 escrow = new SICEscrowV04(usdcAddr, treasury, arbiter, 50, uint64(3 days), false);
        vm.stopBroadcast();

        console2.log("CHAIN_ID", block.chainid);
        console2.log("USDC", usdcAddr);
        console2.log("ESCROW_V04", address(escrow));
    }
}
