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



(define-constant ERR_INVALID_PARAMETERS (err u104))

(define-map action-configs
  { action: (string-ascii 50) }
  { 
    base-price: uint,
    surge-multiplier: uint,
    decay-rate: uint,
    time-window: uint
  }
)

(define-map action-demand-data
  { action: (string-ascii 50) }
  {
    total-usage: uint,
    window-start: uint,
    current-price: uint
  }
)

(define-map user-action-history
  { user: principal, action: (string-ascii 50) }
  { last-price-paid: uint, total-spent: uint, usage-count: uint }
)

(define-data-var total-revenue uint u0)

(define-public (configure-action 
  (action (string-ascii 50)) 
  (base-price uint) 
  (surge-multiplier uint) 
  (decay-rate uint) 
  (time-window uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (and (> base-price u0) (> surge-multiplier u100) (> time-window u0)) ERR_INVALID_PARAMETERS)
    (map-set action-configs
      { action: action }
      { 
        base-price: base-price,
        surge-multiplier: surge-multiplier,
        decay-rate: decay-rate,
        time-window: time-window
      }
    )
    (map-set action-demand-data
      { action: action }
      { total-usage: u0, window-start: stacks-block-height, current-price: base-price }
    )
    (ok true)
  )
)

(define-public (execute-action (action (string-ascii 50)))
  (let (
    (config (unwrap! (map-get? action-configs { action: action }) ERR_ACTION_NOT_FOUND))
    (demand-data (unwrap! (map-get? action-demand-data { action: action }) ERR_ACTION_NOT_FOUND))
    (current-block stacks-block-height)
    (updated-demand (update-demand-metrics action config demand-data current-block))
    (current-price (get current-price updated-demand))
    (user-history (default-to 
      { last-price-paid: u0, total-spent: u0, usage-count: u0 }
      (map-get? user-action-history { user: tx-sender, action: action })
    ))
  )
    (begin
      (asserts! (>= (stx-get-balance tx-sender) current-price) ERR_INSUFFICIENT_PAYMENT)
      
      (if (> current-price u0)
        (begin
          (unwrap! (stx-transfer? current-price tx-sender (as-contract tx-sender)) ERR_TRANSFER_FAILED)
          (var-set total-revenue (+ (var-get total-revenue) current-price))
        )
        true
      )
      
      (map-set action-demand-data
        { action: action }
        {
          total-usage: (+ (get total-usage updated-demand) u1),
          window-start: (get window-start updated-demand),
          current-price: (calculate-new-price config (+ (get total-usage updated-demand) u1))
        }
      )
      
      (map-set user-action-history
        { user: tx-sender, action: action }
        {
          last-price-paid: current-price,
          total-spent: (+ (get total-spent user-history) current-price),
          usage-count: (+ (get usage-count user-history) u1)
        }
      )
      
      (ok {
        action: action,
        price-paid: current-price,
        new-price: (calculate-new-price config (+ (get total-usage updated-demand) u1)),
        demand-level: (+ (get total-usage updated-demand) u1)
      })
    )
  )
)

(define-private (update-demand-metrics (action (string-ascii 50)) (config (tuple (base-price uint) (surge-multiplier uint) (decay-rate uint) (time-window uint))) (demand-data (tuple (total-usage uint) (window-start uint) (current-price uint))) (current-block uint))
  (let (
    (time-window (get time-window config))
    (window-start (get window-start demand-data))
    (blocks-elapsed (- current-block window-start))
  )
    (if (>= blocks-elapsed time-window)
      {
        total-usage: u0,
        window-start: current-block,
        current-price: (get base-price config)
      }
      (let (
        (decay-amount (/ (* (get total-usage demand-data) (get decay-rate config)) u100))
        (decayed-usage (if (> (get total-usage demand-data) decay-amount)
          (- (get total-usage demand-data) decay-amount)
          u0))
      )
        {
          total-usage: decayed-usage,
          window-start: window-start,
          current-price: (calculate-new-price config decayed-usage)
        }
      )
    )
  )
)

(define-private (calculate-new-price (config (tuple (base-price uint) (surge-multiplier uint) (decay-rate uint) (time-window uint))) (usage-count uint))
  (let (
    (base-price (get base-price config))
    (surge-multiplier (get surge-multiplier config))
    (surge-factor (+ u100 (* usage-count (- surge-multiplier u100))))
  )
    (/ (* base-price surge-factor) u100)
  )
)

(define-public (withdraw-revenue (amount uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (<= amount (var-get total-revenue)) ERR_INSUFFICIENT_PAYMENT)
    (unwrap! (as-contract (stx-transfer? amount tx-sender CONTRACT_OWNER)) ERR_TRANSFER_FAILED)
    (var-set total-revenue (- (var-get total-revenue) amount))
    (ok amount)
  )
)

(define-read-only (get-current-price (action (string-ascii 50)))
  (let (
    (config (map-get? action-configs { action: action }))
    (demand-data (map-get? action-demand-data { action: action }))
  )
    (match config
      some-config
        (match demand-data
          some-demand
            (let (
              (updated-demand (update-demand-metrics action some-config some-demand stacks-block-height))
            )
              (some (get current-price updated-demand))
            )
          none
        )
      none
    )
  )
)

(define-read-only (get-action-stats (action (string-ascii 50)))
  (let (
    (config (map-get? action-configs { action: action }))
    (demand-data (map-get? action-demand-data { action: action }))
  )
    (match config
      some-config
        (match demand-data
          some-demand
            (some {
              base-price: (get base-price some-config),
              current-price: (get current-price some-demand),
              total-usage: (get total-usage some-demand),
              window-start: (get window-start some-demand)
            })
          none
        )
      none
    )
  )
)

(define-read-only (get-user-stats (user principal) (action (string-ascii 50)))
  (map-get? user-action-history { user: user, action: action })
)

(define-read-only (get-total-revenue)
  (var-get total-revenue)
)

(define-read-only (predict-next-price (action (string-ascii 50)))
  (let (
    (config (map-get? action-configs { action: action }))
    (demand-data (map-get? action-demand-data { action: action }))
  )
    (match config
      some-config
        (match demand-data
          some-demand
            (let (
              (updated-demand (update-demand-metrics action some-config some-demand stacks-block-height))
              (next-usage (+ (get total-usage updated-demand) u1))
            )
              (some (calculate-new-price some-config next-usage))
            )
          none
        )
      none
    )
  )
)