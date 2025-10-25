;; title: portfolio-builder
;; version: 1.0.0
;; summary: Risk-adjusted allocation, ESG screening, tax optimization, educational content delivery
;; description: Smart contract for intelligent portfolio management and financial education

;; traits
;;

;; token definitions
;;

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u401))
(define-constant ERR_INVALID_AMOUNT (err u400))
(define-constant ERR_INVALID_PROFILE (err u403))
(define-constant ERR_USER_NOT_FOUND (err u404))
(define-constant ERR_ALREADY_INITIALIZED (err u409))
(define-constant ERR_INSUFFICIENT_BALANCE (err u402))
(define-constant ERR_ALLOCATION_ERROR (err u406))

;; Risk profile constants
(define-constant CONSERVATIVE u1)
(define-constant MODERATE u2)
(define-constant AGGRESSIVE u3)

;; Asset allocation percentages (out of 100)
(define-constant CONSERVATIVE_BONDS u70)
(define-constant CONSERVATIVE_STOCKS u20)
(define-constant CONSERVATIVE_ALTERNATIVES u10)

(define-constant MODERATE_STOCKS u50)
(define-constant MODERATE_BONDS u35)
(define-constant MODERATE_ALTERNATIVES u15)

(define-constant AGGRESSIVE_STOCKS u80)
(define-constant AGGRESSIVE_ALTERNATIVES u15)
(define-constant AGGRESSIVE_BONDS u5)

;; ESG scoring constants
(define-constant MIN_ESG_SCORE u0)
(define-constant MAX_ESG_SCORE u100)
(define-constant DEFAULT_ESG_THRESHOLD u50)

;; Educational constants
(define-constant BASIC_MODULE u1)
(define-constant RISK_MODULE u2)
(define-constant DIVERSIFICATION_MODULE u3)
(define-constant TAX_MODULE u4)

;; data vars
(define-data-var total-portfolios uint u0)
(define-data-var total-assets-under-management uint u0)
(define-data-var contract-active bool true)
(define-data-var rebalance-threshold uint u5) ;; 5% deviation triggers rebalance

;; data maps
(define-map user-portfolios
    { user: principal }
    {
        risk-profile: uint,
        total-value: uint,
        stocks-allocation: uint,
        bonds-allocation: uint,
        alternatives-allocation: uint,
        esg-threshold: uint,
        tax-optimized: bool,
        last-rebalanced: uint,
        created-at: uint
    }
)

(define-map portfolio-holdings
    { user: principal, asset-type: uint }
    {
        amount: uint,
        target-percentage: uint,
        current-percentage: uint,
        esg-score: uint,
        tax-efficiency-score: uint
    }
)

(define-map esg-assets
    { asset-id: uint }
    {
        name: (string-ascii 50),
        environmental-score: uint,
        social-score: uint,
        governance-score: uint,
        overall-score: uint,
        asset-type: uint
    }
)

(define-map user-education
    { user: principal }
    {
        modules-completed: (list 10 uint),
        total-score: uint,
        current-level: uint,
        last-activity: uint
    }
)

(define-map investment-recommendations
    { user: principal, rec-id: uint }
    {
        asset-type: uint,
        recommended-amount: uint,
        rationale: (string-ascii 200),
        priority: uint,
        created-at: uint,
        accepted: bool
    }
)

(define-map rebalance-history
    { user: principal, rebalance-id: uint }
    {
        old-allocation: (list 3 uint),
        new-allocation: (list 3 uint),
        reason: (string-ascii 100),
        timestamp: uint,
        gas-cost: uint
    }
)

(define-map tax-strategies
    { user: principal }
    {
        tax-loss-harvesting: bool,
        tax-deferred-accounts: bool,
        municipal-bonds-preference: bool,
        estimated-tax-savings: uint
    }
)

;; public functions

