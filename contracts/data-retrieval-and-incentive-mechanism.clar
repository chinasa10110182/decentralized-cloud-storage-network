;; Data Retrieval and Incentive Mechanism Contract
;; Handles file retrieval optimization, caching, provider rewards, and penalties

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-already-exists (err u202))
(define-constant err-invalid-amount (err u203))
(define-constant err-not-provider (err u204))
(define-constant err-provider-inactive (err u205))
(define-constant err-invalid-tier (err u206))
(define-constant err-insufficient-stake (err u207))
(define-constant err-invalid-performance (err u208))
(define-constant err-cache-full (err u209))
(define-constant err-invalid-request (err u210))

;; Storage tier constants
(define-constant tier-hot u1)
(define-constant tier-warm u2)
(define-constant tier-cold u3)

;; Performance thresholds
(define-constant min-response-time u100)    ;; milliseconds
(define-constant max-response-time u5000)   ;; milliseconds
(define-constant min-success-rate u80)      ;; percentage

;; Reward multipliers
(define-constant premium-reward-multiplier u150)  ;; 1.5x
(define-constant standard-reward-multiplier u100) ;; 1.0x
(define-constant penalty-multiplier u50)          ;; 0.5x

;; Cache settings
(define-constant max-cache-size u1000)  ;; GB
(define-constant cache-duration u1000)  ;; blocks

;; Penalty settings
(define-constant downtime-penalty-rate u10)     ;; per block
(define-constant failed-retrieval-penalty u100)
(define-constant stake-slash-percentage u20)    ;; 20% slash

;; Data Variables
(define-data-var total-retrievals uint u0)
(define-data-var total-cache-hits uint u0)
(define-data-var total-penalties-applied uint u0)
(define-data-var total-rewards-distributed uint u0)
(define-data-var current-cache-size uint u0)

;; Provider Performance Tracking
(define-map provider-performance
    principal
    {
        total-requests: uint,
        successful-requests: uint,
        failed-requests: uint,
        avg-response-time: uint,
        premium-status: bool,
        tier-level: uint,
        downtime-blocks: uint,
        last-active-block: uint,
        total-penalties: uint,
        total-rewards: uint
    }
)

;; File Cache Management
(define-map cached-files
    {file-id: (string-ascii 64)}
    {
        cache-node: principal,
        cache-time: uint,
        access-count: uint,
        size: uint,
        tier: uint,
        expiry-block: uint
    }
)

;; Retrieval Request Tracking
(define-map retrieval-requests
    {request-id: (string-ascii 64)}
    {
        requester: principal,
        file-id: (string-ascii 64),
        provider: principal,
        request-block: uint,
        response-time: uint,
        success: bool,
        tier: uint
    }
)

;; Node Migration Tracking
(define-map migration-queue
    {file-id: (string-ascii 64), old-node: principal}
    {
        new-node: principal,
        migration-block: uint,
        status: (string-ascii 20),
        priority: uint
    }
)

;; Penalty Records
(define-map penalty-records
    {provider: principal, penalty-id: uint}
    {
        amount: uint,
        reason: (string-ascii 50),
        applied-block: uint,
        stake-slashed: bool
    }
)

;; Provider Stake Management
(define-map provider-stakes
    principal
    {
        staked-amount: uint,
        slashed-amount: uint,
        locked-until: uint
    }
)

;; Read-only functions

;; Get provider performance metrics
(define-read-only (get-provider-performance (provider principal))
    (map-get? provider-performance provider)
)

;; Get cached file details
(define-read-only (get-cached-file (file-id (string-ascii 64)))
    (map-get? cached-files {file-id: file-id})
)

;; Get retrieval request details
(define-read-only (get-retrieval-request (request-id (string-ascii 64)))
    (map-get? retrieval-requests {request-id: request-id})
)

;; Get system statistics
(define-read-only (get-system-stats)
    (ok {
        total-retrievals: (var-get total-retrievals),
        cache-hits: (var-get total-cache-hits),
        cache-hit-rate: (if (> (var-get total-retrievals) u0)
            (/ (* (var-get total-cache-hits) u100) (var-get total-retrievals))
            u0
        ),
        penalties-applied: (var-get total-penalties-applied),
        rewards-distributed: (var-get total-rewards-distributed),
        cache-utilization: (/ (* (var-get current-cache-size) u100) max-cache-size)
    })
)

