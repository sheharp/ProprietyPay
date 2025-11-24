;; title: ProprietyPay
;; version: 1.0.0
;; summary: High-security escrow for real estate tokenization and sale
;; description: Holds significant tokenized value until all legal and on-chain transfer conditions are met

;; traits
;;

;; token definitions
;;

;; constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-ESCROW-NOT-FOUND (err u101))
(define-constant ERR-ESCROW-ALREADY-EXISTS (err u102))
(define-constant ERR-INVALID-AMOUNT (err u103))
(define-constant ERR-ESCROW-NOT-FUNDED (err u104))
(define-constant ERR-CONDITIONS-NOT-MET (err u105))
(define-constant ERR-ESCROW-ALREADY-COMPLETED (err u106))
(define-constant ERR-ESCROW-EXPIRED (err u107))
(define-constant ERR-INVALID-STATE (err u108))
(define-constant ERR-NOT-ARBITER (err u109))
(define-constant ERR-DISPUTE-ACTIVE (err u110))
(define-constant ERR-NO-DISPUTE (err u111))
(define-constant ERR-INVALID-EXPIRY (err u112))

;; Escrow states
(define-constant STATE-CREATED u0)
(define-constant STATE-FUNDED u1)
(define-constant STATE-CONDITIONS-MET u2)
(define-constant STATE-COMPLETED u3)
(define-constant STATE-REFUNDED u4)
(define-constant STATE-DISPUTED u5)

;; Condition types
(define-constant CONDITION-LEGAL-APPROVAL u0)
(define-constant CONDITION-TITLE-TRANSFER u1)
(define-constant CONDITION-INSPECTION-PASSED u2)
(define-constant CONDITION-FINANCING-SECURED u3)
(define-constant CONDITION-CUSTOM u4)

;; data vars
(define-data-var escrow-nonce uint u0)
(define-data-var platform-fee-rate uint u100) ;; 1% = 100 basis points (out of 10000)
(define-data-var collected-fees uint u0)

;; data maps
(define-map escrows
  { escrow-id: uint }
  {
    buyer: principal,
    seller: principal,
    arbiter: principal,
    amount: uint,
    property-id: (string-ascii 64),
    state: uint,
    created-at: uint,
    expires-at: uint,
    funded-at: uint,
    completed-at: uint
  }
)

(define-map escrow-conditions
  { escrow-id: uint, condition-id: uint }
  {
    condition-type: uint,
    description: (string-ascii 256),
    is-met: bool,
    verified-by: (optional principal),
    verified-at: uint
  }
)

(define-map escrow-condition-count
  { escrow-id: uint }
  { count: uint }
)

(define-map disputes
  { escrow-id: uint }
  {
    initiated-by: principal,
    reason: (string-ascii 512),
    initiated-at: uint,
    resolved: bool,
    resolution: (string-ascii 512),
    resolved-at: uint
  }
)

;; Authorized verifiers for specific condition types
(define-map authorized-verifiers
  { verifier: principal, condition-type: uint }
  { authorized: bool }
)

;; public functions

;; Create a new escrow for a real estate transaction
(define-public (create-escrow
    (seller principal)
    (arbiter principal)
    (amount uint)
    (property-id (string-ascii 64))
    (expires-at uint))
  (let
    (
      (escrow-id (var-get escrow-nonce))
      (current-block stacks-block-height)
    )
    ;; Validate inputs
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (> expires-at current-block) ERR-INVALID-EXPIRY)
    (asserts! (is-none (map-get? escrows { escrow-id: escrow-id })) ERR-ESCROW-ALREADY-EXISTS)

    ;; Create the escrow
    (map-set escrows
      { escrow-id: escrow-id }
      {
        buyer: tx-sender,
        seller: seller,
        arbiter: arbiter,
        amount: amount,
        property-id: property-id,
        state: STATE-CREATED,
        created-at: current-block,
        expires-at: expires-at,
        funded-at: u0,
        completed-at: u0
      }
    )

    ;; Initialize condition count
    (map-set escrow-condition-count
      { escrow-id: escrow-id }
      { count: u0 }
    )

    ;; Increment nonce
    (var-set escrow-nonce (+ escrow-id u1))

    (ok escrow-id)
  )
)

