# ProprietyPay

A high-security escrow smart contract for real estate tokenization and sale on the Stacks blockchain. ProprietyPay holds significant tokenized value until all legal and on-chain transfer conditions are met, providing a trustless intermediary for property transactions.

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions](#contract-functions)
- [Deployment Guide](#deployment-guide)
- [Security Notes](#security-notes)
- [License](#license)

## Overview

ProprietyPay facilitates secure real estate transactions by acting as a programmable escrow that enforces customizable conditions before releasing funds. The contract supports multi-party transactions involving buyers, sellers, and arbiters, with built-in dispute resolution mechanisms.

### Key Participants

- **Buyer**: Initiates escrow, deposits funds, and releases payment upon condition satisfaction
- **Seller**: Receives funds after all conditions are verified
- **Arbiter**: Neutral third party who verifies conditions and resolves disputes
- **Verifiers**: Authorized parties who can verify specific condition types (e.g., legal professionals, inspectors)

## Features

### Core Escrow Functionality
- Create escrows with customizable amounts, expiration dates, and property identifiers
- Secure STX fund deposits held by the contract
- Automatic fee calculation and collection
- Support for full refunds when conditions are not met

### Condition Management
- Five predefined condition types:
  - Legal Approval
  - Title Transfer
  - Inspection Passed
  - Financing Secured
  - Custom conditions
- Individual condition verification with audit trail
- Authorized verifier system for specialized condition types

### Dispute Resolution
- Buyer or seller can initiate disputes on funded escrows
- Arbiter-only resolution authority
- Detailed dispute records with reasons and resolutions
- Flexible outcome routing (to buyer or seller)

### State Machine
Escrows progress through defined states:
1. **Created** (0) - Initial state after escrow creation
2. **Funded** (1) - Buyer has deposited funds
3. **Conditions Met** (2) - All conditions verified
4. **Completed** (3) - Funds released to seller
5. **Refunded** (4) - Funds returned to buyer
6. **Disputed** (5) - Active dispute in progress

### Administrative Controls
- Configurable platform fee rate (default 1%, max 10%)
- Authorized verifier management
- Fee withdrawal functionality

## Technical Specifications

| Specification | Value |
|--------------|-------|
| Blockchain | Stacks |
| Language | Clarity |
| Version | 1.0.0 |
| Default Fee Rate | 100 basis points (1%) |
| Maximum Fee Rate | 1000 basis points (10%) |
| Property ID Format | string-ascii (max 64 chars) |
| Description Format | string-ascii (max 256 chars) |
| Dispute Reason Format | string-ascii (max 512 chars) |

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-NOT-AUTHORIZED | Caller lacks required permissions |
| u101 | ERR-ESCROW-NOT-FOUND | Escrow ID does not exist |
| u102 | ERR-ESCROW-ALREADY-EXISTS | Escrow ID already in use |
| u103 | ERR-INVALID-AMOUNT | Amount must be greater than zero |
| u104 | ERR-ESCROW-NOT-FUNDED | Escrow has not been funded |
| u105 | ERR-CONDITIONS-NOT-MET | Required conditions not satisfied |
| u106 | ERR-ESCROW-ALREADY-COMPLETED | Escrow already finalized |
| u107 | ERR-ESCROW-EXPIRED | Escrow has passed expiration block |
| u108 | ERR-INVALID-STATE | Operation not allowed in current state |
| u109 | ERR-NOT-ARBITER | Only arbiter can perform this action |
| u110 | ERR-DISPUTE-ACTIVE | Dispute already exists for escrow |
| u111 | ERR-NO-DISPUTE | No dispute found for escrow |
| u112 | ERR-INVALID-EXPIRY | Expiration must be future block |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity development environment
- [Node.js](https://nodejs.org/) (v16 or higher) - For running tests
- [Git](https://git-scm.com/) - Version control

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/ProprietyPay.git
cd ProprietyPay
```

2. Install dependencies:
```bash
cd ProprietyPay_contract
npm install
```

3. Verify installation:
```bash
clarinet check
```

### Running Tests

```bash
clarinet test
```

Or using Vitest:
```bash
npm test
```

### Console Interaction

Launch the Clarinet console for interactive testing:
```bash
clarinet console
```

## Usage Examples

### Creating an Escrow

```clarity
;; Buyer creates an escrow for a property sale
(contract-call? .ProprietyPay create-escrow
    'ST2SELLER...     ;; seller principal
    'ST3ARBITER...    ;; arbiter principal
    u1000000000       ;; amount in microSTX (1000 STX)
    "PROP-2024-001"   ;; property identifier
    u150000           ;; expires at block 150000
)
;; Returns: (ok u0) - escrow ID
```

### Adding Conditions

```clarity
;; Add legal approval condition
(contract-call? .ProprietyPay add-condition
    u0                ;; escrow ID
    u0                ;; CONDITION-LEGAL-APPROVAL
    "Title deed verification by licensed attorney"
)

;; Add inspection condition
(contract-call? .ProprietyPay add-condition
    u0                ;; escrow ID
    u2                ;; CONDITION-INSPECTION-PASSED
    "Property inspection by certified inspector"
)
```

### Funding the Escrow

```clarity
;; Buyer funds the escrow with STX
(contract-call? .ProprietyPay fund-escrow u0)
;; Transfers specified STX amount to contract
```

### Verifying Conditions

```clarity
;; Arbiter or authorized verifier verifies a condition
(contract-call? .ProprietyPay verify-condition u0 u0)

;; After all conditions verified, confirm completion
(contract-call? .ProprietyPay confirm-all-conditions-met u0)
```

### Releasing Funds

```clarity
;; Release funds to seller after conditions are met
(contract-call? .ProprietyPay release-funds u0)
;; Seller receives amount minus platform fee
```

### Handling Disputes

```clarity
;; Buyer or seller initiates dispute
(contract-call? .ProprietyPay initiate-dispute
    u0
    "Seller misrepresented property condition"
)

;; Arbiter resolves dispute
(contract-call? .ProprietyPay resolve-dispute
    u0
    false             ;; false = refund to buyer, true = release to seller
    "Property inspection revealed undisclosed foundation damage"
)
```

### Administrative Functions

```clarity
;; Contract owner authorizes a verifier
(contract-call? .ProprietyPay authorize-verifier
    'ST4INSPECTOR...  ;; verifier principal
    u2                ;; CONDITION-INSPECTION-PASSED
    true              ;; authorized
)

;; Update platform fee rate to 2%
(contract-call? .ProprietyPay set-platform-fee-rate u200)

;; Withdraw collected fees
(contract-call? .ProprietyPay withdraw-fees 'ST5TREASURY...)
```

### Reading Contract State

```clarity
;; Get escrow details
(contract-call? .ProprietyPay get-escrow u0)

;; Get condition details
(contract-call? .ProprietyPay get-condition u0 u0)

;; Check if escrow is expired
(contract-call? .ProprietyPay is-escrow-expired u0)

;; Get platform fee rate
(contract-call? .ProprietyPay get-platform-fee-rate)
```

## Contract Functions

### Public Functions

#### Escrow Lifecycle

| Function | Parameters | Description |
|----------|------------|-------------|
| `create-escrow` | seller, arbiter, amount, property-id, expires-at | Create a new escrow as the buyer |
| `add-condition` | escrow-id, condition-type, description | Add a condition to an unfunded escrow |
| `fund-escrow` | escrow-id | Deposit STX into the escrow |
| `verify-condition` | escrow-id, condition-id | Mark a condition as verified |
| `confirm-all-conditions-met` | escrow-id | Transition escrow to conditions-met state |
| `release-funds` | escrow-id | Release funds to seller |
| `refund-buyer` | escrow-id | Return funds to buyer |

#### Dispute Management

| Function | Parameters | Description |
|----------|------------|-------------|
| `initiate-dispute` | escrow-id, reason | Start a dispute on a funded escrow |
| `resolve-dispute` | escrow-id, release-to-seller, resolution | Arbiter resolves the dispute |

#### Administrative

| Function | Parameters | Description |
|----------|------------|-------------|
| `authorize-verifier` | verifier, condition-type, authorized | Manage verifier permissions |
| `set-platform-fee-rate` | new-rate | Update fee rate (max 1000 = 10%) |
| `withdraw-fees` | recipient | Withdraw accumulated platform fees |

### Read-Only Functions

| Function | Parameters | Returns |
|----------|------------|---------|
| `get-escrow` | escrow-id | Escrow details or none |
| `get-condition` | escrow-id, condition-id | Condition details or none |
| `get-condition-count` | escrow-id | Number of conditions |
| `get-dispute` | escrow-id | Dispute details or none |
| `get-escrow-nonce` | - | Current escrow counter |
| `get-platform-fee-rate` | - | Fee rate in basis points |
| `get-collected-fees` | - | Total unclaimed fees |
| `is-verifier-authorized` | verifier, condition-type | Authorization status |
| `get-state-name` | state | Human-readable state string |
| `is-escrow-expired` | escrow-id | Boolean expiration check |

## Deployment Guide

### Testnet Deployment

1. Configure your Clarinet.toml with testnet settings
2. Ensure you have testnet STX for deployment fees
3. Deploy using Clarinet:

```bash
clarinet deployments generate --testnet
clarinet deployments apply -p deployments/default.testnet-plan.yaml
```

### Mainnet Deployment

1. Update Clarinet.toml with mainnet configuration
2. Ensure adequate STX for deployment
3. Review and audit all contract code
4. Generate and apply deployment:

```bash
clarinet deployments generate --mainnet
clarinet deployments apply -p deployments/default.mainnet-plan.yaml
```

### Post-Deployment Setup

1. **Set Platform Fee**: Adjust the fee rate if the default 1% is not desired
2. **Authorize Verifiers**: Register trusted verifiers for each condition type
3. **Test Transactions**: Execute test escrows on testnet before mainnet use

### Verification

After deployment, verify the contract:
1. Call `get-platform-fee-rate` to confirm fee settings
2. Create a test escrow to verify functionality
3. Check contract principal matches expected address

## Security Notes

### Access Control
- Contract owner is immutably set to the deployer (`tx-sender` at deployment)
- Only authorized parties can perform sensitive operations
- Arbiter has special privileges for dispute resolution and condition verification

### Fund Safety
- All STX is held by the contract principal
- Funds can only be released to predefined buyer or seller
- Platform fees are separated from escrow amounts
- Expired escrows allow automatic refunds

### Best Practices

1. **Arbiter Selection**: Choose trusted, impartial arbiters for high-value transactions
2. **Condition Verification**: Use specialized authorized verifiers for technical conditions
3. **Expiration Planning**: Set realistic expiration blocks accounting for condition verification time
4. **Amount Validation**: Verify amounts in microSTX (1 STX = 1,000,000 microSTX)

### Known Considerations

- **Block Height Dependency**: Expiration uses block height, not wall-clock time
- **No Partial Releases**: Full amount is released or refunded (minus fees)
- **Single Arbiter**: Each escrow has one arbiter; consider multi-sig alternatives for high-value transactions
- **Immutable Conditions**: Conditions cannot be removed after creation
- **Fee Timing**: Fees are only collected on successful completions and disputed releases to seller

### Audit Recommendations

Before mainnet deployment with significant value:
1. Conduct professional security audit
2. Test all edge cases on testnet
3. Verify authorization logic thoroughly
4. Review STX transfer operations
5. Test dispute resolution paths completely

## License

This project is licensed under the MIT License - see the LICENSE file for details.

---

**Disclaimer**: This smart contract is provided as-is. Users should conduct their own due diligence and security audits before deploying to mainnet or using with real assets. Real estate transactions involve legal complexities that may require additional off-chain verification and compliance measures.
