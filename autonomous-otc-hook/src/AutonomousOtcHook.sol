// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {BeforeSwapDelta, BeforeSwapDeltaLibrary} from "@uniswap/v4-core/src/types/BeforeSwapDelta.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";

import {BaseHook} from "@openzeppelin/uniswap-hooks/src/base/BaseHook.sol";
import {CurrencySettler} from "@openzeppelin/uniswap-hooks/src/utils/CurrencySettler.sol";

import {AutonomousOtcOrderBook} from "./infra/AutonomousOtcOrderBook.sol";

contract AutonomousOtcHook is BaseHook {
    using SafeERC20 for IERC20;
    using CurrencySettler for Currency;

    struct HookIntent {
        uint256 orderId;
        address trader;
        address maker;
        int24 priceAdjustmentBps;
        uint128 minOutputAmount;
    }

    AutonomousOtcOrderBook public immutable orderBook;
    uint256 public immutable threshold;
    HookIntent private _activeIntent;

    error UnsupportedSwapMode();
    error OtcRoutingRequired();
    error InvalidIntent();
    error OutputBelowAuthorizedFloor();

    event LargeFlowMatched(uint256 indexed orderId, address indexed trader, uint256 inputAmount, uint256 outputAmount);

    constructor(IPoolManager _poolManager, AutonomousOtcOrderBook _orderBook, uint256 _threshold) BaseHook(_poolManager) {
        orderBook = _orderBook;
        threshold = _threshold;
    }

    function getHookPermissions() public pure override returns (Hooks.Permissions memory permissions) {
        return Hooks.Permissions({
            beforeInitialize: false,
            afterInitialize: false,
            beforeAddLiquidity: false,
            afterAddLiquidity: false,
            beforeRemoveLiquidity: false,
            afterRemoveLiquidity: false,
            beforeSwap: true,
            afterSwap: true,
            beforeDonate: false,
            afterDonate: false,
            beforeSwapReturnDelta: false,
            afterSwapReturnDelta: true,
            afterAddLiquidityReturnDelta: false,
            afterRemoveLiquidityReturnDelta: false
        });
    }

    function _beforeSwap(address, PoolKey calldata, SwapParams calldata params, bytes calldata hookData)
        internal
        override
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        if (params.amountSpecified >= 0) revert UnsupportedSwapMode();

        uint256 amountIn = uint256(-params.amountSpecified);
        if (amountIn < threshold) {
            delete _activeIntent;
            return (this.beforeSwap.selector, BeforeSwapDeltaLibrary.ZERO_DELTA, 0);
        }

        if (hookData.length == 0) revert OtcRoutingRequired();
        (AutonomousOtcOrderBook.FillAuthorization memory authorization, bytes memory signature) =
            abi.decode(hookData, (AutonomousOtcOrderBook.FillAuthorization, bytes));
        if (authorization.amountIn != amountIn) revert InvalidIntent();

        AutonomousOtcOrderBook.RangeOrder memory order =
            orderBook.consumeSignedAuthorization(authorization, signature, params.zeroForOne);

        _activeIntent = HookIntent({
            orderId: authorization.orderId,
            trader: authorization.trader,
            maker: order.maker,
            priceAdjustmentBps: order.priceAdjustmentBps,
            minOutputAmount: authorization.minOutputAmount
        });
        return (this.beforeSwap.selector, BeforeSwapDeltaLibrary.ZERO_DELTA, 0);
    }

    function _afterSwap(address, PoolKey calldata key, SwapParams calldata params, BalanceDelta delta, bytes calldata)
        internal
        override
        returns (bytes4, int128)
    {
        HookIntent memory intent = _activeIntent;
        delete _activeIntent;
        if (intent.orderId == 0) return (this.afterSwap.selector, 0);

        uint256 inputAmount = params.zeroForOne ? uint256(uint128(-delta.amount0())) : uint256(uint128(-delta.amount1()));
        uint256 outputAmount = params.zeroForOne ? uint256(uint128(delta.amount1())) : uint256(uint128(delta.amount0()));
        if (outputAmount < intent.minOutputAmount) revert OutputBelowAuthorizedFloor();

        Currency outputCurrency = params.zeroForOne ? key.currency1 : key.currency0;
        int128 hookDelta = 0;

        if (intent.priceAdjustmentBps > 0) {
            uint256 premium = (outputAmount * uint24(intent.priceAdjustmentBps)) / 10_000;
            outputCurrency.take(poolManager, address(this), premium, true);
            outputCurrency.settle(poolManager, address(this), premium, true);
            outputCurrency.take(poolManager, intent.maker, premium, false);
            hookDelta = int128(uint128(premium));
        } else if (intent.priceAdjustmentBps < 0) {
            uint256 discount = (outputAmount * uint24(-intent.priceAdjustmentBps)) / 10_000;
            if (discount > 0) {
                orderBook.payoutDiscount(intent.orderId, intent.trader, discount);
            }
        }

        emit LargeFlowMatched(intent.orderId, intent.trader, inputAmount, outputAmount);
        return (this.afterSwap.selector, hookDelta);
    }
}