;; Calculate provider success rate
(define-read-only (get-provider-success-rate (provider principal))
    (match (map-get? provider-performance provider)
        perf-data
            (if (> (get total-requests perf-data) u0)
                (ok (/ (* (get successful-requests perf-data) u100) (get total-requests perf-data)))
                (ok u0)
            )
        err-not-found
    )
)

;; Check if provider is premium
(define-read-only (is-premium-provider (provider principal))
    (match (map-get? provider-performance provider)
        perf-data (ok (get premium-status perf-data))
        (ok false)
    )
)

;; Get provider tier
(define-read-only (get-provider-tier (provider principal))
    (match (map-get? provider-performance provider)
        perf-data (ok (get tier-level perf-data))
        err-not-found
    )
)

;; Public functions

;; Initialize provider performance tracking
(define-public (initialize-provider-performance)
    (let
        (
            (provider tx-sender)
        )
        ;; Check if already initialized
        (asserts! (is-none (map-get? provider-performance provider)) err-already-exists)
        
        ;; Initialize performance tracking
        (map-set provider-performance
            provider
            {
                total-requests: u0,
                successful-requests: u0,
                failed-requests: u0,
                avg-response-time: u0,
                premium-status: false,
                tier-level: tier-warm,
                downtime-blocks: u0,
                last-active-block: stacks-block-height,
                total-penalties: u0,
                total-rewards: u0
            }
        )
        
        ;; Initialize stake
        (map-set provider-stakes
            provider
            {
                staked-amount: u0,
                slashed-amount: u0,
                locked-until: u0
            }
        )
        
        (ok true)
    )
)

;; Request file retrieval
(define-public (request-file-retrieval
    (request-id (string-ascii 64))
    (file-id (string-ascii 64))
    (provider principal)
    (tier uint)
)
    (let
        (
            (requester tx-sender)
        )
        ;; Validate tier
        (asserts! (and (>= tier tier-hot) (<= tier tier-cold)) err-invalid-tier)
        
        ;; Check if request already exists
        (asserts! (is-none (map-get? retrieval-requests {request-id: request-id})) err-already-exists)
        
        ;; Create retrieval request
        (map-set retrieval-requests
            {request-id: request-id}
            {
                requester: requester,
                file-id: file-id,
                provider: provider,
                request-block: stacks-block-height,
                response-time: u0,
                success: false,
                tier: tier
            }
        )
        
        ;; Update total retrievals
        (var-set total-retrievals (+ (var-get total-retrievals) u1))
        
        (ok true)
    )
)

;; Complete retrieval request and update performance
(define-public (complete-retrieval
    (request-id (string-ascii 64))
    (response-time uint)
    (success bool)
)
    (let
        (
            (request-data (unwrap! (map-get? retrieval-requests {request-id: request-id}) err-not-found))
            (provider (get provider request-data))
            (perf-data (unwrap! (map-get? provider-performance provider) err-not-provider))
        )
        ;; Update request
        (map-set retrieval-requests
            {request-id: request-id}
            (merge request-data {
                response-time: response-time,
                success: success
            })
        )
        
        ;; Update provider performance
        (map-set provider-performance
            provider
            (merge perf-data {
                total-requests: (+ (get total-requests perf-data) u1),
                successful-requests: (if success
                    (+ (get successful-requests perf-data) u1)
                    (get successful-requests perf-data)
                ),
                failed-requests: (if success
                    (get failed-requests perf-data)
                    (+ (get failed-requests perf-data) u1)
                ),
                avg-response-time: (/ (+ (* (get avg-response-time perf-data) (get total-requests perf-data)) response-time)
                    (+ (get total-requests perf-data) u1)
                ),
                last-active-block: stacks-block-height
            })
        )
        
        (ok true)
    )
)

;; Cache frequently accessed file
(define-public (cache-file
    (file-id (string-ascii 64))
    (size uint)
    (tier uint)
)
    (let
        (
            (cache-node tx-sender)
        )
        ;; Check cache capacity
        (asserts! (<= (+ (var-get current-cache-size) size) max-cache-size) err-cache-full)
        
        ;; Validate tier
        (asserts! (and (>= tier tier-hot) (<= tier tier-cold)) err-invalid-tier)
        
        ;; Cache the file
        (map-set cached-files
            {file-id: file-id}
            {
                cache-node: cache-node,
                cache-time: stacks-block-height,
                access-count: u1,
                size: size,
                tier: tier,
                expiry-block: (+ stacks-block-height cache-duration)
            }
        )
        
        ;; Update cache size
        (var-set current-cache-size (+ (var-get current-cache-size) size))
        (var-set total-cache-hits (+ (var-get total-cache-hits) u1))
        
        (ok true)
    )
)

