// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script, console2} from "forge-std/Script.sol";

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {Constants} from "@uniswap/v4-core/test/utils/Constants.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {HookMiner} from "@uniswap/v4-periphery/src/utils/HookMiner.sol";

import {Deployers} from "../../test/utils/Deployers.sol";
import {MintableToken} from "../../src/mocks/MintableToken.sol";
import {AutonomousOtcHook} from "../../src/AutonomousOtcHook.sol";
import {AutonomousOtcOrderBook} from "../../src/infra/AutonomousOtcOrderBook.sol";

contract DeployAutonomousOtcLocalScript is Script, Deployers {
    function run() external {
        require(block.chainid == 31337, "local anvil only");

        deployArtifacts();

        uint256 privateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(privateKey);
        uint256 threshold = vm.envOr("OTC_THRESHOLD", uint256(5 ether));

        vm.startBroadcast(privateKey);

        MintableToken tokenA = new MintableToken("USD Alpha", "USDA", 10_000_000 ether, deployer);
        MintableToken tokenB = new MintableToken("USD Beta", "USDB", 10_000_000 ether, deployer);
        (MintableToken token0, MintableToken token1) = address(tokenA) < address(tokenB) ? (tokenA, tokenB) : (tokenB, tokenA);

        AutonomousOtcOrderBook orderBook = new AutonomousOtcOrderBook(deployer, address(0));

        uint160 flags = uint160(Hooks.BEFORE_SWAP_FLAG | Hooks.AFTER_SWAP_FLAG | Hooks.AFTER_SWAP_RETURNS_DELTA_FLAG);
        bytes memory constructorArgs = abi.encode(poolManager, orderBook, threshold);
        (address hookAddress, bytes32 salt) =
            HookMiner.find(CREATE2_FACTORY, flags, type(AutonomousOtcHook).creationCode, constructorArgs);
        AutonomousOtcHook hook = new AutonomousOtcHook{salt: salt}(poolManager, orderBook, threshold);
        require(address(hook) == hookAddress, "hook address mismatch");

        orderBook.setExecutor(address(hook));

        PoolKey memory poolKey =
            PoolKey(Currency.wrap(address(token0)), Currency.wrap(address(token1)), 3000, 60, IHooks(address(hook)));
        poolManager.initialize(poolKey, Constants.SQRT_PRICE_1_1);

        vm.stopBroadcast();

        console2.log("token0", address(token0));
        console2.log("token1", address(token1));
        console2.log("poolManager", address(poolManager));
        console2.log("positionManager", address(positionManager));
        console2.log("swapRouter", address(swapRouter));
        console2.log("orderBook", address(orderBook));
        console2.log("hook", address(hook));
        console2.log("threshold", threshold);
        console2.log("pool initialized", true);
    }

    function _etch(address target, bytes memory bytecode) internal override {
        vm.rpc("anvil_setCode", string.concat('["', vm.toString(target), '","', vm.toString(bytecode), '"]'));
    }
}
