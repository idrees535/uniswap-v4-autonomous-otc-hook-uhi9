// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {EIP712} from "@openzeppelin/contracts/utils/cryptography/EIP712.sol";
import {SignatureChecker} from "@openzeppelin/contracts/utils/cryptography/SignatureChecker.sol";

contract AutonomousOtcOrderBook is EIP712 {
    using SafeERC20 for IERC20;

    bytes32 public constant FILL_AUTHORIZATION_TYPEHASH =
        keccak256(
            "FillAuthorization(uint256 orderId,address trader,uint128 amountIn,uint128 minOutputAmount,uint256 nonce,uint64 deadline)"
        );

    struct RangeOrder {
        address maker;
        address taker;
        address escrowToken;
        bool zeroForOne;
        uint128 minClipSize;
        uint128 maxClipSize;
        uint128 remainingInput;
        int24 priceAdjustmentBps;
        uint64 expiry;
        bool active;
    }

    struct RangeOrderParams {
        address taker;
        address escrowToken;
        bool zeroForOne;
        uint128 minClipSize;
        uint128 maxClipSize;
        uint128 totalInput;
        int24 priceAdjustmentBps;
        uint64 expiry;
    }

    struct FillAuthorization {
        uint256 orderId;
        address trader;
        uint128 amountIn;
        uint128 minOutputAmount;
        uint256 nonce;
        uint64 deadline;
    }

    address public immutable admin;
    address public executor;
    uint256 public nextOrderId = 1;
    mapping(uint256 orderId => RangeOrder order) public orders;
    mapping(address trader => mapping(uint256 nonce => bool used)) public usedNonces;

    error Unauthorized();
    error InvalidOrder();
    error InvalidSignature();
    error NonceUsed();
    error InsufficientEscrow();

    constructor(address _admin, address _executor) EIP712("AutonomousOtcOrderBook", "1") {
        admin = _admin;
        executor = _executor;
    }

    function createRangeOrder(
        address taker,
        address escrowToken,
        bool zeroForOne,
        uint128 minClipSize,
        uint128 maxClipSize,
        uint128 totalInput,
        int24 priceAdjustmentBps,
        uint64 expiry
    ) external returns (uint256 orderId) {
        RangeOrderParams memory params = RangeOrderParams({
            taker: taker,
            escrowToken: escrowToken,
            zeroForOne: zeroForOne,
            minClipSize: minClipSize,
            maxClipSize: maxClipSize,
            totalInput: totalInput,
            priceAdjustmentBps: priceAdjustmentBps,
            expiry: expiry
        });
        return _createRangeOrder(params);
    }

    function createRangeOrders(RangeOrderParams[] calldata params) external returns (uint256[] memory orderIds) {
        uint256 length = params.length;
        orderIds = new uint256[](length);
        for (uint256 i = 0; i < length; ++i) {
            orderIds[i] = _createRangeOrder(params[i]);
        }
    }

    function fundEscrow(uint256 orderId, uint256 amount) external {
        RangeOrder memory order = orders[orderId];
        if (order.maker != msg.sender) revert Unauthorized();
        IERC20(order.escrowToken).safeTransferFrom(msg.sender, address(this), amount);
    }

    function setExecutor(address newExecutor) external {
        if (msg.sender != admin) revert Unauthorized();
        executor = newExecutor;
    }

    function getOrder(uint256 orderId) external view returns (RangeOrder memory) {
        return orders[orderId];
    }

    function invalidateNonce(uint256 nonce) external {
        usedNonces[msg.sender][nonce] = true;
    }

    function invalidateNonces(uint256[] calldata nonces) external {
        uint256 length = nonces.length;
        for (uint256 i = 0; i < length; ++i) {
            usedNonces[msg.sender][nonces[i]] = true;
        }
    }

    function cancelOrder(uint256 orderId) external {
        RangeOrder storage order = orders[orderId];
        if (order.maker != msg.sender) revert Unauthorized();
        order.active = false;
    }

    function cancelOrders(uint256[] calldata orderIds) external {
        uint256 length = orderIds.length;
        for (uint256 i = 0; i < length; ++i) {
            RangeOrder storage order = orders[orderIds[i]];
            if (order.maker != msg.sender) revert Unauthorized();
            order.active = false;
        }
    }

    function hashFillAuthorization(FillAuthorization memory authorization) public view returns (bytes32 digest) {
        digest = _hashTypedDataV4(
            keccak256(
                abi.encode(
                    FILL_AUTHORIZATION_TYPEHASH,
                    authorization.orderId,
                    authorization.trader,
                    authorization.amountIn,
                    authorization.minOutputAmount,
                    authorization.nonce,
                    authorization.deadline
                )
            )
        );
    }

    function consumeSignedAuthorization(FillAuthorization calldata authorization, bytes calldata signature, bool zeroForOne)
        external
        returns (RangeOrder memory order)
    {
        if (msg.sender != executor && msg.sender != admin) revert Unauthorized();

        order = orders[authorization.orderId];
        if (usedNonces[authorization.trader][authorization.nonce]) revert NonceUsed();
        if (authorization.deadline < block.timestamp) revert InvalidOrder();

        bytes32 digest = hashFillAuthorization(authorization);
        if (!SignatureChecker.isValidSignatureNow(authorization.trader, digest, signature)) revert InvalidSignature();

        RangeOrder storage orderStorage = orders[authorization.orderId];
        if (
            !orderStorage.active || orderStorage.expiry < block.timestamp || orderStorage.taker != authorization.trader
                || orderStorage.zeroForOne != zeroForOne
        ) revert InvalidOrder();

        uint128 amountIn = authorization.amountIn;
        if (
            amountIn > orderStorage.remainingInput
                || (
                    amountIn < orderStorage.minClipSize && amountIn != orderStorage.remainingInput
                        && orderStorage.remainingInput >= orderStorage.minClipSize
                ) || amountIn > orderStorage.maxClipSize
        ) revert InvalidOrder();

        usedNonces[authorization.trader][authorization.nonce] = true;
        orderStorage.remainingInput -= amountIn;
        if (orderStorage.remainingInput == 0) {
            orderStorage.active = false;
        }

        order = orderStorage;
    }

    function payoutDiscount(uint256 orderId, address to, uint256 amount) external {
        if (msg.sender != executor && msg.sender != admin) revert Unauthorized();
        IERC20 token = IERC20(orders[orderId].escrowToken);
        if (token.balanceOf(address(this)) < amount) revert InsufficientEscrow();
        token.safeTransfer(to, amount);
    }

    function _createRangeOrder(RangeOrderParams memory params) internal returns (uint256 orderId) {
        if (
            params.minClipSize == 0 || params.maxClipSize < params.minClipSize || params.totalInput < params.minClipSize
                || params.expiry <= block.timestamp
        ) revert InvalidOrder();

        orderId = nextOrderId++;
        orders[orderId] = RangeOrder({
            maker: msg.sender,
            taker: params.taker,
            escrowToken: params.escrowToken,
            zeroForOne: params.zeroForOne,
            minClipSize: params.minClipSize,
            maxClipSize: params.maxClipSize,
            remainingInput: params.totalInput,
            priceAdjustmentBps: params.priceAdjustmentBps,
            expiry: params.expiry,
            active: true
        });
    }
}
