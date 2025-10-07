;; compliance-incentives
;; Smart contract for managing compliance incentives and reputation scoring

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u500))
(define-constant ERR_NOT_FOUND (err u501))
(define-constant ERR_INVALID_PARAMETERS (err u502))
(define-constant ERR_INSUFFICIENT_FUNDS (err u503))

;; data maps
(define-map supplier-scores
  { supplier: principal }
  {
    compliance-score: uint,
    total-harvests: uint,
    verified-harvests: uint,
    violations: uint,
    reputation-level: (string-ascii 20),
    last-updated: uint
  }
)

(define-map reward-pool
  { period: uint }
  {
    total-rewards: uint,
    distributed: uint,
    participants: uint,
    period-start: uint,
    period-end: uint
  }
)

(define-map incentive-claims
  { claim-id: uint }
  {
    supplier: principal,
    period: uint,
    reward-amount: uint,
    claimed-at: uint,
    verified: bool
  }
)

(define-data-var next-claim-id uint u1)
(define-data-var current-period uint u1)
(define-data-var total-pool-balance uint u0)

;; private functions
(define-private (calculate-compliance-score (verified uint) (total uint) (violations uint))
  (if (is-eq total u0)
    u0
    (let (
      (success-rate (/ (* verified u100) total))
      (violation-penalty (* violations u5))
    )
      (if (>= success-rate violation-penalty)
        (- success-rate violation-penalty)
        u0
      )
    )
  )
)

(define-private (determine-reputation-level (score uint))
  (if (>= score u90)
    "platinum"
    (if (>= score u80)
      "gold"
      (if (>= score u70)
        "silver"
        (if (>= score u60)
          "bronze"
          "standard"
        )
      )
    )
  )
)

;; public functions
(define-public (register-supplier (supplier principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (ok (map-set supplier-scores
      { supplier: supplier }
      {
        compliance-score: u0,
        total-harvests: u0,
        verified-harvests: u0,
        violations: u0,
        reputation-level: "standard",
        last-updated: block-height
      }
    ))
  )
)

(define-public (record-harvest-compliance (supplier principal) (verified bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (match (map-get? supplier-scores { supplier: supplier })
      current-score (
        let (
          (new-total (+ (get total-harvests current-score) u1))
          (new-verified (if verified 
                         (+ (get verified-harvests current-score) u1)
                         (get verified-harvests current-score)
                       ))
          (violations (get violations current-score))
          (new-score (calculate-compliance-score new-verified new-total violations))
          (new-level (determine-reputation-level new-score))
        )
          (ok (map-set supplier-scores
            { supplier: supplier }
            {
              compliance-score: new-score,
              total-harvests: new-total,
              verified-harvests: new-verified,
              violations: violations,
              reputation-level: new-level,
              last-updated: block-height
            }
          ))
        )
      )
      ERR_NOT_FOUND
    )
  )
)

(define-public (record-violation (supplier principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (match (map-get? supplier-scores { supplier: supplier })
      current-score (
        let (
          (new-violations (+ (get violations current-score) u1))
          (total (get total-harvests current-score))
          (verified (get verified-harvests current-score))
          (new-score (calculate-compliance-score verified total new-violations))
          (new-level (determine-reputation-level new-score))
        )
          (ok (map-set supplier-scores
            { supplier: supplier }
            {
              compliance-score: new-score,
              total-harvests: total,
              verified-harvests: verified,
              violations: new-violations,
              reputation-level: new-level,
              last-updated: block-height
            }
          ))
        )
      )
      ERR_NOT_FOUND
    )
  )
)

(define-public (fund-reward-pool (amount uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (> amount u0) ERR_INVALID_PARAMETERS)
    (var-set total-pool-balance (+ (var-get total-pool-balance) amount))
    (ok amount)
  )
)

(define-public (claim-incentive (period uint))
  (let (
    (claim-id (var-get next-claim-id))
  )
    (begin
      (match (map-get? supplier-scores { supplier: tx-sender })
        score (
          let (
            (reward-amount (/ (get compliance-score score) u10))
          )
            (begin
              (asserts! (>= (var-get total-pool-balance) reward-amount) ERR_INSUFFICIENT_FUNDS)
              (asserts! (>= (get compliance-score score) u70) ERR_UNAUTHORIZED)
              (map-set incentive-claims
                { claim-id: claim-id }
                {
                  supplier: tx-sender,
                  period: period,
                  reward-amount: reward-amount,
                  claimed-at: block-height,
                  verified: false
                }
              )
              (var-set next-claim-id (+ claim-id u1))
              (var-set total-pool-balance (- (var-get total-pool-balance) reward-amount))
              (ok claim-id)
            )
          )
        )
        ERR_NOT_FOUND
      )
    )
  )
)

;; read-only functions
(define-read-only (get-supplier-score (supplier principal))
  (map-get? supplier-scores { supplier: supplier })
)

(define-read-only (get-reward-pool-info (period uint))
  (map-get? reward-pool { period: period })
)

(define-read-only (get-incentive-claim (claim-id uint))
  (map-get? incentive-claims { claim-id: claim-id })
)

(define-read-only (check-eligibility (supplier principal))
  (match (map-get? supplier-scores { supplier: supplier })
    score (
      {
        eligible: (>= (get compliance-score score) u70),
        score: (get compliance-score score),
        level: (get reputation-level score)
      }
    )
    { eligible: false, score: u0, level: "unknown" }
  )
)

