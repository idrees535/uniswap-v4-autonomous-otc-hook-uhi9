export const ERC20_ABI = [
  "function approve(address spender, uint256 value) external returns (bool)",
  "function allowance(address owner, address spender) external view returns (uint256)",
  "function balanceOf(address owner) external view returns (uint256)",
  "function decimals() external view returns (uint8)",
  "function symbol() external view returns (string)",
];

export const PERMIT2_ABI = [
  "function approve(address token,address spender,uint160 amount,uint48 expiration) external",
];

export const SWAP_ROUTER_ABI = [
  "function swapExactTokensForTokens(uint256 amountIn,uint256 amountOutMin,bool zeroForOne,(address currency0,address currency1,uint24 fee,int24 tickSpacing,address hooks) poolKey,bytes hookData,address receiver,uint256 deadline) external payable returns ((int128 amount0,int128 amount1))",
];

export const HOOK_ABI = [
  "function threshold() external view returns (uint256)",
  "function orderBook() external view returns (address)",
];

export const ORDER_BOOK_ABI = [
  "function executor() external view returns (address)",
  "function nextOrderId() external view returns (uint256)",
  "function createRangeOrder(address taker,address escrowToken,bool zeroForOne,uint128 minClipSize,uint128 maxClipSize,uint128 totalInput,int24 priceAdjustmentBps,uint64 expiry) external returns (uint256 orderId)",
  "function fundEscrow(uint256 orderId, uint256 amount) external",
  "function getOrder(uint256 orderId) external view returns ((address maker,address taker,address escrowToken,bool zeroForOne,uint128 minClipSize,uint128 maxClipSize,uint128 remainingInput,int24 priceAdjustmentBps,uint64 expiry,bool active))",
  "function hashFillAuthorization((uint256 orderId,address trader,uint128 amountIn,uint128 minOutputAmount,uint256 nonce,uint64 deadline) authorization) external view returns (bytes32)",
  "function usedNonces(address trader, uint256 nonce) external view returns (bool)",
];

export const FILL_AUTH_TYPES = {
  FillAuthorization: [
    { name: "orderId", type: "uint256" },
    { name: "trader", type: "address" },
    { name: "amountIn", type: "uint128" },
    { name: "minOutputAmount", type: "uint128" },
    { name: "nonce", type: "uint256" },
    { name: "deadline", type: "uint64" },
  ],
};
