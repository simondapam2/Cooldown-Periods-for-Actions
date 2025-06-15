(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_COOLDOWN_ACTIVE (err u101))
(define-constant ERR_INVALID_COOLDOWN (err u102))
(define-constant ERR_ACTION_NOT_FOUND (err u103))
(define-constant ERR_INSUFFICIENT_PAYMENT (err u104))
(define-constant ERR_TRANSFER_FAILED (err u105))

(define-map user-last-action-time 
  { user: principal, action: (string-ascii 50) } 
  { last-time: uint }
)

(define-map action-cooldowns 
  { action: (string-ascii 50) } 
  { cooldown-blocks: uint, cost: uint }
)

(define-map user-action-counts 
  { user: principal, action: (string-ascii 50) } 
  { count: uint }
)

(define-data-var contract-balance uint u0)

(define-public (initialize-action (action (string-ascii 50)) (cooldown-blocks uint) (cost uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (> cooldown-blocks u0) ERR_INVALID_COOLDOWN)
    (ok (map-set action-cooldowns 
      { action: action } 
      { cooldown-blocks: cooldown-blocks, cost: cost }
    ))
  )
)

(define-public (perform-action (action (string-ascii 50)))
  (let (
    (action-data (unwrap! (map-get? action-cooldowns { action: action }) ERR_ACTION_NOT_FOUND))
    (last-action-data (map-get? user-last-action-time { user: tx-sender, action: action }))
    (current-block stacks-block-height)
    (cooldown-blocks (get cooldown-blocks action-data))
    (action-cost (get cost action-data))
    (current-count (default-to u0 (get count (map-get? user-action-counts { user: tx-sender, action: action }))))
  )
    (begin
      (asserts! (>= (stx-get-balance tx-sender) action-cost) ERR_INSUFFICIENT_PAYMENT)
      
      (match last-action-data
        some-data 
          (asserts! 
            (>= current-block (+ (get last-time some-data) cooldown-blocks)) 
            ERR_COOLDOWN_ACTIVE
          )
        true
      )
      
      (if (> action-cost u0)
        (begin
          (unwrap! (stx-transfer? action-cost tx-sender (as-contract tx-sender)) ERR_TRANSFER_FAILED)
          (var-set contract-balance (+ (var-get contract-balance) action-cost))
        )
        true
      )
      
      (map-set user-last-action-time 
        { user: tx-sender, action: action } 
        { last-time: current-block }
      )
      
      (map-set user-action-counts 
        { user: tx-sender, action: action } 
        { count: (+ current-count u1) }
      )
      
      (ok { 
        action: action, 
        user: tx-sender, 
        block: current-block, 
        count: (+ current-count u1),
        cost-paid: action-cost
      })
    )
  )
)

(define-public (batch-perform-actions (actions (list 10 (string-ascii 50))))
  (let (
    (results (map perform-single-action-internal actions))
  )
    (ok results)
  )
)

(define-private (perform-single-action-internal (action (string-ascii 50)))
  (match (perform-action action)
    success success
    error { 
      action: action, 
      user: tx-sender, 
      block: u0, 
      count: u0, 
      cost-paid: u0, 
      error: error 
    }
  )
)

(define-public (update-action-cooldown (action (string-ascii 50)) (new-cooldown-blocks uint))
  (let (
    (action-data (unwrap! (map-get? action-cooldowns { action: action }) ERR_ACTION_NOT_FOUND))
  )
    (begin
      (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
      (asserts! (> new-cooldown-blocks u0) ERR_INVALID_COOLDOWN)
      (ok (map-set action-cooldowns 
        { action: action } 
        { cooldown-blocks: new-cooldown-blocks, cost: (get cost action-data) }
      ))
    )
  )
)

(define-public (update-action-cost (action (string-ascii 50)) (new-cost uint))
  (let (
    (action-data (unwrap! (map-get? action-cooldowns { action: action }) ERR_ACTION_NOT_FOUND))
  )
    (begin
      (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
      (ok (map-set action-cooldowns 
        { action: action } 
        { cooldown-blocks: (get cooldown-blocks action-data), cost: new-cost }
      ))
    )
  )
)

(define-public (withdraw-funds (amount uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (<= amount (var-get contract-balance)) ERR_INSUFFICIENT_PAYMENT)
    (unwrap! (as-contract (stx-transfer? amount tx-sender CONTRACT_OWNER)) ERR_TRANSFER_FAILED)
    (var-set contract-balance (- (var-get contract-balance) amount))
    (ok amount)
  )
)

(define-read-only (get-action-info (action (string-ascii 50)))
  (map-get? action-cooldowns { action: action })
)

(define-read-only (get-user-last-action (user principal) (action (string-ascii 50)))
  (map-get? user-last-action-time { user: user, action: action })
)

(define-read-only (get-user-action-count (user principal) (action (string-ascii 50)))
  (default-to u0 (get count (map-get? user-action-counts { user: user, action: action })))
)

(define-read-only (can-perform-action (user principal) (action (string-ascii 50)))
  (let (
    (action-data (map-get? action-cooldowns { action: action }))
    (last-action-data (map-get? user-last-action-time { user: user, action: action }))
    (current-block stacks-block-height)
  )
    (match action-data
      some-action-data
        (match last-action-data
          some-last-action
            (>= current-block (+ (get last-time some-last-action) (get cooldown-blocks some-action-data)))
          true
        )
      false
    )
  )
)

(define-read-only (get-remaining-cooldown (user principal) (action (string-ascii 50)))
  (let (
    (action-data (map-get? action-cooldowns { action: action }))
    (last-action-data (map-get? user-last-action-time { user: user, action: action }))
    (current-block stacks-block-height)
  )
    (match action-data
      some-action-data
        (match last-action-data
          some-last-action
            (let (
              (cooldown-end (+ (get last-time some-last-action) (get cooldown-blocks some-action-data)))
            )
              (if (> cooldown-end current-block)
                (some (- cooldown-end current-block))
                (some u0)
              )
            )
          (some u0)
        )
      none
    )
  )
)

(define-read-only (get-contract-balance)
  (var-get contract-balance)
)

(define-read-only (get-contract-owner)
  CONTRACT_OWNER
)