;; NFT-Backed Microcredit Contract
;; A decentralized lending platform where users can borrow STX against their NFT collateral

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-LOAN-NOT-FOUND (err u101))
(define-constant ERR-LOAN-ALREADY-EXISTS (err u102))
(define-constant ERR-INSUFFICIENT-COLLATERAL (err u103))
(define-constant ERR-LOAN-EXPIRED (err u104))
(define-constant ERR-LOAN-NOT-EXPIRED (err u105))
(define-constant ERR-INVALID-AMOUNT (err u106))
(define-constant ERR-REPAYMENT-FAILED (err u107))
(define-constant ERR-NFT-TRANSFER-FAILED (err u108))
(define-constant ERR-ALREADY-LIQUIDATED (err u109))
(define-constant ERR-INVALID-DURATION (err u110))

;; Maximum loan duration in blocks (approximately 30 days)
(define-constant MAX-LOAN-DURATION u4320)
;; Minimum loan duration in blocks (approximately 1 day)
(define-constant MIN-LOAN-DURATION u144)
;; Interest rate basis points (5% = 500 basis points)
(define-constant INTEREST-RATE u500)
;; Liquidation threshold (150% collateral ratio)
(define-constant LIQUIDATION-THRESHOLD u150)
;; Platform fee basis points (1% = 100 basis points)
(define-constant PLATFORM-FEE u100)

;; Data Variables
(define-data-var next-loan-id uint u1)
(define-data-var total-loans-count uint u0)
(define-data-var total-stx-lent uint u0)
(define-data-var platform-treasury uint u0)

;; Data Maps
;; Loan structure
(define-map loans
  { loan-id: uint }
  {
    borrower: principal,
    nft-contract: principal,
    nft-token-id: uint,
    loan-amount: uint,
    collateral-value: uint,
    interest-amount: uint,
    total-repayment: uint,
    start-block: uint,
    duration-blocks: uint,
    is-active: bool,
    is-liquidated: bool
  }
)

;; NFT collateral registry
(define-map nft-collateral
  { nft-contract: principal, token-id: uint }
  { loan-id: uint, is-locked: bool }
)

;; User loan tracking
(define-map user-loans
  { user: principal }
  { loan-ids: (list 50 uint), active-count: uint }
)

;; NFT valuation (simplified - in production would use oracle)
(define-map nft-values
  { nft-contract: principal }
  { floor-price: uint, last-updated: uint }
)

;; Lender pool (for future implementation)
(define-map lender-deposits
  { lender: principal }
  { amount: uint, earned-interest: uint }
)

;; Private Functions

;; Calculate interest amount based on loan amount and duration
(define-private (calculate-interest (loan-amount uint) (duration-blocks uint))
  (let
    (
      (annual-interest (/ (* loan-amount INTEREST-RATE) u10000))
      (daily-interest (/ annual-interest u365))
      (loan-days (/ duration-blocks u144))
    )
    (* daily-interest loan-days)
  )
)

;; Calculate platform fee
(define-private (calculate-platform-fee (amount uint))
  (/ (* amount PLATFORM-FEE) u10000)
)

;; Check if loan is expired
(define-private (is-loan-expired (loan-id uint))
  (match (map-get? loans { loan-id: loan-id })
    loan-data
    (let
      (
        (end-block (+ (get start-block loan-data) (get duration-blocks loan-data)))
      )
      (>= stacks-block-height end-block)
    )
    false
  )
)

;; Validate NFT ownership (simplified - assumes standard SIP-009)
(define-private (verify-nft-ownership (nft-contract principal) (token-id uint) (owner principal))
  ;; In a real implementation, this would call the NFT contract's owner function
  ;; For now, we'll assume ownership is valid
  true
)

;; Update user loan list
(define-private (add-loan-to-user (user principal) (loan-id uint))
  (let
    (
      (current-data (default-to { loan-ids: (list), active-count: u0 } 
                                (map-get? user-loans { user: user })))
      (new-loan-ids (unwrap-panic (as-max-len? 
                                  (append (get loan-ids current-data) loan-id) 
                                  u50)))
    )
    (map-set user-loans
      { user: user }
      {
        loan-ids: new-loan-ids,
        active-count: (+ (get active-count current-data) u1)
      }
    )
  )
)

