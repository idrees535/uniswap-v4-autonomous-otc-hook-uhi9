import { BrowserProvider, JsonRpcProvider, Wallet, Contract, AbiCoder, formatUnits, parseUnits } from "https://esm.sh/ethers@6.13.1";
import { LOCAL_CONFIG, SEPOLIA_CONFIG, STORAGE_KEY } from "./config.js";
import { ERC20_ABI, FILL_AUTH_TYPES, HOOK_ABI, ORDER_BOOK_ABI, PERMIT2_ABI, SWAP_ROUTER_ABI } from "./contracts.js";

const PERMIT2_ADDRESS = "0x000000000022D473030F116dDEE9F6B43aC78BA3";
const POOL_FEE = 3000;
const TICK_SPACING = 60;
const PRESET_CONFIGS = {
  31337: LOCAL_CONFIG,
  11155111: SEPOLIA_CONFIG,
};

const state = {
  provider: null,
  signer: null,
  wallet: null,
  connectedChainId: null,
  config: loadConfig(),
  signaturePayload: null,
};

const el = {
  connectButton: document.getElementById("connectButton"),
  prepareDemoButton: document.getElementById("prepareDemoButton"),
  runDemoButton: document.getElementById("runDemoButton"),
  walletAddress: document.getElementById("walletAddress"),
  networkLabel: document.getElementById("networkLabel"),
  rpcLabel: document.getElementById("rpcLabel"),
  rpcUrl: document.getElementById("rpcUrl"),
  chainId: document.getElementById("chainId"),
  hookAddress: document.getElementById("hookAddress"),
  orderBookAddress: document.getElementById("orderBookAddress"),
  token0Address: document.getElementById("token0Address"),
  token1Address: document.getElementById("token1Address"),
  swapRouterAddress: document.getElementById("swapRouterAddress"),
  poolManagerAddress: document.getElementById("poolManagerAddress"),
  saveConfigButton: document.getElementById("saveConfigButton"),
  loadLocalButton: document.getElementById("loadLocalButton"),
  loadSepoliaButton: document.getElementById("loadSepoliaButton"),
  refreshStateButton: document.getElementById("refreshStateButton"),
  thresholdValue: document.getElementById("thresholdValue"),
  executorValue: document.getElementById("executorValue"),
  nextOrderIdValue: document.getElementById("nextOrderIdValue"),
  suggestedOrderId: document.getElementById("suggestedOrderId"),
  useSuggestedOrderButton: document.getElementById("useSuggestedOrderButton"),
  badgeActive: document.getElementById("badgeActive"),
  badgeFunded: document.getElementById("badgeFunded"),
  badgeConsumed: document.getElementById("badgeConsumed"),
  makerTaker: document.getElementById("makerTaker"),
  makerEscrowToken: document.getElementById("makerEscrowToken"),
  makerDirection: document.getElementById("makerDirection"),
  makerMinClip: document.getElementById("makerMinClip"),
  makerMaxClip: document.getElementById("makerMaxClip"),
  makerTotalInput: document.getElementById("makerTotalInput"),
  makerAdjustment: document.getElementById("makerAdjustment"),
  makerExpiryHours: document.getElementById("makerExpiryHours"),
  makerEscrowAmount: document.getElementById("makerEscrowAmount"),
  createOrderButton: document.getElementById("createOrderButton"),
  fundEscrowButton: document.getElementById("fundEscrowButton"),
  existingOrderId: document.getElementById("existingOrderId"),
  takerOrderId: document.getElementById("takerOrderId"),
  takerAmountIn: document.getElementById("takerAmountIn"),
  takerMinOutput: document.getElementById("takerMinOutput"),
  takerNonce: document.getElementById("takerNonce"),
  takerDeadlineMinutes: document.getElementById("takerDeadlineMinutes"),
  signFillButton: document.getElementById("signFillButton"),
  executeSwapButton: document.getElementById("executeSwapButton"),
  copyHookDataButton: document.getElementById("copyHookDataButton"),
  hookDataOutput: document.getElementById("hookDataOutput"),
  inspectOrderId: document.getElementById("inspectOrderId"),
  inspectOrderButton: document.getElementById("inspectOrderButton"),
  orderStateOutput: document.getElementById("orderStateOutput"),
  orderSummary: document.getElementById("orderSummary"),
  activityLog: document.getElementById("activityLog"),
};

