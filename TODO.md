# Travel Agent Wallet — Build TODO

Living checklist for the Celo Onchain Agents Hackathon submission. Update after every work session.

## Contracts

- [x] `TravelAgentWallet.sol` — core wallet (deposit, withdraw, daily limits, router allowlist, travel payment)
- [x] `ICreditModule.sol` + mocks — future micro-credit extension hook
- [x] Foundry scaffold (forge-std, OpenZeppelin, tests, deploy script)
- [x] Initial mainnet deploy (non-upgradeable, superseded) — `0x653068dd0Fb139322B41E610d28f75D01cc25Db3`
- [x] Convert `TravelAgentWallet` to UUPS upgradeable (proxy + implementation), 16/16 tests passing
- [x] Redeploy as upgradeable proxy on Celo mainnet — proxy `0x2145b5833C07cbdddb9274B757CB6A54AAb58Ce1`, implementation `0xa4e98988dB4700545EA0018bEd1D1fC5D9E3705f`
- [ ] Fund wallet with a small amount of a Mento stablecoin (USDm) — first deposit tx

## ERC-8004 / Agent Identity

- [ ] Write spec-compliant agent card (services array, `eip-8004#registration-v1`, `ipfs://` metadata URI)
- [ ] Pin agent card to IPFS
- [ ] Register agent on ERC-8004 Identity Registry (mainnet `0x8004A169FB4a3325136EB29fA0ceB6D2e539a432`)
- [ ] Verify agent shows up on 8004scan.io
- [ ] Self Agent ID (proof-of-human) for the agent operator address

## Off-chain agent

- [ ] viem-based agent script: read wallet balances, find best Mento route, call `executeTravelPayment`
- [ ] Conversational layer ("I'm in Lagos, pay this 5,000 NGNm invoice")
- [ ] Real Mento V3 Router swap integration (mainnet)

## Frontend (minimal)

- [ ] Single page: chat-style input → agent response → on-chain tx link
- [ ] Connect to deployed proxy contract, show balances + activity log

## Testing

- [x] Unit tests (Foundry, mocked router/credit module + UUPS upgrade) — 16 passing
- [ ] Fork test against Celo mainnet (`anvil --fork-url https://forno.celo.org`) — real Mento liquidity, no real funds
- [ ] Final small real-money smoke test on mainnet (e.g. $1 USDm travel payment) for demo video

## Submission

- [ ] Quote-tweet hackathon announcement with ERC-8004 registry link
- [ ] Join Telegram
- [ ] Tweet with 8004scan agentId + Self Agent ID
- [ ] Submit via Celopedia Skill
- [ ] Update README with final addresses, demo video/link

## Repo / housekeeping

- [x] Git initialized, local author set to "Marvy"
- [ ] Remote configured + pushed (need GitHub repo)
- [ ] `.env` / README kept in sync with latest deployed addresses
