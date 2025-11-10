(define-constant ERR-NOT-AUTHORIZED (err u401))
(define-constant ERR-LOTTERY-NOT-OPEN (err u402))
(define-constant ERR-ALREADY-PURCHASED (err u403))
(define-constant ERR-INSUFFICIENT-FUNDS (err u404))
(define-constant ERR-LOTTERY-NOT-CLOSED (err u405))
(define-constant ERR-DRAW-NOT-READY (err u406))
(define-constant ERR-ALREADY-DRAWN (err u407))
(define-constant ERR-TICKETS-LOCKED (err u408))
(define-constant ERR-NO-WINNER (err u409))

(define-constant ERR-SUBSCRIPTION-EXISTS (err u501))
(define-constant ERR-SUBSCRIPTION-NOT-FOUND (err u502))
(define-constant ERR-INSUFFICIENT-SUBSCRIPTION (err u503))

(define-constant ERR-REFERRAL-EXISTS (err u601))
(define-constant ERR-REFERRAL-NOT-FOUND (err u602))
(define-constant ERR-SELF-REFERRAL (err u603))
(define-constant ERR-INSUFFICIENT-CREDIT (err u604))

(define-constant REFERRAL-BONUS-PERCENT u5)

(define-constant ERR-INVALID-TIER (err u410))
(define-constant ERR-TIER-ALREADY-CLAIMED (err u411))

(define-data-var tier-1-percent uint u60)
(define-data-var tier-2-percent uint u25)
(define-data-var tier-3-percent uint u15)

(define-data-var referral-pool uint u0)

(define-data-var lottery-admin principal tx-sender)
(define-data-var lottery-status (string-ascii 20) "open")
(define-data-var ticket-price uint u1000000)
(define-data-var draw-block-height uint u0)
(define-data-var total-tickets uint u0)
(define-data-var lottery-pool uint u0)
(define-data-var winner (optional principal) none)
(define-data-var lottery-id uint u1)

(define-map tickets
  { lottery-id: uint, ticket-id: uint }
  { owner: principal, purchase-block: uint, locked: bool }
)

(define-map player-tickets
  { lottery-id: uint, player: principal }
  { ticket-count: uint, ticket-ids: (list 100 uint) }
)

(define-map lottery-stats
  { lottery-id: uint }
  { start-block: uint, end-block: uint, total-pool: uint, winner: (optional principal) }
)

(define-private (get-current-block-height)
  stacks-block-height
)

(define-read-only (get-lottery-info)
  {
    lottery-id: (var-get lottery-id),
    status: (var-get lottery-status),
    ticket-price: (var-get ticket-price),
    draw-block: (var-get draw-block-height),
    total-tickets: (var-get total-tickets),
    lottery-pool: (var-get lottery-pool),
    winner: (var-get winner),
    current-block: (get-current-block-height)
  }
)

(define-read-only (get-ticket-info (ticket-id uint))
  (map-get? tickets { lottery-id: (var-get lottery-id), ticket-id: ticket-id })
)

(define-read-only (get-player-tickets (player principal))
  (map-get? player-tickets { lottery-id: (var-get lottery-id), player: player })
)

(define-read-only (is-draw-ready)
  (and 
    (is-eq (var-get lottery-status) "closed")
    (>= (get-current-block-height) (var-get draw-block-height))
  )
)

(define-read-only (are-tickets-unlocked)
  (>= (get-current-block-height) (var-get draw-block-height))
)

(define-private (generate-random-seed)
  (let ((block-hash (unwrap-panic (get-stacks-block-info? id-header-hash (- (get-current-block-height) u1)))))
    (+ (get-current-block-height) (len block-hash))
  )
)

(define-private (select-winner-ticket)
  (if (> (var-get total-tickets) u0)
    (some (+ (mod (generate-random-seed) (var-get total-tickets)) u1))
    none
  )
)

