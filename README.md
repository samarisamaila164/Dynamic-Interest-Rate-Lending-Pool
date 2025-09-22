# 🏦 Dynamic Interest Rate Lending Pool

A decentralized lending protocol built on Stacks that automatically adjusts interest rates based on pool utilization. Perfect for learning algorithmic rate models and DeFi mechanics! 📈

## ✨ Features

- 💰 **Dynamic Interest Rates**: Borrowing costs adjust automatically based on pool utilization
- 🔒 **Collateralized Lending**: Secure borrowing with STX collateral requirements  
- ⚡ **Real-time Updates**: Interest rates update with every block
- 🛡️ **Liquidation Protection**: Automated liquidation when positions become undercollateralized
- 📊 **Health Factor Monitoring**: Track your loan's safety in real-time
- 🏊 **Liquidity Pool**: Users earn yield by providing liquidity to the pool

## 🎯 How It Works

### Interest Rate Model
The protocol uses a kinked interest rate model:
- **Base Rate**: 5% APY minimum
- **Optimal Utilization**: 80% of pool funds
- **Below Optimal**: Linear increase from 5% to 25% APY
- **Above Optimal**: Steep jump to discourage over-borrowing (up to 100%+ APY)

### Collateralization
- **Minimum Collateral Ratio**: 150% (borrow $100 with $150 collateral)
- **Liquidation Threshold**: 130% (liquidated if ratio drops below this)
- **Safety Buffer**: 20% buffer between minimum and liquidation

## 🚀 Quick Start

### For Lenders 💸

```clarity
;; Deposit STX to earn yield
(contract-call? .dynamic-interest-rate-lending-pool deposit u1000000) ;; 1 STX
```

```clarity
;; Withdraw your deposits + earnings
(contract-call? .dynamic-interest-rate-lending-pool withdraw u500000) ;; 0.5 STX
```

### For Borrowers 🏠

```clarity
;; Borrow STX with collateral (must provide 150% collateral)
(contract-call? .dynamic-interest-rate-lending-pool borrow u1000000 u1500000) ;; Borrow 1 STX with 1.5 STX collateral
```

```clarity
;; Repay your loan
(contract-call? .dynamic-interest-rate-lending-pool repay u500000) ;; Repay 0.5 STX
```

```clarity
;; Add more collateral to improve health factor
(contract-call? .dynamic-interest-rate-lending-pool add-collateral u300000) ;; Add 0.3 STX
```

### Pool Monitoring 📈

```clarity
;; Check pool statistics
(contract-call? .dynamic-interest-rate-lending-pool get-pool-stats)
;; Returns: {total-deposits, total-borrows, utilization-rate, interest-rate, available-liquidity}
```

```clarity
;; Check your loan health
(contract-call? .dynamic-interest-rate-lending-pool calculate-health-factor 'SP1ABC...)
;; Returns: health factor (150000000 = 150%)
```

## 📋 Contract Functions

### 🏦 Core Functions

| Function | Description | Parameters |
|----------|-------------|------------|
| `deposit` | Add STX to the lending pool | `amount: uint` |
| `withdraw` | Remove STX from the pool | `amount: uint` |
| `borrow` | Borrow STX with collateral | `amount: uint, collateral-amount: uint` |
| `repay` | Repay borrowed STX + interest | `amount: uint` |
| `liquidate` | Liquidate undercollateralized position | `borrower: principal` |

### 🔧 Collateral Management

| Function | Description | Parameters |
|----------|-------------|------------|
| `add-collateral` | Increase loan collateral | `amount: uint` |
| `remove-collateral` | Decrease loan collateral | `amount: uint` |

### 📊 Read-Only Functions

| Function | Description | Returns |
|----------|-------------|---------|
| `get-pool-stats` | Pool utilization & rates | Pool statistics object |
| `get-user-deposit` | User's deposit balance | `uint` |
| `get-user-loan` | User's loan details | Loan object or none |
| `calculate-health-factor` | Loan health ratio | `uint` (percentage) |
| `get-liquidation-price` | Price at which loan gets liquidated | `uint` |

## ⚠️ Risk Parameters

- **Minimum Collateral Ratio**: 150%
- **Liquidation Threshold**: 130% 
- **Base Interest Rate**: 5% APY
- **Maximum Interest Rate**: 100%+ APY at high utilization
- **Optimal Utilization**: 80%
- **Reserve Factor**: 10%

## 🧮 Example Scenarios

### Scenario 1: Conservative Lender 🛡️
```clarity
;; Deposit 10 STX to earn yield
(contract-call? .dynamic-interest-rate-lending-pool deposit u10000000)
;; Earn ~5-25% APY depending on pool utilization
```

### Scenario 2: Leveraged Position 📈
```clarity
;; Borrow 2 STX with 3.5 STX collateral (175% ratio)
(contract-call? .dynamic-interest-rate-lending-pool borrow u2000000 u3500000)
;; Health factor: 175% (safe from liquidation at 130%)
```

### Scenario 3: Liquidation Opportunity ⚡
```clarity
;; Find undercollateralized borrower and liquidate for profit
(contract-call? .dynamic-interest-rate-lending-pool liquidate 'SP1RISKY...)
;; Receive borrower's collateral for paying off their debt
```

## 🔄 Interest Calculation

Interest compounds every block using this formula:
```
New Interest = Principal × (Interest Rate ÷ 144,000) × Blocks Elapsed
```

*Note: Assuming ~144,000 blocks per year on Stacks*

## 🚨 Important Notes

- All amounts are in microSTX (1 STX = 1,000,000 microSTX)
- Interest accrues every block automatically
- Liquidations are profitable for liquidators
- Always maintain healthy collateral ratios
- Pool utilization affects everyone's rates

## 🧪 Testing

Run the test suite to explore different scenarios:

```bash
clarinet test
```

## 📈 Educational Value

This contract teaches:
- **Algorithmic Interest Rate Models** 📊
- **Collateralized Lending Mechanics** 🔐  
- **Liquidation Systems** ⚡
- **Pool-based DeFi Protocols** 🏊
- **Risk Management in DeFi** 🛡️

Perfect for understanding how protocols like Aave, Compound, and other lending platforms work under the hood!

---

*Built with ❤️ on Stacks using Clarity smart contracts*