hydrateConfigFields();
bindEvents();
resetOrderStatus();
appendLog("Submission note", "This frontend is meant for demo and operator flow, not for full router-side retail UX.");
el.networkLabel.textContent = `${state.config.rpcLabel} / chain ${state.config.chainId}`;
refreshState();

async function connectWallet() {
  if (window.ethereum) {
    state.provider = new BrowserProvider(window.ethereum);
    await state.provider.send("eth_requestAccounts", []);
    state.signer = await state.provider.getSigner();
    state.wallet = await state.signer.getAddress();
    const network = await state.provider.getNetwork();
    state.connectedChainId = Number(network.chainId);
    await syncConfigToConnectedChain(state.connectedChainId);

    el.walletAddress.textContent = shorten(state.wallet);
    el.networkLabel.textContent = `${state.config.rpcLabel} / chain ${network.chainId}`;
    el.makerTaker.value ||= state.wallet;
    appendLog("Wallet connected", `${state.wallet} on chain ${network.chainId}`);
    await refreshState();
    return;
  }

  state.config = readConfigFields();
  if (!state.config.demoPrivateKey) {
    appendLog("Wallet missing", "Injected wallet not found. Use MetaMask or run the local Anvil demo config.");
    return;
  }

  state.provider = new JsonRpcProvider(state.config.rpcUrl, Number(state.config.chainId));
  state.signer = new Wallet(state.config.demoPrivateKey, state.provider);
  state.wallet = await state.signer.getAddress();
  const network = await state.provider.getNetwork();
  state.connectedChainId = Number(network.chainId);
  el.walletAddress.textContent = shorten(state.wallet);
  el.networkLabel.textContent = `${state.config.rpcLabel} / chain ${network.chainId} / demo signer`;
  el.makerTaker.value ||= state.wallet;
  appendLog("Demo signer connected", `${state.wallet} on chain ${network.chainId}`);
  await refreshState();
}

function bindEvents() {
  el.connectButton.addEventListener("click", connectWallet);
  el.prepareDemoButton.addEventListener("click", prepareDemoInputs);
  el.runDemoButton.addEventListener("click", runDemoRunbook);
  el.saveConfigButton.addEventListener("click", async () => {
    state.config = readConfigFields();
    localStorage.setItem(STORAGE_KEY, JSON.stringify(state.config));
    appendLog("Config saved", "Local browser config updated.");
    await refreshState();
  });
  el.loadLocalButton.addEventListener("click", async () => {
    state.config = structuredClone(LOCAL_CONFIG);
    hydrateConfigFields();
    localStorage.setItem(STORAGE_KEY, JSON.stringify(state.config));
    appendLog("Config reset", "Reverted to the local demo deployment values.");
    await refreshState();
  });
  el.loadSepoliaButton.addEventListener("click", async () => {
    state.config = structuredClone(SEPOLIA_CONFIG);
    hydrateConfigFields();
    localStorage.setItem(STORAGE_KEY, JSON.stringify(state.config));
    appendLog("Config reset", "Loaded Sepolia demo values.");
    await refreshState();
  });
  el.refreshStateButton.addEventListener("click", refreshState);
  el.useSuggestedOrderButton.addEventListener("click", useSuggestedOrder);
  el.createOrderButton.addEventListener("click", createOrder);
  el.fundEscrowButton.addEventListener("click", fundEscrow);
  el.signFillButton.addEventListener("click", signFillAuthorization);
  el.executeSwapButton.addEventListener("click", executeSwap);
  el.copyHookDataButton.addEventListener("click", copyHookData);
  el.inspectOrderButton.addEventListener("click", inspectOrder);
}

async function refreshState() {
  state.config = readConfigFields();
  try {
    const provider = getReadProvider();
    const hook = new Contract(state.config.hookAddress, HOOK_ABI, provider);
    const orderBook = new Contract(state.config.orderBookAddress, ORDER_BOOK_ABI, provider);

    const [threshold, executor, nextOrderId] = await Promise.all([
      hook.threshold(),
      orderBook.executor(),
      orderBook.nextOrderId(),
    ]);

    el.thresholdValue.textContent = `${formatUnits(threshold, 18)} tokens`;
    el.executorValue.textContent = shorten(executor);
    el.nextOrderIdValue.textContent = nextOrderId.toString();
    updateSuggestedOrder(Number(nextOrderId));
    appendLog("State refreshed", "Pulled hook threshold and order-book state from chain.");
  } catch (error) {
    appendLog("Refresh failed", normalizeError(error));
  }
}

