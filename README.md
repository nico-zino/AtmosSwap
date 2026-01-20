# AtmosSwap

Climate-linked derivative infrastructure enabling decentralized position taking on atmospheric conditions, precipitation patterns, and meteorological data streams through oracle-backed synthetic instruments.

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage](#usage)
- [Contract Functions](#contract-functions)
- [Deployment Guide](#deployment-guide)
- [Security Considerations](#security-considerations)
- [License](#license)

## Overview

AtmosSwap is a decentralized weather derivatives protocol built on the Stacks blockchain using Clarity smart contracts. It allows users to create and trade synthetic instruments tied to real-world meteorological data, enabling hedging against weather-related risks or speculative position taking on atmospheric conditions.

The protocol operates through a parimutuel market structure where users stake STX on either long (above strike) or short (below strike) positions. Markets are settled using data from authorized oracles, with winnings distributed proportionally to participants on the correct side.

## Features

### Multi-Asset Weather Markets
- **Temperature**: Trade on temperature readings for specific locations
- **Precipitation**: Position on rainfall and precipitation levels
- **Wind Speed**: Markets based on wind velocity measurements
- **Humidity**: Derivative instruments tied to humidity data

### Oracle-Backed Settlement
- Authorized oracle network for reliable weather data submission
- Freshness threshold enforcement (6 blocks / ~10 minutes) to ensure data accuracy
- Multiple oracle support with principal-based authorization

### Parimutuel Market Structure
- Long positions: Betting the actual value will be at or above the strike
- Short positions: Betting the actual value will be below the strike
- Proportional payout distribution among winners
- No counterparty risk - all stakes held in contract

### User Account System
- Deposit and withdrawal functionality for STX
- Internal balance management for efficient trading
- Position tracking across multiple markets

### Protocol Governance
- Owner-controlled oracle authorization
- Emergency pause functionality
- Protocol fee collection (1%) for sustainability
- Location registry for geographic metadata

## Technical Specifications

| Specification | Value |
|---------------|-------|
| Blockchain | Stacks |
| Language | Clarity |
| Version | 1.0.0 |
| Protocol Fee | 1% (100 basis points) |
| Oracle Freshness | 6 blocks (~10 minutes) |
| Value Scaling | 100x for precision |
| Coordinate Scaling | 1,000,000x for lat/long |

### Market Types

| Type ID | Description |
|---------|-------------|
| `u1` | Temperature |
| `u2` | Precipitation |
| `u3` | Wind Speed |
| `u4` | Humidity |

### Position Types

| Type ID | Description |
|---------|-------------|
| `u1` | Long (above strike) |
| `u2` | Short (below strike) |

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| `u100` | ERR-NOT-AUTHORIZED | Caller lacks required permissions |
| `u101` | ERR-INVALID-ORACLE | Oracle not authorized or data unavailable |
| `u102` | ERR-MARKET-NOT-FOUND | Market ID does not exist |
| `u103` | ERR-MARKET-EXPIRED | Market has passed expiry block |
| `u104` | ERR-MARKET-NOT-SETTLED | Market awaiting settlement |
| `u105` | ERR-INSUFFICIENT-BALANCE | User balance too low |
| `u106` | ERR-INVALID-AMOUNT | Invalid amount specified |
| `u107` | ERR-POSITION-NOT-FOUND | No position exists for user |
| `u108` | ERR-MARKET-ALREADY-SETTLED | Market already settled |
| `u109` | ERR-INVALID-STRIKE | Invalid market type or strike |
| `u110` | ERR-ORACLE-DATA-STALE | Oracle data exceeds freshness threshold |
| `u111` | ERR-MARKET-ACTIVE | Market still active (not expired) |
| `u112` | ERR-NO-POSITION | No winning position to claim |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v1.0.0 or higher
- [Node.js](https://nodejs.org/) v16 or higher
- [npm](https://www.npmjs.com/) or [yarn](https://yarnpkg.com/)

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/AtmosSwap.git
cd AtmosSwap
```

2. Install dependencies:
```bash
cd AtmosSwap_contract
npm install
```

3. Verify the installation:
```bash
clarinet check
```

### Running Tests

Execute the test suite using Vitest:
```bash
npm test
```

Or run Clarinet console for interactive testing:
```bash
clarinet console
```

## Usage

### Depositing Funds

Before taking positions, users must deposit STX into the contract:

```clarity
(contract-call? .AtmosSwap deposit u1000000) ;; Deposit 1 STX (1,000,000 microSTX)
```

### Creating a Market

Create a new weather derivative market:

```clarity
;; Create a temperature market for location 1
;; Strike: 25.00 degrees (scaled by 100 = 2500)
;; Duration: 144 blocks (~24 hours)
(contract-call? .AtmosSwap create-market u1 u1 2500 u144)
```

### Taking a Position

Place a bet on a market outcome:

```clarity
;; Take a long position (betting temp >= strike) with 0.5 STX
(contract-call? .AtmosSwap take-position u0 u1 u500000)

;; Take a short position (betting temp < strike) with 0.5 STX
(contract-call? .AtmosSwap take-position u0 u2 u500000)
```

### Settling a Market

After expiry, anyone can trigger settlement:

```clarity
(contract-call? .AtmosSwap settle-market u0)
```

### Claiming Winnings

Winners can claim their proportional share:

```clarity
(contract-call? .AtmosSwap claim-winnings u0)
```

### Withdrawing Funds

Withdraw available balance:

```clarity
(contract-call? .AtmosSwap withdraw u1000000)
```

## Contract Functions

### Admin Functions

| Function | Parameters | Description |
|----------|------------|-------------|
| `add-oracle` | `(oracle principal)` | Authorize an oracle to submit weather data |
| `remove-oracle` | `(oracle principal)` | Revoke oracle authorization |
| `register-location` | `(location-id uint) (name string-ascii) (latitude int) (longitude int)` | Register a geographic location |
| `set-protocol-paused` | `(paused bool)` | Enable/disable protocol operations |
| `withdraw-fees` | `(amount uint) (recipient principal)` | Withdraw collected protocol fees |

### Oracle Functions

| Function | Parameters | Description |
|----------|------------|-------------|
| `submit-oracle-data` | `(data-type uint) (location-id uint) (value int)` | Submit weather reading (authorized oracles only) |

### User Functions

| Function | Parameters | Description |
|----------|------------|-------------|
| `deposit` | `(amount uint)` | Deposit STX into user balance |
| `withdraw` | `(amount uint)` | Withdraw STX from user balance |
| `create-market` | `(market-type uint) (location-id uint) (strike-value int) (duration-blocks uint)` | Create a new derivative market |
| `take-position` | `(market-id uint) (position-type uint) (amount uint)` | Stake on a market position |
| `settle-market` | `(market-id uint)` | Settle an expired market using oracle data |
| `claim-winnings` | `(market-id uint)` | Claim winnings from a settled market |

### Read-Only Functions

| Function | Parameters | Returns |
|----------|------------|---------|
| `get-market` | `(market-id uint)` | Market details or none |
| `get-position` | `(market-id uint) (user principal)` | User position or none |
| `get-balance` | `(user principal)` | User's STX balance |
| `get-oracle-data` | `(data-type uint) (location-id uint)` | Latest oracle reading |
| `get-location` | `(location-id uint)` | Location metadata |
| `is-oracle-authorized` | `(oracle principal)` | Authorization status |
| `get-total-markets` | none | Total markets created |
| `get-protocol-fees` | none | Accumulated protocol fees |
| `is-protocol-paused` | none | Protocol pause state |
| `calculate-potential-payout` | `(market-id uint) (position-type uint) (amount uint)` | Estimated payout |
| `get-market-types` | none | Market type constants |

## Deployment Guide

### Local Development (Devnet)

1. Start the Clarinet devnet:
```bash
clarinet devnet start
```

2. Deploy the contract:
```bash
clarinet deployments apply -p deployments/default.devnet-plan.yaml
```

### Testnet Deployment

1. Configure your testnet settings in `settings/Testnet.toml`

2. Ensure your deployer wallet has sufficient STX for deployment

3. Generate deployment plan:
```bash
clarinet deployments generate --testnet
```

4. Apply the deployment:
```bash
clarinet deployments apply -p deployments/default.testnet-plan.yaml
```

### Mainnet Deployment

1. Configure mainnet settings in `settings/Mainnet.toml`

2. Review and audit the contract thoroughly

3. Generate mainnet deployment plan:
```bash
clarinet deployments generate --mainnet
```

4. Apply with caution:
```bash
clarinet deployments apply -p deployments/default.mainnet-plan.yaml
```

### Post-Deployment Setup

After deployment, the contract owner must:

1. Register authorized oracles:
```clarity
(contract-call? .AtmosSwap add-oracle 'SP1ORACLE...)
```

2. Register locations:
```clarity
(contract-call? .AtmosSwap register-location u1 "New York" 40712776 -74005974)
```

3. Ensure oracles are submitting data before users create markets

## Security Considerations

### Access Control
- Contract owner privileges are immutable (set at deployment)
- Only authorized oracles can submit weather data
- Protocol can be paused in emergencies

### Oracle Security
- Oracle data freshness is enforced (6 block threshold)
- Multiple oracles can be authorized for redundancy
- Stale data cannot be used for settlement

### Financial Safety
- All user funds held in contract escrow
- Protocol fees capped at 1%
- Users can only withdraw their available balance
- Positions cannot be modified after market expiry

### Known Limitations
- Oracle centralization risk - depends on authorized oracle reliability
- Block time variance may affect market timing precision
- No partial position exits once committed
- Markets require both long and short participation for meaningful payouts

### Recommendations
- Conduct thorough testing on testnet before mainnet deployment
- Implement multi-sig for contract ownership in production
- Establish oracle redundancy with multiple data providers
- Monitor oracle freshness and data accuracy
- Consider formal verification for critical functions

### Audit Status
This contract should undergo professional security audit before mainnet deployment with significant value at risk.

## License

This project is licensed under the MIT License. See the LICENSE file for details.

---

For questions, issues, or contributions, please open an issue or pull request on the project repository.
