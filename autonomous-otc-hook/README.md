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
- local deployment script
- testnet deployment script
- demo order creation script

## Test coverage

Run:

```bash
forge test -vv
```

Main suites:

- `test/AutonomousOtcHook.t.sol`
- `test/AutonomousOtcOrderBook.t.sol`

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

This project is fully usable locally and the testnet deployment path is implemented, but an actual live testnet deployment still requires:

- a funded deployer key
- a testnet RPC URL
- testnet token addresses and liquidity plan outside this repo