async function createOrder() {
  if (!ensureSigner()) return;
  state.config = readConfigFields();

  const orderBook = new Contract(state.config.orderBookAddress, ORDER_BOOK_ABI, state.signer);
  const escrowTokenAddress = resolveTokenAddress(el.makerEscrowToken.value);
  const amountDecimals = await getTokenDecimals(escrowTokenAddress);

  const params = {
    taker: el.makerTaker.value.trim(),
    escrowToken: escrowTokenAddress,
    zeroForOne: el.makerDirection.value === "true",
    minClipSize: parseUnits(el.makerMinClip.value, amountDecimals),
    maxClipSize: parseUnits(el.makerMaxClip.value, amountDecimals),
    totalInput: parseUnits(el.makerTotalInput.value, amountDecimals),
    priceAdjustmentBps: Number(el.makerAdjustment.value),
    expiry: BigInt(Math.floor(Date.now() / 1000) + Number(el.makerExpiryHours.value) * 3600),
  };

  try {
    const tx = await orderBook.createRangeOrder(
      params.taker,
      params.escrowToken,
      params.zeroForOne,
      params.minClipSize,
      params.maxClipSize,
      params.totalInput,
      params.priceAdjustmentBps,
      params.expiry
    );
    appendLog("Create order submitted", tx.hash);
    await tx.wait();
    appendLog("Create order confirmed", "Order created successfully.");
    await refreshState();
    useSuggestedOrder();
  } catch (error) {
    appendLog("Create order failed", normalizeError(error));
  }
}

async function fundEscrow() {
  if (!ensureSigner()) return;
  state.config = readConfigFields();

  const orderId = Number(el.existingOrderId.value);
  const escrowTokenAddress = resolveTokenAddress(el.makerEscrowToken.value);
  const decimals = await getTokenDecimals(escrowTokenAddress);
  const amount = parseUnits(el.makerEscrowAmount.value, decimals);

  try {
    const token = new Contract(escrowTokenAddress, ERC20_ABI, state.signer);
    const approveTx = await token.approve(state.config.orderBookAddress, amount);
    appendLog("Escrow approve submitted", approveTx.hash);
    await approveTx.wait();

    const orderBook = new Contract(state.config.orderBookAddress, ORDER_BOOK_ABI, state.signer);
    const fundTx = await orderBook.fundEscrow(orderId, amount);
    appendLog("Escrow funding submitted", fundTx.hash);
    await fundTx.wait();
    appendLog("Escrow funding confirmed", `Order ${orderId} funded.`);
  } catch (error) {
    appendLog("Escrow funding failed", normalizeError(error));
  }
}

async function signFillAuthorization() {
  if (!ensureSigner()) return;
  state.config = readConfigFields();

  const orderBook = new Contract(state.config.orderBookAddress, ORDER_BOOK_ABI, getReadProvider());
  const escrowTokenAddress = state.config.token1Address;
  const decimals = await getTokenDecimals(escrowTokenAddress);

  const authorization = {
    orderId: BigInt(el.takerOrderId.value),
    trader: state.wallet,
    amountIn: parseUnits(el.takerAmountIn.value, decimals),
    minOutputAmount: parseUnits(el.takerMinOutput.value, decimals),
    nonce: BigInt(el.takerNonce.value),
    deadline: BigInt(Math.floor(Date.now() / 1000) + Number(el.takerDeadlineMinutes.value) * 60),
  };

  try {
    const network = await state.provider.getNetwork();
    const domain = {
      name: "AutonomousOtcOrderBook",
      version: "1",
      chainId: Number(network.chainId),
      verifyingContract: state.config.orderBookAddress,
    };

    const signature = await state.signer.signTypedData(domain, FILL_AUTH_TYPES, authorization);
    const hookData = AbiCoder.defaultAbiCoder().encode(
      [
        "tuple(uint256 orderId,address trader,uint128 amountIn,uint128 minOutputAmount,uint256 nonce,uint64 deadline)",
        "bytes",
      ],
      [authorization, signature]
    );

    state.signaturePayload = { authorization, signature, hookData };
    el.hookDataOutput.textContent = JSON.stringify(
      {
        authorization: serializeBigints(authorization),
        signature,
        hookData,
      },
      null,
      2
    );

    const digest = await orderBook.hashFillAuthorization(authorization);
    appendLog("Authorization signed", `Digest ${digest}`);
  } catch (error) {
    appendLog("Sign failed", normalizeError(error));
  }
}

