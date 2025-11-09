;; Storage Provisioning and Payment Contract
;; Manages storage providers, payments, reputation, and data sharding

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-insufficient-balance (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-not-provider (err u105))
(define-constant err-provider-inactive (err u106))
(define-constant err-invalid-capacity (err u107))
(define-constant err-storage-full (err u108))
(define-constant err-invalid-redundancy (err u109))
(define-constant err-file-not-found (err u110))

;; Minimum storage capacity in GB
(define-constant min-storage-capacity u10)

;; Minimum stake required to become a provider (in microSTX)
(define-constant min-provider-stake u1000000)

;; Payment rate per GB per block (in microSTX)
(define-constant payment-rate-per-gb u100)

;; Reputation score thresholds
(define-constant min-reputation-score u50)
(define-constant max-reputation-score u100)

;; Default redundancy factor
(define-constant default-redundancy u3)

;; Data Variables
(define-data-var total-providers uint u0)
(define-data-var total-storage-capacity uint u0)
(define-data-var total-used-storage uint u0)
(define-data-var contract-balance uint u0)

;; Storage Provider Data Structure
(define-map storage-providers
    principal
    {
        capacity: uint,           ;; Total storage capacity in GB
        used: uint,               ;; Used storage in GB
        stake: uint,              ;; Staked amount
        reputation: uint,         ;; Reputation score (0-100)
        uptime-blocks: uint,      ;; Number of blocks online
        total-blocks: uint,       ;; Total blocks since registration
        earnings: uint,           ;; Total earnings
        active: bool,             ;; Active status
        registered-at: uint       ;; Block height of registration
    }
)

;; File Storage Data Structure
(define-map file-storage
    {file-id: (string-ascii 64)}
    {
        owner: principal,
        size: uint,               ;; File size in GB
        redundancy: uint,         ;; Number of copies
        upload-block: uint,       ;; Block when uploaded
        encrypted-hash: (string-ascii 64),
        active: bool
    }
)

;; File Shards Mapping (file-id -> shard-index -> provider)
(define-map file-shards
    {file-id: (string-ascii 64), shard-index: uint}
    {
        provider: principal,
        shard-hash: (string-ascii 64),
        verified: bool,
        last-proof-block: uint
    }
)

;; Provider Payment Tracking
(define-map provider-payments
    {provider: principal, stacks-block-height: uint}
    {amount: uint, processed: bool}
)

;; Read-only functions

;; Get storage provider details
(define-read-only (get-provider (provider principal))
    (map-get? storage-providers provider)
)

;; Get file storage details
(define-read-only (get-file-storage (file-id (string-ascii 64)))
    (map-get? file-storage {file-id: file-id})
)

;; Get file shard details
(define-read-only (get-file-shard (file-id (string-ascii 64)) (shard-index uint))
    (map-get? file-shards {file-id: file-id, shard-index: shard-index})
)

;; Get contract statistics
(define-read-only (get-contract-stats)
    (ok {
        total-providers: (var-get total-providers),
        total-capacity: (var-get total-storage-capacity),
        used-storage: (var-get total-used-storage),
        available-storage: (- (var-get total-storage-capacity) (var-get total-used-storage)),
        contract-balance: (var-get contract-balance)
    })
)

;; Check if provider is active
(define-read-only (is-provider-active (provider principal))
    (match (map-get? storage-providers provider)
        provider-data (ok (get active provider-data))
        (ok false)
    )
)

;; Calculate provider utilization percentage
(define-read-only (get-provider-utilization (provider principal))
    (match (map-get? storage-providers provider)
        provider-data 
            (if (> (get capacity provider-data) u0)
                (ok (/ (* (get used provider-data) u100) (get capacity provider-data)))
                (ok u0)
            )
        err-not-found
    )
)

;; Calculate provider uptime percentage
(define-read-only (get-provider-uptime (provider principal))
    (match (map-get? storage-providers provider)
        provider-data
            (if (> (get total-blocks provider-data) u0)
                (ok (/ (* (get uptime-blocks provider-data) u100) (get total-blocks provider-data)))
                (ok u0)
            )
        err-not-found
    )
)

;; Public functions

;; Register as a storage provider
(define-public (register-provider (capacity uint))
    (let
        (
            (provider tx-sender)
        )
        ;; Validate capacity
        (asserts! (>= capacity min-storage-capacity) err-invalid-capacity)
        
        ;; Check if provider already exists
        (asserts! (is-none (map-get? storage-providers provider)) err-already-exists)
        
        ;; Validate stake (simplified - in production would use STX transfer)
        (asserts! (>= capacity min-provider-stake) err-insufficient-balance)
        
        ;; Register provider
        (map-set storage-providers
            provider
            {
                capacity: capacity,
                used: u0,
                stake: min-provider-stake,
                reputation: u75,  ;; Start with medium reputation
                uptime-blocks: u0,
                total-blocks: u0,
                earnings: u0,
                active: true,
                registered-at: stacks-block-height
            }
        )
        
        ;; Update totals
        (var-set total-providers (+ (var-get total-providers) u1))
        (var-set total-storage-capacity (+ (var-get total-storage-capacity) capacity))
        
        (ok true)
    )
)

