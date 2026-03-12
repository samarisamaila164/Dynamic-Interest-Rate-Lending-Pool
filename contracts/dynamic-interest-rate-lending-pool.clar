(define-constant contract-owner tx-sender)
(define-constant err-not-authorized (err u100))
(define-constant err-insufficient-funds (err u101))
(define-constant err-invalid-amount (err u102))
(define-constant err-loan-not-found (err u103))
(define-constant err-insufficient-collateral (err u104))
(define-constant err-loan-already-exists (err u105))
(define-constant err-liquidation-not-allowed (err u106))
(define-constant err-repayment-exceeds-debt (err u107))
(define-constant err-no-rewards (err u108))

(define-constant base-rate u5000000)
(define-constant slope-rate u20000000)
(define-constant jump-rate u100000000)
(define-constant optimal-utilization u80000000)
(define-constant liquidation-threshold u130000000)
(define-constant min-collateral-ratio u150000000)
(define-constant reward-rate-per-block u1000000)
(define-constant reward-precision u1000000000000)

(define-data-var total-deposits uint u0)
(define-data-var total-borrows uint u0)
(define-data-var reserve-factor uint u10000000)
(define-data-var last-update-height uint u0)
(define-data-var total-rewards-distributed uint u0)
(define-data-var last-reward-height uint u0)
(define-data-var total-collateral uint u0)

(define-constant flash-loan-fee-bps u10)

(define-trait flash-loan-user
  (
    (execute-operation (uint principal) (response bool uint))
  )
)

(define-map user-deposits principal uint)
(define-map user-borrows principal
  {
    amount: uint,
    collateral: uint,
    last-update: uint,
    accumulated-interest: uint
  }
)
(define-map user-rewards principal
  {
    accumulated-rewards: uint,
    last-reward-height: uint
  }
)

(define-map loan-exists principal bool)

(define-read-only (get-pool-stats)
  (let 
    (
      (deposits (var-get total-deposits))
      (borrows (var-get total-borrows))
      (utilization (calculate-utilization-rate deposits borrows))
      (rate (calculate-interest-rate utilization))
    )
    {
      total-deposits: deposits,
      total-borrows: borrows,
      utilization-rate: utilization,
      interest-rate: rate,
      available-liquidity: (- deposits borrows)
    }
  )
)

(define-read-only (get-user-deposit (user principal))
  (default-to u0 (map-get? user-deposits user))
)

(define-read-only (get-user-loan (user principal))
  (map-get? user-borrows user)
)

(define-read-only (calculate-utilization-rate (deposits uint) (borrows uint))
  (if (is-eq deposits u0)
    u0
    (/ (* borrows u100000000) deposits)
  )
)

(define-read-only (calculate-interest-rate (utilization uint))
  (if (<= utilization optimal-utilization)
    (+ base-rate (/ (* slope-rate utilization) optimal-utilization))
    (let
      (
        (excess-util (- utilization optimal-utilization))
        (normal-rate (+ base-rate slope-rate))
      )
      (+ normal-rate (/ (* jump-rate excess-util) (- u100000000 optimal-utilization)))
    )
  )
)

(define-read-only (calculate-health-factor (user principal))
  (match (map-get? user-borrows user)
    loan-data
    (let
      (
        (collateral-value (get collateral loan-data))
        (debt-value (+ (get amount loan-data) (get accumulated-interest loan-data)))
      )
      (if (is-eq debt-value u0)
        u999999999
        (/ (* collateral-value u100000000) debt-value)
      )
    )
    u999999999
  )
)

(define-read-only (get-liquidation-price (user principal))
  (match (map-get? user-borrows user)
    loan-data
    (let
      (
        (debt (+ (get amount loan-data) (get accumulated-interest loan-data)))
      )
      (/ (* debt liquidation-threshold) u100000000)
    )
    u0
  )
)

(define-read-only (calculate-pending-rewards (user principal))
  (let
    (
      (user-deposit (get-user-deposit user))
      (total-dep (var-get total-deposits))
      (current-height stacks-block-height)
      (reward-height (var-get last-reward-height))
      (height-diff (if (> current-height reward-height) (- current-height reward-height) u0))
    )
    (if (or (is-eq user-deposit u0) (is-eq total-dep u0))
      u0
      (let
        (
          (user-share (/ (* user-deposit reward-precision) total-dep))
          (total-block-rewards (* reward-rate-per-block height-diff))
          (user-block-rewards (/ (* total-block-rewards user-share) reward-precision))
        )
        user-block-rewards
      )
    )
  )
)

