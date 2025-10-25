;; title: round-up-engine
;; version: 1.0.0
;; summary: Transaction monitoring, surplus identification, micro-saving automation, goal tracking
;; description: Smart contract for automated spare change collection and micro-investment processing

;; traits
;;

;; token definitions
;;

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u401))
(define-constant ERR_INVALID_AMOUNT (err u400))
(define-constant ERR_INSUFFICIENT_BALANCE (err u402))
(define-constant ERR_USER_NOT_FOUND (err u404))
(define-constant ERR_ALREADY_INITIALIZED (err u409))
(define-constant ERR_GOAL_NOT_FOUND (err u405))
(define-constant MIN_ROUND_UP_AMOUNT u1)
(define-constant MAX_ROUND_UP_AMOUNT u100)
(define-constant MICRO_STX_UNIT u1000000) ;; 1 STX = 1,000,000 micro-STX

;; data vars
(define-data-var total-users uint u0)
(define-data-var total-round-ups uint u0)
(define-data-var total-amount-collected uint u0)
(define-data-var contract-active bool true)

;; data maps
(define-map user-accounts
    { user: principal }
    {
        balance: uint,
        total-invested: uint,
        round-up-count: uint,
        auto-invest-enabled: bool,
        created-at: uint
    }
)

(define-map user-goals
    { user: principal, goal-id: uint }
    {
        target-amount: uint,
        current-amount: uint,
        description: (string-ascii 100),
        target-date: uint,
        completed: bool,
        created-at: uint
    }
)

(define-map goal-counter
    { user: principal }
    { count: uint }
)

(define-map transaction-history
    { user: principal, tx-id: uint }
    {
        original-amount: uint,
        round-up-amount: uint,
        timestamp: uint,
        processed: bool
    }
)

(define-map user-tx-counter
    { user: principal }
    { count: uint }
)

;; public functions

;; Initialize user account for micro-investing
(define-public (initialize-account)
    (let (
        (user tx-sender)
        (existing-account (map-get? user-accounts { user: user }))
    )
        (asserts! (is-eq (var-get contract-active) true) ERR_UNAUTHORIZED)
        (asserts! (is-none existing-account) ERR_ALREADY_INITIALIZED)
        
        (map-set user-accounts
            { user: user }
            {
                balance: u0,
                total-invested: u0,
                round-up-count: u0,
                auto-invest-enabled: true,
                created-at: stacks-block-height
            }
        )
        
        (map-set goal-counter { user: user } { count: u0 })
        (map-set user-tx-counter { user: user } { count: u0 })
        (var-set total-users (+ (var-get total-users) u1))
        
        (ok true)
    )
)

;; Process a transaction and collect spare change
(define-public (process-transaction (transaction-amount uint))
    (let (
        (user tx-sender)
        (account (unwrap! (map-get? user-accounts { user: user }) ERR_USER_NOT_FOUND))
        (round-up-amount (calculate-round-up transaction-amount))
        (tx-counter-data (unwrap! (map-get? user-tx-counter { user: user }) ERR_USER_NOT_FOUND))
        (new-tx-id (+ (get count tx-counter-data) u1))
    )
        (asserts! (is-eq (var-get contract-active) true) ERR_UNAUTHORIZED)
        (asserts! (> transaction-amount u0) ERR_INVALID_AMOUNT)
        (asserts! (>= round-up-amount MIN_ROUND_UP_AMOUNT) ERR_INVALID_AMOUNT)
        
        ;; Record transaction
        (map-set transaction-history
            { user: user, tx-id: new-tx-id }
            {
                original-amount: transaction-amount,
                round-up-amount: round-up-amount,
                timestamp: stacks-block-height,
                processed: false
            }
        )
        
        ;; Update user account
        (map-set user-accounts
            { user: user }
            (merge account {
                balance: (+ (get balance account) round-up-amount),
                round-up-count: (+ (get round-up-count account) u1)
            })
        )
        
        ;; Update counters
        (map-set user-tx-counter { user: user } { count: new-tx-id })
        (var-set total-round-ups (+ (var-get total-round-ups) u1))
        (var-set total-amount-collected (+ (var-get total-amount-collected) round-up-amount))
        
        ;; Auto-invest if enabled
        (if (get auto-invest-enabled account)
            (begin (try! (auto-invest-round-up user round-up-amount)) u0)
            u0
        )
        
        (ok round-up-amount)
    )
)

;; Create investment goal
(define-public (create-goal (target-amount uint) (description (string-ascii 100)) (target-date uint))
    (let (
        (user tx-sender)
        (account (unwrap! (map-get? user-accounts { user: user }) ERR_USER_NOT_FOUND))
        (goal-counter-data (unwrap! (map-get? goal-counter { user: user }) ERR_USER_NOT_FOUND))
        (new-goal-id (+ (get count goal-counter-data) u1))
    )
        (asserts! (is-eq (var-get contract-active) true) ERR_UNAUTHORIZED)
        (asserts! (> target-amount u0) ERR_INVALID_AMOUNT)
        (asserts! (>= target-date stacks-block-height) ERR_INVALID_AMOUNT)
        
        (map-set user-goals
            { user: user, goal-id: new-goal-id }
            {
                target-amount: target-amount,
                current-amount: u0,
                description: description,
                target-date: target-date,
                completed: false,
                created-at: stacks-block-height
            }
        )
        
        (map-set goal-counter { user: user } { count: new-goal-id })
        
        (ok new-goal-id)
    )
)

