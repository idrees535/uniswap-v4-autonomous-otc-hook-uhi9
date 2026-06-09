const secrets = globalThis.OTC_DEMO_SECRETS || {};

export const LOCAL_CONFIG = {
  rpcLabel: "Local Anvil Demo",
  rpcUrl: "http://127.0.0.1:8545",
  chainId: 31337,
  demoPrivateKey: "0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80",
  hookAddress: "0x8674f0B7A190cB1Bce5198fcBB9f4B36B0B980c4",
  orderBookAddress: "0x9fE46736679d2D9a65F0992F2272dE9f3c7fa6e0",
  token0Address: "0x5FbDB2315678afecb367f032d93F642f64180aa3",
  token1Address: "0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512",
  swapRouterAddress: "0x2279B7A0a67DB372996a5FaB50D91eAA73d2eBe6",
  poolManagerAddress: "0x8A791620dd6260079BF849Dc5567aDC3F2FdC318",
};

export const SEPOLIA_CONFIG = {
  rpcLabel: secrets.sepolia?.rpcLabel || "Sepolia Demo",
  rpcUrl: secrets.sepolia?.rpcUrl || "",
  chainId: 11155111,
  demoPrivateKey: secrets.sepolia?.demoPrivateKey || "",
  hookAddress: secrets.sepolia?.hookAddress || "",
  orderBookAddress: secrets.sepolia?.orderBookAddress || "",
  token0Address: secrets.sepolia?.token0Address || "",
  token1Address: secrets.sepolia?.token1Address || "",
  swapRouterAddress: secrets.sepolia?.swapRouterAddress || "0xf13D190e9117920c703d79B5F33732e10049b115",
  poolManagerAddress: secrets.sepolia?.poolManagerAddress || "0xE03A1074c86CFeDd5C142C4F04F1a1536e203543",
};

export const STORAGE_KEY = "autonomous-otc-hook-demo-config";