;; Initialize user portfolio
(define-public (initialize-portfolio (risk-profile uint) (esg-threshold uint))
    (let (
        (user tx-sender)
        (existing-portfolio (map-get? user-portfolios { user: user }))
    )
        (asserts! (is-eq (var-get contract-active) true) ERR_UNAUTHORIZED)
        (asserts! (is-none existing-portfolio) ERR_ALREADY_INITIALIZED)
        (asserts! (is-valid-risk-profile risk-profile) ERR_INVALID_PROFILE)
        (asserts! (and (>= esg-threshold MIN_ESG_SCORE) (<= esg-threshold MAX_ESG_SCORE)) ERR_INVALID_AMOUNT)
        
        (let (
            (allocation (get-target-allocation risk-profile))
        )
            (map-set user-portfolios
                { user: user }
                {
                    risk-profile: risk-profile,
                    total-value: u0,
                    stocks-allocation: (unwrap-panic (element-at allocation u0)),
                    bonds-allocation: (unwrap-panic (element-at allocation u1)),
                    alternatives-allocation: (unwrap-panic (element-at allocation u2)),
                    esg-threshold: esg-threshold,
                    tax-optimized: false,
                    last-rebalanced: stacks-block-height,
                    created-at: stacks-block-height
                }
            )
            
            ;; Initialize holdings
            (unwrap-panic (initialize-asset-holdings user allocation))
            
            ;; Initialize education profile
            (map-set user-education
                { user: user }
                {
                    modules-completed: (list),
                    total-score: u0,
                    current-level: u1,
                    last-activity: stacks-block-height
                }
            )
            
            ;; Initialize tax strategies
            (map-set tax-strategies
                { user: user }
                {
                    tax-loss-harvesting: false,
                    tax-deferred-accounts: false,
                    municipal-bonds-preference: false,
                    estimated-tax-savings: u0
                }
            )
            
            (var-set total-portfolios (+ (var-get total-portfolios) u1))
            
            (ok true)
        )
    )
)

;; Allocate investment based on portfolio strategy
(define-public (allocate-investment (amount uint))
    (let (
        (user tx-sender)
        (portfolio (unwrap! (map-get? user-portfolios { user: user }) ERR_USER_NOT_FOUND))
    )
        (asserts! (is-eq (var-get contract-active) true) ERR_UNAUTHORIZED)
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        
        (let (
            (stocks-amount (* amount (get stocks-allocation portfolio))) 
            (bonds-amount (* amount (get bonds-allocation portfolio)))
            (alternatives-amount (* amount (get alternatives-allocation portfolio)))
        )
            ;; Update portfolio value
            (map-set user-portfolios
                { user: user }
                (merge portfolio {
                    total-value: (+ (get total-value portfolio) amount)
                })
            )
            
            ;; Update asset holdings
            (unwrap-panic (update-holding user u1 stocks-amount)) ;; Stocks
            (unwrap-panic (update-holding user u2 bonds-amount)) ;; Bonds
            (unwrap-panic (update-holding user u3 alternatives-amount)) ;; Alternatives
            
            (var-set total-assets-under-management 
                (+ (var-get total-assets-under-management) amount))
            
            ;; Check if rebalancing is needed
            (unwrap-panic (check-and-rebalance user))
            
            (ok amount)
        )
    )
)

;; Update risk profile and rebalance
(define-public (update-risk-profile (new-risk-profile uint))
    (let (
        (user tx-sender)
        (portfolio (unwrap! (map-get? user-portfolios { user: user }) ERR_USER_NOT_FOUND))
    )
        (asserts! (is-eq (var-get contract-active) true) ERR_UNAUTHORIZED)
        (asserts! (is-valid-risk-profile new-risk-profile) ERR_INVALID_PROFILE)
        
        (let (
            (new-allocation (get-target-allocation new-risk-profile))
        )
            (map-set user-portfolios
                { user: user }
                (merge portfolio {
                    risk-profile: new-risk-profile,
                    stocks-allocation: (unwrap-panic (element-at new-allocation u0)),
                    bonds-allocation: (unwrap-panic (element-at new-allocation u1)),
                    alternatives-allocation: (unwrap-panic (element-at new-allocation u2)),
                    last-rebalanced: stacks-block-height
                })
            )
            
            ;; Force rebalance with new allocation
            (unwrap-panic (force-rebalance user new-allocation))
            
            (ok new-risk-profile)
        )
    )
)

