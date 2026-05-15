# PRJCT0 — PROJECT ZERO

> Fair-launch GPU-mintable PoW memecoin on Base mainnet.

```
╔═══════════════════════════════════════════════════╗
║                                                   ║
║     ██████╗ ██████╗      ██╗ ██████╗████████╗ ██████╗ 
║     ██╔══██╗██╔══██╗     ██║██╔════╝╚══██╔══╝██╔═████╗
║     ██████╔╝██████╔╝     ██║██║        ██║   ██║██╔██║
║     ██╔═══╝ ██╔══██╗██   ██║██║        ██║   ████╔╝██║
║     ██║     ██║  ██║╚█████╔╝╚██████╗   ██║   ╚██████╔╝
║     ╚═╝     ╚═╝  ╚═╝ ╚════╝  ╚═════╝   ╚═╝    ╚═════╝ 
║                                                   ║
╚═══════════════════════════════════════════════════╝
```

---

## What is this

PRJCT0 is a **fair-launch** memecoin on Base where the only way to earn the supply is by solving a keccak256 PoW puzzle on-chain. No team allocation, no presale, no VC. Anyone with a GPU (or a lot of patience) can mine.

## Tokenomics

| | |
|---|---|
| **Total supply** | 21,000,000 PRJCT0 |
| **LP premine** | 1,050,000 (5%) — paired with ETH at 25% mint threshold, locked 1y |
| **Public mint** | 19,950,000 (95%) via PoW |
| **Per mint** | 500 PRJCT0 (flat, no halving) |
| **Per-wallet cap** | 10,000 PRJCT0 (= 20 mints) |
| **Mint fee** | 0.00007 ETH (~$0.20 anti-spam) |
| **Difficulty** | 8 leading hex zeros (32-bit keccak256) |
| **Chain** | Base mainnet |
| **Owner** | Renounced after deploy (no admin powers post-launch) |

## How mining works

1. Solve `keccak256(challenge ‖ msg.sender ‖ nonce) ≤ target`
2. `target = uint256.max >> 32` (32-bit difficulty)
3. `challenge` rotates every 256 mints to prevent precomputation
4. Submit `mint(nonce)` with `0.00007 ETH` fee
5. Get 500 PRJCT0 per successful mint

Average solve time on RTX 5070 Ti: ~1.7 seconds. CPU mining is technically possible but slow (~1 hour/solve on a typical desktop).

## LP autopilot

When the **9,975th mint** happens (= 25% of public pool), the contract emits `LPThresholdReached`. An off-chain bot listens for this event and:

1. Pulls `accumulated_ETH × 50%` from the fee recipient wallet
2. Pairs with the 1.05M PRJCT0 premine
3. Seeds a Uniswap V3 pool (1% fee tier)
4. Locks the LP NFT for 1 year via UNCX

The other 50% of accumulated ETH stays in the treasury for ongoing development / bounties.

## Repo layout

```
.
├── src/PRJCT0.sol              ← the contract
├── test/PRJCT0.t.sol           ← Foundry tests (13 passing)
├── script/Deploy.s.sol         ← deploy script
├── genwallet.js                ← safe wallet generator (mode-600 file)
├── foundry.toml
└── .env.example
```

## Building & testing

```bash
# Install Foundry if you don't have it
curl -L https://foundry.paradigm.xyz | bash
foundryup

# Install deps (forge-std + OpenZeppelin)
forge install foundry-rs/forge-std --no-git
forge install OpenZeppelin/openzeppelin-contracts --no-git

# Build
forge build

# Test
forge test -vv
```

Expected: **13/13 tests passing**.

## Deploying (Base mainnet)

```bash
# 1. Generate a fresh wallet (writes to wallet.txt mode 600 — never prints PK to stdout)
node genwallet.js

# 2. Open wallet.txt manually with your editor, copy address, fund with ~0.0005 ETH on Base

# 3. Deploy
PRIVATE_KEY=$(grep '^PRIVATE_KEY=' wallet.txt | cut -d= -f2) \
  forge script script/Deploy.s.sol:DeployPRJCT0 \
  --rpc-url https://mainnet.base.org \
  --broadcast \
  --verify \
  --etherscan-api-key YOUR_BASESCAN_API_KEY
```

The deploy mints 1.05M PRJCT0 (5% LP premine) directly into the deployer wallet at construction.

## Security

- ✅ No admin keys after `renounce()`
- ✅ `setFeeRecipient` blocked after first mint
- ✅ ERC20 from OpenZeppelin (audited)
- ✅ Custom errors (cheap reverts)
- ✅ Fee path uses `.call{value: …}` with revert-on-failure
- ✅ Overpayment auto-refund
- ⚠️ **Not formally audited.** Use at your own risk.

## License

MIT