(define-read-only (get-user-rewards (user principal))
  (match (map-get? user-rewards user)
    reward-data
    (let
      (
        (accumulated (get accumulated-rewards reward-data))
        (pending (calculate-pending-rewards user))
      )
      (+ accumulated pending)
    )
    u0
  )
)

(define-read-only (get-user-position (user principal))
  (let
    (
      (user-deposit (get-user-deposit user))
      (loan (map-get? user-borrows user))
      (rewards (get-user-rewards user))
      (health (calculate-health-factor user))
      (liq-price (get-liquidation-price user))
      (pending-interest (calculate-pending-interest user))
      (current-debt (calculate-current-debt user))
    )
    (match loan
      loan-data
      {
        has-loan: true,
        deposit: user-deposit,
        loan-amount: (get amount loan-data),
        collateral: (get collateral loan-data),
        accumulated-interest: (get accumulated-interest loan-data),
        pending-interest: pending-interest,
        total-debt: current-debt,
        health-factor: health,
        liquidation-price: liq-price,
        rewards: rewards
      }
      {
        has-loan: false,
        deposit: user-deposit,
        loan-amount: u0,
        collateral: u0,
        accumulated-interest: u0,
        pending-interest: u0,
        total-debt: u0,
        health-factor: health,
        liquidation-price: liq-price,
        rewards: rewards
      }
    )
  )
)

(define-read-only (calculate-pending-interest (user principal))
  (match (map-get? user-borrows user)
    loan-data
    (let
      (
        (current-height stacks-block-height)
        (last-height (get last-update loan-data))
        (height-diff (if (> current-height last-height) (- current-height last-height) u0))
        (current-rate (calculate-interest-rate
          (calculate-utilization-rate (var-get total-deposits) (var-get total-borrows))))
        (interest-per-block (/ current-rate u144000))
        (new-interest (* (* (get amount loan-data) interest-per-block) height-diff))
      )
      new-interest
    )
    u0
  )
)

(define-read-only (calculate-current-debt (user principal))
  (match (map-get? user-borrows user)
    loan-data
    (let
      (
        (base (+ (get amount loan-data) (get accumulated-interest loan-data)))
        (pending (calculate-pending-interest user))
      )
      (+ base pending)
    )
    u0
  )
)

(define-read-only (preview-interest (user principal) (blocks uint))
  (match (map-get? user-borrows user)
    loan-data
    (let
      (
        (current-rate (calculate-interest-rate
          (calculate-utilization-rate (var-get total-deposits) (var-get total-borrows))))
        (interest-per-block (/ current-rate u144000))
      )
      (* (* (get amount loan-data) interest-per-block) blocks)
    )
    u0
  )
)

(define-read-only (quote-borrow (amount uint) (collateral-amount uint))
  (let
    (
      (deposits (var-get total-deposits))
      (borrows (var-get total-borrows))
      (available-liquidity (- deposits borrows))
      (collateral-ratio (if (is-eq amount u0) u0 (/ (* collateral-amount u100000000) amount)))
      (utilization-after (calculate-utilization-rate deposits (+ borrows amount)))
      (rate-after (calculate-interest-rate utilization-after))
      (valid (and (> amount u0) (> collateral-amount u0)))
      (allowed (and valid (<= amount available-liquidity) (>= collateral-ratio min-collateral-ratio)))
    )
    {
      allowed: allowed,
      collateral-ratio: collateral-ratio,
      utilization-after: utilization-after,
      interest-rate-after: rate-after,
      available-liquidity: available-liquidity
    }
  )
)

(define-private (update-interest (user principal))
  (match (map-get? user-borrows user)
    loan-data
    (let
      (
        (current-height stacks-block-height)
        (last-height (get last-update loan-data))
        (height-diff (- current-height last-height))
        (current-rate (calculate-interest-rate
          (calculate-utilization-rate (var-get total-deposits) (var-get total-borrows))))
        (interest-per-block (/ current-rate u144000))
        (new-interest (* (* (get amount loan-data) interest-per-block) height-diff))
      )
      (map-set user-borrows user
        (merge loan-data
          {
            last-update: current-height,
            accumulated-interest: (+ (get accumulated-interest loan-data) new-interest)
          }
        )
      )
      new-interest
    )
    u0
  )
)

