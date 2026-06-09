# Autonomous OTC Hook

Dedicated Foundry project for the Uniswap v4 `AutonomousOtcHook`.

## What it is

This hook segments order flow into two lanes:

- small swaps continue on the public AMM path
- swaps above a configured threshold require signed OTC authorization and settle against maker-defined range orders

Core contracts:

- `src/AutonomousOtcHook.sol`
- `src/infra/AutonomousOtcOrderBook.sol`

## Included

- standalone contracts
- end-to-end Foundry tests
- isolated order-book tests
- minimal demo frontend
- local deployment script
- testnet deployment script
- demo order creation script
- live OTC swap execution path in the frontend

## Test coverage

Run:

```bash
forge test -vv
```

Main suites:

- `test/AutonomousOtcHook.t.sol`
- `test/AutonomousOtcOrderBook.t.sol`

Current validation:

- `forge test -q` passes

## Frontend demo

There is also a minimal demo UI in:

- `/Users/idrees/Code/uhi-hook/autonomous-otc-hook/frontend/index.html`

Run it with:

```bash
cd frontend
python3 -m http.server 8080
```

For the local Codex demo, a gitignored `frontend/local-secrets.js` can preload Sepolia RPC, addresses, and a demo signer. This is only for demo use and should never be shipped publicly with a real private key.

## Local deployment

Start Anvil:

```bash
anvil
```

Deploy local v4 artifacts, tokens, order book, hook, and initialize the pool:

```bash
PRIVATE_KEY=<anvil_private_key> forge script script/deploy/01_DeployAutonomousOtcLocal.s.sol:DeployAutonomousOtcLocalScript \
  --rpc-url http://127.0.0.1:8545 \
  --broadcast
```

Optional env:

- `OTC_THRESHOLD`

Then add full-range liquidity:

```bash
HOOK=<hook_address> \
TOKEN0=<token0_address> \
TOKEN1=<token1_address> \
INITIAL_LIQUIDITY=100000000000000000000 \
PRIVATE_KEY=<anvil_private_key> \
forge script script/deploy/04_InitializePoolAndAddLiquidity.s.sol:InitializePoolAndAddLiquidityScript \
  --rpc-url http://127.0.0.1:8545 \
  --broadcast
```

## Testnet deployment

Supported by the underlying address constants for chains like:

- `Sepolia`
- `Base Sepolia`
- `Arbitrum Sepolia`
- `Unichain Sepolia`

Deploy:

```bash
ORDERBOOK_ADMIN=<admin_address> \
OTC_THRESHOLD=5000000000000000000 \
PRIVATE_KEY=<deployer_private_key> \
forge script script/deploy/02_DeployAutonomousOtcTestnet.s.sol:DeployAutonomousOtcTestnetScript \
  --rpc-url <testnet_rpc_url> \
  --broadcast
```

If `ORDERBOOK_ADMIN` is not the same as the broadcasting account, the admin must later call:

```solidity
setExecutor(<hook_address>)
```

on the deployed order book.

## Create a demo maker order

```bash
ORDERBOOK=<orderbook_address> \
TAKER=<authorized_taker> \
ESCROW_TOKEN=<token_address> \
ZERO_FOR_ONE=true \
MIN_CLIP=5000000000000000000 \
MAX_CLIP=10000000000000000000 \
TOTAL_INPUT=12000000000000000000 \
PRICE_ADJUSTMENT_BPS=-500 \
ESCROW_AMOUNT=5000000000000000000 \
PRIVATE_KEY=<maker_private_key> \
forge script script/deploy/03_CreateDemoOrder.s.sol:CreateDemoOrderScript \
  --rpc-url <rpc_url> \
  --broadcast
```

## Current boundary

This project is fully usable locally, and the Sepolia demo path is live. See:

- `/Users/idrees/Code/uhi-hook/autonomous-otc-hook/SEPOLIA_DEPLOYMENT.txt`

It is still not a production-ready OTC venue. Remaining gaps are operational and security hardening:

- no formal audit
- no monitoring or alerting stack
- no multisig/timelock governance surface
- no frontend auth separation for maker vs taker vs admin roles
- no offchain RFQ or quote-discovery network
