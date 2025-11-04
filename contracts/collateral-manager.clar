(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_LOAN_NOT_FOUND (err u201))
(define-constant ERR_COLLATERAL_EXISTS (err u202))
(define-constant ERR_INVALID_COLLATERAL (err u203))
(define-constant ERR_TRANSFER_FAILED (err u204))
(define-constant ERR_LOAN_ACTIVE (err u205))

(define-map loan-collateral
  uint
  {
    nft-contract: principal,
    nft-id: uint,
    collateral-value: uint,
    deposited-block: uint,
    released: bool
  }
)

(define-map collateral-multipliers
  principal
  uint
)

(define-data-var total-collateralized-loans uint u0)
(define-data-var total-collateral-value uint u0)

(define-public (deposit-collateral (loan-id uint) (nft-contract principal) (nft-id uint) (collateral-value uint))
  (let ((existing-collateral (map-get? loan-collateral loan-id)))
    (asserts! (is-none existing-collateral) ERR_COLLATERAL_EXISTS)
    (asserts! (> collateral-value u0) ERR_INVALID_COLLATERAL)
    
    (map-set loan-collateral loan-id {
      nft-contract: nft-contract,
      nft-id: nft-id,
      collateral-value: collateral-value,
      deposited-block: stacks-block-height,
      released: false
    })
    
    (var-set total-collateralized-loans (+ (var-get total-collateralized-loans) u1))
    (var-set total-collateral-value (+ (var-get total-collateral-value) collateral-value))
    
    (ok loan-id)
  )
)

(define-public (release-collateral (loan-id uint))
  (let ((collateral (unwrap! (map-get? loan-collateral loan-id) ERR_LOAN_NOT_FOUND)))
    (asserts! (not (get released collateral)) ERR_UNAUTHORIZED)
    
    (map-set loan-collateral loan-id (merge collateral {released: true}))
    (var-set total-collateral-value (- (var-get total-collateral-value) (get collateral-value collateral)))
    
    (ok loan-id)
  )
)

(define-read-only (calculate-collateral-bonus (collateral-value uint) (loan-amount uint))
  (let ((collateral-ratio (/ (* collateral-value u10000) loan-amount)))
    (if (>= collateral-ratio u15000)
      u5000
      (if (>= collateral-ratio u10000)
        u3000
        (if (>= collateral-ratio u7500)
          u2000
          u0
        )
      )
    )
  )
)

(define-read-only (get-collateralized-interest-rate (base-rate uint) (collateral-bonus uint))
  (if (> base-rate collateral-bonus)
    (- base-rate collateral-bonus)
    u100
  )
)

(define-read-only (get-collateral-details (loan-id uint))
  (map-get? loan-collateral loan-id)
)

(define-read-only (get-collateral-stats)
  {
    total-collateralized-loans: (var-get total-collateralized-loans),
    total-collateral-value: (var-get total-collateral-value)
  }
)
