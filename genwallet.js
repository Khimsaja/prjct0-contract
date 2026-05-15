#!/usr/bin/env node
/**
 * SAFE wallet generator for PRJCT0 deployment.
 *
 * SECURITY DESIGN:
 *   - Generates a fresh EVM wallet via viem's audited generatePrivateKey().
 *   - Writes private key to wallet.txt with mode 0600 (root-only).
 *   - stdout prints ONLY the address + the file path.
 *   - The PK NEVER touches stdout, never enters the agent's transcript,
 *     never gets cat'd or logged.
 *
 * NEXT STEPS (user, manually):
 *   1. nano /root/prjct0-contract/wallet.txt           # view PK
 *   2. import that PK into MetaMask (optional, if you want to manage on phone)
 *   3. fund the printed address with ~0.0005 ETH on Base mainnet
 *   4. tell the agent: "done"
 *   5. agent runs deploy script — PK stays in mode-600 file the whole time
 *   6. AFTER deploy + verify success: shred -u /root/prjct0-contract/wallet.txt
 */

const fs   = require("fs");
const path = require("path");

const { generatePrivateKey, privateKeyToAccount } = require("viem/accounts");

const pk = generatePrivateKey();
const account = privateKeyToAccount(pk);

const outPath = path.join(__dirname, "wallet.txt");
const body =
`# PRJCT0 deploy wallet — KEEP PRIVATE
# generated: ${new Date().toISOString()}
# address  : ${account.address}
PRIVATE_KEY=${pk}
ADDRESS=${account.address}
`;

fs.writeFileSync(outPath, body, { mode: 0o600 });
fs.chmodSync(outPath, 0o600);

console.log("");
console.log("✅ Wallet generated.");
console.log("");
console.log("   Address : " + account.address);
console.log("   File    : " + outPath + " (mode 600)");
console.log("");
console.log("NEXT STEPS:");
console.log("   1. open file:    nano " + outPath);
console.log("   2. fund address with ~0.0005 ETH on Base mainnet");
console.log("   3. tell the agent: 'done'");
console.log("");
console.log("⚠️  PK was NEVER printed to stdout. It only exists in:");
console.log("    - " + outPath);
console.log("    - the wallet itself (until you export)");
console.log("");
