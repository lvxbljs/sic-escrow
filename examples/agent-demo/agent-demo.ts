import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { createPublicClient, getAddress, http, type Address, type Hex } from "viem";
import { assertSupportedChain, createSicClient, createSicReader } from "../../sdk/src/client.ts";
import { formatUnitsExact } from "../../sdk/src/format.ts";

import { ANVIL } from "../../sdk/scripts/anvilAccounts.ts";

type BroadcastTx = {
  transactionType?: string;
  contractName?: string;
  contractAddress?: string | null;
};

function repoRoot(): string {
  return path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../..");
}

function readLocalBroadcast(root: string, chainId: number): { usdc: Address; escrow: Address } {
  const file = path.join(root, `broadcast/DeployLocal.s.sol/${chainId}/run-latest.json`);
  if (!existsSync(file)) {
    throw new Error(`Missing local broadcast at ${file}. Run examples/agent-demo/run-anvil.sh first.`);
  }
  const json = JSON.parse(readFileSync(file, "utf8")) as { transactions?: BroadcastTx[] };
  const creates = (json.transactions ?? []).filter((tx) => tx.transactionType === "CREATE");
  const usdc = creates.find((tx) => tx.contractName === "MockUSDC")?.contractAddress;
  const escrow = creates.find((tx) => tx.contractName === "SICEscrow")?.contractAddress;
  if (!usdc || !escrow) throw new Error(`Broadcast ${file} missing MockUSDC or SICEscrow.`);
  return { usdc: getAddress(usdc), escrow: getAddress(escrow) };
}

function writesEnabled(): boolean {
  const raw = process.env.SIC_ALLOW_WRITES?.trim().toLowerCase();
  return raw === "1" || raw === "true" || raw === "yes";
}
async function main(): Promise<void> {
  const rpcUrl = process.env.SIC_RPC_URL ?? "http://127.0.0.1:18545";
  const probe = createPublicClient({ transport: http(rpcUrl) });
  const chainId = await probe.getChainId();
  assertSupportedChain(chainId);

  const isLocal = chainId === 31337 || chainId === 1337;
  const addresses =
    process.env.SIC_ESCROW_ADDRESS && process.env.SIC_USDC_ADDRESS
      ? {
          escrow: getAddress(process.env.SIC_ESCROW_ADDRESS),
          usdc: getAddress(process.env.SIC_USDC_ADDRESS),
        }
      : readLocalBroadcast(repoRoot(), chainId);

  const taskAmount = BigInt(process.env.SIC_DEMO_AMOUNT ?? (isLocal ? "10000000" : "500000"));
  const allowWrites = writesEnabled();

  const reader = await createSicReader({ rpcUrl, ...addresses });
  const config = await reader.readConfig();
  const quote = await reader.quoteFee(taskAmount);

  console.log("=== SIC Autonomous Two-Agent Demo ===");
  console.log(`Chain ID   : ${chainId}`);
  console.log(`Escrow     : ${addresses.escrow}`);
  console.log(`USDC       : ${addresses.usdc}`);
  console.log(`Mode       : ${allowWrites ? "LIVE WRITES ENABLED" : "DRY-RUN (read-only)"}`);
  console.log(`Task Amount: ${formatUnitsExact(taskAmount, 6)} USDC`);
  console.log(`Fee Quote  : ${formatUnitsExact(quote.fee, 6)} USDC (${config.feeBps} bps)`);
  console.log(`Worker Net : ${formatUnitsExact(quote.workerNet, 6)} USDC`);

  if (!allowWrites) {
    console.log("\nDry-run complete. No transactions sent. Set SIC_ALLOW_WRITES=true to execute.");
    return;
  }

  const posterKey = (process.env.SIC_POSTER_PRIVATE_KEY ?? (isLocal ? ANVIL.poster.privateKey : "")) as Hex;
  const workerKey = (process.env.SIC_WORKER_PRIVATE_KEY ?? (isLocal ? ANVIL.worker.privateKey : "")) as Hex;
  if (!posterKey || !workerKey) {
    throw new Error("Set SIC_POSTER_PRIVATE_KEY and SIC_WORKER_PRIVATE_KEY to broadcast.");
  }

  const poster = await createSicClient({ rpcUrl, ...addresses, privateKey: posterKey });
  const worker = await createSicClient({ rpcUrl, ...addresses, privateKey: workerKey });
  if (poster.account === worker.account) {
    throw new Error("Poster and worker must use two distinct keys.");
  }

  console.log(`\nPoster     : ${poster.account}`);
  console.log(`Worker     : ${worker.account}`);

  const deadline = BigInt(Math.floor(Date.now() / 1000) + 86_400);

  // Flow A: post -> assign -> submit -> accept
  console.log("\n--- Flow A: Post -> Assign -> Submit -> Accept ---");
  const t1 = await poster.postTask(taskAmount, deadline, "Agent Demo Task A (Accept path)");
  console.log(`1. postTask   -> task #${t1.taskId} | tx: ${t1.hash} | status: ${(await poster.readTask(t1.taskId)).statusName}`);

  const a1 = await poster.assignWorker(t1.taskId, worker.account);
  console.log(`2. assign     -> worker assigned | tx: ${a1.hash} | status: ${(await poster.readTask(t1.taskId)).statusName}`);

  const s1 = await worker.submitResult(t1.taskId, "Result A delivered by autonomous worker");
  console.log(`3. submit     -> result hashed   | tx: ${s1.hash} | status: ${(await poster.readTask(t1.taskId)).statusName}`);

  const ac1 = await poster.acceptTask(t1.taskId);
  console.log(`4. accept     -> worker paid     | tx: ${ac1.hash} | status: ${(await poster.readTask(t1.taskId)).statusName}`);

  // Flow B: post -> assign -> submit -> finalize (after reviewWindow)
  console.log("\n--- Flow B: Post -> Assign -> Submit -> Finalize ---");
  const t2 = await poster.postTask(taskAmount, deadline, "Agent Demo Task B (Finalize path)");
  console.log(`5. postTask   -> task #${t2.taskId} | tx: ${t2.hash} | status: ${(await poster.readTask(t2.taskId)).statusName}`);

  const a2 = await poster.assignWorker(t2.taskId, worker.account);
  console.log(`6. assign     -> worker assigned | tx: ${a2.hash} | status: ${(await poster.readTask(t2.taskId)).statusName}`);

  const s2 = await worker.submitResult(t2.taskId, "Result B delivered by autonomous worker");
  console.log(`7. submit     -> result hashed   | tx: ${s2.hash} | status: ${(await poster.readTask(t2.taskId)).statusName}`);

  if (isLocal) {
    const advance = Number(config.reviewWindow) + 5;
    await probe.request({ method: "evm_increaseTime" as never, params: [advance] as never });
    await probe.request({ method: "evm_mine" as never, params: [] as never });
    const f2 = await worker.finalizeTask(t2.taskId);
    console.log(`8. finalize   -> auto-settled    | tx: ${f2.hash} | status: ${(await poster.readTask(t2.taskId)).statusName}`);
  } else {
    console.log(`8. finalize   -> waiting ${config.reviewWindow}s review window on live network before calling finalizeTask(${t2.taskId})`);
  }

  console.log("\nAll steps completed cleanly.");
}

main().catch((err) => { console.error(err); process.exit(1); });