(define-public (purchase-ticket)
  (let 
    (
      (current-lottery (var-get lottery-id))
      (current-tickets (var-get total-tickets))
      (new-ticket-id (+ current-tickets u1))
      (current-block (get-current-block-height))
      (existing-tickets (default-to { ticket-count: u0, ticket-ids: (list) } 
                        (map-get? player-tickets { lottery-id: current-lottery, player: tx-sender })))
    )
    (asserts! (is-eq (var-get lottery-status) "open") ERR-LOTTERY-NOT-OPEN)
    (asserts! (<= (len (get ticket-ids existing-tickets)) u99) ERR-ALREADY-PURCHASED)
    
    (try! (stx-transfer? (var-get ticket-price) tx-sender (as-contract tx-sender)))
    
    (map-set tickets
      { lottery-id: current-lottery, ticket-id: new-ticket-id }
      { owner: tx-sender, purchase-block: current-block, locked: true }
    )
    
    (map-set player-tickets
      { lottery-id: current-lottery, player: tx-sender }
      { 
        ticket-count: (+ (get ticket-count existing-tickets) u1),
        ticket-ids: (unwrap-panic (as-max-len? (append (get ticket-ids existing-tickets) new-ticket-id) u100))
      }
    )
    
    (var-set total-tickets new-ticket-id)
    (var-set lottery-pool (+ (var-get lottery-pool) (var-get ticket-price)))
    
    (ok new-ticket-id)
  )
)

(define-public (close-lottery (draw-delay uint))
  (begin
    (asserts! (is-eq tx-sender (var-get lottery-admin)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (var-get lottery-status) "open") ERR-LOTTERY-NOT-OPEN)
    
    (var-set lottery-status "closed")
    (var-set draw-block-height (+ (get-current-block-height) draw-delay))
    
    (ok true)
  )
)

(define-public (conduct-draw)
  (let 
    (
      (winning-ticket (select-winner-ticket))
      (current-lottery (var-get lottery-id))
    )
    (asserts! (is-draw-ready) ERR-DRAW-NOT-READY)
    (asserts! (is-none (var-get winner)) ERR-ALREADY-DRAWN)
    
    (match winning-ticket
      winning-id
      (let ((ticket-info (unwrap-panic (map-get? tickets { lottery-id: current-lottery, ticket-id: winning-id }))))
        (var-set winner (some (get owner ticket-info)))
        
        (map-set lottery-stats
          { lottery-id: current-lottery }
          {
            start-block: u0,
            end-block: (var-get draw-block-height),
            total-pool: (var-get lottery-pool),
            winner: (some (get owner ticket-info))
          }
        )
        
        (ok (get owner ticket-info))
      )
      ERR-NO-WINNER
    )
  )
)

(define-public (claim-prize)
  (let ((current-winner (var-get winner)))
    (asserts! (is-some current-winner) ERR-NO-WINNER)
    (asserts! (is-eq tx-sender (unwrap-panic current-winner)) ERR-NOT-AUTHORIZED)
    (asserts! (are-tickets-unlocked) ERR-TICKETS-LOCKED)
    
    (let ((prize-amount (var-get lottery-pool)))
      (try! (as-contract (stx-transfer? prize-amount tx-sender tx-sender)))
      (var-set lottery-pool u0)
      (ok prize-amount)
    )
  )
)

(define-public (unlock-ticket (ticket-id uint))
  (let 
    (
      (current-lottery (var-get lottery-id))
      (ticket-info (unwrap! (map-get? tickets { lottery-id: current-lottery, ticket-id: ticket-id }) ERR-NOT-AUTHORIZED))
    )
    (asserts! (is-eq tx-sender (get owner ticket-info)) ERR-NOT-AUTHORIZED)
    (asserts! (are-tickets-unlocked) ERR-TICKETS-LOCKED)
    
    (map-set tickets
      { lottery-id: current-lottery, ticket-id: ticket-id }
      (merge ticket-info { locked: false })
    )
    
    (ok true)
  )
)

(define-public (start-new-lottery (new-ticket-price uint))
  (begin
    (asserts! (is-eq tx-sender (var-get lottery-admin)) ERR-NOT-AUTHORIZED)
    (asserts! (or (is-eq (var-get lottery-status) "drawn") (is-eq (var-get lottery-status) "completed")) ERR-LOTTERY-NOT-CLOSED)
    
    (var-set lottery-id (+ (var-get lottery-id) u1))
    (var-set lottery-status "open")
    (var-set ticket-price new-ticket-price)
    (var-set draw-block-height u0)
    (var-set total-tickets u0)
    (var-set lottery-pool u0)
    (var-set winner none)
    
    (ok (var-get lottery-id))
  )
)

