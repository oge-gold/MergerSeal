;; title: MergerSeal
;; version: 1.0.0
;; summary: On-chain approval flows for M&A transactions and corporate restructuring proposals
;; description: MergerSeal enables authorized parties to create, review, approve, and
;;   finalize merger/acquisition proposals on-chain with multi-signatory approval workflows.

;; =====================
;; Constants
;; =====================

;; Contract deployer is the admin
(define-constant CONTRACT_OWNER tx-sender)

;; Proposal statuses
(define-constant STATUS_DRAFT u0)
(define-constant STATUS_OPEN u1)
(define-constant STATUS_APPROVED u2)
(define-constant STATUS_REJECTED u3)
(define-constant STATUS_EXECUTED u4)
(define-constant STATUS_CANCELLED u5)

;; Error codes
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_ALREADY_EXISTS (err u102))
(define-constant ERR_INVALID_STATUS (err u103))
(define-constant ERR_ALREADY_VOTED (err u104))
(define-constant ERR_NOT_SIGNATORY (err u105))
(define-constant ERR_THRESHOLD_NOT_MET (err u106))
(define-constant ERR_INVALID_THRESHOLD (err u107))
(define-constant ERR_PROPOSAL_EXPIRED (err u108))
(define-constant ERR_INVALID_INPUT (err u109))

;; Maximum signatories per proposal
(define-constant MAX_SIGNATORIES u10)

;; =====================
;; Data Variables
;; =====================

;; Auto-incrementing proposal ID counter
(define-data-var proposal-counter uint u0)

;; =====================
;; Data Maps
;; =====================

;; Core proposal data
(define-map proposals
  { proposal-id: uint }
  {
    creator: principal,
    title: (string-ascii 80),
    description: (string-ascii 256),
    proposal-type: (string-ascii 32),       ;; "merger", "acquisition", "restructuring"
    target-entity: (string-ascii 80),
    status: uint,
    approval-threshold: uint,               ;; number of approvals required
    total-signatories: uint,
    approvals: uint,
    rejections: uint,
    created-at: uint,
    expires-at: uint,
    finalized-at: uint
  }
)

;; Tracks which principals are authorized signatories for each proposal
(define-map proposal-signatories
  { proposal-id: uint, signatory: principal }
  { authorized: bool }
)

;; Tracks individual votes per proposal
(define-map signatory-votes
  { proposal-id: uint, signatory: principal }
  { vote: bool, voted-at: uint }
)

;; Tracks authorized proposal creators (admins can add/remove)
(define-map authorized-creators
  { creator: principal }
  { authorized: bool }
)

;; =====================
;; Private Functions
;; =====================

;; Check if caller is the contract owner
(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT_OWNER)
)

;; Check if a principal is an authorized creator
(define-private (is-authorized-creator (who principal))
  (or
    (is-eq who CONTRACT_OWNER)
    (default-to false (get authorized (map-get? authorized-creators { creator: who })))
  )
)

;; Check if a principal is a signatory for a proposal
(define-private (is-signatory (proposal-id uint) (who principal))
  (default-to false (get authorized (map-get? proposal-signatories { proposal-id: proposal-id, signatory: who })))
)

;; Check if a proposal has expired
(define-private (is-expired (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    proposal (> stacks-block-height (get expires-at proposal))
    false
  )
)

;; =====================
;; Public Functions
;; =====================

;; --- Admin Functions ---

;; Grant creator authorization to a principal
(define-public (authorize-creator (who principal))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (map-set authorized-creators { creator: who } { authorized: true })
    (ok true)
  )
)

;; Revoke creator authorization
(define-public (revoke-creator (who principal))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (map-set authorized-creators { creator: who } { authorized: false })
    (ok true)
  )
)

;; --- Proposal Lifecycle ---