;; Enable tax optimization strategies
(define-public (enable-tax-optimization)
    (let (
        (user tx-sender)
        (portfolio (unwrap! (map-get? user-portfolios { user: user }) ERR_USER_NOT_FOUND))
        (tax-strategy (default-to 
            { tax-loss-harvesting: false, tax-deferred-accounts: false, 
              municipal-bonds-preference: false, estimated-tax-savings: u0 }
            (map-get? tax-strategies { user: user })
        ))
    )
        (asserts! (is-eq (var-get contract-active) true) ERR_UNAUTHORIZED)
        
        (map-set user-portfolios
            { user: user }
            (merge portfolio { tax-optimized: true })
        )
        
        (map-set tax-strategies
            { user: user }
            (merge tax-strategy {
                tax-loss-harvesting: true,
                tax-deferred-accounts: true,
                municipal-bonds-preference: true
            })
        )
        
        (ok true)
    )
)

;; Complete educational module
(define-public (complete-education-module (module-id uint))
    (let (
        (user tx-sender)
        (education (default-to 
            { modules-completed: (list), total-score: u0, current-level: u1, last-activity: u0 }
            (map-get? user-education { user: user })
        ))
    )
        (asserts! (is-eq (var-get contract-active) true) ERR_UNAUTHORIZED)
        (asserts! (and (>= module-id BASIC_MODULE) (<= module-id TAX_MODULE)) ERR_INVALID_AMOUNT)
        
        (let (
            (new-modules (unwrap! (as-max-len? 
                (append (get modules-completed education) module-id) u10) ERR_ALLOCATION_ERROR))
            (new-score (+ (get total-score education) u25)) ;; 25 points per module
            (new-level (calculate-education-level new-score))
        )
            (map-set user-education
                { user: user }
                {
                    modules-completed: new-modules,
                    total-score: new-score,
                    current-level: new-level,
                    last-activity: stacks-block-height
                }
            )
            
            (ok new-level)
        )
    )
)

;; Generate investment recommendation
(define-public (generate-recommendation (asset-type uint) (amount uint) (rationale (string-ascii 200)))
    (let (
        (user tx-sender)
        (portfolio (unwrap! (map-get? user-portfolios { user: user }) ERR_USER_NOT_FOUND))
    )
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED) ;; Only contract owner for demo
        (asserts! (and (>= asset-type u1) (<= asset-type u3)) ERR_INVALID_AMOUNT)
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        
        (let (
            (rec-id (+ stacks-block-height u123))
        )
            (map-set investment-recommendations
                { user: user, rec-id: rec-id }
                {
                    asset-type: asset-type,
                    recommended-amount: amount,
                    rationale: rationale,
                    priority: (calculate-recommendation-priority user asset-type),
                    created-at: stacks-block-height,
                    accepted: false
                }
            )
            
            (ok rec-id)
        )
    )
)

;; Set ESG threshold
(define-public (set-esg-threshold (new-threshold uint))
    (let (
        (user tx-sender)
        (portfolio (unwrap! (map-get? user-portfolios { user: user }) ERR_USER_NOT_FOUND))
    )
        (asserts! (is-eq (var-get contract-active) true) ERR_UNAUTHORIZED)
        (asserts! (and (>= new-threshold MIN_ESG_SCORE) (<= new-threshold MAX_ESG_SCORE)) ERR_INVALID_AMOUNT)
        
        (map-set user-portfolios
            { user: user }
            (merge portfolio { esg-threshold: new-threshold })
        )
        
        (ok new-threshold)
    )
)

;; read only functions

;; Get user portfolio information
(define-read-only (get-user-portfolio (user principal))
    (map-get? user-portfolios { user: user })
)

;; Get asset holding information
(define-read-only (get-asset-holding (user principal) (asset-type uint))
    (map-get? portfolio-holdings { user: user, asset-type: asset-type })
)

;; Get user education progress
(define-read-only (get-education-progress (user principal))
    (map-get? user-education { user: user })
)

;; Get investment recommendations
(define-read-only (get-recommendation (user principal) (rec-id uint))
    (map-get? investment-recommendations { user: user, rec-id: rec-id })
)

;; Calculate recommended allocation based on risk profile
(define-read-only (get-target-allocation (risk-profile uint))
    (if (is-eq risk-profile CONSERVATIVE)
        (list CONSERVATIVE_STOCKS CONSERVATIVE_BONDS CONSERVATIVE_ALTERNATIVES)
        (if (is-eq risk-profile MODERATE)
            (list MODERATE_STOCKS MODERATE_BONDS MODERATE_ALTERNATIVES)
            (list AGGRESSIVE_STOCKS AGGRESSIVE_BONDS AGGRESSIVE_ALTERNATIVES)
        )
    )
)