(define-public (set-admin (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender (var-get lottery-admin)) ERR-NOT-AUTHORIZED)
    (var-set lottery-admin new-admin)
    (ok true)
  )
)

(define-read-only (get-admin)
  (var-get lottery-admin)
)

(define-read-only (get-lottery-history (lottery-id-param uint))
  (map-get? lottery-stats { lottery-id: lottery-id-param })
)




(define-map player-subscriptions
  principal
  { balance: uint, tickets-per-lottery: uint, active: bool }
)

(define-data-var total-subscription-balance uint u0)

(define-read-only (get-subscription-info (player principal))
  (map-get? player-subscriptions player)
)

(define-read-only (get-total-subscriptions)
  (var-get total-subscription-balance)
)

(define-public (create-subscription (tickets-per-lottery uint))
  (let ((existing-sub (map-get? player-subscriptions tx-sender)))
    (asserts! (is-none existing-sub) ERR-SUBSCRIPTION-EXISTS)
    (asserts! (> tickets-per-lottery u0) ERR-INSUFFICIENT-FUNDS)
    
    (map-set player-subscriptions tx-sender
      { balance: u0, tickets-per-lottery: tickets-per-lottery, active: true }
    )
    
    (ok true)
  )
)

(define-public (fund-subscription (amount uint))
  (let ((subscription (unwrap! (map-get? player-subscriptions tx-sender) ERR-SUBSCRIPTION-NOT-FOUND)))
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (map-set player-subscriptions tx-sender
      (merge subscription { balance: (+ (get balance subscription) amount) })
    )
    
    (var-set total-subscription-balance (+ (var-get total-subscription-balance) amount))
    (ok (+ (get balance subscription) amount))
  )
)

(define-public (withdraw-subscription (amount uint))
  (let ((subscription (unwrap! (map-get? player-subscriptions tx-sender) ERR-SUBSCRIPTION-NOT-FOUND)))
    (asserts! (>= (get balance subscription) amount) ERR-INSUFFICIENT-SUBSCRIPTION)
    
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    
    (map-set player-subscriptions tx-sender
      (merge subscription { balance: (- (get balance subscription) amount) })
    )
    
    (var-set total-subscription-balance (- (var-get total-subscription-balance) amount))
    (ok (- (get balance subscription) amount))
  )
)

(define-public (toggle-subscription)
  (let ((subscription (unwrap! (map-get? player-subscriptions tx-sender) ERR-SUBSCRIPTION-NOT-FOUND)))
    (map-set player-subscriptions tx-sender
      (merge subscription { active: (not (get active subscription)) })
    )
    
    (ok (not (get active subscription)))
  )
)

(define-public (process-subscription-tickets (player principal))
  (let 
    (
      (subscription (unwrap! (map-get? player-subscriptions player) ERR-SUBSCRIPTION-NOT-FOUND))
      (total-cost (* (get tickets-per-lottery subscription) (var-get ticket-price)))
    )
    (asserts! (get active subscription) (ok u0))
    (asserts! (>= (get balance subscription) total-cost) (ok u0))
    (asserts! (is-eq (var-get lottery-status) "open") (ok u0))
    
    (map-set player-subscriptions player
      (merge subscription { balance: (- (get balance subscription) total-cost) })
    )
    
    (var-set total-subscription-balance (- (var-get total-subscription-balance) total-cost))
    (var-set lottery-pool (+ (var-get lottery-pool) total-cost))
    
    (ok (get tickets-per-lottery subscription))
  )
)

(define-map referrers
  principal
  { total-referrals: uint, credits-earned: uint, credits-withdrawn: uint }
)

(define-map referred-by
  principal
  principal
)

(define-public (register-as-referrer)
  (let ((existing (map-get? referrers tx-sender)))
    (asserts! (is-none existing) ERR-REFERRAL-EXISTS)
    (map-set referrers tx-sender
      { total-referrals: u0, credits-earned: u0, credits-withdrawn: u0 }
    )
    (ok true)
  )
)

