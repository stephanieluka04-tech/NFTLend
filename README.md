
NFTLend is a decentralized lending platform built on Stacks that allows users to borrow STX tokens using their NFTs as collateral. The platform provides quick access to liquidity without requiring users to sell their digital collectibles.

## Features

### Core Functionality
- **Collateral-based Lending**: Borrow STX against NFT collateral
- **Automated Liquidation**: Time-based loan expiration with liquidation mechanism  
- **Dynamic Interest Rates**: 5% annual interest rate with flexible loan durations
- **Loan Extensions**: Borrowers can extend loan duration before expiration
- **Platform Fees**: 1% platform fee on loan origination

### Key Parameters
- **Loan Duration**: 1-30 days (144-4,320 blocks)
- **Collateral Ratio**: 150% minimum (borrow up to 66.7% of NFT value)
- **Interest Rate**: 5% annually (500 basis points)
- **Platform Fee**: 1% on loan amount
- **Maximum Loans per User**: 50 active loans

## Smart Contract Architecture

### Data Structures

#### Loans Map
```clarity
{
  borrower: principal,
  nft-contract: principal,
  nft-token-id: uint,
  loan-amount: uint,
  collateral-value: uint,
  interest-amount: uint,
  total-repayment: uint,
  start-block: uint,
  duration-blocks: uint,
  is-active: bool,
  is-liquidated: bool
}
```

#### NFT Collateral Registry
```clarity
{
  nft-contract: principal,
  token-id: uint,
  loan-id: uint,
  is-locked: bool
}
```

### Core Functions

#### Public Functions
- `create-loan`: Create a new loan against NFT collateral
- `repay-loan`: Repay loan and unlock collateral
- `liquidate-loan`: Liquidate expired loans
- `extend-loan`: Extend loan duration (with additional interest)
- `set-nft-floor-price`: Set NFT floor prices (contract owner only)

#### Read-Only Functions
- `get-loan`: Retrieve loan details
- `get-user-loans`: Get all loans for a user
- `get-nft-collateral-status`: Check NFT collateral status
- `get-platform-stats`: View platform statistics
- `check-loan-expired`: Check if loan is expired
- `get-max-loan-amount`: Calculate maximum borrowable amount

## Usage Guide

### Creating a Loan

1. **Set NFT Floor Price** (Contract owner)
   ```clarity
   (contract-call? .nft-microcredit set-nft-floor-price 'SP123...NFT-CONTRACT u1000000)
   ```

2. **Create Loan Request**
   ```clarity
   (contract-call? .nft-microcredit create-loan 
     'SP123...NFT-CONTRACT  ;; NFT contract address
     u1                     ;; NFT token ID
     u500000                ;; Requested amount (0.5 STX)
     u1440)                 ;; Duration (10 days)
   ```

3. **Repay Loan**
   ```clarity
   (contract-call? .nft-microcredit repay-loan u1) ;; Loan ID
   ```

### Liquidation Process

Loans become eligible for liquidation after expiration:
```clarity
(contract-call? .nft-microcredit liquidate-loan u1) ;; Loan ID
```

## Interest Calculation

Interest is calculated based on:
- **Principal Amount**: Original loan amount
- **Duration**: Loan duration in days
- **Rate**: 5% annual rate

Formula: `Daily Interest = (Principal × 0.05) / 365 × Days`

## Security Features

### Validation Checks
- NFT ownership verification
- Collateral ratio enforcement (150% minimum)
- Loan duration limits (1-30 days)
- Double-collateral prevention
- Authorization checks for all operations

### Error Codes
- `u100`: ERR-NOT-AUTHORIZED
- `u101`: ERR-LOAN-NOT-FOUND
- `u102`: ERR-LOAN-ALREADY-EXISTS
- `u103`: ERR-INSUFFICIENT-COLLATERAL
- `u104`: ERR-LOAN-EXPIRED
- `u105`: ERR-LOAN-NOT-EXPIRED
- `u106`: ERR-INVALID-AMOUNT
- `u107`: ERR-REPAYMENT-FAILED
- `u108`: ERR-NFT-TRANSFER-FAILED
- `u109`: ERR-ALREADY-LIQUIDATED
- `u110`: ERR-INVALID-DURATION

## Development Setup

### Prerequisites
- [Clarinet](https://docs.hiro.so/clarinet/) installed
- Node.js for running tests

### Installation
```bash
# Clone project
git clone <repository-url>
cd NFTLend

# Install dependencies
npm install

# Check contract syntax
clarinet check

# Run tests
npm test
```

### Testing
```bash
# Check all contracts
clarinet check

# Run TypeScript tests
npm test

# Interactive console
clarinet console
```

## Architecture Decisions

### Simplified Design Choices
1. **No Cross-Contract Calls**: Self-contained contract for simplicity
2. **Manual Price Setting**: Simplified oracle mechanism for NFT pricing
3. **Basic Liquidation**: Direct liquidation without auction mechanism
4. **Single Token Support**: Focus on STX lending only

### Future Enhancements
- Oracle integration for dynamic NFT pricing
- Auction-based liquidation system
- Multi-token lending support
- Governance token for platform decisions
- Staking rewards for lenders

## License

MIT License - see LICENSE file for details

## Contributing

1. Fork the repository
2. Create feature branch
3. Add comprehensive tests
4. Submit pull request

## Disclaimer

This is experimental software. Use at your own risk. Always verify contract code before interacting with mainnet deployments.