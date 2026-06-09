// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script, console2} from "forge-std/Script.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {LiquidityAmounts} from "@uniswap/v4-core/test/utils/LiquidityAmounts.sol";
import {Constants} from "@uniswap/v4-core/test/utils/Constants.sol";
import {IPositionManager} from "@uniswap/v4-periphery/src/interfaces/IPositionManager.sol";

import {Deployers} from "../../test/utils/Deployers.sol";
import {EasyPosm} from "../../test/utils/libraries/EasyPosm.sol";

contract InitializePoolAndAddLiquidityScript is Script, Deployers {
    using EasyPosm for IPositionManager;
    function run() external {
        deployArtifacts();

        uint256 privateKey = vm.envUint("PRIVATE_KEY");
        address hook = vm.envAddress("HOOK");
        address tokenA = vm.envAddress("TOKEN0");
        address tokenB = vm.envAddress("TOKEN1");
        uint24 fee = uint24(vm.envOr("POOL_FEE", uint256(3000)));
        int24 tickSpacing = int24(int256(vm.envOr("TICK_SPACING", uint256(60))));
        uint128 liquidityAmount = uint128(vm.envOr("INITIAL_LIQUIDITY", uint256(100 ether)));

        (address token0, address token1) = tokenA < tokenB ? (tokenA, tokenB) : (tokenB, tokenA);
        PoolKey memory poolKey =
            PoolKey(Currency.wrap(token0), Currency.wrap(token1), fee, tickSpacing, IHooks(hook));

        vm.startBroadcast(privateKey);

        IERC20(token0).approve(address(permit2), type(uint256).max);
        IERC20(token1).approve(address(permit2), type(uint256).max);
        permit2.approve(token0, address(positionManager), type(uint160).max, type(uint48).max);
        permit2.approve(token1, address(positionManager), type(uint160).max, type(uint48).max);

        poolManager.initialize(poolKey, Constants.SQRT_PRICE_1_1);

        int24 tickLower = TickMath.minUsableTick(tickSpacing);
        int24 tickUpper = TickMath.maxUsableTick(tickSpacing);
        (uint256 amount0Expected, uint256 amount1Expected) = LiquidityAmounts.getAmountsForLiquidity(
            Constants.SQRT_PRICE_1_1,
            TickMath.getSqrtPriceAtTick(tickLower),
            TickMath.getSqrtPriceAtTick(tickUpper),
            liquidityAmount
        );

        positionManager.mint(
            poolKey,
            tickLower,
            tickUpper,
            liquidityAmount,
            amount0Expected + 1,
            amount1Expected + 1,
            msg.sender,
            block.timestamp + 1 hours,
            Constants.ZERO_BYTES
        );

        vm.stopBroadcast();

        console2.log("pool initialized with hook", hook);
        console2.log("token0", token0);
        console2.log("token1", token1);
        console2.log("initial liquidity", uint256(liquidityAmount));
    }

    function _etch(address, bytes memory) internal pure override {
        revert("etch unsupported");
    }
}