;; Promote provider to premium status
(define-public (promote-to-premium (provider principal))
    (let
        (
            (perf-data (unwrap! (map-get? provider-performance provider) err-not-provider))
            (success-rate (unwrap! (get-provider-success-rate provider) err-invalid-performance))
        )
        ;; Check eligibility
        (asserts! (>= success-rate min-success-rate) err-invalid-performance)
        (asserts! (<= (get avg-response-time perf-data) max-response-time) err-invalid-performance)
        
        ;; Promote to premium
        (map-set provider-performance
            provider
            (merge perf-data {
                premium-status: true,
                tier-level: tier-hot
            })
        )
        
        (ok true)
    )
)

;; Apply penalty for poor performance
(define-public (apply-penalty
    (provider principal)
    (penalty-id uint)
    (amount uint)
    (reason (string-ascii 50))
    (slash-stake bool)
)
    (let
        (
            (perf-data (unwrap! (map-get? provider-performance provider) err-not-provider))
            (stake-data (unwrap! (map-get? provider-stakes provider) err-not-provider))
        )
        ;; Record penalty
        (map-set penalty-records
            {provider: provider, penalty-id: penalty-id}
            {
                amount: amount,
                reason: reason,
                applied-block: stacks-block-height,
                stake-slashed: slash-stake
            }
        )
        
        ;; Update provider performance
        (map-set provider-performance
            provider
            (merge perf-data {
                total-penalties: (+ (get total-penalties perf-data) amount),
                premium-status: false
            })
        )
        
        ;; Slash stake if applicable
        (unwrap! (if slash-stake
            (let
                (
                    (slash-amount (/ (* (get staked-amount stake-data) stake-slash-percentage) u100))
                )
                (map-set provider-stakes
                    provider
                    (merge stake-data {
                        slashed-amount: (+ (get slashed-amount stake-data) slash-amount),
                        staked-amount: (- (get staked-amount stake-data) slash-amount)
                    })
                )
                (ok true)
            )
            (ok true)
        ) err-invalid-amount)
        
        ;; Update totals
        (var-set total-penalties-applied (+ (var-get total-penalties-applied) u1))
        
        (ok true)
    )
)

;; Distribute rewards to high-performing providers
(define-public (distribute-reward
    (provider principal)
    (base-amount uint)
)
    (let
        (
            (perf-data (unwrap! (map-get? provider-performance provider) err-not-provider))
            (multiplier (if (get premium-status perf-data) premium-reward-multiplier standard-reward-multiplier))
            (reward-amount (/ (* base-amount multiplier) u100))
        )
        ;; Update provider rewards
        (map-set provider-performance
            provider
            (merge perf-data {
                total-rewards: (+ (get total-rewards perf-data) reward-amount)
            })
        )
        
        ;; Update totals
        (var-set total-rewards-distributed (+ (var-get total-rewards-distributed) reward-amount))
        
        (ok reward-amount)
    )
)

;; Queue file migration from unreliable node
(define-public (queue-migration
    (file-id (string-ascii 64))
    (old-node principal)
    (new-node principal)
    (priority uint)
)
    (begin
        ;; Queue migration
        (map-set migration-queue
            {file-id: file-id, old-node: old-node}
            {
                new-node: new-node,
                migration-block: stacks-block-height,
                status: "pending",
                priority: priority
            }
        )
        
        (ok true)
    )
)

;; Update provider tier based on performance
(define-public (update-provider-tier (provider principal))
    (let
        (
            (perf-data (unwrap! (map-get? provider-performance provider) err-not-provider))
            (success-rate (unwrap! (get-provider-success-rate provider) err-invalid-performance))
            (new-tier (if (and (>= success-rate u95) (<= (get avg-response-time perf-data) min-response-time))
                tier-hot
                (if (and (>= success-rate u80) (<= (get avg-response-time perf-data) max-response-time))
                    tier-warm
                    tier-cold
                )
            ))
        )
        ;; Update tier
        (map-set provider-performance
            provider
            (merge perf-data {
                tier-level: new-tier
            })
        )
        
        (ok new-tier)
    )
)