async function executeSwap() {
  if (!ensureSigner()) return;
  if (!state.signaturePayload) {
    appendLog("Swap blocked", "Sign the fill authorization first.");
    return;
  }

  state.config = readConfigFields();

  try {
    const provider = getReadProvider();
    const orderBook = new Contract(state.config.orderBookAddress, ORDER_BOOK_ABI, provider);
    const order = await orderBook.getOrder(state.signaturePayload.authorization.orderId);
    const zeroForOne = order.zeroForOne;
    const inputTokenAddress = zeroForOne ? state.config.token0Address : state.config.token1Address;
    const outputTokenAddress = zeroForOne ? state.config.token1Address : state.config.token0Address;

    const inputToken = new Contract(inputTokenAddress, ERC20_ABI, state.signer);
    const outputToken = new Contract(outputTokenAddress, ERC20_ABI, provider);
    const permit2 = new Contract(PERMIT2_ADDRESS, PERMIT2_ABI, state.signer);
    const router = new Contract(state.config.swapRouterAddress, SWAP_ROUTER_ABI, state.signer);

    const amountIn = BigInt(state.signaturePayload.authorization.amountIn);
    const beforeBalance = await outputToken.balanceOf(state.wallet);

    await ensureAllowance(inputToken, state.config.swapRouterAddress, amountIn);
    await ensureAllowance(inputToken, PERMIT2_ADDRESS, amountIn);
    await ensurePermit2Approval(permit2, inputTokenAddress);

    const poolKey = {
      currency0: state.config.token0Address,
      currency1: state.config.token1Address,
      fee: POOL_FEE,
      tickSpacing: TICK_SPACING,
      hooks: state.config.hookAddress,
    };

    const tx = await router.swapExactTokensForTokens(
      amountIn,
      0,
      zeroForOne,
      poolKey,
      state.signaturePayload.signature ? state.signaturePayload.hookData : "0x",
      state.wallet,
      BigInt(Math.floor(Date.now() / 1000) + 3600)
    );
    appendLog("Swap submitted", tx.hash);
    await tx.wait();

    const afterBalance = await outputToken.balanceOf(state.wallet);
    const decimals = await outputToken.decimals();
    appendLog("Swap confirmed", `Received ${formatUnits(afterBalance - beforeBalance, decimals)} output tokens.`);
    await refreshState();
    await inspectOrder();
  } catch (error) {
    appendLog("Swap failed", normalizeError(error));
  }
}

async function copyHookData() {
  if (!state.signaturePayload) {
    appendLog("Copy skipped", "Generate a signature first.");
    return;
  }
  await navigator.clipboard.writeText(state.signaturePayload.hookData);
  appendLog("Hook data copied", "Encoded hookData copied to clipboard.");
}

async function inspectOrder() {
  try {
    const orderBook = new Contract(state.config.orderBookAddress, ORDER_BOOK_ABI, getReadProvider());
    const orderId = Number(el.inspectOrderId.value);
    const order = await orderBook.getOrder(orderId);
    const escrowToken = new Contract(order.escrowToken, ERC20_ABI, getReadProvider());
    const escrowBalance = await escrowToken.balanceOf(state.config.orderBookAddress);
    el.orderStateOutput.textContent = JSON.stringify(serializeOrder(order), null, 2);
    renderOrderStatus(order, escrowBalance);
    appendLog("Order loaded", `Order ${orderId} inspected.`);
  } catch (error) {
    resetOrderStatus();
    appendLog("Inspect failed", normalizeError(error));
  }
}

function ensureSigner() {
  if (!state.signer || !state.wallet) {
    appendLog("Wallet required", "Connect a wallet first.");
    return false;
  }
  return true;
}

