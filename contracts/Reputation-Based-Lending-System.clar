(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INSUFFICIENT_FUNDS (err u101))
(define-constant ERR_LOAN_NOT_FOUND (err u102))
(define-constant ERR_LOAN_ALREADY_REPAID (err u103))
(define-constant ERR_LOAN_NOT_DUE (err u104))
(define-constant ERR_INVALID_AMOUNT (err u105))
(define-constant ERR_INSUFFICIENT_REPUTATION (err u106))
(define-constant ERR_LOAN_OVERDUE (err u107))
(define-constant ERR_POLICY_NOT_FOUND (err u108))
(define-constant ERR_POLICY_INACTIVE (err u109))
(define-constant ERR_INSUFFICIENT_INSURANCE_FUNDS (err u110))


(define-constant ERR_ALREADY_EXTENDED (err u111))
(define-constant ERR_EXTENSION_NOT_ALLOWED (err u112))

(define-data-var referral-reward-pool uint u0)
(define-data-var total-referral-rewards-distributed uint u0)

(define-data-var insurance-pool-balance uint u0)
(define-data-var total-premiums-collected uint u0)

(define-data-var next-loan-id uint u1)
(define-data-var total-pool-balance uint u0)

(define-data-var total-loans-issued uint u0)
(define-data-var total-defaults uint u0)
(define-data-var total-interest-collected uint u0)
(define-data-var system-start-block uint u0)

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


(define-map insurance-policies
  uint
  {
    loan-id: uint,
    borrower: principal,
    coverage-amount: uint,
    premium-paid: uint,
    active: bool,
    created-block: uint
  }
)

(define-map user-insurance-contributions
  principal
  {
    total-contributed: uint,
    contribution-count: uint,
    last-contribution: uint
  }
)


(define-public (contribute-to-insurance (amount uint))
  (let ((current-contribution (default-to {total-contributed: u0, contribution-count: u0, last-contribution: u0} 
                               (map-get? user-insurance-contributions tx-sender)))
        (current-rep (get-user-reputation tx-sender)))
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set insurance-pool-balance (+ (var-get insurance-pool-balance) amount))
    (map-set user-insurance-contributions tx-sender {
      total-contributed: (+ (get total-contributed current-contribution) amount),
      contribution-count: (+ (get contribution-count current-contribution) u1),
      last-contribution: stacks-block-height
    })
    (map-set user-reputation tx-sender (merge current-rep {
      score: (+ (get score current-rep) u5),
      last-activity: stacks-block-height
    }))
    (ok amount)
  )
)

(define-public (purchase-loan-insurance (loan-id uint))
  (let ((loan (unwrap! (map-get? active-loans loan-id) ERR_LOAN_NOT_FOUND))
        (borrower-rep (get-user-reputation tx-sender))
        (coverage-amount (get amount loan))
        (premium (calculate-insurance-premium coverage-amount (get score borrower-rep))))
    (asserts! (is-eq (get borrower loan) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (not (get repaid loan)) ERR_LOAN_ALREADY_REPAID)
    (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))
    (var-set insurance-pool-balance (+ (var-get insurance-pool-balance) premium))
    (var-set total-premiums-collected (+ (var-get total-premiums-collected) premium))
    (map-set insurance-policies loan-id {
      loan-id: loan-id,
      borrower: tx-sender,
      coverage-amount: coverage-amount,
      premium-paid: premium,
      active: true,
      created-block: stacks-block-height
    })
    (ok premium)
  )
)

