// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {TravelAgentWallet} from "../src/TravelAgentWallet.sol";

/// @notice Deploys TravelAgentWallet (UUPS implementation + ERC1967 proxy) to Celo mainnet.
///
/// Usage:
///   forge script script/Deploy.s.sol --rpc-url celo --broadcast
///
/// Env vars:
///   PRIVATE_KEY    - deployer key (becomes the wallet owner). Required.
///   AGENT_ADDRESS  - address that operates the wallet as the agent.
///                    Defaults to the deployer if unset.
contract Deploy is Script {
    function run() external returns (TravelAgentWallet wallet, TravelAgentWallet implementation) {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerKey);
        address agent = vm.envOr("AGENT_ADDRESS", deployer);

        console.log("Deployer (owner):", deployer);
        console.log("Agent:           ", agent);

        vm.startBroadcast(deployerKey);

        implementation = new TravelAgentWallet();
        bytes memory initData = abi.encodeCall(TravelAgentWallet.initialize, (deployer, agent));
        ERC1967Proxy proxy = new ERC1967Proxy(address(implementation), initData);
        wallet = TravelAgentWallet(address(proxy));

        vm.stopBroadcast();

        console.log("Implementation deployed to:", address(implementation));
        console.log("Proxy (use this address) deployed to:", address(wallet));
    }
}
