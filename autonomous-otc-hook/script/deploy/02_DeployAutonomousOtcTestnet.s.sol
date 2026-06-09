// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script, console2} from "forge-std/Script.sol";

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {HookMiner} from "@uniswap/v4-periphery/src/utils/HookMiner.sol";

import {Deployers} from "../../test/utils/Deployers.sol";
import {AutonomousOtcHook} from "../../src/AutonomousOtcHook.sol";
import {AutonomousOtcOrderBook} from "../../src/infra/AutonomousOtcOrderBook.sol";

contract DeployAutonomousOtcTestnetScript is Script, Deployers {
    function run() external {
        require(block.chainid != 31337, "use local script for anvil");

        deployArtifacts();

        uint256 privateKey = vm.envUint("PRIVATE_KEY");
        address orderBookAdmin = vm.envAddress("ORDERBOOK_ADMIN");
        uint256 threshold = vm.envOr("OTC_THRESHOLD", uint256(5 ether));

        vm.startBroadcast(privateKey);

        AutonomousOtcOrderBook orderBook = new AutonomousOtcOrderBook(orderBookAdmin, address(0));

        uint160 flags = uint160(Hooks.BEFORE_SWAP_FLAG | Hooks.AFTER_SWAP_FLAG | Hooks.AFTER_SWAP_RETURNS_DELTA_FLAG);
        bytes memory constructorArgs = abi.encode(poolManager, orderBook, threshold);
        (address hookAddress, bytes32 salt) =
            HookMiner.find(CREATE2_FACTORY, flags, type(AutonomousOtcHook).creationCode, constructorArgs);
        AutonomousOtcHook hook = new AutonomousOtcHook{salt: salt}(poolManager, orderBook, threshold);
        require(address(hook) == hookAddress, "hook address mismatch");

        if (orderBookAdmin == vm.addr(privateKey)) {
            orderBook.setExecutor(address(hook));
        }

        vm.stopBroadcast();

        console2.log("chainId", block.chainid);
        console2.log("poolManager", address(poolManager));
        console2.log("positionManager", address(positionManager));
        console2.log("swapRouter", address(swapRouter));
        console2.log("orderBook", address(orderBook));
        console2.log("hook", address(hook));
        console2.log("threshold", threshold);
        if (orderBookAdmin != vm.addr(privateKey)) {
            console2.log("NOTE: ORDERBOOK_ADMIN differs from broadcaster; call setExecutor(hook) separately.");
        }
    }

    function _etch(address, bytes memory) internal pure override {
        revert("etch unsupported");
    }
}