(define-public (purchase-ticket-with-referral (referrer-address principal))
  (let 
    (
      (current-lottery (var-get lottery-id))
      (current-tickets (var-get total-tickets))
      (new-ticket-id (+ current-tickets u1))
      (current-block (get-current-block-height))
      (ticket-cost (var-get ticket-price))
      (referral-bonus (/ (* ticket-cost REFERRAL-BONUS-PERCENT) u100))
      (existing-tickets (default-to { ticket-count: u0, ticket-ids: (list) } 
                        (map-get? player-tickets { lottery-id: current-lottery, player: tx-sender })))
      (referrer-info (unwrap! (map-get? referrers referrer-address) ERR-REFERRAL-NOT-FOUND))
    )
    (asserts! (is-eq (var-get lottery-status) "open") ERR-LOTTERY-NOT-OPEN)
    (asserts! (<= (len (get ticket-ids existing-tickets)) u99) ERR-ALREADY-PURCHASED)
    (asserts! (not (is-eq tx-sender referrer-address)) ERR-SELF-REFERRAL)
    
    (try! (stx-transfer? ticket-cost tx-sender (as-contract tx-sender)))
    
    (map-set tickets
      { lottery-id: current-lottery, ticket-id: new-ticket-id }
      { owner: tx-sender, purchase-block: current-block, locked: true }
    )
    
    (map-set player-tickets
      { lottery-id: current-lottery, player: tx-sender }
      { 
        ticket-count: (+ (get ticket-count existing-tickets) u1),
        ticket-ids: (unwrap-panic (as-max-len? (append (get ticket-ids existing-tickets) new-ticket-id) u100))
      }
    )
    
    (map-set referrers referrer-address
      {
        total-referrals: (+ (get total-referrals referrer-info) u1),
        credits-earned: (+ (get credits-earned referrer-info) referral-bonus),
        credits-withdrawn: (get credits-withdrawn referrer-info)
      }
    )
    
    (map-set referred-by tx-sender referrer-address)
    (var-set referral-pool (+ (var-get referral-pool) referral-bonus))
    (var-set total-tickets new-ticket-id)
    (var-set lottery-pool (+ (var-get lottery-pool) (- ticket-cost referral-bonus)))
    
    (ok new-ticket-id)
  )
)