;; Remove loan from user list (when repaid or liquidated)
(define-private (update-user-loan-status (user principal))
  (let
    (
      (current-data (unwrap-panic (map-get? user-loans { user: user })))
    )
    (map-set user-loans
      { user: user }
      {
        loan-ids: (get loan-ids current-data),
        active-count: (- (get active-count current-data) u1)
      }
    )
  )
)

;; Public Functions

;; Set NFT floor price (contract owner only - in production would use oracle)
(define-public (set-nft-floor-price (nft-contract principal) (floor-price uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> floor-price u0) ERR-INVALID-AMOUNT)
    (ok (map-set nft-values
      { nft-contract: nft-contract }
      { floor-price: floor-price, last-updated: stacks-block-height }
    ))
  )
)

;; Create a loan request
(define-public (create-loan (nft-contract principal) 
                           (nft-token-id uint) 
                           (requested-amount uint) 
                           (duration-blocks uint))
  (let
    (
      (loan-id (var-get next-loan-id))
      (nft-value-data (unwrap! (map-get? nft-values { nft-contract: nft-contract }) ERR-INSUFFICIENT-COLLATERAL))
      (collateral-value (get floor-price nft-value-data))
      (max-loan-amount (/ (* collateral-value u100) LIQUIDATION-THRESHOLD))
      (interest-amount (calculate-interest requested-amount duration-blocks))
      (platform-fee (calculate-platform-fee requested-amount))
      (total-repayment (+ requested-amount interest-amount))
    )
    ;; Validation checks
    (asserts! (> requested-amount u0) ERR-INVALID-AMOUNT)
    (asserts! (<= requested-amount max-loan-amount) ERR-INSUFFICIENT-COLLATERAL)
    (asserts! (and (>= duration-blocks MIN-LOAN-DURATION) (<= duration-blocks MAX-LOAN-DURATION)) ERR-INVALID-DURATION)
    (asserts! (verify-nft-ownership nft-contract nft-token-id tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? nft-collateral { nft-contract: nft-contract, token-id: nft-token-id })) ERR-LOAN-ALREADY-EXISTS)
    
    ;; Lock the NFT as collateral
    (map-set nft-collateral
      { nft-contract: nft-contract, token-id: nft-token-id }
      { loan-id: loan-id, is-locked: true }
    )
    
    ;; Create the loan record
    (map-set loans
      { loan-id: loan-id }
      {
        borrower: tx-sender,
        nft-contract: nft-contract,
        nft-token-id: nft-token-id,
        loan-amount: requested-amount,
        collateral-value: collateral-value,
        interest-amount: interest-amount,
        total-repayment: total-repayment,
        start-block: stacks-block-height,
        duration-blocks: duration-blocks,
        is-active: true,
        is-liquidated: false
      }
    )
    
    ;; Update tracking variables
    (var-set next-loan-id (+ loan-id u1))
    (var-set total-loans-count (+ (var-get total-loans-count) u1))
    (var-set total-stx-lent (+ (var-get total-stx-lent) requested-amount))
    (var-set platform-treasury (+ (var-get platform-treasury) platform-fee))
    
    ;; Add loan to user's record
    (add-loan-to-user tx-sender loan-id)
    
    ;; Transfer STX to borrower (minus platform fee)
    (try! (stx-transfer? (- requested-amount platform-fee) (as-contract tx-sender) tx-sender))
    
    (ok loan-id)
  )
)

;; Repay a loan
(define-public (repay-loan (loan-id uint))
  (let
    (
      (loan-data (unwrap! (map-get? loans { loan-id: loan-id }) ERR-LOAN-NOT-FOUND))
    )
    ;; Validation checks
    (asserts! (is-eq tx-sender (get borrower loan-data)) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active loan-data) ERR-LOAN-NOT-FOUND)
    (asserts! (not (get is-liquidated loan-data)) ERR-ALREADY-LIQUIDATED)
    
    ;; Transfer repayment amount from borrower
    (try! (stx-transfer? (get total-repayment loan-data) tx-sender (as-contract tx-sender)))
    
    ;; Update loan status
    (map-set loans
      { loan-id: loan-id }
      (merge loan-data { is-active: false })
    )
    
    ;; Unlock NFT collateral
    (map-delete nft-collateral 
      { nft-contract: (get nft-contract loan-data), token-id: (get nft-token-id loan-data) }
    )
    
    ;; Update user loan status
    (update-user-loan-status tx-sender)
    
    ;; Update global statistics
    (var-set total-stx-lent (- (var-get total-stx-lent) (get loan-amount loan-data)))
    
    (ok true)
  )
)