;; Contribute to specific goal
(define-public (contribute-to-goal (goal-id uint) (amount uint))
    (let (
        (user tx-sender)
        (account (unwrap! (map-get? user-accounts { user: user }) ERR_USER_NOT_FOUND))
        (goal (unwrap! (map-get? user-goals { user: user, goal-id: goal-id }) ERR_GOAL_NOT_FOUND))
    )
        (asserts! (is-eq (var-get contract-active) true) ERR_UNAUTHORIZED)
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (asserts! (>= (get balance account) amount) ERR_INSUFFICIENT_BALANCE)
        (asserts! (is-eq (get completed goal) false) ERR_INVALID_AMOUNT)
        
        (let (
            (new-current-amount (+ (get current-amount goal) amount))
            (is-completed (>= new-current-amount (get target-amount goal)))
        )
            ;; Update goal
            (map-set user-goals
                { user: user, goal-id: goal-id }
                (merge goal {
                    current-amount: new-current-amount,
                    completed: is-completed
                })
            )
            
            ;; Update account balance
            (map-set user-accounts
                { user: user }
                (merge account {
                    balance: (- (get balance account) amount),
                    total-invested: (+ (get total-invested account) amount)
                })
            )
            
            (ok is-completed)
        )
    )
)

;; Toggle auto-invest feature
(define-public (toggle-auto-invest)
    (let (
        (user tx-sender)
        (account (unwrap! (map-get? user-accounts { user: user }) ERR_USER_NOT_FOUND))
    )
        (asserts! (is-eq (var-get contract-active) true) ERR_UNAUTHORIZED)
        
        (map-set user-accounts
            { user: user }
            (merge account {
                auto-invest-enabled: (not (get auto-invest-enabled account))
            })
        )
        
        (ok (not (get auto-invest-enabled account)))
    )
)

;; Withdraw balance (admin function)
(define-public (withdraw-balance (amount uint))
    (let (
        (user tx-sender)
        (account (unwrap! (map-get? user-accounts { user: user }) ERR_USER_NOT_FOUND))
    )
        (asserts! (is-eq (var-get contract-active) true) ERR_UNAUTHORIZED)
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (asserts! (>= (get balance account) amount) ERR_INSUFFICIENT_BALANCE)
        
        (map-set user-accounts
            { user: user }
            (merge account {
                balance: (- (get balance account) amount)
            })
        )
        
        (ok amount)
    )
)

;; Emergency pause contract (admin only)
(define-public (pause-contract)
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (var-set contract-active false)
        (ok true)
    )
)

;; Resume contract (admin only)
(define-public (resume-contract)
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (var-set contract-active true)
        (ok true)
    )
)

;; read only functions

;; Get user account information
(define-read-only (get-user-account (user principal))
    (map-get? user-accounts { user: user })
)

;; Get user goal information
(define-read-only (get-user-goal (user principal) (goal-id uint))
    (map-get? user-goals { user: user, goal-id: goal-id })
)

;; Get contract statistics
(define-read-only (get-contract-stats)
    {
        total-users: (var-get total-users),
        total-round-ups: (var-get total-round-ups),
        total-amount-collected: (var-get total-amount-collected),
        contract-active: (var-get contract-active)
    }
)

;; Get user transaction history
(define-read-only (get-transaction-history (user principal) (tx-id uint))
    (map-get? transaction-history { user: user, tx-id: tx-id })
)

;; Calculate round-up amount for given transaction
(define-read-only (calculate-round-up (amount uint))
    (let (
        (remainder (mod amount MICRO_STX_UNIT))
        (round-up (if (is-eq remainder u0) u0 (- MICRO_STX_UNIT remainder)))
    )
        (if (> round-up MAX_ROUND_UP_AMOUNT)
            MAX_ROUND_UP_AMOUNT
            round-up
        )
    )
)

;; Get user goal count
(define-read-only (get-user-goal-count (user principal))
    (default-to { count: u0 } (map-get? goal-counter { user: user }))
)

;; Check if user exists
(define-read-only (is-user-registered (user principal))
    (is-some (map-get? user-accounts { user: user }))
)

;; private functions

;; Auto-invest collected round-up amounts
(define-private (auto-invest-round-up (user principal) (amount uint))
    (let (
        (account (unwrap! (map-get? user-accounts { user: user }) ERR_USER_NOT_FOUND))
    )
        ;; For now, just mark as invested - in production would integrate with portfolio-builder
        (map-set user-accounts
            { user: user }
            (merge account {
                total-invested: (+ (get total-invested account) amount),
                balance: (- (get balance account) amount)
            })
        )
        
        (ok amount)
    )
)

;; Validate transaction amount
(define-private (is-valid-amount (amount uint))
    (and (> amount u0) (<= amount (* MICRO_STX_UNIT u1000000))) ;; Max 1M STX
)
