# 💰 On-Chain Bill Splitting Smart Contract

A Clarity smart contract that automatically splits bills between multiple wallets on the Stacks blockchain.

## 🌟 Features

- 📝 **Create Bills**: Set up shared expenses with multiple participants
- 💵 **Add Expenses**: Track individual expenses within a bill  
- 🧮 **Auto-Split**: Automatically calculate each participant's share
- 💸 **Debt Settlement**: Pay debts directly through the contract
- 📊 **Balance Tracking**: View credits and debts for each participant

## 🚀 Quick Start

### Prerequisites
- Clarinet installed
- Stacks wallet

### Installation
```bash
git clone <repository-url>
cd On-Chain-Bill-Splitting
clarinet console
```

## 📋 Usage

### Creating a Bill
```clarity
(contract-call? .On-Chain-Bill-Splitting create-bill 
    "Dinner at Restaurant" 
    (list 'SP1... 'SP2... 'SP3...)
)
```

### Adding an Expense
```clarity
(contract-call? .On-Chain-Bill-Splitting add-expense 
    u1  ; bill-id
    u100000000  ; amount in micro-STX (100 STX)
    "Pizza and drinks"
)
```

### Settling the Bill
```clarity
(contract-call? .On-Chain-Bill-Splitting settle-bill u1)
```

### Paying Debt
```clarity
(contract-call? .On-Chain-Bill-Splitting pay-debt 
    u1  ; bill-id
    'SP2...  ; recipient
    u33333333  ; amount in micro-STX
)
```

### Checking Balances
```clarity
(contract-call? .On-Chain-Bill-Splitting get-participant-balance 
    u1  ; bill-id
    'SP1...  ; participant
)
```

## 🔍 Read-Only Functions

- `get-bill(bill-id)` - Get bill details
- `get-participant-balance(bill-id, participant)` - Get participant's balance
- `calculate-debt(bill-id, participant)` - Calculate amount owed
- `calculate-credit(bill-id, participant)` - Calculate amount owed to participant
- `get-total-bills()` - Get total number of bills created

## 💡 How It Works

1. **Create Bill**: Organizer creates a bill with participant list
2. **Add Expenses**: Participants add their expenses to the bill
3. **Auto-Calculate**: Contract automatically splits costs evenly
4. **Settle**: Organizer marks the bill as settled
5. **Pay Debts**: Participants transfer STX to settle their debts

## 🔒 Security Features

- Only bill creators can settle bills
- Only participants can add expenses
- Debt payments require sufficient balance
- All transactions are recorded on-chain

## 📊 Example Scenario

3 friends go to dinner:
- Alice creates bill with Bob and Charlie
- Alice pays $60, Bob pays $30, Charlie pays $10
- Total: $100, split 3 ways = $33.33 each
- Result: Alice is owed $26.67, Bob is owed $3.33, Charlie owes $23.33

## 🧪 Testing

```bash
clarinet test
```

## 📄 License

MIT License
