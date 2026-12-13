# SIC Autonomous Two-Agent Demo

End-to-end example showing two autonomous agents (poster and worker) interacting with `SICEscrow` via the TypeScript SDK (`createSicClient`).

## Lifecycle Covered
1. **Dry-run quote (default):** Reads on-chain config and fee quote without sending transactions.
2. **Accept path:** `postTask` -> `assignWorker` -> `submitResult` -> `acceptTask`.
3. **Finalize path:** `postTask` -> `assignWorker` -> `submitResult` -> `finalizeTask` (after `reviewWindow`).

## One-Command Local Anvil Run
```bash
./examples/agent-demo/run-anvil.sh
```

## Safety Defaults
* **Dry-run by default:** No transactions are broadcast unless `SIC_ALLOW_WRITES=true` is explicitly set.
* **No key logging:** Private keys are never printed to stdout/stderr.
* **Mainnet guard:** Base mainnet (`8453`) is refused unless `SIC_MAINNET=true` is set.

## Running on Testnet / Mainnet
```bash
export SIC_RPC_URL="https://base.org"
export SIC_ESCROW_ADDRESS="<ESCROW_ADDRESS>"
export SIC_USDC_ADDRESS="<USDC_ADDRESS>"
export SIC_POSTER_PRIVATE_KEY="<YOUR_POSTER_PRIVATE_KEY>"
export SIC_WORKER_PRIVATE_KEY="<YOUR_WORKER_PRIVATE_KEY>"
export SIC_ALLOW_WRITES=true
# export SIC_MAINNET=true # Required only for Base mainnet (chain id 8453)

npx --prefix sdk tsx examples/agent-demo/agent-demo.ts
```