(define-public (claim-insurance (loan-id uint))
  (let ((loan (unwrap! (map-get? active-loans loan-id) ERR_LOAN_NOT_FOUND))
        (policy (unwrap! (map-get? insurance-policies loan-id) ERR_POLICY_NOT_FOUND))
        (coverage-amount (get coverage-amount policy)))
    (asserts! (get repaid loan) ERR_LOAN_NOT_DUE)
    (asserts! (get active policy) ERR_POLICY_INACTIVE)
    (asserts! (> stacks-block-height (get due-block loan)) ERR_LOAN_NOT_DUE)
    (asserts! (>= (var-get insurance-pool-balance) coverage-amount) ERR_INSUFFICIENT_INSURANCE_FUNDS)
    (map-set insurance-policies loan-id (merge policy {active: false}))
    (var-set insurance-pool-balance (- (var-get insurance-pool-balance) coverage-amount))
    (var-set total-pool-balance (+ (var-get total-pool-balance) coverage-amount))
    (ok coverage-amount)
  )
)

(define-read-only (calculate-insurance-premium (coverage-amount uint) (reputation-score uint))
  (let ((base-rate (if (>= reputation-score u200) u100
                    (if (>= reputation-score u150) u200
                     (if (>= reputation-score u100) u300 u500)))))
    (/ (* coverage-amount base-rate) u10000)
  )
)

(define-read-only (get-insurance-pool-balance)
  (var-get insurance-pool-balance)
)

(define-read-only (get-insurance-policy (loan-id uint))
  (map-get? insurance-policies loan-id)
)

(define-read-only (get-user-insurance-stats (user principal))
  (default-to {total-contributed: u0, contribution-count: u0, last-contribution: u0}
              (map-get? user-insurance-contributions user))
)


(define-map user-referrals
  principal
  {
    referrer: (optional principal),
    total-referred: uint,
    active-referees: uint,
    total-earned: uint,
    last-reward: uint
  }
)

(define-map referral-earnings
  principal
  {
    pending-rewards: uint,
    lifetime-earnings: uint,
    last-claim: uint
  }
)

(define-public (register-referral (referrer principal))
  (let ((existing-referral (get referrer (default-to {referrer: none, total-referred: u0, active-referees: u0, total-earned: u0, last-reward: u0} (map-get? user-referrals tx-sender))))
        (referrer-data (default-to {referrer: none, total-referred: u0, active-referees: u0, total-earned: u0, last-reward: u0} (map-get? user-referrals referrer))))
    (asserts! (is-none existing-referral) ERR_UNAUTHORIZED)
    (asserts! (not (is-eq referrer tx-sender)) ERR_UNAUTHORIZED)
    (asserts! (> (get score (get-user-reputation referrer)) u0) ERR_INSUFFICIENT_REPUTATION)
    
    (map-set user-referrals tx-sender {
      referrer: (some referrer),
      total-referred: u0,
      active-referees: u0,
      total-earned: u0,
      last-reward: u0
    })
    
    (map-set user-referrals referrer (merge referrer-data {
      total-referred: (+ (get total-referred referrer-data) u1),
      active-referees: (+ (get active-referees referrer-data) u1)
    }))
    
    (ok referrer)
  )
)

(define-public (fund-referral-pool (amount uint))
  (begin
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set referral-reward-pool (+ (var-get referral-reward-pool) amount))
    (ok amount)
  )
)

(define-public (process-referral-reward (referee principal))
  (let ((referee-referral (default-to {referrer: none, total-referred: u0, active-referees: u0, total-earned: u0, last-reward: u0} (map-get? user-referrals referee)))
        (referrer-opt (get referrer referee-referral)))
    (match referrer-opt
      referrer-principal
      (let ((loan-id-opt (map-get? user-active-loan referee))
            (referrer-data (default-to {referrer: none, total-referred: u0, active-referees: u0, total-earned: u0, last-reward: u0} (map-get? user-referrals referrer-principal)))
            (earnings-data (default-to {pending-rewards: u0, lifetime-earnings: u0, last-claim: u0} (map-get? referral-earnings referrer-principal))))
        (match loan-id-opt
          loan-id
          (let ((loan (unwrap! (map-get? active-loans loan-id) ERR_LOAN_NOT_FOUND))
                (reward-amount (/ (get amount loan) u100)))
            (asserts! (get repaid loan) ERR_LOAN_NOT_DUE)
            
            (map-set referral-earnings referrer-principal (merge earnings-data {
              pending-rewards: (+ (get pending-rewards earnings-data) reward-amount),
              lifetime-earnings: (+ (get lifetime-earnings earnings-data) reward-amount)
            }))
            
            (map-set user-referrals referrer-principal (merge referrer-data {
              total-earned: (+ (get total-earned referrer-data) reward-amount),
              last-reward: stacks-block-height
            }))
            
            (ok reward-amount)
          )
          ERR_LOAN_NOT_FOUND
        )
      )
      ERR_LOAN_NOT_FOUND
    )
  )
)