;; Liquidate an expired loan
(define-public (liquidate-loan (loan-id uint))
  (let
    (
      (loan-data (unwrap! (map-get? loans { loan-id: loan-id }) ERR-LOAN-NOT-FOUND))
    )
    ;; Validation checks
    (asserts! (get is-active loan-data) ERR-LOAN-NOT-FOUND)
    (asserts! (not (get is-liquidated loan-data)) ERR-ALREADY-LIQUIDATED)
    (asserts! (is-loan-expired loan-id) ERR-LOAN-NOT-EXPIRED)
    
    ;; Update loan status
    (map-set loans
      { loan-id: loan-id }
      (merge loan-data { is-active: false, is-liquidated: true })
    )
    
    ;; Transfer NFT to liquidator (simplified - in production would auction)
    ;; For now, NFT remains locked and ownership transfers to contract
    (map-set nft-collateral
      { nft-contract: (get nft-contract loan-data), token-id: (get nft-token-id loan-data) }
      { loan-id: loan-id, is-locked: false }
    )
    
    ;; Update user loan status
    (update-user-loan-status (get borrower loan-data))
    
    ;; Update global statistics
    (var-set total-stx-lent (- (var-get total-stx-lent) (get loan-amount loan-data)))
    
    (ok true)
  )
)

;; Emergency loan extension (borrower can extend before expiration)
(define-public (extend-loan (loan-id uint) (additional-blocks uint))
  (let
    (
      (loan-data (unwrap! (map-get? loans { loan-id: loan-id }) ERR-LOAN-NOT-FOUND))
      (additional-interest (calculate-interest (get loan-amount loan-data) additional-blocks))
      (extension-fee (calculate-platform-fee additional-interest))
    )
    ;; Validation checks
    (asserts! (is-eq tx-sender (get borrower loan-data)) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active loan-data) ERR-LOAN-NOT-FOUND)
    (asserts! (not (is-loan-expired loan-id)) ERR-LOAN-EXPIRED)
    (asserts! (<= (+ (get duration-blocks loan-data) additional-blocks) MAX-LOAN-DURATION) ERR-INVALID-DURATION)
    
    ;; Charge extension fee
    (try! (stx-transfer? extension-fee tx-sender (as-contract tx-sender)))
    
    ;; Update loan with extended duration and additional interest
    (map-set loans
      { loan-id: loan-id }
      (merge loan-data {
        duration-blocks: (+ (get duration-blocks loan-data) additional-blocks),
        interest-amount: (+ (get interest-amount loan-data) additional-interest),
        total-repayment: (+ (get total-repayment loan-data) additional-interest)
      })
    )
    
    ;; Update platform treasury
    (var-set platform-treasury (+ (var-get platform-treasury) extension-fee))
    
    (ok true)
  )
)

;; Read-only functions

;; Get loan details
(define-read-only (get-loan (loan-id uint))
  (map-get? loans { loan-id: loan-id })
)

;; Get user's loans
(define-read-only (get-user-loans (user principal))
  (map-get? user-loans { user: user })
)

;; Get NFT collateral status
(define-read-only (get-nft-collateral-status (nft-contract principal) (token-id uint))
  (map-get? nft-collateral { nft-contract: nft-contract, token-id: token-id })
)

;; Get NFT floor price
(define-read-only (get-nft-floor-price (nft-contract principal))
  (map-get? nft-values { nft-contract: nft-contract })
)

;; Get platform statistics
(define-read-only (get-platform-stats)
  {
    total-loans: (var-get total-loans-count),
    total-stx-lent: (var-get total-stx-lent),
    next-loan-id: (var-get next-loan-id),
    platform-treasury: (var-get platform-treasury)
  }
)

;; Check if loan is expired
(define-read-only (check-loan-expired (loan-id uint))
  (is-loan-expired loan-id)
)

;; Calculate maximum borrowable amount for NFT
(define-read-only (get-max-loan-amount (nft-contract principal))
  (match (map-get? nft-values { nft-contract: nft-contract })
    nft-value-data
    (some (/ (* (get floor-price nft-value-data) u100) LIQUIDATION-THRESHOLD))
    none
  )
)
