;; Dynamic IP Valuation Oracle Smart Contract
;; Manages intellectual property valuations with dynamic pricing based on market factors

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-ip-not-found (err u102))
(define-constant err-invalid-valuation (err u103))
(define-constant err-oracle-not-found (err u104))
(define-constant err-insufficient-stake (err u105))
(define-constant err-already-exists (err u106))

;; Minimum stake required for oracles (in microSTX)
(define-constant min-oracle-stake u1000000)

;; Data Variables
(define-data-var valuation-counter uint u0)
(define-data-var oracle-counter uint u0)

;; Data Maps
;; IP Asset Registry
(define-map ip-assets
  { ip-id: uint }
  {
    owner: principal,
    name: (string-ascii 100),
    ip-type: (string-ascii 50),
    current-valuation: uint,
    valuation-count: uint,
    active: bool,
    created-at: uint
  }
)

;; Valuation History
(define-map valuations
  { valuation-id: uint }
  {
    ip-id: uint,
    oracle: principal,
    value: uint,
    confidence-score: uint,
    market-factor: uint,
    utility-score: uint,
    timestamp: uint,
    rationale: (string-ascii 200)
  }
)

;; Oracle Registry
(define-map oracles
  { oracle-address: principal }
  {
    oracle-id: uint,
    name: (string-ascii 100),
    reputation-score: uint,
    total-valuations: uint,
    stake-amount: uint,
    active: bool,
    registered-at: uint
  }
)

;; Oracle Stake Holdings
(define-map oracle-stakes
  { oracle-address: principal }
  { staked: uint }
)

;; IP to Latest Valuation mapping
(define-map ip-latest-valuation
  { ip-id: uint }
  { valuation-id: uint }
)

;; Read-only functions
(define-read-only (get-ip-asset (ip-id uint))
  (map-get? ip-assets { ip-id: ip-id })
)

(define-read-only (get-valuation (valuation-id uint))
  (map-get? valuations { valuation-id: valuation-id })
)

(define-read-only (get-oracle (oracle-address principal))
  (map-get? oracles { oracle-address: oracle-address })
)

(define-read-only (get-oracle-stake (oracle-address principal))
  (default-to { staked: u0 } (map-get? oracle-stakes { oracle-address: oracle-address }))
)

(define-read-only (get-latest-valuation (ip-id uint))
  (match (map-get? ip-latest-valuation { ip-id: ip-id })
    latest-val (map-get? valuations { valuation-id: (get valuation-id latest-val) })
    none
  )
)

(define-read-only (get-ip-current-value (ip-id uint))
  (match (get-ip-asset ip-id)
    ip-data (ok (get current-valuation ip-data))
    (err err-ip-not-found)
  )
)

(define-read-only (calculate-weighted-valuation (base-value uint) (market-factor uint) (utility-score uint))
  (let
    (
      (market-weight (/ (* base-value market-factor) u100))
      (utility-weight (/ (* base-value utility-score) u100))
      (final-value (/ (+ market-weight utility-weight) u2))
    )
    (ok final-value)
  )
)

;; Public functions
;; Register a new IP asset
(define-public (register-ip-asset (name (string-ascii 100)) (ip-type (string-ascii 50)) (initial-valuation uint))
  (let
    (
      (ip-id (+ (var-get valuation-counter) u1))
      (current-time (default-to u0 (get-stacks-block-info? time u0)))
    )
    (asserts! (> initial-valuation u0) err-invalid-valuation)
    (map-set ip-assets
      { ip-id: ip-id }
      {
        owner: tx-sender,
        name: name,
        ip-type: ip-type,
        current-valuation: initial-valuation,
        valuation-count: u0,
        active: true,
        created-at: current-time
      }
    )
    (var-set valuation-counter ip-id)
    (ok ip-id)
  )
)