function readConfigFields() {
  return {
    rpcLabel: el.rpcLabel.value.trim() || state.config.rpcLabel || LOCAL_CONFIG.rpcLabel,
    rpcUrl: el.rpcUrl.value.trim() || state.config.rpcUrl || LOCAL_CONFIG.rpcUrl,
    chainId: Number(el.chainId.value || state.config.chainId || LOCAL_CONFIG.chainId),
    hookAddress: el.hookAddress.value.trim() || state.config.hookAddress || LOCAL_CONFIG.hookAddress,
    orderBookAddress: el.orderBookAddress.value.trim() || state.config.orderBookAddress || LOCAL_CONFIG.orderBookAddress,
    token0Address: el.token0Address.value.trim() || state.config.token0Address || LOCAL_CONFIG.token0Address,
    token1Address: el.token1Address.value.trim() || state.config.token1Address || LOCAL_CONFIG.token1Address,
    swapRouterAddress: el.swapRouterAddress.value.trim() || state.config.swapRouterAddress || LOCAL_CONFIG.swapRouterAddress,
    poolManagerAddress: el.poolManagerAddress.value.trim() || state.config.poolManagerAddress || LOCAL_CONFIG.poolManagerAddress,
    demoPrivateKey: state.config.demoPrivateKey || "",
  };
}

function updateSuggestedOrder(nextOrderId) {
  const suggested = Math.max(1, nextOrderId - 1);
  el.suggestedOrderId.textContent = String(suggested);
}

function useSuggestedOrder() {
  const suggested = Number(el.suggestedOrderId.textContent || "1");
  if (!Number.isFinite(suggested) || suggested <= 0) return;
  el.existingOrderId.value = String(suggested);
  el.takerOrderId.value = String(suggested);
  el.inspectOrderId.value = String(suggested);
  if (state.wallet && !el.makerTaker.value.trim()) {
    el.makerTaker.value = state.wallet;
  }
  el.takerNonce.value = String(Math.floor(Date.now() / 1000));
  appendLog("Demo inputs prepared", `Loaded order ${suggested} into maker, taker, and inspector fields.`);
}

function prepareDemoInputs() {
  useSuggestedOrder();
  if (state.wallet) {
    el.makerTaker.value = state.wallet;
  }
  appendLog("Demo helper", "Prepared the latest likely active order and a fresh nonce for signing.");
}

async function runDemoRunbook() {
  if (!state.signer || !state.wallet) {
    appendLog("Runbook blocked", "Connect wallet first. The runbook helper does not bypass wallet approval.");
    return;
  }

  await refreshState();
  prepareDemoInputs();
  await inspectOrder();
  appendLog(
    "Runbook ready",
    "The demo fields are staged. If the inspected order is active, continue with Sign Fill and Execute OTC Swap."
  );
}

function renderOrderStatus(order, escrowBalance) {
  const isActive = Boolean(order.active) && BigInt(order.remainingInput) > 0n;
  const isConsumed = !Boolean(order.active) && BigInt(order.remainingInput) === 0n;
  const isDiscountOrder = Number(order.priceAdjustmentBps) < 0;
  const hasEscrow = isDiscountOrder ? BigInt(escrowBalance) > 0n : true;

  setBadge(el.badgeActive, `Active: ${isActive ? "Yes" : "No"}`, isActive ? "good" : "neutral");
  setBadge(
    el.badgeFunded,
    `Funded: ${hasEscrow ? "Yes" : "No"}`,
    hasEscrow ? "good" : (isDiscountOrder ? "bad" : "neutral")
  );
  setBadge(
    el.badgeConsumed,
    `Consumed: ${isConsumed ? "Yes" : "No"}`,
    isConsumed ? "warn" : "neutral"
  );

  const remaining = Number(formatUnits(order.remainingInput, 18));
  const summary = [];
  summary.push(`Order maker ${shorten(order.maker)} -> taker ${shorten(order.taker)}.`);
  summary.push(`Remaining input: ${remaining.toFixed(4)} tokens.`);
  summary.push(`Direction: ${order.zeroForOne ? "token0 to token1" : "token1 to token0"}.`);
  if (isDiscountOrder) {
    summary.push(hasEscrow ? "Escrow appears available for discount payouts." : "Escrow appears empty for this discount order.");
  } else {
    summary.push("This order uses premium pricing rather than discount escrow.");
  }
  summary.push(isConsumed ? "This order looks consumed. Use the suggested next active order." : "This order can be used for the demo flow.");
  el.orderSummary.textContent = summary.join(" ");
}