(define-public (withdraw-referral-credits (amount uint))
  (let ((referrer-info (unwrap! (map-get? referrers tx-sender) ERR-REFERRAL-NOT-FOUND)))
    (let ((available-credits (- (get credits-earned referrer-info) (get credits-withdrawn referrer-info))))
      (asserts! (>= available-credits amount) ERR-INSUFFICIENT-CREDIT)
      (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
      (map-set referrers tx-sender
        (merge referrer-info { credits-withdrawn: (+ (get credits-withdrawn referrer-info) amount) })
      )
      (var-set referral-pool (- (var-get referral-pool) amount))
      (ok available-credits)
    )
  )
)

(define-read-only (get-referrer-info (referrer principal))
  (map-get? referrers referrer)
)

(define-read-only (get-my-referrer)
  (map-get? referred-by tx-sender)
)

(define-read-only (get-available-credits (referrer principal))
  (match (map-get? referrers referrer)
    info (ok (- (get credits-earned info) (get credits-withdrawn info)))
    ERR-REFERRAL-NOT-FOUND
  )
)

(define-map prize-tiers
  { lottery-id: uint }
  { tier-1: (optional principal), tier-2: (optional principal), tier-3: (optional principal), tier-1-claimed: bool, tier-2-claimed: bool, tier-3-claimed: bool }
)

(define-private (calculate-tier-prize (tier uint))
  (let ((pool (var-get lottery-pool)))
    (if (is-eq tier u1)
      (/ (* pool (var-get tier-1-percent)) u100)
      (if (is-eq tier u2)
        (/ (* pool (var-get tier-2-percent)) u100)
        (/ (* pool (var-get tier-3-percent)) u100)
      )
    )
  )
)

(define-private (select-tier-winners)
  (let 
    (
      (total (var-get total-tickets))
      (seed (generate-random-seed))
    )
    (if (>= total u3)
      {
        winner-1: (some (+ (mod seed total) u1)),
        winner-2: (some (+ (mod (+ seed u17) total) u1)),
        winner-3: (some (+ (mod (+ seed u42) total) u1))
      }
      { winner-1: none, winner-2: none, winner-3: none }
    )
  )
)

(define-public (conduct-tiered-draw)
  (let 
    (
      (winners (select-tier-winners))
      (current-lottery (var-get lottery-id))
    )
    (asserts! (is-draw-ready) ERR-DRAW-NOT-READY)
    (asserts! (is-none (map-get? prize-tiers { lottery-id: current-lottery })) ERR-ALREADY-DRAWN)
    
    (match (get winner-1 winners)
      ticket-1
      (match (get winner-2 winners)
        ticket-2
        (match (get winner-3 winners)
          ticket-3
          (let 
            (
              (tier-1-owner (get owner (unwrap-panic (map-get? tickets { lottery-id: current-lottery, ticket-id: ticket-1 }))))
              (tier-2-owner (get owner (unwrap-panic (map-get? tickets { lottery-id: current-lottery, ticket-id: ticket-2 }))))
              (tier-3-owner (get owner (unwrap-panic (map-get? tickets { lottery-id: current-lottery, ticket-id: ticket-3 }))))
            )
            (map-set prize-tiers 
              { lottery-id: current-lottery }
              { tier-1: (some tier-1-owner), tier-2: (some tier-2-owner), tier-3: (some tier-3-owner), tier-1-claimed: false, tier-2-claimed: false, tier-3-claimed: false }
            )
            (var-set lottery-status "drawn")
            (ok { tier-1: tier-1-owner, tier-2: tier-2-owner, tier-3: tier-3-owner })
          )
          ERR-NO-WINNER
        )
        ERR-NO-WINNER
      )
      ERR-NO-WINNER
    )
  )
)

(define-public (claim-tiered-prize)
  (let 
    (
      (current-lottery (var-get lottery-id))
      (tier-info (unwrap! (map-get? prize-tiers { lottery-id: current-lottery }) ERR-NO-WINNER))
    )
    (asserts! (are-tickets-unlocked) ERR-TICKETS-LOCKED)
    
    (let 
      (
        (is-tier-1 (is-eq (some tx-sender) (get tier-1 tier-info)))
        (is-tier-2 (is-eq (some tx-sender) (get tier-2 tier-info)))
        (is-tier-3 (is-eq (some tx-sender) (get tier-3 tier-info)))
      )
      (asserts! (or is-tier-1 (or is-tier-2 is-tier-3)) ERR-NOT-AUTHORIZED)
      
      (if is-tier-1
        (begin
          (asserts! (not (get tier-1-claimed tier-info)) ERR-TIER-ALREADY-CLAIMED)
          (let ((prize (calculate-tier-prize u1)))
            (try! (as-contract (stx-transfer? prize tx-sender tx-sender)))
            (map-set prize-tiers { lottery-id: current-lottery } (merge tier-info { tier-1-claimed: true }))
            (ok prize)
          )
        )
        (if is-tier-2
          (begin
            (asserts! (not (get tier-2-claimed tier-info)) ERR-TIER-ALREADY-CLAIMED)
            (let ((prize (calculate-tier-prize u2)))
              (try! (as-contract (stx-transfer? prize tx-sender tx-sender)))
              (map-set prize-tiers { lottery-id: current-lottery } (merge tier-info { tier-2-claimed: true }))
              (ok prize)
            )
          )
          (begin
            (asserts! (not (get tier-3-claimed tier-info)) ERR-TIER-ALREADY-CLAIMED)
            (let ((prize (calculate-tier-prize u3)))
              (try! (as-contract (stx-transfer? prize tx-sender tx-sender)))
              (map-set prize-tiers { lottery-id: current-lottery } (merge tier-info { tier-3-claimed: true }))
              (ok prize)
            )
          )
        )
      )
    )
  )
)

(define-read-only (get-tier-winners (lottery-id-param uint))
  (map-get? prize-tiers { lottery-id: lottery-id-param })
)

(define-read-only (get-my-tier)
  (match (map-get? prize-tiers { lottery-id: (var-get lottery-id) })
    tier-info
    (if (is-eq (some tx-sender) (get tier-1 tier-info))
      (ok u1)
      (if (is-eq (some tx-sender) (get tier-2 tier-info))
        (ok u2)
        (if (is-eq (some tx-sender) (get tier-3 tier-info))
          (ok u3)
          ERR-NO-WINNER
        )
      )
    )
    ERR-NO-WINNER
  )
)