// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

/**
 * @title  PRJCT0 — PROJECT ZERO
 * @notice Fair-launch GPU-mintable PoW memecoin on Base.
 *
 *   Total supply       : 21,000,000 PRJCT0
 *   LP premine         : 1,050,000  (5%) → deployer at construction
 *   Public mint pool   : 19,950,000 (95%) via PoW (39,900 mints)
 *
 *   Per mint           : 500 PRJCT0  (FLAT, no halving)
 *   Per-wallet cap     : 10,000 PRJCT0  (= 20 mints)
 *   Mint fee           : 0.00007 ETH  (~ $0.20 anti-spam)
 *   PoW algo           : keccak256(challenge, msg.sender, nonce) <= target
 *   Difficulty         : 8 leading hex zeros (32-bit work) — STATIC
 *
 *   Fee flow           : 100% → feeRecipient (deployer)
 *   LP autopilot       : at 25% minted (mint #9,975), contract emits
 *                        LPThresholdReached(). An off-chain bot picks this
 *                        up and seeds a Uniswap V3 pool from the recipient
 *                        wallet using 50% accumulated ETH + 1.05M premine.
 *
 * Owner powers (pre-launch only):
 *   - setFeeRecipient(addr)  — fix typo before first mint
 *   - renounce()             — permanently revoke owner role
 *
 * After first mint OR renounce: contract is immutable.
 */
