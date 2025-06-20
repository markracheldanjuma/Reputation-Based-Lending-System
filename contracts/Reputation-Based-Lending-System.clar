(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INSUFFICIENT_FUNDS (err u101))
(define-constant ERR_LOAN_NOT_FOUND (err u102))
(define-constant ERR_LOAN_ALREADY_REPAID (err u103))
(define-constant ERR_LOAN_NOT_DUE (err u104))
(define-constant ERR_INVALID_AMOUNT (err u105))
(define-constant ERR_INSUFFICIENT_REPUTATION (err u106))
(define-constant ERR_LOAN_OVERDUE (err u107))

(define-data-var next-loan-id uint u1)
(define-data-var total-pool-balance uint u0)

(define-map user-reputation
  principal
  {
    score: uint,
    total-borrowed: uint,
    total-repaid: uint,
    loans-completed: uint,
    dao-participation: uint,
    last-activity: uint
  }
)

(define-map active-loans
  uint
  {
    borrower: principal,
    amount: uint,
    interest-rate: uint,
    due-block: uint,
    repaid: bool,
    created-block: uint
  }
)

(define-map user-active-loan principal uint)

(define-public (deposit-to-pool (amount uint))
  (begin
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set total-pool-balance (+ (var-get total-pool-balance) amount))
    (ok amount)
  )
)

(define-public (initialize-reputation)
  (let ((existing-rep (get-user-reputation tx-sender)))
    (if (is-eq (get score existing-rep) u0)
      (begin
        (map-set user-reputation tx-sender {
          score: u100,
          total-borrowed: u0,
          total-repaid: u0,
          loans-completed: u0,
          dao-participation: u0,
          last-activity: stacks-block-height
        })
        (ok u100)
      )
      (ok (get score existing-rep))
    )
  )
)

(define-public (participate-in-dao)
  (let ((current-rep (get-user-reputation tx-sender)))
    (map-set user-reputation tx-sender (merge current-rep {
      dao-participation: (+ (get dao-participation current-rep) u1),
      score: (+ (get score current-rep) u10),
      last-activity: stacks-block-height
    }))
    (ok (+ (get score current-rep) u10))
  )
)

(define-public (request-loan (amount uint))
  (let (
    (borrower-rep (get-user-reputation tx-sender))
    (reputation-score (get score borrower-rep))
    (max-loan-amount (calculate-max-loan-amount reputation-score))
    (interest-rate (calculate-interest-rate reputation-score))
    (loan-duration (calculate-loan-duration reputation-score))
    (loan-id (var-get next-loan-id))
    (existing-loan (map-get? user-active-loan tx-sender))
  )
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (>= reputation-score u50) ERR_INSUFFICIENT_REPUTATION)
    (asserts! (<= amount max-loan-amount) ERR_INSUFFICIENT_REPUTATION)
    (asserts! (>= (var-get total-pool-balance) amount) ERR_INSUFFICIENT_FUNDS)
    (asserts! (is-none existing-loan) ERR_UNAUTHORIZED)
    
    (map-set active-loans loan-id {
      borrower: tx-sender,
      amount: amount,
      interest-rate: interest-rate,
      due-block: (+ stacks-block-height loan-duration),
      repaid: false,
      created-block: stacks-block-height
    })
    
    (map-set user-active-loan tx-sender loan-id)
    
    (map-set user-reputation tx-sender (merge borrower-rep {
      total-borrowed: (+ (get total-borrowed borrower-rep) amount),
      last-activity: stacks-block-height
    }))
    
    (var-set next-loan-id (+ loan-id u1))
    (var-set total-pool-balance (- (var-get total-pool-balance) amount))
    
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    (ok loan-id)
  )
)

(define-public (repay-loan)
  (let (
    (loan-id-opt (map-get? user-active-loan tx-sender))
    (loan-id (unwrap! loan-id-opt ERR_LOAN_NOT_FOUND))
    (loan (unwrap! (map-get? active-loans loan-id) ERR_LOAN_NOT_FOUND))
    (borrower-rep (get-user-reputation tx-sender))
    (principal-amount (get amount loan))
    (interest-amount (/ (* principal-amount (get interest-rate loan)) u10000))
    (total-repayment (+ principal-amount interest-amount))
    (is-on-time (<= stacks-block-height (get due-block loan)))
  )
    (asserts! (is-eq (get borrower loan) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (not (get repaid loan)) ERR_LOAN_ALREADY_REPAID)
    
    (try! (stx-transfer? total-repayment tx-sender (as-contract tx-sender)))
    
    (map-set active-loans loan-id (merge loan { repaid: true }))
    (map-delete user-active-loan tx-sender)
    
    (let ((reputation-bonus (if is-on-time u20 u5)))
      (map-set user-reputation tx-sender (merge borrower-rep {
        score: (+ (get score borrower-rep) reputation-bonus),
        total-repaid: (+ (get total-repaid borrower-rep) total-repayment),
        loans-completed: (+ (get loans-completed borrower-rep) u1),
        last-activity: stacks-block-height
      }))
    )
    
    (var-set total-pool-balance (+ (var-get total-pool-balance) total-repayment))
    (ok total-repayment)
  )
)

(define-public (liquidate-loan (loan-id uint))
  (let (
    (loan (unwrap! (map-get? active-loans loan-id) ERR_LOAN_NOT_FOUND))
    (borrower (get borrower loan))
    (borrower-rep (get-user-reputation borrower))
  )
    (asserts! (> stacks-block-height (get due-block loan)) ERR_LOAN_NOT_DUE)
    (asserts! (not (get repaid loan)) ERR_LOAN_ALREADY_REPAID)
    
    (map-set active-loans loan-id (merge loan { repaid: true }))
    (map-delete user-active-loan borrower)
    
    (map-set user-reputation borrower (merge borrower-rep {
      score: (if (>= (get score borrower-rep) u50) (- (get score borrower-rep) u50) u0),
      last-activity: stacks-block-height
    }))
    
    (ok loan-id)
  )
)

(define-read-only (get-user-reputation (user principal))
  (default-to {
    score: u0,
    total-borrowed: u0,
    total-repaid: u0,
    loans-completed: u0,
    dao-participation: u0,
    last-activity: u0
  } (map-get? user-reputation user))
)

(define-read-only (get-loan-details (loan-id uint))
  (map-get? active-loans loan-id)
)

(define-read-only (get-user-active-loan-id (user principal))
  (map-get? user-active-loan user)
)

(define-read-only (get-pool-balance)
  (var-get total-pool-balance)
)

(define-read-only (calculate-max-loan-amount (reputation-score uint))
  (if (>= reputation-score u200)
    u10000000
    (if (>= reputation-score u150)
      u5000000
      (if (>= reputation-score u100)
        u2000000
        u1000000
      )
    )
  )
)

(define-read-only (calculate-interest-rate (reputation-score uint))
  (if (>= reputation-score u200)
    u500
    (if (>= reputation-score u150)
      u750
      (if (>= reputation-score u100)
        u1000
        u1500
      )
    )
  )
)

(define-read-only (calculate-loan-duration (reputation-score uint))
  (if (>= reputation-score u200)
    u2016
    (if (>= reputation-score u150)
      u1512
      (if (>= reputation-score u100)
        u1008
        u504
      )
    )
  )
)

(define-read-only (get-loan-terms (user principal))
  (let ((reputation-score (get score (get-user-reputation user))))
    {
      max-amount: (calculate-max-loan-amount reputation-score),
      interest-rate: (calculate-interest-rate reputation-score),
      duration-blocks: (calculate-loan-duration reputation-score),
      reputation-score: reputation-score
    }
  )
)
