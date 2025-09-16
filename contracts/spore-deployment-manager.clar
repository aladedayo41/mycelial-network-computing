;; spore-deployment-manager Smart Contract
;; Manages the deployment and replication of computational tasks across network nodes

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_INPUT (err u101))
(define-constant ERR_NOT_FOUND (err u102))
(define-constant ERR_ALREADY_EXISTS (err u103))
(define-constant ERR_INSUFFICIENT_BALANCE (err u104))
(define-constant ERR_CONTRACT_PAUSED (err u105))
(define-constant ERR_NODE_UNAVAILABLE (err u106))

;; Data Variables
(define-data-var contract-paused bool false)
(define-data-var total-deployments uint u0)
(define-data-var admin principal tx-sender)
(define-data-var network-health uint u100)

;; Data Maps
(define-map deployments 
    uint 
    {
        id: uint,
        deployer: principal,
        timestamp: uint,
        status: (string-ascii 20),
        task-data: (string-utf8 256),
        target-nodes: (list 10 (string-ascii 64)),
        replication-factor: uint
    }
)

(define-map network-nodes 
    (string-ascii 64)
    {
        node-id: (string-ascii 64),
        capacity: uint,
        current-load: uint,
        active: bool,
        registered-at: uint,
        performance-score: uint
    }
)

(define-map node-permissions 
    principal 
    {
        role: (string-ascii 20),
        active: bool,
        granted-at: uint,
        node-id: (string-ascii 64)
    }
)

;; Private Functions
(define-private (is-admin (user principal))
    (is-eq user (var-get admin))
)

(define-private (is-node-operator (user principal))
    (or 
        (is-admin user)
        (match (map-get? node-permissions user)
            permission (get active permission)
            false
        )
    )
)

(define-private (increment-deployments)
    (let ((current (var-get total-deployments)))
        (var-set total-deployments (+ current u1))
        (ok (+ current u1))
    )
)

(define-private (validate-task-data (data (string-utf8 256)))
    (and 
        (> (len data) u0)
        (< (len data) u257)
    )
)

(define-private (generate-deployment-id)
    (+ (var-get total-deployments) u1)
)

(define-private (calculate-optimal-nodes (task-size uint))
    (if (> task-size u1000)
        u5
        (if (> task-size u500)
            u3
            u2
        )
    )
)

;; Read-Only Functions
(define-read-only (get-contract-info)
    (ok {
        admin: (var-get admin),
        paused: (var-get contract-paused),
        total-deployments: (var-get total-deployments),
        network-health: (var-get network-health),
        contract-name: "spore-deployment-manager"
    })
)

(define-read-only (get-deployment (deployment-id uint))
    (match (map-get? deployments deployment-id)
        deployment (ok deployment)
        ERR_NOT_FOUND
    )
)

(define-read-only (get-node-info (node-id (string-ascii 64)))
    (match (map-get? network-nodes node-id)
        node (ok node)
        ERR_NOT_FOUND
    )
)

(define-read-only (get-network-capacity)
    (ok {
        total-nodes: u10,
        active-nodes: u8,
        average-load: u65,
        health-score: (var-get network-health)
    })
)

;; Public Functions
(define-public (initialize (new-admin principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (var-set admin new-admin)
        (var-set contract-paused false)
        (var-set total-deployments u0)
        (var-set network-health u100)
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

(define-public (register-node (node-id (string-ascii 64)) (capacity uint))
    (begin
        (asserts! (is-admin tx-sender) ERR_UNAUTHORIZED)
        (asserts! (not (var-get contract-paused)) ERR_CONTRACT_PAUSED)
        (asserts! (> capacity u0) ERR_INVALID_INPUT)
        
        (map-set network-nodes node-id {
            node-id: node-id,
            capacity: capacity,
            current-load: u0,
            active: true,
            registered-at: block-height,
            performance-score: u100
        })
        
        (ok true)
    )
)

(define-public (grant-node-permission (user principal) (role (string-ascii 20)) (node-id (string-ascii 64)))
    (begin
        (asserts! (is-admin tx-sender) ERR_UNAUTHORIZED)
        (asserts! (not (var-get contract-paused)) ERR_CONTRACT_PAUSED)
        (map-set node-permissions user {
            role: role,
            active: true,
            granted-at: block-height,
            node-id: node-id
        })
        (ok true)
    )
)

(define-public (deploy-task (task-data (string-utf8 256)) (replication-factor uint))
    (let (
        (deployment-id (generate-deployment-id))
        (optimal-nodes (calculate-optimal-nodes (len task-data)))
    )
        (asserts! (not (var-get contract-paused)) ERR_CONTRACT_PAUSED)
        (asserts! (is-node-operator tx-sender) ERR_UNAUTHORIZED)
        (asserts! (validate-task-data task-data) ERR_INVALID_INPUT)
        (asserts! (and (> replication-factor u0) (<= replication-factor u10)) ERR_INVALID_INPUT)
        
        (map-set deployments deployment-id {
            id: deployment-id,
            deployer: tx-sender,
            timestamp: block-height,
            status: "deploying",
            task-data: task-data,
            target-nodes: (list "node-1" "node-2"),
            replication-factor: replication-factor
        })
        
        (increment-deployments)
    )
)

(define-public (update-deployment-status (deployment-id uint) (new-status (string-ascii 20)))
    (let (
        (deployment (unwrap! (map-get? deployments deployment-id) ERR_NOT_FOUND))
    )
        (asserts! (not (var-get contract-paused)) ERR_CONTRACT_PAUSED)
        (asserts! (is-node-operator tx-sender) ERR_UNAUTHORIZED)
        
        (map-set deployments deployment-id (merge deployment {status: new-status}))
        (ok true)
    )
)

(define-public (update-node-load (node-id (string-ascii 64)) (new-load uint))
    (let (
        (node (unwrap! (map-get? network-nodes node-id) ERR_NOT_FOUND))
    )
        (asserts! (not (var-get contract-paused)) ERR_CONTRACT_PAUSED)
        (asserts! (is-node-operator tx-sender) ERR_UNAUTHORIZED)
        (asserts! (<= new-load (get capacity node)) ERR_INVALID_INPUT)
        
        (map-set network-nodes node-id (merge node {current-load: new-load}))
        (ok true)
    )
)

(define-public (replicate-deployment (deployment-id uint) (target-node (string-ascii 64)))
    (let (
        (deployment (unwrap! (map-get? deployments deployment-id) ERR_NOT_FOUND))
        (node (unwrap! (map-get? network-nodes target-node) ERR_NOT_FOUND))
    )
        (asserts! (not (var-get contract-paused)) ERR_CONTRACT_PAUSED)
        (asserts! (is-node-operator tx-sender) ERR_UNAUTHORIZED)
        (asserts! (get active node) ERR_NODE_UNAVAILABLE)
        
        (map-set deployments deployment-id 
            (merge deployment {status: "replicated"}))
            
        (ok {
            deployment-id: deployment-id,
            target-node: target-node,
            status: "replicated",
            timestamp: block-height
        })
    )
)

(define-public (optimize-network-topology)
    (begin
        (asserts! (is-admin tx-sender) ERR_UNAUTHORIZED)
        (asserts! (not (var-get contract-paused)) ERR_CONTRACT_PAUSED)
        
        ;; Simplified optimization - in real implementation would be more complex
        (var-set network-health (+ (var-get network-health) u5))
        
        (ok {
            optimization-completed: true,
            new-health-score: (var-get network-health),
            timestamp: block-height
        })
    )
)