(define-private (update-user-rewards (user principal))
  (let
    (
      (pending (calculate-pending-rewards user))
      (current-height stacks-block-height)
    )
    (if (> pending u0)
      (match (map-get? user-rewards user)
        reward-data
        (map-set user-rewards user
          {
            accumulated-rewards: (+ (get accumulated-rewards reward-data) pending),
            last-reward-height: current-height
          }
        )
        (map-set user-rewards user
          {
            accumulated-rewards: pending,
            last-reward-height: current-height
          }
        )
      )
      true
    )
  )
)

(define-public (deposit (amount uint))
  (begin
    (asserts! (> amount u0) err-invalid-amount)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (update-user-rewards tx-sender)
    (map-set user-deposits tx-sender
      (+ (get-user-deposit tx-sender) amount))
    (var-set total-deposits (+ (var-get total-deposits) amount))
    (var-set last-update-height stacks-block-height)
    (var-set last-reward-height stacks-block-height)
    (ok amount)
  )
)

(define-public (withdraw (amount uint))
  (let
    (
      (user-balance (get-user-deposit tx-sender))
      (available-liquidity (- (var-get total-deposits) (var-get total-borrows)))
    )
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (<= amount user-balance) err-insufficient-funds)
    (asserts! (<= amount available-liquidity) err-insufficient-funds)
    (update-user-rewards tx-sender)
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    (map-set user-deposits tx-sender (- user-balance amount))
    (var-set total-deposits (- (var-get total-deposits) amount))
    (var-set last-update-height stacks-block-height)
    (var-set last-reward-height stacks-block-height)
    (ok amount)
  )
)

(define-public (borrow (amount uint) (collateral-amount uint))
  (let
    (
      (collateral-ratio (/ (* collateral-amount u100000000) amount))
      (available-liquidity (- (var-get total-deposits) (var-get total-borrows)))
    )
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (> collateral-amount u0) err-invalid-amount)
    (asserts! (<= amount available-liquidity) err-insufficient-funds)
    (asserts! (>= collateral-ratio min-collateral-ratio) err-insufficient-collateral)
    (asserts! (is-none (map-get? loan-exists tx-sender)) err-loan-already-exists)
    
    (try! (stx-transfer? collateral-amount tx-sender (as-contract tx-sender)))
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    
    (map-set user-borrows tx-sender
      {
        amount: amount,
        collateral: collateral-amount,
        last-update: stacks-block-height,
        accumulated-interest: u0
      }
    )
    (map-set loan-exists tx-sender true)
    (var-set total-borrows (+ (var-get total-borrows) amount))
    (var-set total-collateral (+ (var-get total-collateral) collateral-amount))
    (var-set last-update-height stacks-block-height)
    (ok amount)
  )
)

(define-public (repay-on-behalf (borrower principal) (amount uint))
  (match (map-get? user-borrows borrower)
    loan-data
    (let
      (
        (interest-accrued (update-interest borrower))
        (total-debt (+ (get amount loan-data) (get accumulated-interest loan-data)))
        (repay-amount (if (<= amount total-debt) amount total-debt))
        (remaining-debt (- total-debt repay-amount))
      )
      (asserts! (> amount u0) err-invalid-amount)
      (try! (stx-transfer? repay-amount tx-sender (as-contract tx-sender)))
      
      (if (is-eq remaining-debt u0)
        (begin
          (try! (as-contract (stx-transfer? (get collateral loan-data) tx-sender borrower)))
          (map-delete user-borrows borrower)
          (map-delete loan-exists borrower)
          (var-set total-borrows (- (var-get total-borrows) (get amount loan-data)))
          (var-set total-collateral (- (var-get total-collateral) (get collateral loan-data)))
        )
        (map-set user-borrows borrower
          (merge loan-data
            {
              amount: (if (> repay-amount (get accumulated-interest loan-data))
                        (- (get amount loan-data) (- repay-amount (get accumulated-interest loan-data)))
                        (get amount loan-data)),
              accumulated-interest: (if (> repay-amount (get accumulated-interest loan-data))
                                     u0
                                     (- (get accumulated-interest loan-data) repay-amount)),
              last-update: stacks-block-height
            }
          )
        )
      )
      (var-set last-update-height stacks-block-height)
      (ok repay-amount)
    )
    err-loan-not-found
  )
)

(define-public (repay (amount uint))
  (repay-on-behalf tx-sender amount)
)