;; Add a condition to an escrow
(define-public (add-condition
    (escrow-id uint)
    (condition-type uint)
    (description (string-ascii 256)))
  (let
    (
      (escrow (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
      (condition-count-data (default-to { count: u0 } (map-get? escrow-condition-count { escrow-id: escrow-id })))
      (new-condition-id (get count condition-count-data))
    )
    ;; Only buyer or seller can add conditions before funding
    (asserts! (or (is-eq tx-sender (get buyer escrow))
                  (is-eq tx-sender (get seller escrow))
                  (is-eq tx-sender CONTRACT-OWNER)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get state escrow) STATE-CREATED) ERR-INVALID-STATE)

    ;; Add the condition
    (map-set escrow-conditions
      { escrow-id: escrow-id, condition-id: new-condition-id }
      {
        condition-type: condition-type,
        description: description,
        is-met: false,
        verified-by: none,
        verified-at: u0
      }
    )

    ;; Update condition count
    (map-set escrow-condition-count
      { escrow-id: escrow-id }
      { count: (+ new-condition-id u1) }
    )

    (ok new-condition-id)
  )
)

;; Fund the escrow (buyer deposits STX)
(define-public (fund-escrow (escrow-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
      (amount (get amount escrow))
    )
    ;; Validate
    (asserts! (is-eq tx-sender (get buyer escrow)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get state escrow) STATE-CREATED) ERR-INVALID-STATE)
    (asserts! (<= stacks-block-height (get expires-at escrow)) ERR-ESCROW-EXPIRED)

    ;; Transfer STX to contract
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))

    ;; Update escrow state
    (map-set escrows
      { escrow-id: escrow-id }
      (merge escrow {
        state: STATE-FUNDED,
        funded-at: stacks-block-height
      })
    )

    (ok true)
  )
)

;; Verify a condition (by authorized verifier or arbiter)
(define-public (verify-condition (escrow-id uint) (condition-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
      (condition (unwrap! (map-get? escrow-conditions { escrow-id: escrow-id, condition-id: condition-id }) ERR-ESCROW-NOT-FOUND))
      (verifier-auth (default-to { authorized: false }
        (map-get? authorized-verifiers { verifier: tx-sender, condition-type: (get condition-type condition) })))
    )
    ;; Check authorization
    (asserts! (or
                (is-eq tx-sender (get arbiter escrow))
                (is-eq tx-sender CONTRACT-OWNER)
                (get authorized verifier-auth)) ERR-NOT-AUTHORIZED)
    (asserts! (or (is-eq (get state escrow) STATE-FUNDED)
                  (is-eq (get state escrow) STATE-CONDITIONS-MET)) ERR-INVALID-STATE)

    ;; Mark condition as met
    (map-set escrow-conditions
      { escrow-id: escrow-id, condition-id: condition-id }
      (merge condition {
        is-met: true,
        verified-by: (some tx-sender),
        verified-at: stacks-block-height
      })
    )

    (ok true)
  )
)

;; Mark all conditions as met (after individual verification)
(define-public (confirm-all-conditions-met (escrow-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
    )
    ;; Only arbiter or contract owner can confirm
    (asserts! (or (is-eq tx-sender (get arbiter escrow))
                  (is-eq tx-sender CONTRACT-OWNER)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get state escrow) STATE-FUNDED) ERR-INVALID-STATE)

    ;; Update state
    (map-set escrows
      { escrow-id: escrow-id }
      (merge escrow {
        state: STATE-CONDITIONS-MET
      })
    )

    (ok true)
  )
)

;; Release funds to seller (complete the transaction)
(define-public (release-funds (escrow-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
      (amount (get amount escrow))
      (fee (/ (* amount (var-get platform-fee-rate)) u10000))
      (seller-amount (- amount fee))
    )
    ;; Validate
    (asserts! (or (is-eq tx-sender (get buyer escrow))
                  (is-eq tx-sender (get arbiter escrow))
                  (is-eq tx-sender CONTRACT-OWNER)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get state escrow) STATE-CONDITIONS-MET) ERR-CONDITIONS-NOT-MET)

    ;; Transfer funds to seller
    (try! (as-contract (stx-transfer? seller-amount tx-sender (get seller escrow))))

    ;; Update collected fees
    (var-set collected-fees (+ (var-get collected-fees) fee))

    ;; Update escrow state
    (map-set escrows
      { escrow-id: escrow-id }
      (merge escrow {
        state: STATE-COMPLETED,
        completed-at: stacks-block-height
      })
    )

    (ok true)
  )
)

;; Refund buyer (if conditions not met or expired)
(define-public (refund-buyer (escrow-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
      (amount (get amount escrow))
    )
    ;; Check if expired or authorized to refund
    (asserts! (or
                (> stacks-block-height (get expires-at escrow))
                (is-eq tx-sender (get arbiter escrow))
                (is-eq tx-sender CONTRACT-OWNER)) ERR-NOT-AUTHORIZED)
    (asserts! (or (is-eq (get state escrow) STATE-FUNDED)
                  (is-eq (get state escrow) STATE-DISPUTED)) ERR-INVALID-STATE)

    ;; Transfer funds back to buyer
    (try! (as-contract (stx-transfer? amount tx-sender (get buyer escrow))))

    ;; Update escrow state
    (map-set escrows
      { escrow-id: escrow-id }
      (merge escrow {
        state: STATE-REFUNDED,
        completed-at: stacks-block-height
      })
    )

    (ok true)
  )
)

;; Initiate a dispute
(define-public (initiate-dispute (escrow-id uint) (reason (string-ascii 512)))
  (let
    (
      (escrow (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
    )
    ;; Only buyer or seller can initiate dispute
    (asserts! (or (is-eq tx-sender (get buyer escrow))
                  (is-eq tx-sender (get seller escrow))) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get state escrow) STATE-FUNDED) ERR-INVALID-STATE)
    (asserts! (is-none (map-get? disputes { escrow-id: escrow-id })) ERR-DISPUTE-ACTIVE)

    ;; Create dispute
    (map-set disputes
      { escrow-id: escrow-id }
      {
        initiated-by: tx-sender,
        reason: reason,
        initiated-at: stacks-block-height,
        resolved: false,
        resolution: "",
        resolved-at: u0
      }
    )

    ;; Update escrow state
    (map-set escrows
      { escrow-id: escrow-id }
      (merge escrow {
        state: STATE-DISPUTED
      })
    )

    (ok true)
  )
)

