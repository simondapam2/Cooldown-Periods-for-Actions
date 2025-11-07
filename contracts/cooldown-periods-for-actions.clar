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

(define-constant ERR_METADATA_NOT_FOUND (err u112))
(define-constant ERR_ACTION_ALREADY_REGISTERED (err u113))
(define-constant ERR_INVALID_METADATA (err u114))

(define-map action-metadata
  { action: (string-ascii 50) }
  {
    name: (string-ascii 50),
    description: (string-ascii 200),
    version: (string-ascii 20),
    active: bool,
    created-block: uint,
    updated-block: uint
  }
)

(define-map action-index
  { index: uint }
  { action: (string-ascii 50) }
)

(define-data-var registered-actions-count uint u0)

(define-public (register-action-metadata (action (string-ascii 50)) (name (string-ascii 50)) (description (string-ascii 200)) (version (string-ascii 20)) (active bool))
  (let (
    (existing (map-get? action-metadata { action: action }))
    (current-block stacks-block-height)
    (count (var-get registered-actions-count))
  )
    (begin
      (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
      (asserts! (is-none existing) ERR_ACTION_ALREADY_REGISTERED)
      (map-set action-metadata
        { action: action }
        {
          name: name,
          description: description,
          version: version,
          active: active,
          created-block: current-block,
          updated-block: current-block
        }
      )
      (map-set action-index { index: count } { action: action })
      (var-set registered-actions-count (+ count u1))
      (ok {
        action: action,
        name: name,
        version: version,
        active: active,
        index: count
      })
    )
  )
)

(define-public (update-action-metadata (action (string-ascii 50)) (name (string-ascii 50)) (description (string-ascii 200)) (version (string-ascii 20)) (active bool))
  (let (
    (meta (unwrap! (map-get? action-metadata { action: action }) ERR_METADATA_NOT_FOUND))
    (current-block stacks-block-height)
  )
    (begin
      (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
      (map-set action-metadata
        { action: action }
        {
          name: name,
          description: description,
          version: version,
          active: active,
          created-block: (get created-block meta),
          updated-block: current-block
        }
      )
      (ok true)
    )
  )
)

(define-public (set-action-active (action (string-ascii 50)) (active bool))
  (let (
    (meta (unwrap! (map-get? action-metadata { action: action }) ERR_METADATA_NOT_FOUND))
    (current-block stacks-block-height)
  )
    (begin
      (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
      (map-set action-metadata
        { action: action }
        {
          name: (get name meta),
          description: (get description meta),
          version: (get version meta),
          active: active,
          created-block: (get created-block meta),
          updated-block: current-block
        }
      )
      (ok active)
    )
  )
)

(define-read-only (get-action-metadata (action (string-ascii 50)))
  (map-get? action-metadata { action: action })
)

(define-read-only (get-registered-actions-count)
  (var-get registered-actions-count)
)

(define-read-only (get-action-by-index (index uint))
  (map-get? action-index { index: index })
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

(define-constant ERR_SUBSCRIPTION_NOT_FOUND (err u106))
(define-constant ERR_INSUFFICIENT_CREDITS (err u107))

(define-map action-subscription-plans
  { action: (string-ascii 50) }
  { 
    credits-per-subscription: uint,
    subscription-price: uint,
    active: bool
  }
)

(define-map user-subscriptions
  { user: principal, action: (string-ascii 50) }
  { 
    credits-remaining: uint,
    subscription-block: uint,
    total-credits-purchased: uint
  }
)

(define-data-var subscription-revenue uint u0)

(define-public (create-subscription-plan 
  (action (string-ascii 50)) 
  (credits-per-subscription uint) 
  (subscription-price uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (and (> credits-per-subscription u0) (> subscription-price u0)) ERR_INVALID_PARAMETERS)
    (ok (map-set action-subscription-plans
      { action: action }
      { 
        credits-per-subscription: credits-per-subscription,
        subscription-price: subscription-price,
        active: true
      }
    ))
  )
)

(define-public (purchase-subscription (action (string-ascii 50)))
  (let (
    (plan (unwrap! (map-get? action-subscription-plans { action: action }) ERR_SUBSCRIPTION_NOT_FOUND))
    (subscription-price (get subscription-price plan))
    (credits-per-subscription (get credits-per-subscription plan))
    (current-subscription (default-to 
      { credits-remaining: u0, subscription-block: u0, total-credits-purchased: u0 }
      (map-get? user-subscriptions { user: tx-sender, action: action })
    ))
  )
    (begin
      (asserts! (get active plan) ERR_SUBSCRIPTION_NOT_FOUND)
      (asserts! (>= (stx-get-balance tx-sender) subscription-price) ERR_INSUFFICIENT_PAYMENT)
      
      (unwrap! (stx-transfer? subscription-price tx-sender (as-contract tx-sender)) ERR_TRANSFER_FAILED)
      (var-set subscription-revenue (+ (var-get subscription-revenue) subscription-price))
      
      (map-set user-subscriptions
        { user: tx-sender, action: action }
        {
          credits-remaining: (+ (get credits-remaining current-subscription) credits-per-subscription),
          subscription-block: stacks-block-height,
          total-credits-purchased: (+ (get total-credits-purchased current-subscription) credits-per-subscription)
        }
      )
      
      (ok {
        action: action,
        credits-added: credits-per-subscription,
        total-credits: (+ (get credits-remaining current-subscription) credits-per-subscription),
        price-paid: subscription-price
      })
    )
  )
)

(define-public (perform-subscription-action (action (string-ascii 50)))
  (let (
    (subscription (unwrap! (map-get? user-subscriptions { user: tx-sender, action: action }) ERR_SUBSCRIPTION_NOT_FOUND))
    (credits-remaining (get credits-remaining subscription))
    (current-count (default-to u0 (get count (map-get? user-action-counts { user: tx-sender, action: action }))))
  )
    (begin
      (asserts! (> credits-remaining u0) ERR_INSUFFICIENT_CREDITS)
      
      (map-set user-subscriptions
        { user: tx-sender, action: action }
        {
          credits-remaining: (- credits-remaining u1),
          subscription-block: (get subscription-block subscription),
          total-credits-purchased: (get total-credits-purchased subscription)
        }
      )
      
      (map-set user-last-action-time 
        { user: tx-sender, action: action } 
        { last-time: stacks-block-height }
      )
      
      (map-set user-action-counts 
        { user: tx-sender, action: action } 
        { count: (+ current-count u1) }
      )
      
      (ok { 
        action: action, 
        user: tx-sender, 
        block: stacks-block-height, 
        count: (+ current-count u1),
        credits-remaining: (- credits-remaining u1),
        subscription-used: true
      })
    )
  )
)

(define-public (toggle-subscription-plan (action (string-ascii 50)) (active bool))
  (let (
    (plan (unwrap! (map-get? action-subscription-plans { action: action }) ERR_SUBSCRIPTION_NOT_FOUND))
  )
    (begin
      (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
      (ok (map-set action-subscription-plans
        { action: action }
        { 
          credits-per-subscription: (get credits-per-subscription plan),
          subscription-price: (get subscription-price plan),
          active: active
        }
      ))
    )
  )
)

(define-public (withdraw-subscription-revenue (amount uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (<= amount (var-get subscription-revenue)) ERR_INSUFFICIENT_PAYMENT)
    (unwrap! (as-contract (stx-transfer? amount tx-sender CONTRACT_OWNER)) ERR_TRANSFER_FAILED)
    (var-set subscription-revenue (- (var-get subscription-revenue) amount))
    (ok amount)
  )
)

(define-read-only (get-subscription-plan (action (string-ascii 50)))
  (map-get? action-subscription-plans { action: action })
)

(define-read-only (get-user-subscription (user principal) (action (string-ascii 50)))
  (map-get? user-subscriptions { user: user, action: action })
)

(define-read-only (get-subscription-revenue)
  (var-get subscription-revenue)
)

(define-read-only (can-use-subscription (user principal) (action (string-ascii 50)))
  (let (
    (subscription (map-get? user-subscriptions { user: user, action: action }))
    (plan (map-get? action-subscription-plans { action: action }))
  )
    (match subscription
      some-subscription
        (match plan
          some-plan
            (and (get active some-plan) (> (get credits-remaining some-subscription) u0))
          false
        )
      false
    )
  )
)

(define-constant ERR_INVALID_TIMEFRAME (err u108))

(define-map action-analytics
  { action: (string-ascii 50) }
  {
    total-executions: uint,
    total-revenue: uint,
    first-execution-block: uint,
    last-execution-block: uint,
    unique-users: uint,
    failed-attempts: uint
  }
)

(define-map daily-analytics
  { action: (string-ascii 50), day: uint }
  {
    executions: uint,
    revenue: uint,
    unique-users-today: uint
  }
)

(define-map user-analytics
  { user: principal }
  {
    total-actions: uint,
    total-spent: uint,
    first-action-block: uint,
    last-action-block: uint,
    unique-actions-used: uint
  }
)

(define-map action-user-registry
  { action: (string-ascii 50), user: principal }
  { has-used: bool }
)

(define-map daily-user-registry
  { action: (string-ascii 50), day: uint, user: principal }
  { has-used-today: bool }
)

(define-data-var total-contract-executions uint u0)
(define-data-var total-unique-users uint u0)
(define-data-var contract-launch-block uint u0)

(define-public (initialize-analytics)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-eq (var-get contract-launch-block) u0) ERR_UNAUTHORIZED)
    (var-set contract-launch-block stacks-block-height)
    (ok true)
  )
)

(define-private (update-analytics (action (string-ascii 50)) (user principal) (revenue uint) (success bool))
  (let (
    (current-block stacks-block-height)
    (current-day (/ current-block u144))
    (action-stats (default-to 
      { total-executions: u0, total-revenue: u0, first-execution-block: u0, last-execution-block: u0, unique-users: u0, failed-attempts: u0 }
      (map-get? action-analytics { action: action })
    ))
    (daily-stats (default-to 
      { executions: u0, revenue: u0, unique-users-today: u0 }
      (map-get? daily-analytics { action: action, day: current-day })
    ))
    (user-stats (default-to 
      { total-actions: u0, total-spent: u0, first-action-block: u0, last-action-block: u0, unique-actions-used: u0 }
      (map-get? user-analytics { user: user })
    ))
    (is-new-user (is-none (map-get? action-user-registry { action: action, user: user })))
    (is-new-daily-user (is-none (map-get? daily-user-registry { action: action, day: current-day, user: user })))
  )
    (if success
      (begin
        (map-set action-analytics
          { action: action }
          {
            total-executions: (+ (get total-executions action-stats) u1),
            total-revenue: (+ (get total-revenue action-stats) revenue),
            first-execution-block: (if (is-eq (get first-execution-block action-stats) u0) current-block (get first-execution-block action-stats)),
            last-execution-block: current-block,
            unique-users: (if is-new-user (+ (get unique-users action-stats) u1) (get unique-users action-stats)),
            failed-attempts: (get failed-attempts action-stats)
          }
        )
        (map-set daily-analytics
          { action: action, day: current-day }
          {
            executions: (+ (get executions daily-stats) u1),
            revenue: (+ (get revenue daily-stats) revenue),
            unique-users-today: (if is-new-daily-user (+ (get unique-users-today daily-stats) u1) (get unique-users-today daily-stats))
          }
        )
        (map-set user-analytics
          { user: user }
          {
            total-actions: (+ (get total-actions user-stats) u1),
            total-spent: (+ (get total-spent user-stats) revenue),
            first-action-block: (if (is-eq (get first-action-block user-stats) u0) current-block (get first-action-block user-stats)),
            last-action-block: current-block,
            unique-actions-used: (if is-new-user (+ (get unique-actions-used user-stats) u1) (get unique-actions-used user-stats))
          }
        )
        (if is-new-user
          (map-set action-user-registry { action: action, user: user } { has-used: true })
          true
        )
        (if is-new-daily-user
          (map-set daily-user-registry { action: action, day: current-day, user: user } { has-used-today: true })
          true
        )
        (var-set total-contract-executions (+ (var-get total-contract-executions) u1))
      )
      (map-set action-analytics
        { action: action }
        {
          total-executions: (get total-executions action-stats),
          total-revenue: (get total-revenue action-stats),
          first-execution-block: (get first-execution-block action-stats),
          last-execution-block: (get last-execution-block action-stats),
          unique-users: (get unique-users action-stats),
          failed-attempts: (+ (get failed-attempts action-stats) u1)
        }
      )
    )
  )
)

(define-public (perform-action-with-analytics (action (string-ascii 50)))
  (let (
    (result (perform-action action))
  )
    (match result
      success (begin
        (update-analytics action tx-sender (get cost-paid success) true)
        (ok success)
      )
      error (begin
        (update-analytics action tx-sender u0 false)
        (err error)
      )
    )
  )
)

(define-public (perform-subscription-action-with-analytics (action (string-ascii 50)))
  (let (
    (result (perform-subscription-action action))
  )
    (match result
      success (begin
        (update-analytics action tx-sender u0 true)
        (ok success)
      )
      error (begin
        (update-analytics action tx-sender u0 false)
        (err error)
      )
    )
  )
)

(define-read-only (get-action-analytics (action (string-ascii 50)))
  (map-get? action-analytics { action: action })
)

(define-read-only (get-daily-analytics (action (string-ascii 50)) (day uint))
  (map-get? daily-analytics { action: action, day: day })
)

(define-read-only (get-user-analytics (user principal))
  (map-get? user-analytics { user: user })
)

(define-read-only (get-action-performance-summary (action (string-ascii 50)))
  (let (
    (stats (map-get? action-analytics { action: action }))
    (current-block stacks-block-height)
  )
    (match stats
      some-stats (some {
        total-executions: (get total-executions some-stats),
        total-revenue: (get total-revenue some-stats),
        unique-users: (get unique-users some-stats),
        success-rate: (if (> (+ (get total-executions some-stats) (get failed-attempts some-stats)) u0)
          (/ (* (get total-executions some-stats) u100) (+ (get total-executions some-stats) (get failed-attempts some-stats)))
          u0),
        average-revenue-per-execution: (if (> (get total-executions some-stats) u0)
          (/ (get total-revenue some-stats) (get total-executions some-stats))
          u0),
        days-active: (if (> (get first-execution-block some-stats) u0)
          (/ (- current-block (get first-execution-block some-stats)) u144)
          u0)
      })
      none
    )
  )
)

(define-read-only (get-contract-overview)
  (let (
    (current-block stacks-block-height)
    (launch-block (var-get contract-launch-block))
  )
    {
      total-executions: (var-get total-contract-executions),
      total-revenue: (+ (var-get contract-balance) (var-get total-revenue) (var-get subscription-revenue)),
      days-since-launch: (if (> launch-block u0) (/ (- current-block launch-block) u144) u0),
      current-block: current-block,
      launch-block: launch-block
    }
  )
)

(define-read-only (get-top-actions-by-revenue (limit uint))
  (let (
    (all-actions (list "action1" "action2" "action3" "action4" "action5"))
  )
    (map get-action-revenue-summary all-actions)
  )
)

(define-private (get-action-revenue-summary (action (string-ascii 50)))
  (let (
    (stats (map-get? action-analytics { action: action }))
  )
    (match stats
      some-stats {
        action: action,
        total-revenue: (get total-revenue some-stats),
        total-executions: (get total-executions some-stats)
      }
      {
        action: action,
        total-revenue: u0,
        total-executions: u0
      }
    )
  )
)

(define-read-only (get-user-engagement-score (user principal))
  (let (
    (stats (map-get? user-analytics { user: user }))
    (current-block stacks-block-height)
  )
    (match stats
      some-stats
        (let (
          (days-since-first-action (if (> (get first-action-block some-stats) u0)
            (/ (- current-block (get first-action-block some-stats)) u144)
            u1))
          (days-since-last-action (if (> (get last-action-block some-stats) u0)
            (/ (- current-block (get last-action-block some-stats)) u144)
            u0))
        )
          {
            total-actions: (get total-actions some-stats),
            total-spent: (get total-spent some-stats),
            unique-actions-used: (get unique-actions-used some-stats),
            actions-per-day: (if (> days-since-first-action u0)
              (/ (get total-actions some-stats) days-since-first-action)
              u0),
            recency-score: (if (<= days-since-last-action u7) u100 
              (if (<= days-since-last-action u30) u50 u0))
          }
        )
      {
        total-actions: u0,
        total-spent: u0,
        unique-actions-used: u0,
        actions-per-day: u0,
        recency-score: u0
      }
    )
  )
)

(define-constant ERR_DELEGATION_NOT_FOUND (err u109))
(define-constant ERR_DELEGATION_EXPIRED (err u110))
(define-constant ERR_DELEGATION_REVOKED (err u111))

(define-map user-delegations
  { delegator: principal, delegate: principal, action: (string-ascii 50) }
  {
    authorized: bool,
    expiry-block: uint,
    created-block: uint,
    total-executions: uint
  }
)

(define-map delegation-registry
  { delegator: principal }
  {
    total-delegates: uint,
    total-delegations: uint,
    active-delegations: uint
  }
)

(define-public (authorize-delegate (delegate principal) (action (string-ascii 50)) (expiry-block uint))
  (let (
    (current-block stacks-block-height)
    (registry (default-to 
      { total-delegates: u0, total-delegations: u0, active-delegations: u0 }
      (map-get? delegation-registry { delegator: tx-sender })
    ))
  )
    (begin
      (asserts! (> expiry-block current-block) ERR_INVALID_PARAMETERS)
      (asserts! (not (is-eq delegate tx-sender)) ERR_INVALID_PARAMETERS)
      
      (map-set user-delegations
        { delegator: tx-sender, delegate: delegate, action: action }
        {
          authorized: true,
          expiry-block: expiry-block,
          created-block: current-block,
          total-executions: u0
        }
      )
      
      (map-set delegation-registry
        { delegator: tx-sender }
        {
          total-delegates: (+ (get total-delegates registry) u1),
          total-delegations: (+ (get total-delegations registry) u1),
          active-delegations: (+ (get active-delegations registry) u1)
        }
      )
      
      (ok {
        delegator: tx-sender,
        delegate: delegate,
        action: action,
        expiry-block: expiry-block
      })
    )
  )
)

(define-public (revoke-delegation (delegate principal) (action (string-ascii 50)))
  (let (
    (delegation (unwrap! (map-get? user-delegations { delegator: tx-sender, delegate: delegate, action: action }) ERR_DELEGATION_NOT_FOUND))
    (registry (unwrap! (map-get? delegation-registry { delegator: tx-sender }) ERR_DELEGATION_NOT_FOUND))
  )
    (begin
      (asserts! (get authorized delegation) ERR_DELEGATION_REVOKED)
      
      (map-set user-delegations
        { delegator: tx-sender, delegate: delegate, action: action }
        {
          authorized: false,
          expiry-block: (get expiry-block delegation),
          created-block: (get created-block delegation),
          total-executions: (get total-executions delegation)
        }
      )
      
      (map-set delegation-registry
        { delegator: tx-sender }
        {
          total-delegates: (get total-delegates registry),
          total-delegations: (get total-delegations registry),
          active-delegations: (- (get active-delegations registry) u1)
        }
      )
      
      (ok true)
    )
  )
)

(define-public (perform-delegated-action (delegator principal) (action (string-ascii 50)))
  (let (
    (delegation (unwrap! (map-get? user-delegations { delegator: delegator, delegate: tx-sender, action: action }) ERR_DELEGATION_NOT_FOUND))
    (action-data (unwrap! (map-get? action-cooldowns { action: action }) ERR_ACTION_NOT_FOUND))
    (last-action-data (map-get? user-last-action-time { user: delegator, action: action }))
    (current-block stacks-block-height)
    (cooldown-blocks (get cooldown-blocks action-data))
    (action-cost (get cost action-data))
    (current-count (default-to u0 (get count (map-get? user-action-counts { user: delegator, action: action }))))
  )
    (begin
      (asserts! (get authorized delegation) ERR_DELEGATION_REVOKED)
      (asserts! (<= current-block (get expiry-block delegation)) ERR_DELEGATION_EXPIRED)
      (asserts! (>= (stx-get-balance delegator) action-cost) ERR_INSUFFICIENT_PAYMENT)
      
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
          (unwrap! (stx-transfer? action-cost delegator (as-contract tx-sender)) ERR_TRANSFER_FAILED)
          (var-set contract-balance (+ (var-get contract-balance) action-cost))
        )
        true
      )
      
      (map-set user-last-action-time 
        { user: delegator, action: action } 
        { last-time: current-block }
      )
      
      (map-set user-action-counts 
        { user: delegator, action: action } 
        { count: (+ current-count u1) }
      )
      
      (map-set user-delegations
        { delegator: delegator, delegate: tx-sender, action: action }
        {
          authorized: (get authorized delegation),
          expiry-block: (get expiry-block delegation),
          created-block: (get created-block delegation),
          total-executions: (+ (get total-executions delegation) u1)
        }
      )
      
      (ok { 
        delegator: delegator,
        delegate: tx-sender,
        action: action, 
        block: current-block, 
        count: (+ current-count u1),
        cost-paid: action-cost
      })
    )
  )
)

