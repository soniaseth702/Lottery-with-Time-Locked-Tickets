# 🎟️ Lottery with Time-Locked Tickets

A Clarity smart contract implementing a secure lottery system where tickets are time-locked until draw day, preventing manipulation and ensuring fair play.

## 🚀 Features

- 🔒 **Time-Locked Tickets**: Tickets cannot be transferred or manipulated until draw day
- 🎯 **Fair Random Selection**: Uses block hash for provably fair winner selection  
- 💰 **Automatic Prize Pool**: All ticket sales go directly to the winner
- 🛡️ **Admin Controls**: Secure lottery management with admin-only functions
- 📊 **Lottery History**: Track past lottery results and statistics

## 🎮 How to Play

### For Players

1. **Purchase Ticket** 🎫
   ```clarity
   (contract-call? .lottery-contract purchase-ticket)
   ```

2. **Check Your Tickets** 📋
   ```clarity
   (contract-call? .lottery-contract get-player-tickets tx-sender)
   ```

3. **Wait for Draw** ⏰
   - Tickets remain locked until draw block height is reached
   - Monitor lottery status with `get-lottery-info`

4. **Claim Prize** (if you win!) 🏆
   ```clarity
   (contract-call? .lottery-contract claim-prize)
   ```

### For Admins

1. **Close Lottery** 🚪
   ```clarity
   (contract-call? .lottery-contract close-lottery u144) ;; 144 blocks delay
   ```

2. **Conduct Draw** 🎲
   ```clarity
   (contract-call? .lottery-contract conduct-draw)
   ```

3. **Start New Lottery** 🔄
   ```clarity
   (contract-call? .lottery-contract start-new-lottery u1000000) ;; 1 STX ticket price
   ```

## 📖 Contract Functions

### Read-Only Functions
- `get-lottery-info()` - Get current lottery status and info
- `get-ticket-info(ticket-id)` - Get details of a specific ticket
- `get-player-tickets(player)` - Get all tickets for a player
- `is-draw-ready()` - Check if draw can be conducted
- `are-tickets-unlocked()` - Check if tickets can be transferred
- `get-admin()` - Get current admin principal
- `get-lottery-history(lottery-id)` - Get historical lottery data

### Public Functions
- `purchase-ticket()` - Buy a lottery ticket
- `close-lottery(draw-delay)` - Close lottery and set draw block
- `conduct-draw()` - Select winner and finalize lottery
- `claim-prize()` - Winner claims their prize
- `unlock-ticket(ticket-id)` - Unlock ticket after draw
- `start-new-lottery(ticket-price)` - Start fresh lottery round
- `set-admin(new-admin)` - Transfer admin privileges

## ⚙️ Configuration

- **Default Ticket Price**: 1 STX (1,000,000 microSTX)
- **Max Tickets per Player**: 100
- **Draw Delay**: Configurable block delay for draw execution
- **Time Lock**: Tickets locked until draw block height reached

## 🔐 Security Features

- ✅ Time-locked tickets prevent pre-draw manipulation
- ✅ Admin-only critical functions (close, draw, new lottery)
- ✅ Overflow protection on ticket purchases
- ✅ Proper STX transfer validation
- ✅ Block-hash based randomness for fair draws

## 🛠️ Development

### Testing
```bash
clarinet test
```

### Deploy
```bash
clarinet deploy --network testnet
```

### Check Syntax
```bash
clarinet check
```

## 📊 Lottery States

1. **Open** 🟢 - Players can purchase tickets
2. **Closed** 🔴 - No more ticket sales, waiting for draw
3. **Drawn** 🎯 - Winner selected, prize available for claim
4. **Completed** ✅ - Prize claimed, ready for new lottery

## 🎉 Example Usage

```clarity
;; Admin closes lottery with 144 block delay (24 hours)
(contract-call? .lottery close-lottery u144)

;; Player buys ticket
(contract-call? .lottery purchase-ticket)

;; After draw block reached, conduct draw
(contract-call? .lottery conduct-draw)

;; Winner claims prize
(contract-call? .lottery claim-prize)
```

---

Built with ❤️ using Clarity and Clarinet