;; Update provider status and uptime
(define-public (update-provider-uptime (is-online bool))
    (let
        (
            (provider tx-sender)
            (provider-data (unwrap! (map-get? storage-providers provider) err-not-provider))
        )
        ;; Update provider stats
        (map-set storage-providers
            provider
            (merge provider-data {
                uptime-blocks: (if is-online 
                    (+ (get uptime-blocks provider-data) u1)
                    (get uptime-blocks provider-data)
                ),
                total-blocks: (+ (get total-blocks provider-data) u1),
                active: is-online
            })
        )
        
        (ok true)
    )
)

;; Store a file with sharding and redundancy
(define-public (store-file 
    (file-id (string-ascii 64))
    (size uint)
    (encrypted-hash (string-ascii 64))
    (redundancy uint)
)
    (let
        (
            (file-owner tx-sender)
            (total-storage-needed (* size redundancy))
        )
        ;; Validate inputs
        (asserts! (> size u0) err-invalid-amount)
        (asserts! (and (>= redundancy u2) (<= redundancy u5)) err-invalid-redundancy)
        (asserts! (is-none (map-get? file-storage {file-id: file-id})) err-already-exists)
        
        ;; Check available storage
        (asserts! (>= (- (var-get total-storage-capacity) (var-get total-used-storage)) 
                     total-storage-needed) 
                 err-storage-full)
        
        ;; Store file metadata
        (map-set file-storage
            {file-id: file-id}
            {
                owner: file-owner,
                size: size,
                redundancy: redundancy,
                upload-block: stacks-block-height,
                encrypted-hash: encrypted-hash,
                active: true
            }
        )
        
        ;; Update used storage
        (var-set total-used-storage (+ (var-get total-used-storage) total-storage-needed))
        
        (ok true)
    )
)

;; Assign file shard to provider
(define-public (assign-shard 
    (file-id (string-ascii 64))
    (shard-index uint)
    (provider principal)
    (shard-hash (string-ascii 64))
)
    (let
        (
            (file-data (unwrap! (map-get? file-storage {file-id: file-id}) err-file-not-found))
            (provider-data (unwrap! (map-get? storage-providers provider) err-not-provider))
        )
        ;; Verify provider is active
        (asserts! (get active provider-data) err-provider-inactive)
        
        ;; Verify shard index is valid
        (asserts! (< shard-index (get redundancy file-data)) err-invalid-redundancy)
        
        ;; Assign shard
        (map-set file-shards
            {file-id: file-id, shard-index: shard-index}
            {
                provider: provider,
                shard-hash: shard-hash,
                verified: false,
                last-proof-block: stacks-block-height
            }
        )
        
        ;; Update provider used storage
        (map-set storage-providers
            provider
            (merge provider-data {
                used: (+ (get used provider-data) (get size file-data))
            })
        )
        
        (ok true)
    )
)

;; Verify storage proof and update reputation
(define-public (verify-storage-proof
    (file-id (string-ascii 64))
    (shard-index uint)
    (proof-valid bool)
)
    (let
        (
            (shard-data (unwrap! (map-get? file-shards 
                {file-id: file-id, shard-index: shard-index}) err-not-found))
            (provider (get provider shard-data))
            (provider-data (unwrap! (map-get? storage-providers provider) err-not-provider))
        )
        ;; Update shard verification
        (map-set file-shards
            {file-id: file-id, shard-index: shard-index}
            (merge shard-data {
                verified: proof-valid,
                last-proof-block: stacks-block-height
            })
        )
        
        ;; Update provider reputation
        (if proof-valid
            (map-set storage-providers
                provider
                (merge provider-data {
                    reputation: (if (< (get reputation provider-data) max-reputation-score)
                        (+ (get reputation provider-data) u1)
                        max-reputation-score
                    )
                })
            )
            (map-set storage-providers
                provider
                (merge provider-data {
                    reputation: (if (> (get reputation provider-data) u0)
                        (- (get reputation provider-data) u5)
                        u0
                    )
                })
            )
        )
        
        (ok proof-valid)
    )
)

;; Process payment to provider
(define-public (process-payment (provider principal) (amount uint))
    (let
        (
            (provider-data (unwrap! (map-get? storage-providers provider) err-not-provider))
        )
        ;; Verify provider is active
        (asserts! (get active provider-data) err-provider-inactive)
        
        ;; Verify amount
        (asserts! (> amount u0) err-invalid-amount)
        
        ;; Update provider earnings
        (map-set storage-providers
            provider
            (merge provider-data {
                earnings: (+ (get earnings provider-data) amount)
            })
        )
        
        ;; Record payment
        (map-set provider-payments
            {provider: provider, stacks-block-height: stacks-block-height}
            {amount: amount, processed: true}
        )
        
        (ok true)
    )
)

;; Calculate and distribute rewards
(define-public (calculate-provider-reward (provider principal))
    (let
        (
            (provider-data (unwrap! (map-get? storage-providers provider) err-not-provider))
            (storage-provided (get used provider-data))
            (reward (* storage-provided payment-rate-per-gb))
        )
        ;; Process payment
        (process-payment provider reward)
    )
)