;; Create a new M&A proposal (in DRAFT status)
(define-public (create-proposal
    (title (string-ascii 80))
    (description (string-ascii 256))
    (proposal-type (string-ascii 32))
    (target-entity (string-ascii 80))
    (approval-threshold uint)
    (expires-in-blocks uint)
  )
  (let
    (
      (new-id (+ (var-get proposal-counter) u1))
    )
    ;; Only authorized creators
    (asserts! (is-authorized-creator tx-sender) ERR_UNAUTHORIZED)
    ;; Threshold must be at least 1
    (asserts! (>= approval-threshold u1) ERR_INVALID_THRESHOLD)
    ;; Threshold cannot exceed max signatories
    (asserts! (<= approval-threshold MAX_SIGNATORIES) ERR_INVALID_THRESHOLD)
    ;; Expiry must be in the future
    (asserts! (> expires-in-blocks u0) ERR_INVALID_INPUT)

    (map-set proposals
      { proposal-id: new-id }
      {
        creator: tx-sender,
        title: title,
        description: description,
        proposal-type: proposal-type,
        target-entity: target-entity,
        status: STATUS_DRAFT,
        approval-threshold: approval-threshold,
        total-signatories: u0,
        approvals: u0,
        rejections: u0,
        created-at: stacks-block-height,
        expires-at: (+ stacks-block-height expires-in-blocks),
        finalized-at: u0
      }
    )
    (var-set proposal-counter new-id)
    (ok new-id)
  )
)

;; Add a signatory to a DRAFT proposal
(define-public (add-signatory (proposal-id uint) (signatory principal))
  (let
    (
      (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR_NOT_FOUND))
    )
    ;; Only the proposal creator can add signatories
    (asserts! (is-eq tx-sender (get creator proposal)) ERR_UNAUTHORIZED)
    ;; Must be in DRAFT status
    (asserts! (is-eq (get status proposal) STATUS_DRAFT) ERR_INVALID_STATUS)
    ;; Cannot exceed max signatories
    (asserts! (< (get total-signatories proposal) MAX_SIGNATORIES) ERR_INVALID_INPUT)
    ;; Must not already be a signatory
    (asserts! (not (is-signatory proposal-id signatory)) ERR_ALREADY_EXISTS)

    (map-set proposal-signatories
      { proposal-id: proposal-id, signatory: signatory }
      { authorized: true }
    )
    ;; Update signatory count
    (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal { total-signatories: (+ (get total-signatories proposal) u1) })
    )
    (ok true)
  )
)

;; Remove a signatory from a DRAFT proposal
(define-public (remove-signatory (proposal-id uint) (signatory principal))
  (let
    (
      (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender (get creator proposal)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status proposal) STATUS_DRAFT) ERR_INVALID_STATUS)
    (asserts! (is-signatory proposal-id signatory) ERR_NOT_FOUND)

    (map-set proposal-signatories
      { proposal-id: proposal-id, signatory: signatory }
      { authorized: false }
    )
    (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal { total-signatories: (- (get total-signatories proposal) u1) })
    )
    (ok true)
  )
)

;; Open a DRAFT proposal for voting
(define-public (open-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender (get creator proposal)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status proposal) STATUS_DRAFT) ERR_INVALID_STATUS)
    ;; Must have enough signatories to meet threshold
    (asserts! (>= (get total-signatories proposal) (get approval-threshold proposal)) ERR_THRESHOLD_NOT_MET)

    (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal { status: STATUS_OPEN })
    )
    (ok true)
  )
)

;; Cancel a proposal (creator or admin only, must not be executed)
(define-public (cancel-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR_NOT_FOUND))
    )
    (asserts!
      (or (is-eq tx-sender (get creator proposal)) (is-contract-owner))
      ERR_UNAUTHORIZED
    )
    ;; Cannot cancel an already executed or cancelled proposal
    (asserts! (and
      (not (is-eq (get status proposal) STATUS_EXECUTED))
      (not (is-eq (get status proposal) STATUS_CANCELLED))
    ) ERR_INVALID_STATUS)

    (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal { status: STATUS_CANCELLED, finalized-at: stacks-block-height })
    )
    (ok true)
  )
)

;; --- Voting ---