;; Register as an oracle
(define-public (register-oracle (oracle-name (string-ascii 100)) (stake-amount uint))
  (let
    (
      (oracle-id (+ (var-get oracle-counter) u1))
      (current-time (default-to u0 (get-stacks-block-info? time u0)))
    )
    (asserts! (is-none (map-get? oracles { oracle-address: tx-sender })) err-already-exists)
    (asserts! (>= stake-amount min-oracle-stake) err-insufficient-stake)
    
    ;; Record stake
    (map-set oracle-stakes
      { oracle-address: tx-sender }
      { staked: stake-amount }
    )
    
    ;; Register oracle
    (map-set oracles
      { oracle-address: tx-sender }
      {
        oracle-id: oracle-id,
        name: oracle-name,
        reputation-score: u100,
        total-valuations: u0,
        stake-amount: stake-amount,
        active: true,
        registered-at: current-time
      }
    )
    (var-set oracle-counter oracle-id)
    (ok oracle-id)
  )
)

;; Submit a valuation
(define-public (submit-valuation 
    (ip-id uint) 
    (value uint) 
    (confidence-score uint) 
    (market-factor uint) 
    (utility-score uint)
    (rationale (string-ascii 200)))
  (let
    (
      (valuation-id (+ (var-get valuation-counter) u1))
      (current-time (default-to u0 (get-stacks-block-info? time u0)))
      (oracle-data (unwrap! (map-get? oracles { oracle-address: tx-sender }) err-oracle-not-found))
      (ip-data (unwrap! (map-get? ip-assets { ip-id: ip-id }) err-ip-not-found))
    )
    (asserts! (get active oracle-data) err-not-authorized)
    (asserts! (get active ip-data) err-ip-not-found)
    (asserts! (> value u0) err-invalid-valuation)
    (asserts! (<= confidence-score u100) err-invalid-valuation)
    
    ;; Calculate weighted valuation
    (let
      (
        (weighted-val (unwrap-panic (calculate-weighted-valuation value market-factor utility-score)))
      )
      
      ;; Store valuation
      (map-set valuations
        { valuation-id: valuation-id }
        {
          ip-id: ip-id,
          oracle: tx-sender,
          value: value,
          confidence-score: confidence-score,
          market-factor: market-factor,
          utility-score: utility-score,
          timestamp: current-time,
          rationale: rationale
        }
      )
      
      ;; Update latest valuation reference
      (map-set ip-latest-valuation
        { ip-id: ip-id }
        { valuation-id: valuation-id }
      )
      
      ;; Update IP asset
      (map-set ip-assets
        { ip-id: ip-id }
        (merge ip-data {
          current-valuation: weighted-val,
          valuation-count: (+ (get valuation-count ip-data) u1)
        })
      )
      
      ;; Update oracle stats
      (let
        (
          (new-reputation (+ (get reputation-score oracle-data) u1))
          (capped-reputation (if (> new-reputation u1000) u1000 new-reputation))
        )
        (map-set oracles
          { oracle-address: tx-sender }
          (merge oracle-data {
            total-valuations: (+ (get total-valuations oracle-data) u1),
            reputation-score: capped-reputation
          })
        )
      )
      
      (var-set valuation-counter valuation-id)
      (ok valuation-id)
    )
  )
)

;; Update oracle reputation (owner only)
(define-public (update-oracle-reputation (oracle-address principal) (new-score uint))
  (let
    (
      (oracle-data (unwrap! (map-get? oracles { oracle-address: oracle-address }) err-oracle-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set oracles
      { oracle-address: oracle-address }
      (merge oracle-data { reputation-score: new-score })
    )
    (ok true)
  )
)

;; Deactivate IP asset (owner only)
(define-public (deactivate-ip-asset (ip-id uint))
  (let
    (
      (ip-data (unwrap! (map-get? ip-assets { ip-id: ip-id }) err-ip-not-found))
    )
    (asserts! (is-eq tx-sender (get owner ip-data)) err-not-authorized)
    (map-set ip-assets
      { ip-id: ip-id }
      (merge ip-data { active: false })
    )
    (ok true)
  )
)

;; Deactivate oracle
(define-public (deactivate-oracle)
  (let
    (
      (oracle-data (unwrap! (map-get? oracles { oracle-address: tx-sender }) err-oracle-not-found))
    )
    (map-set oracles
      { oracle-address: tx-sender }
      (merge oracle-data { active: false })
    )
    (ok true)
  )
)