(define-public (liquidate (borrower principal))
  (match (map-get? user-borrows borrower)
    loan-data
    (let
      (
        (interest-accrued (update-interest borrower))
        (health-factor (calculate-health-factor borrower))
        (total-debt (+ (get amount loan-data) (get accumulated-interest loan-data)))
        (collateral-value (get collateral loan-data))
      )
      (asserts! (< health-factor liquidation-threshold) err-liquidation-not-allowed)
      (try! (stx-transfer? total-debt tx-sender (as-contract tx-sender)))
      (try! (as-contract (stx-transfer? collateral-value tx-sender tx-sender)))
      
      (map-delete user-borrows borrower)
      (map-delete loan-exists borrower)
      (var-set total-borrows (- (var-get total-borrows) (get amount loan-data)))
      (var-set total-collateral (- (var-get total-collateral) (get collateral loan-data)))
      (var-set last-update-height stacks-block-height)
      (ok collateral-value)
    )
    err-loan-not-found
  )
)

(define-public (add-collateral (amount uint))
  (match (map-get? user-borrows tx-sender)
    loan-data
    (begin
      (asserts! (> amount u0) err-invalid-amount)
      (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
      (update-interest tx-sender)
      (map-set user-borrows tx-sender
        (merge loan-data
          {
            collateral: (+ (get collateral loan-data) amount),
            last-update: stacks-block-height
          }
        )
      )
      (var-set total-collateral (+ (var-get total-collateral) amount))
      (ok amount)
    )
    err-loan-not-found
  )
)

(define-public (remove-collateral (amount uint))
  (match (map-get? user-borrows tx-sender)
    loan-data
    (let
      (
        (current-collateral (get collateral loan-data))
        (total-debt (+ (get amount loan-data) (get accumulated-interest loan-data)))
        (new-collateral (- current-collateral amount))
        (new-ratio (/ (* new-collateral u100000000) total-debt))
      )
      (asserts! (> amount u0) err-invalid-amount)
      (asserts! (<= amount current-collateral) err-insufficient-funds)
      (asserts! (>= new-ratio min-collateral-ratio) err-insufficient-collateral)

      (update-interest tx-sender)
      (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
      (map-set user-borrows tx-sender
        (merge loan-data
          {
            collateral: new-collateral,
            last-update: stacks-block-height
          }
        )
      )
      (var-set total-collateral (- (var-get total-collateral) amount))
      (ok amount)
    )
    err-loan-not-found
  )
)

(define-public (claim-rewards)
  (let
    (
      (total-rewards (get-user-rewards tx-sender))
      (user-deposit (get-user-deposit tx-sender))
    )
    (asserts! (> user-deposit u0) err-insufficient-funds)
    (asserts! (> total-rewards u0) err-no-rewards)
    (update-user-rewards tx-sender)
    (let
      (
        (claimable-rewards (get-user-rewards tx-sender))
      )
      (try! (as-contract (stx-transfer? claimable-rewards tx-sender tx-sender)))
      (map-set user-rewards tx-sender
        {
          accumulated-rewards: u0,
          last-reward-height: stacks-block-height
        }
      )
      (var-set total-rewards-distributed (+ (var-get total-rewards-distributed) claimable-rewards))
      (ok claimable-rewards)
    )
  )
)

(define-public (flash-loan (amount uint) (receiver <flash-loan-user>))
  (let
    (
      (available-liquidity (- (var-get total-deposits) (var-get total-borrows)))
      (fee (/ (* amount flash-loan-fee-bps) u10000))
      (initial-balance (stx-get-balance (as-contract tx-sender)))
      (initial-borrows (var-get total-borrows))
      (initial-deposits (var-get total-deposits))
      (initial-collateral (var-get total-collateral))
    )
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (<= amount available-liquidity) err-insufficient-funds)
    
    (try! (as-contract (stx-transfer? amount tx-sender (contract-of receiver))))
    (try! (contract-call? receiver execute-operation amount tx-sender))
    
    (let
      (
        (final-balance (stx-get-balance (as-contract tx-sender)))
        (final-borrows (var-get total-borrows))
        (final-deposits (var-get total-deposits))
        (final-collateral (var-get total-collateral))
        
        (balance-change (- (to-int final-balance) (to-int initial-balance)))
        (borrows-change (- (to-int final-borrows) (to-int initial-borrows)))
        (deposits-change (- (to-int final-deposits) (to-int initial-deposits)))
        (collateral-change (- (to-int final-collateral) (to-int initial-collateral)))
        
        (nav-change (- (+ balance-change borrows-change) (+ deposits-change collateral-change)))
      )
      (asserts! (>= nav-change (to-int fee)) err-insufficient-funds)
      (ok amount)
    )
  )
)