contract PRJCT0 is ERC20 {
    /* ─────────── constants ─────────── */
    uint256 public constant TOTAL_SUPPLY     = 21_000_000 * 1e18;
    uint256 public constant LP_PREMINE       = 1_050_000  * 1e18;   // 5%
    uint256 public constant PUBLIC_MINT_POOL = 19_950_000 * 1e18;   // 95%
    uint256 public constant REWARD_PER_MINT  = 500 * 1e18;          // FLAT
    uint256 public constant PER_WALLET_CAP   = 10_000 * 1e18;
    uint256 public constant MINT_FEE_WEI     = 70_000_000_000_000;  // 0.00007 ETH ≈ $0.21
    uint8   public constant DIFF_HEX_ZEROS   = 8;                   // 32-bit PoW
    uint256 public constant LP_TRIGGER_MINTS = 9_975;               // 25% of 39,900

    /* ─────────── state ─────────── */
    address public owner;
    address public feeRecipient;
    bool    public renounced;

    uint256 public mintsTotal;
    uint256 public mintedFromPool;          // tracks public-mint pool consumption
    bool    public lpThresholdFired;        // one-shot event guard
    mapping(address => uint256) public mintedByAddress;

    /* ─────────── events ─────────── */
    event Mint(address indexed who, uint256 amount, uint256 mintsTotal);
    event LPThresholdReached(uint256 mintsTotal, uint256 ethBalance);
    event FeeRecipientSet(address recipient);
    event Renounced();

    /* ─────────── errors ─────────── */
    error PoolExhausted();
    error WalletCapReached();
    error InsufficientFee();
    error PuzzleFailed();
    error AlreadyRenounced();
    error NotOwner();
    error ZeroAddress();
    error MintingStarted();
    error FeePaymentFailed();

    constructor(address _feeRecipient) ERC20("PROJECT ZERO", "PRJCT0") {
        if (_feeRecipient == address(0)) revert ZeroAddress();
        owner = msg.sender;
        feeRecipient = _feeRecipient;
        // 5% LP premine to the deployer wallet (which IS the fee recipient by default).
        // This is the supply the LP autopilot bot will pair with ETH on threshold.
        _mint(_feeRecipient, LP_PREMINE);
        emit FeeRecipientSet(_feeRecipient);
    }

    /* ─────────── public read helpers ─────────── */

    /// @notice keccak256 puzzle target — value must be <= this.
    /// @dev    virtual so test harness can lower difficulty without touching production constants.
    function currentTarget() public pure virtual returns (uint256) {
        // 256 - (4 * DIFF_HEX_ZEROS) bits of search space
        return type(uint256).max >> (4 * uint256(DIFF_HEX_ZEROS));
    }

    /// @notice challenge rotates every 256 mints to discourage precomputation.
    ///         keyed to (epoch, chainid, contract addr) — fully deterministic on-chain,
    ///         per-wallet binding happens inside powHash() via msg.sender.
    function currentChallenge() public view returns (bytes32) {
        uint256 epoch = mintsTotal / 256;
        return keccak256(abi.encodePacked(epoch, block.chainid, address(this)));
    }

    /// @notice the canonical PoW hash a miner must satisfy
    function powHash(address miner, uint256 nonce) public view returns (bytes32) {
        return keccak256(abi.encodePacked(currentChallenge(), miner, nonce));
    }

    /// @notice true if (miner, nonce) satisfies current puzzle
    function checkWork(address miner, uint256 nonce) public view returns (bool) {
        return uint256(powHash(miner, nonce)) <= currentTarget();
    }

    /// @notice helper for UI / miners
    function miningState() external view returns (
        uint256 totalMintedSupply,
        uint256 totalSupplyCap,
        uint256 publicPoolMinted,
        uint256 publicPoolCap,
        uint256 mintsCount,
        uint256 reward,
        uint256 fee,
        uint256 walletCap,
        uint8   diffHexZeros,
        bool    lpFired
    ) {
        totalMintedSupply = totalSupply();
        totalSupplyCap    = TOTAL_SUPPLY;
        publicPoolMinted  = mintedFromPool;
        publicPoolCap     = PUBLIC_MINT_POOL;
        mintsCount        = mintsTotal;
        reward            = REWARD_PER_MINT;
        fee               = MINT_FEE_WEI;
        walletCap         = PER_WALLET_CAP;
        diffHexZeros      = DIFF_HEX_ZEROS;
        lpFired           = lpThresholdFired;
    }

    /* ─────────── mint ─────────── */

    /// @notice solve the PoW puzzle, pay $0.20 fee, get 500 PRJCT0.
    /// @param  nonce  uint256 such that checkWork(msg.sender, nonce) is true
    function mint(uint256 nonce) external payable {
        if (msg.value < MINT_FEE_WEI) revert InsufficientFee();
        if (!checkWork(msg.sender, nonce)) revert PuzzleFailed();
        if (mintedFromPool + REWARD_PER_MINT > PUBLIC_MINT_POOL) revert PoolExhausted();
        if (mintedByAddress[msg.sender] + REWARD_PER_MINT > PER_WALLET_CAP) revert WalletCapReached();

        mintedByAddress[msg.sender] += REWARD_PER_MINT;
        mintedFromPool              += REWARD_PER_MINT;
        unchecked { mintsTotal += 1; }

        _mint(msg.sender, REWARD_PER_MINT);

        // Forward fee to recipient (100% — single wallet)
        (bool ok, ) = feeRecipient.call{value: MINT_FEE_WEI}("");
        if (!ok) revert FeePaymentFailed();

        // Refund overpayment
        if (msg.value > MINT_FEE_WEI) {
            (bool refundOk, ) = msg.sender.call{value: msg.value - MINT_FEE_WEI}("");
            require(refundOk, "refund failed");
        }

        emit Mint(msg.sender, REWARD_PER_MINT, mintsTotal);

        // Fire LP threshold event ONCE when public mint hits 25% of pool
        if (!lpThresholdFired && mintsTotal >= LP_TRIGGER_MINTS) {
            lpThresholdFired = true;
            emit LPThresholdReached(mintsTotal, feeRecipient.balance);
        }
    }

    /* ─────────── owner — pre-launch only ─────────── */

    modifier onlyOwner() { if (msg.sender != owner) revert NotOwner(); _; }
    modifier preLaunch() { if (mintsTotal != 0) revert MintingStarted(); _; }

    /// @notice owner can adjust feeRecipient ONCE before first mint
    function setFeeRecipient(address _recipient) external onlyOwner preLaunch {
        if (_recipient == address(0)) revert ZeroAddress();
        if (renounced) revert AlreadyRenounced();
        feeRecipient = _recipient;
        emit FeeRecipientSet(_recipient);
    }

    /// @notice permanently revoke owner role
    function renounce() external onlyOwner {
        renounced = true;
        owner = address(0);
        emit Renounced();
    }
}
