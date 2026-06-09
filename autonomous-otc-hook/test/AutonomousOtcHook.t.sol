// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {MockERC20} from "solmate/src/test/utils/mocks/MockERC20.sol";

import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {LiquidityAmounts} from "@uniswap/v4-core/test/utils/LiquidityAmounts.sol";
import {Constants} from "@uniswap/v4-core/test/utils/Constants.sol";
import {IPositionManager} from "@uniswap/v4-periphery/src/interfaces/IPositionManager.sol";

import {EasyPosm} from "./utils/libraries/EasyPosm.sol";
import {BaseTest} from "./utils/BaseTest.sol";
import {AutonomousOtcHook} from "../src/AutonomousOtcHook.sol";
import {AutonomousOtcOrderBook} from "../src/infra/AutonomousOtcOrderBook.sol";

contract AutonomousOtcHookTest is BaseTest {
    using EasyPosm for IPositionManager;

    uint256 constant TRADER_PK = 0xB0B;

    Currency currency0;
    Currency currency1;
    PoolKey poolKey;
    AutonomousOtcHook hook;
    AutonomousOtcOrderBook orderBook;
    address maker = address(0xCAFE);
    address trader;

    function setUp() public {
        deployArtifactsAndLabel();
        (currency0, currency1) = deployCurrencyPair();
        address flags = address(
            uint160(Hooks.BEFORE_SWAP_FLAG | Hooks.AFTER_SWAP_FLAG | Hooks.AFTER_SWAP_RETURNS_DELTA_FLAG) ^ (0xAAAA << 144)
        );
        orderBook = new AutonomousOtcOrderBook(address(this), flags);
        deployCodeTo("AutonomousOtcHook.sol:AutonomousOtcHook", abi.encode(poolManager, orderBook, 5 ether), flags);
        hook = AutonomousOtcHook(flags);
        trader = vm.addr(TRADER_PK);

        poolKey = PoolKey(currency0, currency1, 3000, 60, IHooks(hook));
        poolManager.initialize(poolKey, Constants.SQRT_PRICE_1_1);

        int24 tickLower = TickMath.minUsableTick(poolKey.tickSpacing);
        int24 tickUpper = TickMath.maxUsableTick(poolKey.tickSpacing);
        uint128 liquidityAmount = 100e18;
        (uint256 amount0Expected, uint256 amount1Expected) = LiquidityAmounts.getAmountsForLiquidity(
            Constants.SQRT_PRICE_1_1,
            TickMath.getSqrtPriceAtTick(tickLower),
            TickMath.getSqrtPriceAtTick(tickUpper),
            liquidityAmount
        );
        positionManager.mint(
            poolKey, tickLower, tickUpper, liquidityAmount, amount0Expected + 1, amount1Expected + 1, address(this), block.timestamp, Constants.ZERO_BYTES
        );

        MockERC20 token0 = MockERC20(Currency.unwrap(currency0));
        MockERC20 token1 = MockERC20(Currency.unwrap(currency1));
        token0.transfer(trader, 30 ether);
        token1.transfer(trader, 30 ether);

        vm.startPrank(trader);
        token0.approve(address(permit2), type(uint256).max);
        token1.approve(address(permit2), type(uint256).max);
        token0.approve(address(swapRouter), type(uint256).max);
        token1.approve(address(swapRouter), type(uint256).max);
        permit2.approve(address(token0), address(poolManager), type(uint160).max, type(uint48).max);
        permit2.approve(address(token1), address(poolManager), type(uint160).max, type(uint48).max);
        vm.stopPrank();
    }

    function testLargeFlowNeedsPrivateLiquidityLayer() public {
        swapRouter.swapExactTokensForTokens(1 ether, 0, true, poolKey, "", address(this), block.timestamp + 1);

        vm.expectRevert();
        swapRouter.swapExactTokensForTokens(6 ether, 0, true, poolKey, "", address(this), block.timestamp + 1);
    }

    function testLargeFlowMatchesDiscountOrder() public {
        MockERC20 token1 = MockERC20(Currency.unwrap(currency1));
        token1.transfer(maker, 20 ether);

        vm.startPrank(maker);
        token1.approve(address(orderBook), type(uint256).max);
        uint256 orderId =
            orderBook.createRangeOrder(trader, address(token1), true, 5 ether, 10 ether, 12 ether, -500, uint64(block.timestamp + 1 days));
        orderBook.fundEscrow(orderId, 5 ether);
        vm.stopPrank();

        uint256 beforeEscrow = token1.balanceOf(address(orderBook));
        vm.prank(trader);
        swapRouter.swapExactTokensForTokens(
            6 ether,
            0,
            true,
            poolKey,
            abi.encode(
                _auth(orderId, trader, 6 ether, 5 ether, 1, uint64(block.timestamp + 1 hours)),
                _sign(orderId, 6 ether, 5 ether, 1, uint64(block.timestamp + 1 hours))
            ),
            trader,
            block.timestamp + 1
        );

        assertLt(token1.balanceOf(address(orderBook)), beforeEscrow);
    }

    function testReplayNonceInvalidatedAndBatchOrdersSupported() public {
        MockERC20 token1 = MockERC20(Currency.unwrap(currency1));
        token1.transfer(maker, 30 ether);

        AutonomousOtcOrderBook.RangeOrderParams[] memory params = new AutonomousOtcOrderBook.RangeOrderParams[](2);
        params[0] = AutonomousOtcOrderBook.RangeOrderParams({
            taker: trader,
            escrowToken: address(token1),
            zeroForOne: true,
            minClipSize: 5 ether,
            maxClipSize: 10 ether,
            totalInput: 12 ether,
            priceAdjustmentBps: -500,
            expiry: uint64(block.timestamp + 1 days)
        });
        params[1] = AutonomousOtcOrderBook.RangeOrderParams({
            taker: trader,
            escrowToken: address(token1),
            zeroForOne: true,
            minClipSize: 5 ether,
            maxClipSize: 10 ether,
            totalInput: 6 ether,
            priceAdjustmentBps: -200,
            expiry: uint64(block.timestamp + 1 days)
        });

        vm.startPrank(maker);
        token1.approve(address(orderBook), type(uint256).max);
        uint256[] memory orderIds = orderBook.createRangeOrders(params);
        orderBook.fundEscrow(orderIds[0], 5 ether);
        orderBook.fundEscrow(orderIds[1], 2 ether);
        vm.stopPrank();

        bytes memory sig1 = _sign(orderIds[0], 6 ether, 5 ether, 10, uint64(block.timestamp + 1 hours));
        AutonomousOtcOrderBook.FillAuthorization memory auth1 =
            _auth(orderIds[0], trader, 6 ether, 5 ether, 10, uint64(block.timestamp + 1 hours));
        vm.prank(trader);
        swapRouter.swapExactTokensForTokens(6 ether, 0, true, poolKey, abi.encode(auth1, sig1), trader, block.timestamp + 1);
        assertEq(orderBook.getOrder(orderIds[0]).remainingInput, 6 ether);

        vm.expectRevert();
        vm.prank(trader);
        swapRouter.swapExactTokensForTokens(6 ether, 0, true, poolKey, abi.encode(auth1, sig1), trader, block.timestamp + 1);

        vm.prank(trader);
        orderBook.invalidateNonce(11);
        assertTrue(orderBook.usedNonces(trader, 11));

        AutonomousOtcOrderBook.FillAuthorization memory auth2 =
            _auth(orderIds[1], trader, 6 ether, 5 ether, 11, uint64(block.timestamp + 1 hours));
        bytes memory sig2 = _sign(orderIds[1], 6 ether, 5 ether, 11, uint64(block.timestamp + 1 hours));
        vm.expectRevert();
        vm.prank(address(hook));
        orderBook.consumeSignedAuthorization(auth2, sig2, true);
    }

    function testReferencePriceDriftRevertsWhenOutputFallsBelowAuthorizedFloor() public {
        MockERC20 token0 = MockERC20(Currency.unwrap(currency0));
        MockERC20 token1 = MockERC20(Currency.unwrap(currency1));
        token0.transfer(trader, 10 ether);
        token1.transfer(maker, 20 ether);

        vm.startPrank(maker);
        token1.approve(address(orderBook), type(uint256).max);
        uint256 orderId =
            orderBook.createRangeOrder(trader, address(token1), true, 5 ether, 10 ether, 12 ether, -500, uint64(block.timestamp + 1 days));
        orderBook.fundEscrow(orderId, 5 ether);
        vm.stopPrank();

        vm.startPrank(trader);
        for (uint256 i = 0; i < 5; ++i) {
            swapRouter.swapExactTokensForTokens(4 ether, 0, true, poolKey, "", trader, block.timestamp + 1);
        }
        vm.stopPrank();

        AutonomousOtcOrderBook.FillAuthorization memory authorization =
            _auth(orderId, trader, 6 ether, 5 ether, 20, uint64(block.timestamp + 1 hours));
        bytes memory signature = _sign(orderId, 6 ether, 5 ether, 20, uint64(block.timestamp + 1 hours));

        vm.prank(trader);
        (bool ok,) = address(swapRouter).call(
            abi.encodeWithSignature(
                "swapExactTokensForTokens(uint256,uint256,bool,(address,address,uint24,int24,address),bytes,address,uint256)",
                6 ether,
                0,
                true,
                poolKey,
                abi.encode(authorization, signature),
                trader,
                block.timestamp + 1
            )
        );
        assertFalse(ok);
    }

    function _auth(uint256 orderId, address _trader, uint128 amountIn, uint128 minOutputAmount, uint256 nonce, uint64 deadline)
        internal
        pure
        returns (AutonomousOtcOrderBook.FillAuthorization memory)
    {
        return AutonomousOtcOrderBook.FillAuthorization({
            orderId: orderId,
            trader: _trader,
            amountIn: amountIn,
            minOutputAmount: minOutputAmount,
            nonce: nonce,
            deadline: deadline
        });
    }

    function _sign(uint256 orderId, uint128 amountIn, uint128 minOutputAmount, uint256 nonce, uint64 deadline)
        internal
        view
        returns (bytes memory)
    {
        AutonomousOtcOrderBook.FillAuthorization memory authorization =
            _auth(orderId, trader, amountIn, minOutputAmount, nonce, deadline);
        bytes32 digest = orderBook.hashFillAuthorization(authorization);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(TRADER_PK, digest);
        return abi.encodePacked(r, s, v);
    }
}