(define-public (claim-referral-rewards)
  (let ((earnings-data (default-to {pending-rewards: u0, lifetime-earnings: u0, last-claim: u0} (map-get? referral-earnings tx-sender)))
        (pending-amount (get pending-rewards earnings-data)))
    (asserts! (> pending-amount u0) ERR_INVALID_AMOUNT)
    (asserts! (>= (var-get referral-reward-pool) pending-amount) ERR_INSUFFICIENT_FUNDS)
    
    (try! (as-contract (stx-transfer? pending-amount tx-sender tx-sender)))
    
    (map-set referral-earnings tx-sender (merge earnings-data {
      pending-rewards: u0,
      last-claim: stacks-block-height
    }))
    
    (var-set referral-reward-pool (- (var-get referral-reward-pool) pending-amount))
    (var-set total-referral-rewards-distributed (+ (var-get total-referral-rewards-distributed) pending-amount))
    
    (ok pending-amount)
  )
)

(define-read-only (get-referral-stats (user principal))
  (default-to {referrer: none, total-referred: u0, active-referees: u0, total-earned: u0, last-reward: u0}
              (map-get? user-referrals user))
)

(define-read-only (get-referral-earnings (user principal))
  (default-to {pending-rewards: u0, lifetime-earnings: u0, last-claim: u0}
              (map-get? referral-earnings user))
)

(define-read-only (get-referral-pool-balance)
  (var-get referral-reward-pool)
)


(define-map daily-analytics
  uint
  {
    loans-issued: uint,
    loans-repaid: uint,
    defaults: uint,
    volume: uint,
    interest-collected: uint,
    active-users: uint
  }
)

(define-public (initialize-analytics)
  (begin
    (var-set system-start-block stacks-block-height)
    (ok true)
  )
)

(define-private (update-daily-analytics (loans-delta uint) (repaid-delta uint) (defaults-delta uint) (volume-delta uint) (interest-delta uint))
  (let ((today (/ stacks-block-height u144))
        (current-data (default-to {loans-issued: u0, loans-repaid: u0, defaults: u0, volume: u0, interest-collected: u0, active-users: u0} 
                                  (map-get? daily-analytics today))))
    (map-set daily-analytics today {
      loans-issued: (+ (get loans-issued current-data) loans-delta),
      loans-repaid: (+ (get loans-repaid current-data) repaid-delta),
      defaults: (+ (get defaults current-data) defaults-delta),
      volume: (+ (get volume current-data) volume-delta),
      interest-collected: (+ (get interest-collected current-data) interest-delta),
      active-users: (get active-users current-data)
    })
  )
)

(define-read-only (get-platform-metrics)
  {
    total-loans-issued: (var-get total-loans-issued),
    total-defaults: (var-get total-defaults),
    total-interest-collected: (var-get total-interest-collected),
    current-pool-balance: (var-get total-pool-balance),
    insurance-pool-balance: (var-get insurance-pool-balance),
    referral-pool-balance: (var-get referral-reward-pool),
    system-uptime-blocks: (- stacks-block-height (var-get system-start-block))
  }
)

