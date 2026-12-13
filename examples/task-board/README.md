# SIC Escrow Read-Only Task Board

Zero-dependency static web interface that reads live task state from `SICEscrow` (`0x6a156bb17046cb941b79ac7691b242163f98a472`) on Base Mainnet.

## Features
* **Zero external dependencies:** Pure HTML/CSS/JS with no CDN scripts or build step required.
* **Multicall3 batching:** Fetches all tasks (`1 .. nextTaskId - 1`) in a single `aggregate3` RPC call via `0xcA11bde05977b3631167028862bE2a173976CA11`.
* **Automatic RPC failover:** Falls back across Base Mainnet public RPC endpoints.
* **Status filtering & BaseScan links:** Filter by `Open`, `Assigned`, `Submitted`, `Accepted`, `Disputed`, `Refunded`, and `Cancelled`.

## Usage
Open `examples/task-board/index.html` directly in any browser or serve locally:
```bash
python3 -m http.server 8080 -d examples/task-board
```