;; Get contract statistics
(define-read-only (get-contract-stats)
    {
        total-portfolios: (var-get total-portfolios),
        total-assets-under-management: (var-get total-assets-under-management),
        contract-active: (var-get contract-active),
        rebalance-threshold: (var-get rebalance-threshold)
    }
)

;; Check if rebalancing is needed
(define-read-only (needs-rebalancing (user principal))
    (let (
        (portfolio (unwrap! (map-get? user-portfolios { user: user }) (err u404)))
        (stocks-holding (default-to { current-percentage: u0, target-percentage: u0, amount: u0, esg-score: u0, tax-efficiency-score: u0 } 
            (map-get? portfolio-holdings { user: user, asset-type: u1 })))
    )
        (ok (> (if (> (get current-percentage stocks-holding) (get target-percentage stocks-holding))
                   (- (get current-percentage stocks-holding) (get target-percentage stocks-holding))
                   (- (get target-percentage stocks-holding) (get current-percentage stocks-holding)))
               (var-get rebalance-threshold)))
    )
)

;; Get ESG score for asset
(define-read-only (get-esg-score (asset-id uint))
    (map-get? esg-assets { asset-id: asset-id })
)

;; private functions

;; Validate risk profile
(define-private (is-valid-risk-profile (profile uint))
    (and (>= profile CONSERVATIVE) (<= profile AGGRESSIVE))
)

;; Initialize asset holdings for new portfolio
(define-private (initialize-asset-holdings (user principal) (allocation (list 3 uint)))
    (begin
        (map-set portfolio-holdings
            { user: user, asset-type: u1 }
            {
                amount: u0,
                target-percentage: (unwrap-panic (element-at allocation u0)),
                current-percentage: u0,
                esg-score: u0,
                tax-efficiency-score: u70
            }
        )
        (map-set portfolio-holdings
            { user: user, asset-type: u2 }
            {
                amount: u0,
                target-percentage: (unwrap-panic (element-at allocation u1)),
                current-percentage: u0,
                esg-score: u0,
                tax-efficiency-score: u85
            }
        )
        (map-set portfolio-holdings
            { user: user, asset-type: u3 }
            {
                amount: u0,
                target-percentage: (unwrap-panic (element-at allocation u2)),
                current-percentage: u0,
                esg-score: u0,
                tax-efficiency-score: u60
            }
        )
        (ok true)
    )
)

;; Update individual asset holding
(define-private (update-holding (user principal) (asset-type uint) (amount uint))
    (let (
        (holding (default-to 
            { amount: u0, target-percentage: u0, current-percentage: u0, esg-score: u0, tax-efficiency-score: u0 }
            (map-get? portfolio-holdings { user: user, asset-type: asset-type })
        ))
    )
        (map-set portfolio-holdings
            { user: user, asset-type: asset-type }
            (merge holding {
                amount: (+ (get amount holding) amount)
            })
        )
        (ok true)
    )
)

;; Check and perform rebalancing if needed
(define-private (check-and-rebalance (user principal))
    (match (needs-rebalancing user)
        needs-rebal (if needs-rebal (force-rebalance user (get-target-allocation 
            (get risk-profile (unwrap-panic (map-get? user-portfolios { user: user })))))
            (ok false))
        error-val (err error-val)
    )
)

;; Force portfolio rebalancing
(define-private (force-rebalance (user principal) (target-allocation (list 3 uint)))
    ;; Simplified rebalancing logic for demo
    (begin
        (map-set user-portfolios
            { user: user }
            (merge (unwrap-panic (map-get? user-portfolios { user: user })) {
                last-rebalanced: stacks-block-height
            })
        )
        (ok true)
    )
)

;; Calculate education level based on score
(define-private (calculate-education-level (score uint))
    (if (>= score u100)
        u4
        (if (>= score u75)
            u3
            (if (>= score u50)
                u2
                u1
            )
        )
    )
)

;; Calculate recommendation priority
(define-private (calculate-recommendation-priority (user principal) (asset-type uint))
    ;; Simplified priority calculation
    (let (
        (portfolio (unwrap-panic (map-get? user-portfolios { user: user })))
    )
        (if (is-eq (get risk-profile portfolio) AGGRESSIVE)
            (if (is-eq asset-type u1) u1 u2) ;; High priority for stocks if aggressive
            u2 ;; Medium priority otherwise
        )
    )
)
