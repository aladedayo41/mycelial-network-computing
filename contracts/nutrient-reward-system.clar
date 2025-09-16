;; nutrient-reward-system Smart Contract
;; Distributes computational rewards based on network contribution and efficiency metrics

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_INPUT (err u101))
(define-constant ERR_NOT_FOUND (err u102))
(define-constant ERR_ALREADY_EXISTS (err u103))
(define-constant ERR_INSUFFICIENT_BALANCE (err u104))
(define-constant ERR_CONTRACT_PAUSED (err u105))
(define-constant ERR_INSUFFICIENT_REWARDS (err u106))

;; Data Variables
(define-data-var contract-paused bool false)
(define-data-var total-rewards-distributed uint u0)
(define-data-var admin principal tx-sender)
(define-data-var reward-pool uint u1000000)
(define-data-var base-reward-rate uint u10)

;; Data Maps
(define-map contributor-metrics 
    principal
    {
        total-contributions: uint,
        efficiency-score: uint,
        last-activity: uint,
        reward-balance: uint,
        network-growth-factor: uint
    }
)

(define-map reward-distributions
    uint
    {
        id: uint,
        recipient: principal,
        amount: uint,
        distribution-type: (string-ascii 20),
        timestamp: uint,
        performance-metrics: (string-utf8 256)
    }
)

(define-map node-contributions
    (string-ascii 64)
    {
        node-id: (string-ascii 64),
        owner: principal,
        computational-work: uint,
        network-maintenance: uint,
        discovery-efficiency: uint,
        uptime-score: uint
    }
)

;; Private Functions
(define-private (is-admin (user principal))
    (is-eq user (var-get admin))
)

(define-private (is-contributor (user principal))
    (is-some (map-get? contributor-metrics user))
)

(define-private (calculate-reward-amount (contribution-score uint) (efficiency uint))
    (let (
        (base-amount (* (var-get base-reward-rate) contribution-score))
        (efficiency-bonus (/ (* base-amount efficiency) u100))
    )
        (+ base-amount efficiency-bonus)
    )
)

(define-private (update-network-growth (contributor principal) (contribution uint))
    (let (
        (current-metrics (default-to 
            {total-contributions: u0, efficiency-score: u50, last-activity: u0, reward-balance: u0, network-growth-factor: u1}
            (map-get? contributor-metrics contributor)
        ))
        (new-growth-factor (+ (get network-growth-factor current-metrics) u1))
    )
        (map-set contributor-metrics contributor
            (merge current-metrics {network-growth-factor: new-growth-factor}))
        (ok new-growth-factor)
    )
)

(define-private (decay-inactive-nodes (contributor principal))
    (let (
        (metrics (unwrap! (map-get? contributor-metrics contributor) ERR_NOT_FOUND))
        (blocks-since-activity (- block-height (get last-activity metrics)))
    )
        (if (> blocks-since-activity u1000)
            (let (
                (decay-factor (/ blocks-since-activity u1000))
                (new-efficiency (max u10 (- (get efficiency-score metrics) decay-factor)))
            )
                (map-set contributor-metrics contributor
                    (merge metrics {efficiency-score: new-efficiency}))
                (ok new-efficiency)
            )
            (ok (get efficiency-score metrics))
        )
    )
)

;; Read-Only Functions
(define-read-only (get-contract-info)
    (ok {
        admin: (var-get admin),
        paused: (var-get contract-paused),
        total-rewards-distributed: (var-get total-rewards-distributed),
        reward-pool: (var-get reward-pool),
        base-reward-rate: (var-get base-reward-rate),
        contract-name: "nutrient-reward-system"
    })
)

(define-read-only (get-contributor-metrics (contributor principal))
    (match (map-get? contributor-metrics contributor)
        metrics (ok metrics)
        ERR_NOT_FOUND
    )
)

(define-read-only (get-node-contributions (node-id (string-ascii 64)))
    (match (map-get? node-contributions node-id)
        contributions (ok contributions)
        ERR_NOT_FOUND
    )
)

(define-read-only (calculate-potential-reward (contributor principal))
    (match (map-get? contributor-metrics contributor)
        metrics
            (let (
                (contribution-score (get total-contributions metrics))
                (efficiency (get efficiency-score metrics))
                (growth-bonus (* (get network-growth-factor metrics) u5))
            )
                (ok (+ (calculate-reward-amount contribution-score efficiency) growth-bonus))
            )
        (ok u0)
    )
)