;; Cast an approval vote on an OPEN proposal
(define-public (approve (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR_NOT_FOUND))
      (new-approvals (+ (get approvals proposal) u1))
    )
    ;; Must be OPEN
    (asserts! (is-eq (get status proposal) STATUS_OPEN) ERR_INVALID_STATUS)
    ;; Must not be expired
    (asserts! (not (is-expired proposal-id)) ERR_PROPOSAL_EXPIRED)
    ;; Must be an authorized signatory
    (asserts! (is-signatory proposal-id tx-sender) ERR_NOT_SIGNATORY)
    ;; Must not have already voted
    (asserts! (is-none (map-get? signatory-votes { proposal-id: proposal-id, signatory: tx-sender })) ERR_ALREADY_VOTED)

    ;; Record the vote
    (map-set signatory-votes
      { proposal-id: proposal-id, signatory: tx-sender }
      { vote: true, voted-at: stacks-block-height }
    )

    ;; Update proposal approval count and check threshold
    (if (>= new-approvals (get approval-threshold proposal))
      ;; Threshold met - auto-approve
      (begin
        (map-set proposals
          { proposal-id: proposal-id }
          (merge proposal {
            approvals: new-approvals,
            status: STATUS_APPROVED,
            finalized-at: stacks-block-height
          })
        )
        (ok true)
      )
      ;; Threshold not yet met
      (begin
        (map-set proposals
          { proposal-id: proposal-id }
          (merge proposal { approvals: new-approvals })
        )
        (ok true)
      )
    )
  )
)

;; Cast a rejection vote on an OPEN proposal
(define-public (reject (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR_NOT_FOUND))
      (new-rejections (+ (get rejections proposal) u1))
      (remaining-voters (- (get total-signatories proposal) (+ (get approvals proposal) new-rejections)))
      (can-still-pass (>= (+ (get approvals proposal) remaining-voters) (get approval-threshold proposal)))
    )
    ;; Must be OPEN
    (asserts! (is-eq (get status proposal) STATUS_OPEN) ERR_INVALID_STATUS)
    ;; Must not be expired
    (asserts! (not (is-expired proposal-id)) ERR_PROPOSAL_EXPIRED)
    ;; Must be an authorized signatory
    (asserts! (is-signatory proposal-id tx-sender) ERR_NOT_SIGNATORY)
    ;; Must not have already voted
    (asserts! (is-none (map-get? signatory-votes { proposal-id: proposal-id, signatory: tx-sender })) ERR_ALREADY_VOTED)

    ;; Record the vote
    (map-set signatory-votes
      { proposal-id: proposal-id, signatory: tx-sender }
      { vote: false, voted-at: stacks-block-height }
    )

    ;; If it's mathematically impossible to reach threshold, auto-reject
    (if (not can-still-pass)
      (begin
        (map-set proposals
          { proposal-id: proposal-id }
          (merge proposal {
            rejections: new-rejections,
            status: STATUS_REJECTED,
            finalized-at: stacks-block-height
          })
        )
        (ok false)
      )
      (begin
        (map-set proposals
          { proposal-id: proposal-id }
          (merge proposal { rejections: new-rejections })
        )
        (ok false)
      )
    )
  )
)

;; --- Execution ---

;; Mark an APPROVED proposal as executed (creator or admin)
(define-public (execute-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR_NOT_FOUND))
    )
    (asserts!
      (or (is-eq tx-sender (get creator proposal)) (is-contract-owner))
      ERR_UNAUTHORIZED
    )
    (asserts! (is-eq (get status proposal) STATUS_APPROVED) ERR_INVALID_STATUS)

    (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal { status: STATUS_EXECUTED, finalized-at: stacks-block-height })
    )
    (ok true)
  )
)

;; =====================
;; Read-Only Functions
;; =====================

;; Get full proposal details
(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals { proposal-id: proposal-id })
)

;; Get the current proposal counter
(define-read-only (get-proposal-count)
  (var-get proposal-counter)
)

;; Check if a principal is a signatory on a proposal
(define-read-only (check-signatory (proposal-id uint) (who principal))
  (is-signatory proposal-id who)
)

;; Get a signatory's vote on a proposal
(define-read-only (get-vote (proposal-id uint) (who principal))
  (map-get? signatory-votes { proposal-id: proposal-id, signatory: who })
)

;; Check if a principal is an authorized creator
(define-read-only (check-authorized-creator (who principal))
  (is-authorized-creator who)
)

;; Get the current status of a proposal
(define-read-only (get-proposal-status (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    proposal (ok (get status proposal))
    ERR_NOT_FOUND
  )
)

;; Check whether a proposal has reached its approval threshold
(define-read-only (is-threshold-met (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    proposal (ok (>= (get approvals proposal) (get approval-threshold proposal)))
    ERR_NOT_FOUND
  )
)

;; Check if proposal is still within its voting window
(define-read-only (is-voting-active (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    proposal (ok (and
      (is-eq (get status proposal) STATUS_OPEN)
      (<= stacks-block-height (get expires-at proposal))
    ))
    ERR_NOT_FOUND
  )
)
