#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

if [[ -d "${HOME}/.foundry/bin" ]]; then
  export PATH="${HOME}/.foundry/bin:${PATH}"
fi

PORT=18545
RPC="http://127.0.0.1:${PORT}"
export PRIVATE_KEY="0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80"

ANVIL_PID=""
cleanup() {
  if [[ -n "${ANVIL_PID}" ]] && kill -0 "${ANVIL_PID}" 2>/dev/null; then
    kill "${ANVIL_PID}" 2>/dev/null || true
    wait "${ANVIL_PID}" 2>/dev/null || true
  fi
}
trap cleanup EXIT

anvil --host 127.0.0.1 --port "${PORT}" --chain-id 31337 --silent > /tmp/sic-agent-demo-anvil.log 2>&1 &
ANVIL_PID=$!

for _ in $(seq 1 50); do
  if cast chain-id --rpc-url "${RPC}" >/dev/null 2>&1; then
    break
  fi
  sleep 0.1
done

forge script script/DeployLocal.s.sol:DeployLocal \
  --rpc-url "${RPC}" \
  --broadcast \
  --non-interactive >/dev/null

if [[ ! -d sdk/node_modules ]]; then
  npm install --prefix sdk --no-fund --no-audit
fi

echo "--- Running Safe Dry-Run Default ---"
NODE_PATH="${ROOT}/sdk/node_modules" SIC_RPC_URL="${RPC}" npx --prefix sdk tsx "${ROOT}/examples/agent-demo/agent-demo.ts"

echo ""
echo "--- Running Full Lifecycle (Writes Enabled) ---"
SIC_RPC_URL="${RPC}" NODE_PATH="${ROOT}/sdk/node_modules" SIC_ALLOW_WRITES=true npx --prefix sdk tsx "${ROOT}/examples/agent-demo/agent-demo.ts"
