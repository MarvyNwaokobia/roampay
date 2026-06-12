# Travel Agent Wallet

An ERC-8004 AI agent that pays your bills in the local currency, wherever you are.

> "I'm in Lagos, pay this 5,000 NGNm invoice from my KESm balance."
> The agent finds the best Mento route, converts, and pays — one signed permission, zero manual bridging.

Built for the Celo **Onchain Agents Hackathon — Build for Real-World Payments & Everyday Applications**.

---

## The problem

Travelers and remote workers across Africa, LatAm, and elsewhere routinely hold stablecoin balances in
their home currency (KESm, NGNm, COPm, ...) but need to pay merchants, invoices, or bills in whatever
currency their destination uses. Today that means: open an exchange, find a route, swap, bridge, wait,
then pay — multiple apps, multiple steps, multiple chances to get the rate wrong.

## The solution

`TravelAgentWallet` is a smart wallet contract that a user funds once and grants a capped daily
allowance to an AI agent (registered on-chain via **ERC-8004**). The agent:

1. Reads the user's available Mento stablecoin balances.
2. Finds the best conversion route via the Mento V3 Router (or any allowlisted router).
3. Executes a single `executeTravelPayment` transaction: swap `tokenIn -> tokenOut` and pay the
   recipient, in one onchain call.
4. Reports back to the user conversationally ("Paid 5,000 NGNm to the merchant, converted from
   38.4 KESm at a rate of ~130.2").

Every action is an onchain event — deposits, payments, swaps, limit changes — giving a clean,
auditable activity trail (and satisfying the hackathon's "onchain activity" judging criterion).

---

## Smart contract: `TravelAgentWallet.sol`

| Concern | Mechanism |
|---|---|
| Non-custodial | Owner can `withdraw` anytime; agent can never move funds to itself |
| Bounded agent risk | `setDailyLimit(token, cap)` — per-token daily spend cap, 0 = unlimited |
| Bounded swap risk | `setRouterAllowed(router, true/false)` — agent can only route through owner-approved routers (e.g. Mento V3 Router) |
| Slippage protection | `executeTravelPayment` reverts via `SlippageExceeded` if `amountOut < minAmountOut` |
| Direct payments | If `tokenIn == tokenOut`, no swap occurs — straight transfer to recipient |
| Auditability | `Deposited`, `Withdrawn`, `TravelPaymentExecuted`, `AdvanceRequested`, etc. emitted on every state change |
| Upgradeable | Deployed behind a UUPS (ERC-1967) proxy — `owner` can `upgradeToAndCall` to a new implementation while the contract address (and any ERC-8004 identity tied to it) stays the same |

See [`src/TravelAgentWallet.sol`](src/TravelAgentWallet.sol).

---

## Future vision: Agent-to-Agent Micro-Credit (`ICreditModule`)

The wallet already has a wired-but-unimplemented extension point for the second half of our
original concept: **reputation-backed instant micro-credit between agents**.

When `executeTravelPayment` hits a balance shortfall, it checks `creditModule` (an
`ICreditModule`, settable by the owner). If set, the wallet asks the module for a short-term
advance; if granted, the payment proceeds immediately and the advance is repaid once the user's
funds settle (e.g. their salary stablecoin deposit lands).

The intended design (not built within the 3-day window, but the hook is live and tested):

- An agent's **ERC-8004 Reputation Registry** score becomes onchain collateral.
- A pool of liquidity-providing agents fronts short-term advances to well-reputed peer agents.
- `ICreditModule.requestAdvance` / `notifyRepayment` are the two calls a real module needs to
  implement — `TravelAgentWallet` requires no further changes to support it.

See [`src/interfaces/ICreditModule.sol`](src/interfaces/ICreditModule.sol) and the
`MockCreditModule` test double in [`src/mocks/`](src/mocks/) for the tested contract-level
contract.

---

## ERC-8004 integration

The agent operating `TravelAgentWallet.agent` is registered on the ERC-8004 Identity Registry with
a spec-compliant agent card (services array, `eip-8004#registration-v1` type, `ipfs://` metadata
URI). Reputation feedback accrues as the agent completes travel payments, which — combined with the
credit module above — is what eventually lets the agent's reputation become useful collateral for
the micro-credit feature.

Verification: the operating wallet additionally holds a **Self Agent ID** (proof-of-human, bound to
a ZK passport proof via Self Protocol) per the hackathon's verification criterion.

---

## Tech stack

- **Contracts**: Solidity 0.8.24, OpenZeppelin (`SafeERC20`, `forceApprove`), Foundry
- **Network**: Celo mainnet (chain `42220`)
- **FX routing**: Mento V3 Router (`0x4861840C2EfB2b98312B0aE34d86fD73E8f9B6f6`)
- **Off-chain agent**: viem (for `feeCurrency` / CIP-64 fee abstraction support)

---

## Deployment (Celo mainnet, chain `42220`)

`TravelAgentWallet` is deployed behind a UUPS (ERC-1967) proxy. **Always interact with the proxy
address** — the implementation address is only needed for verification/upgrades.

| Contract | Address |
|---|---|
| Proxy (use this) | [`0x2145b5833C07cbdddb9274B757CB6A54AAb58Ce1`](https://celoscan.io/address/0x2145b5833C07cbdddb9274B757CB6A54AAb58Ce1) |
| Implementation | [`0xa4e98988dB4700545EA0018bEd1D1fC5D9E3705f`](https://celoscan.io/address/0xa4e98988dB4700545EA0018bEd1D1fC5D9E3705f) |

To upgrade: deploy a new implementation contract, then call `upgradeToAndCall(newImplementation,
data)` on the proxy as the `owner`. Storage layout must remain append-only/compatible across
versions (standard UUPS rules).

---

## Development

```bash
# install dependencies (forge-std + OpenZeppelin)
forge install

# compile contracts
forge build

# run tests
forge test -vv

# deploy implementation + proxy to Celo mainnet (set PRIVATE_KEY in .env first, see .env.example)
source .env && forge script script/Deploy.s.sol --rpc-url celo --broadcast --with-gas-price <gwei>
```
