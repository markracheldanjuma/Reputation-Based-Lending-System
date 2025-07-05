# 🏦 Reputation-Based Lending System

A decentralized lending platform built on Stacks blockchain where users build on-chain creditworthiness through consistent behavior and receive better lending terms based on their reputation score.

## 🌟 Features

- **📊 Reputation Scoring**: Build creditworthiness through loan repayment history and DAO participation
- **💰 Dynamic Lending Terms**: Better reputation = lower interest rates and higher loan limits
- **🏛️ DAO Integration**: Participate in governance to boost your reputation score
- **⚡ Instant Loans**: Get loans immediately based on your reputation without traditional credit checks
- **🔒 Automated Liquidation**: Overdue loans are automatically liquidated with reputation penalties

## 🚀 Getting Started

### Prerequisites

- Clarinet CLI installed
- Stacks wallet with STX tokens

### Installation

```bash
git clone <repository-url>
cd reputation-lending-system
clarinet check
```

## 📖 Usage Guide

### 1. Initialize Your Reputation 🎯

First-time users need to initialize their reputation profile:

```clarity
(contract-call? .reputation-lending initialize-reputation)
```

This gives you a starting reputation score of 100 points.

### 2. Build Your Reputation 📈

#### Participate in DAO Activities
```clarity
(contract-call? .reputation-lending participate-in-dao)
```
Each participation adds 10 points to your reputation score.

### 3. Fund the Lending Pool 💎

Lenders can deposit STX to the lending pool:

```clarity
(contract-call? .reputation-lending deposit-to-pool u1000000)
```

### 4. Request a Loan 📋

Check your loan terms first:
```clarity
(contract-call? .reputation-lending get-loan-terms 'SP1234...)
```

Then request a loan:
```clarity
(contract-call? .reputation-lending request-loan u500000)
```

### 5. Repay Your Loan ✅

```clarity
(contract-call? .reputation-lending repay-loan)
```

Timely repayment increases your reputation score by 20 points, late repayment by only 5 points.

## 🎯 Reputation System

### Score Ranges & Benefits

| Reputation Score | Max Loan Amount | Interest Rate | Loan Duration |
|------------------|-----------------|---------------|---------------|
| 200+ | 10 STX | 5% | ~14 days |
| 150-199 | 5 STX | 7.5% | ~10.5 days |
| 100-149 | 2 STX | 10% | ~7 days |
| 50-99 | 1 STX | 15% | ~3.5 days |

### Ways to Build Reputation

- ✅ **Timely Loan Repayment**: +20 points
- ⏰ **Late Loan Repayment**: +5 points
- 🗳️ **DAO Participation**: +10 points per activity
- 📉 **Loan Default**: -50 points

## 🔍 Read-Only Functions

- `get-user-reputation`: View user's complete reputation profile
- `get-loan-details`: Get details of a specific loan
- `get-pool-balance`: Check total lending pool balance
- `get-loan-terms`: Preview loan terms for a user
- `get-user-active-loan-id`: Check if user has an active loan

## ⚠️ Important Notes

- Users can only have one active loan at a time
- Minimum reputation score of 50 required to borrow
- Overdue loans can be liquidated by anyone
- All amounts are in microSTX (1 STX = 1,000,000 microSTX)

## 🛡️ Security Features

- Contract owner controls for emergency functions
- Automatic liquidation for overdue loans
- Reputation penalties for defaults
- Single active loan per user limit

## 📊 Contract Statistics

Track the ecosystem health through:
- Total pool balance
- Active loans count
- Average reputation scores
- Repayment rates

---

Built with ❤️ on Stacks blockchain using Clarity smart contracts.
```

**Git Commit Message:**
```
feat: implement reputation-based lending MVP with dynamic terms and DAO integration
```

**GitHub Pull Request Title:**
```
🏦 Add Reputation-Based Lending System MVP
```

**GitHub Pull Request Description:**
```
## 🚀 New Feature: Reputation-Based Lending System

This PR introduces a complete MVP for a decentralized reputation-based lending platform on Stacks.

### ✨ What's Added

- **Smart Contract**: Complete Clarity contract with reputation scoring system
- **Dynamic Lending Terms**: Interest rates and loan limits based on user reputation
- **DAO Integration**: Users can build reputation through governance participation  
- **Automated Liquidation**: Overdue loan handling with reputation penalties
- **Comprehensive Documentation**: Full README with usage examples

### 🎯 Key Features

- Reputation scoring (50-200+ points)
- Tiered lending terms (5-15% interest rates)
- Single active loan per user
- Timely repayment bonuses
- Pool-based lending system

### 🧪 Testing

- All functions tested with Clarinet
- Error handling for edge cases
- Proper access controls implemented

Ready for deployment and testing on testnet! 🚀