;; Public Functions
(define-public (initialize (new-admin principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (var-set admin new-admin)
        (var-set contract-paused false)
        (var-set total-rewards-distributed u0)
        (var-set reward-pool u1000000)
        (var-set base-reward-rate u10)
        (ok true)
    )
)

(define-public (pause-contract)
    (begin
        (asserts! (is-admin tx-sender) ERR_UNAUTHORIZED)
        (var-set contract-paused true)
        (ok true)
    )
)

(define-public (register-contributor (contributor principal) (initial-efficiency uint))
    (begin
        (asserts! (is-admin tx-sender) ERR_UNAUTHORIZED)
        (asserts! (not (var-get contract-paused)) ERR_CONTRACT_PAUSED)
        (asserts! (and (> initial-efficiency u0) (<= initial-efficiency u100)) ERR_INVALID_INPUT)
        
        (map-set contributor-metrics contributor {
            total-contributions: u0,
            efficiency-score: initial-efficiency,
            last-activity: block-height,
            reward-balance: u0,
            network-growth-factor: u1
        })
        
        (ok true)
    )
)

(define-public (record-contribution (node-id (string-ascii 64)) (computational-work uint) (network-maintenance uint))
    (begin
        (asserts! (not (var-get contract-paused)) ERR_CONTRACT_PAUSED)
        (asserts! (> computational-work u0) ERR_INVALID_INPUT)
        
        (map-set node-contributions node-id {
            node-id: node-id,
            owner: tx-sender,
            computational-work: computational-work,
            network-maintenance: network-maintenance,
            discovery-efficiency: u75,
            uptime-score: u90
        })
        
        ;; Update contributor metrics
        (let (
            (current-metrics (default-to 
                {total-contributions: u0, efficiency-score: u50, last-activity: u0, reward-balance: u0, network-growth-factor: u1}
                (map-get? contributor-metrics tx-sender)
            ))
        )
            (map-set contributor-metrics tx-sender
                (merge current-metrics {
                    total-contributions: (+ (get total-contributions current-metrics) computational-work),
                    last-activity: block-height
                }))
        )
        
        (update-network-growth tx-sender computational-work)
    )
)

(define-public (distribute-rewards (recipient principal) (distribution-type (string-ascii 20)))
    (let (
        (metrics (unwrap! (map-get? contributor-metrics recipient) ERR_NOT_FOUND))
        (reward-amount (unwrap! (calculate-potential-reward recipient) ERR_INVALID_INPUT))
        (distribution-id (+ (var-get total-rewards-distributed) u1))
    )
        (asserts! (is-admin tx-sender) ERR_UNAUTHORIZED)
        (asserts! (not (var-get contract-paused)) ERR_CONTRACT_PAUSED)
        (asserts! (> reward-amount u0) ERR_INVALID_INPUT)
        (asserts! (<= reward-amount (var-get reward-pool)) ERR_INSUFFICIENT_REWARDS)
        
        ;; Record distribution
        (map-set reward-distributions distribution-id {
            id: distribution-id,
            recipient: recipient,
            amount: reward-amount,
            distribution-type: distribution-type,
            timestamp: block-height,
            performance-metrics: "high-performance"
        })
        
        ;; Update recipient balance
        (map-set contributor-metrics recipient
            (merge metrics {reward-balance: (+ (get reward-balance metrics) reward-amount)}))
        
        ;; Update contract state
        (var-set reward-pool (- (var-get reward-pool) reward-amount))
        (var-set total-rewards-distributed (+ (var-get total-rewards-distributed) u1))
        
        (ok {
            distribution-id: distribution-id,
            recipient: recipient,
            amount: reward-amount,
            timestamp: block-height
        })
    )
)

(define-public (claim-rewards (amount uint))
    (let (
        (metrics (unwrap! (map-get? contributor-metrics tx-sender) ERR_NOT_FOUND))
        (available-balance (get reward-balance metrics))
    )
        (asserts! (not (var-get contract-paused)) ERR_CONTRACT_PAUSED)
        (asserts! (> amount u0) ERR_INVALID_INPUT)
        (asserts! (<= amount available-balance) ERR_INSUFFICIENT_BALANCE)
        
        (map-set contributor-metrics tx-sender
            (merge metrics {reward-balance: (- available-balance amount)}))
        
        (ok {
            claimed-amount: amount,
            remaining-balance: (- available-balance amount),
            timestamp: block-height
        })
    )
)

(define-public (expand-network (new-node-capacity uint))
    (begin
        (asserts! (is-admin tx-sender) ERR_UNAUTHORIZED)
        (asserts! (not (var-get contract-paused)) ERR_CONTRACT_PAUSED)
        (asserts! (> new-node-capacity u0) ERR_INVALID_INPUT)
        
        ;; Add to reward pool for network expansion incentive
        (var-set reward-pool (+ (var-get reward-pool) (* new-node-capacity u100)))
        
        (ok {
            expansion-successful: true,
            new-capacity: new-node-capacity,
            reward-pool-increase: (* new-node-capacity u100),
            timestamp: block-height
        })
    )
)

(define-public (implement-decay-mechanism)
    (begin
        (asserts! (is-admin tx-sender) ERR_UNAUTHORIZED)
        (asserts! (not (var-get contract-paused)) ERR_CONTRACT_PAUSED)
        
        ;; This would iterate through all contributors in a real implementation
        ;; Simplified for demonstration
        (decay-inactive-nodes tx-sender)
    )
)