(define-public (extend-delegation (delegate principal) (action (string-ascii 50)) (new-expiry-block uint))
  (let (
    (delegation (unwrap! (map-get? user-delegations { delegator: tx-sender, delegate: delegate, action: action }) ERR_DELEGATION_NOT_FOUND))
    (current-block stacks-block-height)
  )
    (begin
      (asserts! (get authorized delegation) ERR_DELEGATION_REVOKED)
      (asserts! (> new-expiry-block current-block) ERR_INVALID_PARAMETERS)
      
      (map-set user-delegations
        { delegator: tx-sender, delegate: delegate, action: action }
        {
          authorized: true,
          expiry-block: new-expiry-block,
          created-block: (get created-block delegation),
          total-executions: (get total-executions delegation)
        }
      )
      
      (ok new-expiry-block)
    )
  )
)

(define-read-only (get-delegation (delegator principal) (delegate principal) (action (string-ascii 50)))
  (map-get? user-delegations { delegator: delegator, delegate: delegate, action: action })
)

(define-read-only (is-delegation-active (delegator principal) (delegate principal) (action (string-ascii 50)))
  (let (
    (delegation (map-get? user-delegations { delegator: delegator, delegate: delegate, action: action }))
    (current-block stacks-block-height)
  )
    (match delegation
      some-delegation
        (and 
          (get authorized some-delegation)
          (<= current-block (get expiry-block some-delegation))
        )
      false
    )
  )
)

(define-read-only (get-delegation-registry (delegator principal))
  (map-get? delegation-registry { delegator: delegator })
)

(define-read-only (get-delegation-stats (delegator principal) (delegate principal) (action (string-ascii 50)))
  (let (
    (delegation (map-get? user-delegations { delegator: delegator, delegate: delegate, action: action }))
    (current-block stacks-block-height)
  )
    (match delegation
      some-delegation
        (some {
          is-active: (and (get authorized some-delegation) (<= current-block (get expiry-block some-delegation))),
          total-executions: (get total-executions some-delegation),
          blocks-until-expiry: (if (<= current-block (get expiry-block some-delegation))
            (- (get expiry-block some-delegation) current-block)
            u0),
          created-block: (get created-block some-delegation)
        })
      none
    )
  )
)
