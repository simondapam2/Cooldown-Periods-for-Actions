# 🛡️ Cooldown Periods for Actions

A Clarity smart contract that implements cooldown periods for actions to prevent spamming and abuse. Perfect for learning anti-abuse logic in blockchain applications! ⏰

## 🚀 Features

- ⏳ **Configurable Cooldowns**: Set custom cooldown periods for different actions
- 💰 **Cost-based Actions**: Optional STX payment required for actions
- 📊 **Action Tracking**: Track user action counts and timestamps  
- 🔒 **Anti-spam Protection**: Prevent function abuse through time-based restrictions
- 👥 **Batch Operations**: Perform multiple actions in a single transaction
- 📈 **Analytics**: Query user activity and cooldown status

## 🏗️ Contract Overview

This contract allows you to:
- Define actions with specific cooldown periods and costs
- Enforce waiting periods between action executions
- Collect fees for premium actions
- Track user activity patterns
- Prevent spam and abuse

## 📋 Usage Instructions

### 🔧 Setup Actions

First, initialize actions with their cooldown periods and costs:

```clarity
;; Initialize a "post" action with 10 block cooldown and 1000 microSTX cost
(contract-call? .cooldown-periods-for-actions initialize-action "post" u10 u1000)

;; Initialize a "vote" action with 5 block cooldown and no cost
(contract-call? .cooldown-periods-for-actions initialize-action "vote" u5 u0)
```

### 🎯 Perform Actions

Users can perform actions if cooldown period has passed:

```clarity
;; Perform a post action (will fail if cooldown is active)
(contract-call? .cooldown-periods-for-actions perform-action "post")

;; Perform multiple actions at once
(contract-call? .cooldown-periods-for-actions batch-perform-actions (list "vote" "post"))
```

### 📊 Query Information

Check action status and user activity:

```clarity
;; Check if user can perform an action
(contract-call? .cooldown-periods-for-actions can-perform-action 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM "post")

;; Get remaining cooldown blocks
(contract-call? .cooldown-periods-for-actions get-remaining-cooldown 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM "post")

;; Get user's action count
(contract-call? .cooldown-periods-for-actions get-user-action-count 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM "post")
```

### ⚙️ Admin Functions

Contract owner can update settings:

```clarity
;; Update cooldown period
(contract-call? .cooldown-periods-for-actions update-action-cooldown "post" u20)

;; Update action cost
(contract-call? .cooldown-periods-for-actions update-action-cost "post" u2000)

;; Withdraw collected fees
(contract-call? .cooldown-periods-for-actions withdraw-funds u5000)
```

## 🧪 Testing

Deploy and test with Clarinet:

```bash
clarinet console
```

```clarity
;; Setup test action
(contract-call? .cooldown-periods-for-actions initialize-action "test" u5 u100)

;; Perform action
(contract-call? .cooldown-periods-for-actions perform-action "test")

;; Try again immediately (should fail)
(contract-call? .cooldown-periods-for-actions perform-action "test")
```

## 🔍 Error Codes

- `u100` - Unauthorized (not contract owner)
- `u101` - Cooldown period still active
- `u102` - Invalid cooldown period
- `u103` - Action not found
- `u104` - Insufficient payment
- `u105` - Transfer failed

## 🎓 Learning Objectives

This contract teaches:
- ✅ Time-based access control
- ✅ Anti-spam mechanisms  
- ✅ Fee collection patterns
- ✅ State management
- ✅ User activity tracking
- ✅ Admin privilege patterns

## 🚀 Deployment

1. Add to your Clarinet project
2. Deploy to testnet/mainnet
3. Initialize your desired actions
4. Start preventing spam! 🎉

Perfect for social platforms, voting systems, gaming applications, and any dApp that needs to prevent abuse! 🛡️
```

**Git Commit Message:**
```
feat: implement cooldown periods contract with anti-spam protection
```

**GitHub Pull Request Title:**
```
Add Cooldown Periods Contract - Anti-Spam Protection System
```

**GitHub Pull Request Description:**
```
## 🛡️ Cooldown Periods for Actions - MVP Implementation

This PR adds a complete Clarity smart contract that implements cooldown periods for actions to prevent spamming and abuse.

### ✨ Features Added
- Configurable cooldown periods for different actions
- Optional STX payment requirements for actions  
- User action tracking and analytics
- Batch action processing
- Admin controls for updating settings
- Comprehensive query functions for checking cooldown status

### 🎯 Core Functionality
- `initialize-action` - Set up new actions with cooldown and cost
- `perform-action` - Execute actions with cooldown enforcement
- `batch-perform-actions` - Process multiple actions at once
- Anti-spam protection through time-based restrictions
- Fee collection mechanism for premium actions

### 📚 Educational Value
Perfect for learning anti-abuse logic, time-based access control, and state management patterns in Clarity smart contracts.

Ready for deployment and testing! 🚀

