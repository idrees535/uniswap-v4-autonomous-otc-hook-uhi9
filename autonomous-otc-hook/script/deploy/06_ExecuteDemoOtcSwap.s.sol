// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script, console2} from "forge-std/Script.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";

import {Deployers} from "../../test/utils/Deployers.sol";
import {AutonomousOtcOrderBook} from "../../src/infra/AutonomousOtcOrderBook.sol";

contract ExecuteDemoOtcSwapScript is Script, Deployers {
    function run() external {
        deployArtifacts();

        uint256 privateKey = vm.envUint("PRIVATE_KEY");
        address trader = vm.addr(privateKey);

        address hookAddress = vm.envAddress("HOOK");
        address orderBookAddress = vm.envAddress("ORDERBOOK");
        address tokenA = vm.envAddress("TOKEN0");
        address tokenB = vm.envAddress("TOKEN1");
        uint24 fee = uint24(vm.envOr("POOL_FEE", uint256(3000)));
        int24 tickSpacing = int24(int256(vm.envOr("TICK_SPACING", uint256(60))));

        bool zeroForOne = vm.envBool("ZERO_FOR_ONE");
        uint256 amountIn = vm.envUint("DEMO_SWAP_AMOUNT_IN");
        uint256 minOutputAmount = vm.envUint("DEMO_MIN_OUTPUT");
        uint256 orderId = vm.envUint("DEMO_ORDER_ID");
        uint256 nonce = vm.envOr("DEMO_SWAP_NONCE", uint256(1));
        uint64 deadline = uint64(block.timestamp + vm.envOr("DEMO_SWAP_TTL", uint256(1 hours)));

        (address token0, address token1) = tokenA < tokenB ? (tokenA, tokenB) : (tokenB, tokenA);
        PoolKey memory poolKey =
            PoolKey(Currency.wrap(token0), Currency.wrap(token1), fee, tickSpacing, IHooks(hookAddress));

        AutonomousOtcOrderBook orderBook = AutonomousOtcOrderBook(orderBookAddress);
        AutonomousOtcOrderBook.FillAuthorization memory authorization = AutonomousOtcOrderBook.FillAuthorization({
            orderId: orderId,
            trader: trader,
            amountIn: uint128(amountIn),
            minOutputAmount: uint128(minOutputAmount),
            nonce: nonce,
            deadline: deadline
        });

        bytes32 digest = orderBook.hashFillAuthorization(authorization);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(privateKey, digest);
        bytes memory signature = abi.encodePacked(r, s, v);
        bytes memory hookData = abi.encode(authorization, signature);

        address inputToken = zeroForOne ? token0 : token1;

        vm.startBroadcast(privateKey);
        IERC20(inputToken).approve(address(permit2), type(uint256).max);
        IERC20(inputToken).approve(address(swapRouter), type(uint256).max);
        permit2.approve(inputToken, address(poolManager), type(uint160).max, type(uint48).max);

        BalanceDelta delta =
            swapRouter.swapExactTokensForTokens(amountIn, 0, zeroForOne, poolKey, hookData, trader, block.timestamp + 1 hours);
        vm.stopBroadcast();

        console2.log("chainId", block.chainid);
        console2.log("trader", trader);
        console2.log("orderId", orderId);
        console2.log("amount0 delta", delta.amount0());
        console2.log("amount1 delta", delta.amount1());
    }

    function _etch(address, bytes memory) internal pure override {
        revert("etch unsupported");
    }
}