;; Resolve dispute (arbiter only)
(define-public (resolve-dispute
    (escrow-id uint)
    (release-to-seller bool)
    (resolution (string-ascii 512)))
  (let
    (
      (escrow (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
      (dispute (unwrap! (map-get? disputes { escrow-id: escrow-id }) ERR-NO-DISPUTE))
      (amount (get amount escrow))
      (fee (/ (* amount (var-get platform-fee-rate)) u10000))
      (transfer-amount (- amount fee))
    )
    ;; Only arbiter can resolve
    (asserts! (is-eq tx-sender (get arbiter escrow)) ERR-NOT-ARBITER)
    (asserts! (is-eq (get state escrow) STATE-DISPUTED) ERR-INVALID-STATE)
    (asserts! (not (get resolved dispute)) ERR-INVALID-STATE)

    ;; Transfer funds based on resolution
    (if release-to-seller
      (begin
        (try! (as-contract (stx-transfer? transfer-amount tx-sender (get seller escrow))))
        (var-set collected-fees (+ (var-get collected-fees) fee))
      )
      (try! (as-contract (stx-transfer? amount tx-sender (get buyer escrow))))
    )

    ;; Update dispute
    (map-set disputes
      { escrow-id: escrow-id }
      (merge dispute {
        resolved: true,
        resolution: resolution,
        resolved-at: stacks-block-height
      })
    )

    ;; Update escrow state
    (map-set escrows
      { escrow-id: escrow-id }
      (merge escrow {
        state: (if release-to-seller STATE-COMPLETED STATE-REFUNDED),
        completed-at: stacks-block-height
      })
    )

    (ok true)
  )
)

;; Admin: Authorize a verifier for specific condition types
(define-public (authorize-verifier (verifier principal) (condition-type uint) (authorized bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (map-set authorized-verifiers
      { verifier: verifier, condition-type: condition-type }
      { authorized: authorized }
    )
    (ok true)
  )
)

;; Admin: Update platform fee rate
(define-public (set-platform-fee-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (<= new-rate u1000) ERR-INVALID-AMOUNT) ;; Max 10%
    (var-set platform-fee-rate new-rate)
    (ok true)
  )
)

;; Admin: Withdraw collected fees
(define-public (withdraw-fees (recipient principal))
  (let
    (
      (fees (var-get collected-fees))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> fees u0) ERR-INVALID-AMOUNT)

    (try! (as-contract (stx-transfer? fees tx-sender recipient)))
    (var-set collected-fees u0)
    (ok fees)
  )
)

;; read only functions

;; Get escrow details
(define-read-only (get-escrow (escrow-id uint))
  (map-get? escrows { escrow-id: escrow-id })
)

;; Get condition details
(define-read-only (get-condition (escrow-id uint) (condition-id uint))
  (map-get? escrow-conditions { escrow-id: escrow-id, condition-id: condition-id })
)

;; Get condition count for an escrow
(define-read-only (get-condition-count (escrow-id uint))
  (default-to { count: u0 } (map-get? escrow-condition-count { escrow-id: escrow-id }))
)

;; Get dispute details
(define-read-only (get-dispute (escrow-id uint))
  (map-get? disputes { escrow-id: escrow-id })
)

;; Get current escrow nonce
(define-read-only (get-escrow-nonce)
  (var-get escrow-nonce)
)

;; Get platform fee rate
(define-read-only (get-platform-fee-rate)
  (var-get platform-fee-rate)
)

;; Get collected fees
(define-read-only (get-collected-fees)
  (var-get collected-fees)
)

;; Check if verifier is authorized
(define-read-only (is-verifier-authorized (verifier principal) (condition-type uint))
  (default-to { authorized: false }
    (map-get? authorized-verifiers { verifier: verifier, condition-type: condition-type }))
)

;; Get escrow state as string (for UI)
(define-read-only (get-state-name (state uint))
  (if (is-eq state STATE-CREATED) "created"
    (if (is-eq state STATE-FUNDED) "funded"
      (if (is-eq state STATE-CONDITIONS-MET) "conditions-met"
        (if (is-eq state STATE-COMPLETED) "completed"
          (if (is-eq state STATE-REFUNDED) "refunded"
            (if (is-eq state STATE-DISPUTED) "disputed"
              "unknown"))))))
)

;; Check if escrow is expired
(define-read-only (is-escrow-expired (escrow-id uint))
  (let
    (
      (escrow (map-get? escrows { escrow-id: escrow-id }))
    )
    (match escrow
      escrow-data (> stacks-block-height (get expires-at escrow-data))
      false
    )
  )
)

;; private functions
;;
