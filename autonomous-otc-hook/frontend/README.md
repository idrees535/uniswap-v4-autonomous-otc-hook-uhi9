# Frontend Demo

Minimal browser frontend for demoing:

- wallet connection
- hook / order-book state refresh
- maker order creation
- escrow funding
- taker EIP-712 signing
- encoded `hookData` generation
- order inspection

## Run locally

From the repo root:

```bash
cd frontend
python3 -m http.server 8080
```

Then open:

`http://127.0.0.1:8080`

## Notes

- the default config points at the local `anvil` deployment captured in:
  `/Users/idrees/Code/uhi-hook/autonomous-otc-hook/docs/LOCAL_DEPLOYMENT_SNAPSHOT.md`
- for testnet demos, just overwrite the addresses in the Environment section
- the UI is intentionally minimal and operator-focused, not a retail trading frontend
