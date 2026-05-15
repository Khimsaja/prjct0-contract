// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {PRJCT0} from "../src/PRJCT0.sol";

/// Test subclass that lowers difficulty so brute-force search runs in EVM gas budget.
/// Production contract keeps DIFF=8; this only changes target() for testing.
contract PRJCT0Testable is PRJCT0 {
    constructor(address _feeRecipient) PRJCT0(_feeRecipient) {}

    function currentTarget() public pure override returns (uint256) {
        // Override to 4 leading hex zeros (~65k hashes/solve) so tests run fast.
        return type(uint256).max >> (4 * 4);
    }
}

contract PRJCT0Test is Test {
    PRJCT0Testable public token;
    address public deployer = address(0xDEADBEEF);
    address public miner    = address(0xA11CE);

    function setUp() public {
        vm.prank(deployer);
        token = new PRJCT0Testable(deployer);
        vm.deal(miner, 10 ether);
    }

    /// brute-force a valid nonce for `who` at the current contract state
    function _findNonce(address who) internal view returns (uint256) {
        for (uint256 n = 0; n < 1_000_000; n++) {
            if (token.checkWork(who, n)) return n;
        }
        revert("no nonce found");
    }

    function test_constants() public view {
        assertEq(token.TOTAL_SUPPLY(), 21_000_000 * 1e18);
        assertEq(token.LP_PREMINE(), 1_050_000 * 1e18);
        assertEq(token.PUBLIC_MINT_POOL(), 19_950_000 * 1e18);
        assertEq(token.REWARD_PER_MINT(), 500 * 1e18);
        assertEq(token.PER_WALLET_CAP(), 10_000 * 1e18);
        assertEq(token.MINT_FEE_WEI(), 70_000_000_000_000);
        assertEq(token.DIFF_HEX_ZEROS(), 8);
        assertEq(token.LP_TRIGGER_MINTS(), 9_975);
    }

    function test_lp_premine_to_deployer() public view {
        // 5% premine landed in deployer wallet at construction
        assertEq(token.balanceOf(deployer), 1_050_000 * 1e18);
        assertEq(token.totalSupply(), 1_050_000 * 1e18);
    }

    function test_mint_pays_fee_and_gets_reward() public {
        uint256 nonce = _findNonce(miner);
        uint256 deployerBalBefore = deployer.balance;

        vm.prank(miner);
        token.mint{value: 0.0001 ether}(nonce);

        // reward
        assertEq(token.balanceOf(miner), 500 * 1e18);
        assertEq(token.mintedByAddress(miner), 500 * 1e18);
        assertEq(token.mintsTotal(), 1);
        assertEq(token.mintedFromPool(), 500 * 1e18);

        // 100% fee to recipient
        assertEq(deployer.balance - deployerBalBefore, 70_000_000_000_000);

        // overpayment refunded
        assertEq(miner.balance, 10 ether - 70_000_000_000_000);
    }

    function test_mint_reverts_on_low_fee() public {
        uint256 nonce = _findNonce(miner);
        vm.prank(miner);
        vm.expectRevert(PRJCT0.InsufficientFee.selector);
        token.mint{value: 1}(nonce);
    }

    function test_mint_reverts_on_bad_nonce() public {
        vm.prank(miner);
        vm.expectRevert(PRJCT0.PuzzleFailed.selector);
        token.mint{value: 0.0001 ether}(uint256(keccak256("bad")));
    }

    function test_renounce_locks_owner() public {
        vm.prank(deployer);
        token.renounce();
        assertTrue(token.renounced());
        assertEq(token.owner(), address(0));

        vm.expectRevert(PRJCT0.NotOwner.selector);
        token.setFeeRecipient(address(1));
    }

    function test_setFeeRecipient_blocked_after_first_mint() public {
        uint256 nonce = _findNonce(miner);
        vm.prank(miner);
        token.mint{value: 0.0001 ether}(nonce);

        vm.prank(deployer);
        vm.expectRevert(PRJCT0.MintingStarted.selector);
        token.setFeeRecipient(address(0xBABE));
    }

    function test_only_owner_can_set_recipient() public {
        vm.prank(miner);
        vm.expectRevert(PRJCT0.NotOwner.selector);
        token.setFeeRecipient(address(0xBABE));
    }

    function test_wallet_cap_smoke() public {
        // 2 mints — proves accounting works. Full 20-mint loop is too gas-heavy in EVM.
        for (uint256 i = 0; i < 2; i++) {
            uint256 nonce = _findNonce(miner);
            vm.prank(miner);
            token.mint{value: 0.0001 ether}(nonce);
        }
        assertEq(token.mintedByAddress(miner), 1_000 * 1e18);
        assertEq(token.mintsTotal(), 2);
        assertEq(token.mintedFromPool(), 1_000 * 1e18);
    }

    function test_overpay_refunded() public {
        uint256 nonce = _findNonce(miner);
        uint256 balBefore = miner.balance;
        vm.prank(miner);
        token.mint{value: 1 ether}(nonce);
        assertEq(miner.balance, balBefore - 70_000_000_000_000);
    }

    function test_lp_event_does_not_fire_early() public {
        uint256 nonce = _findNonce(miner);
        vm.recordLogs();
        vm.prank(miner);
        token.mint{value: 0.0001 ether}(nonce);
        // Mint event should fire, LPThresholdReached should NOT
        assertFalse(token.lpThresholdFired());
    }

    function test_zero_fee_recipient_reverts_at_construction() public {
        vm.expectRevert(PRJCT0.ZeroAddress.selector);
        new PRJCT0Testable(address(0));
    }

    function test_pool_supply_split() public view {
        // After construction: 1.05M premine, 19.95M still mintable
        assertEq(token.totalSupply(), 1_050_000 * 1e18);
        assertEq(token.PUBLIC_MINT_POOL(), 19_950_000 * 1e18);
        assertEq(token.totalSupply() + token.PUBLIC_MINT_POOL(), token.TOTAL_SUPPLY());
    }
}
