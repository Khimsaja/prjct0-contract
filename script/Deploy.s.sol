// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";
import {console2} from "forge-std/console2.sol";
import {PRJCT0} from "../src/PRJCT0.sol";

/**
 * Deploy script for PRJCT0 on Base mainnet (chain 8453).
 *
 * Reads PRIVATE_KEY from .env (loaded by forge automatically).
 * The deployer wallet IS the feeRecipient (single wallet design).
 *
 * Run:
 *   forge script script/Deploy.s.sol:DeployPRJCT0 \
 *     --rpc-url $BASE_RPC_URL \
 *     --broadcast \
 *     --verify \
 *     --etherscan-api-key $BASESCAN_API_KEY
 *
 * Dry-run (no broadcast):
 *   forge script script/Deploy.s.sol:DeployPRJCT0 \
 *     --rpc-url $BASE_RPC_URL
 */
contract DeployPRJCT0 is Script {
    function run() external returns (PRJCT0 token) {
        uint256 pk = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(pk);

        console2.log("=== PRJCT0 Deploy ===");
        console2.log("Deployer:", deployer);
        console2.log("Chain ID:", block.chainid);
        console2.log("Balance: ", deployer.balance);

        vm.startBroadcast(pk);
        token = new PRJCT0(deployer);
        vm.stopBroadcast();

        console2.log("=== Deployed ===");
        console2.log("Token address:    ", address(token));
        console2.log("Name:             ", token.name());
        console2.log("Symbol:           ", token.symbol());
        console2.log("Total supply now: ", token.totalSupply());
        console2.log("Deployer balance: ", token.balanceOf(deployer));
        console2.log("Fee recipient:    ", token.feeRecipient());
        console2.log("Difficulty:       ", token.DIFF_HEX_ZEROS());
        console2.log("Mint fee (wei):   ", token.MINT_FEE_WEI());
    }
}