(define-read-only (get-performance-ratios)
  (let ((total-issued (var-get total-loans-issued))
        (default-count (var-get total-defaults)))
    {
      default-rate: (if (> total-issued u0) (/ (* default-count u10000) total-issued) u0),
      repayment-rate: (if (> total-issued u0) (/ (* (- total-issued default-count) u10000) total-issued) u0),
      pool-utilization: (if (> (+ (var-get total-pool-balance) (var-get total-interest-collected)) u0)
                          (/ (* (var-get total-interest-collected) u10000) 
                             (+ (var-get total-pool-balance) (var-get total-interest-collected))) u0)
    }
  )
)

(define-read-only (get-daily-analytics (day uint))
  (map-get? daily-analytics day)
)

(define-read-only (get-current-day-analytics)
  (get-daily-analytics (/ stacks-block-height u144))
)

(define-map loan-extensions
  uint
  {
    extended: bool,
    extension-blocks: uint,
    fee-paid: uint,
    extension-timestamp: uint
  }
)

(define-public (extend-loan-duration)
  (let (
    (loan-id-opt (map-get? user-active-loan tx-sender))
    (loan-id (unwrap! loan-id-opt ERR_LOAN_NOT_FOUND))
    (loan (unwrap! (map-get? active-loans loan-id) ERR_LOAN_NOT_FOUND))
    (borrower-rep (get-user-reputation tx-sender))
    (reputation-score (get score borrower-rep))
    (extension-record (default-to {extended: false, extension-blocks: u0, fee-paid: u0, extension-timestamp: u0} 
                                   (map-get? loan-extensions loan-id)))
    (extension-fee (calculate-extension-fee (get amount loan) reputation-score))
    (extension-duration (calculate-extension-duration reputation-score))
  )
    (asserts! (is-eq (get borrower loan) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (not (get repaid loan)) ERR_LOAN_ALREADY_REPAID)
    (asserts! (not (get extended extension-record)) ERR_ALREADY_EXTENDED)
    (asserts! (< stacks-block-height (get due-block loan)) ERR_LOAN_OVERDUE)
    
    (try! (stx-transfer? extension-fee tx-sender (as-contract tx-sender)))
    
    (map-set active-loans loan-id (merge loan {
      due-block: (+ (get due-block loan) extension-duration)
    }))
    
    (map-set loan-extensions loan-id {
      extended: true,
      extension-blocks: extension-duration,
      fee-paid: extension-fee,
      extension-timestamp: stacks-block-height
    })
    
    (map-set user-reputation tx-sender (merge borrower-rep {
      score: (if (>= (get score borrower-rep) u10) (- (get score borrower-rep) u10) u0),
      last-activity: stacks-block-height
    }))
    
    (var-set total-pool-balance (+ (var-get total-pool-balance) extension-fee))
    
    (ok {fee: extension-fee, new-due-block: (+ (get due-block loan) extension-duration)})
  )
)

(define-read-only (calculate-extension-fee (loan-amount uint) (reputation-score uint))
  (let ((fee-rate (if (>= reputation-score u200) u200
                   (if (>= reputation-score u150) u300
                    (if (>= reputation-score u100) u500 u800)))))
    (/ (* loan-amount fee-rate) u10000)
  )
)

(define-read-only (calculate-extension-duration (reputation-score uint))
  (if (>= reputation-score u200) u504
   (if (>= reputation-score u150) u360
    (if (>= reputation-score u100) u252 u144)))
)

(define-read-only (get-extension-details (loan-id uint))
  (map-get? loan-extensions loan-id)
)

(define-read-only (preview-extension-terms (user principal))
  (let ((loan-id-opt (map-get? user-active-loan user)))
    (match loan-id-opt
      loan-id
      (let ((loan (map-get? active-loans loan-id))
            (reputation-score (get score (get-user-reputation user))))
        (match loan
          loan-data
          (some {
            extension-fee: (calculate-extension-fee (get amount loan-data) reputation-score),
            extension-blocks: (calculate-extension-duration reputation-score),
            current-due-block: (get due-block loan-data),
            reputation-penalty: u10
          })
          none
        )
      )
      none
    )
  )
)