function resetOrderStatus() {
  setBadge(el.badgeActive, "Active: Unknown", "neutral");
  setBadge(el.badgeFunded, "Funded: Unknown", "neutral");
  setBadge(el.badgeConsumed, "Consumed: Unknown", "neutral");
  el.orderSummary.textContent = "Inspect an order to render its live execution summary.";
}

function setBadge(node, text, tone) {
  node.textContent = text;
  node.className = `status-badge status-badge-${tone}`;
}

function hydrateConfigFields() {
  const cfg = state.config;
  el.rpcLabel.value = cfg.rpcLabel;
  el.rpcUrl.value = cfg.rpcUrl;
  el.chainId.value = cfg.chainId;
  el.hookAddress.value = cfg.hookAddress;
  el.orderBookAddress.value = cfg.orderBookAddress;
  el.token0Address.value = cfg.token0Address;
  el.token1Address.value = cfg.token1Address;
  el.swapRouterAddress.value = cfg.swapRouterAddress;
  el.poolManagerAddress.value = cfg.poolManagerAddress;
}

function loadConfig() {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    return raw ? { ...LOCAL_CONFIG, ...JSON.parse(raw) } : structuredClone(LOCAL_CONFIG);
  } catch {
    return structuredClone(LOCAL_CONFIG);
  }
}

function getReadProvider() {
  if (window.ethereum && state.signer && state.provider) {
    if (Number(state.connectedChainId) === Number(state.config.chainId)) {
      return state.provider;
    }
  }
  return new JsonRpcProvider(state.config.rpcUrl, Number(state.config.chainId));
}

async function syncConfigToConnectedChain(chainId) {
  if (Number(state.config.chainId) === Number(chainId)) return;

  const preset = PRESET_CONFIGS[chainId];
  if (!preset) {
    appendLog("Chain mismatch", `Wallet is on chain ${chainId}, but current config is for chain ${state.config.chainId}.`);
    return;
  }

  state.config = structuredClone(preset);
  hydrateConfigFields();
  localStorage.setItem(STORAGE_KEY, JSON.stringify(state.config));
  appendLog("Config switched", `Loaded ${state.config.rpcLabel} because the connected wallet is on chain ${chainId}.`);
}

function resolveTokenAddress(tokenChoice) {
  return tokenChoice === "token0" ? state.config.token0Address : state.config.token1Address;
}

async function getTokenDecimals(tokenAddress) {
  const token = new Contract(tokenAddress, ERC20_ABI, getReadProvider());
  return Number(await token.decimals());
}

async function ensureAllowance(token, spender, minimumAmount) {
  const current = await token.allowance(state.wallet, spender);
  if (current >= minimumAmount) return;
  const tx = await token.approve(spender, (2n ** 256n) - 1n);
  appendLog("Approve submitted", tx.hash);
  await tx.wait();
}

async function ensurePermit2Approval(permit2, tokenAddress) {
  const tx = await permit2.approve(tokenAddress, state.config.poolManagerAddress, (2n ** 160n) - 1n, (2n ** 48n) - 1n);
  appendLog("Permit2 approval submitted", tx.hash);
  await tx.wait();
}

function appendLog(title, body) {
  const entry = document.createElement("div");
  entry.className = "log-entry";
  entry.innerHTML = `<strong>${escapeHtml(title)}</strong><span>${escapeHtml(body)}</span>`;
  el.activityLog.prepend(entry);
}

function normalizeError(error) {
  return error?.shortMessage || error?.reason || error?.message || String(error);
}

function shorten(value) {
  if (!value || value.length < 12) return value;
  return `${value.slice(0, 6)}...${value.slice(-4)}`;
}

function serializeBigints(value) {
  if (typeof value === "bigint") return value.toString();
  if (Array.isArray(value)) return value.map(serializeBigints);
  if (value && typeof value === "object") {
    return Object.fromEntries(Object.entries(value).map(([key, entry]) => [key, serializeBigints(entry)]));
  }
  return value;
}

function serializeOrder(order) {
  return serializeBigints({
    maker: order.maker,
    taker: order.taker,
    escrowToken: order.escrowToken,
    zeroForOne: order.zeroForOne,
    minClipSize: order.minClipSize,
    maxClipSize: order.maxClipSize,
    remainingInput: order.remainingInput,
    priceAdjustmentBps: order.priceAdjustmentBps,
    expiry: order.expiry,
    active: order.active,
  });
}

function escapeHtml(input) {
  return String(input)
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;");
}
