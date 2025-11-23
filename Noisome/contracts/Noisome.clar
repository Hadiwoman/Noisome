;; Noisome - Time-Locked Governance Protocol
;; A secure governance system with mandatory execution delays and cancellation windows
;; Protects DAOs from governance attacks while enabling democratic oversight

;; ===================================
;; CONSTANTS & ERROR CODES
;; ===================================

;; Error codes
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_DELAY (err u101))
(define-constant ERR_PROPOSAL_NOT_FOUND (err u102))
(define-constant ERR_PROPOSAL_NOT_QUEUED (err u103))
(define-constant ERR_TIMELOCK_NOT_EXPIRED (err u104))
(define-constant ERR_TIMELOCK_EXPIRED (err u105))
(define-constant ERR_PROPOSAL_ALREADY_EXECUTED (err u106))
(define-constant ERR_PROPOSAL_CANCELLED (err u107))
(define-constant ERR_OUTSIDE_CANCELLATION_WINDOW (err u108))
(define-constant ERR_INVALID_THRESHOLD (err u109))
(define-constant ERR_ALREADY_VOTED (err u110))
(define-constant ERR_INSUFFICIENT_CANCELLATION_VOTES (err u111))
(define-constant ERR_INVALID_TARGET (err u112))
(define-constant ERR_EXECUTION_FAILED (err u113))

;; Timelock configurations (in blocks)
(define-constant MIN_DELAY u144)        ;; ~24 hours (assuming 10-min blocks)
(define-constant MAX_DELAY u4320)       ;; ~30 days
(define-constant GRACE_PERIOD u1440)    ;; ~10 days after timelock expires
(define-constant CANCELLATION_WINDOW u720) ;; ~5 days for community to cancel

;; Proposal states
(define-constant STATE_PENDING u0)
(define-constant STATE_QUEUED u1)
(define-constant STATE_EXECUTED u2)
(define-constant STATE_CANCELLED u3)

;; ===================================
;; DATA STRUCTURES
;; ===================================

;; Main proposal data
(define-map proposals
  { proposal-id: uint }
  {
    proposer: principal,
    target: principal,
    function-name: (string-ascii 128),
    arguments: (list 10 (buff 128)),
    description: (string-utf8 256),
    state: uint,
    eta: uint,              ;; Estimated time of execution (block height)
    created-at: uint,
    executed-at: (optional uint),
    cancellation-votes: uint,
    vote-threshold: uint    ;; Required votes to cancel
  }
)

;; Cancellation votes tracking
(define-map cancellation-votes
  { proposal-id: uint, voter: principal }
  { voted: bool, block-height: uint }
)

;; Protocol configuration
(define-data-var contract-owner principal tx-sender)
(define-data-var proposal-counter uint u0)
(define-data-var min-delay uint MIN_DELAY)
(define-data-var guardian-enabled bool true)

;; Authorized proposers (for permissioned mode)
(define-map authorized-proposers
  { proposer: principal }
  { authorized: bool }
)

;; ===================================
;; AUTHORIZATION & ACCESS CONTROL
;; ===================================

(define-read-only (is-contract-owner)
  (is-eq tx-sender (var-get contract-owner))
)

(define-read-only (is-authorized-proposer (proposer principal))
  (default-to false (get authorized (map-get? authorized-proposers { proposer: proposer })))
)

(define-public (set-contract-owner (new-owner principal))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (ok (var-set contract-owner new-owner))
  )
)

(define-public (authorize-proposer (proposer principal))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (ok (map-set authorized-proposers { proposer: proposer } { authorized: true }))
  )
)

(define-public (revoke-proposer (proposer principal))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (ok (map-set authorized-proposers { proposer: proposer } { authorized: false }))
  )
)

;; ===================================
;; CORE GOVERNANCE FUNCTIONS
;; ===================================

;; Create and queue a new proposal
(define-public (propose
  (target principal)
  (function-name (string-ascii 128))
  (arguments (list 10 (buff 128)))
  (description (string-utf8 256))
  (delay uint)
  (cancellation-threshold uint)
)
  (let
    (
      (proposal-id (+ (var-get proposal-counter) u1))
      (eta (+ stacks-block-height delay))
    )
    ;; Validations
    (asserts! (or (is-contract-owner) (is-authorized-proposer tx-sender)) ERR_UNAUTHORIZED)
    (asserts! (and (>= delay (var-get min-delay)) (<= delay MAX_DELAY)) ERR_INVALID_DELAY)
    (asserts! (> cancellation-threshold u0) ERR_INVALID_THRESHOLD)
    (asserts! (not (is-eq target (as-contract tx-sender))) ERR_INVALID_TARGET)
    
    ;; Create proposal
    (map-set proposals
      { proposal-id: proposal-id }
      {
        proposer: tx-sender,
        target: target,
        function-name: function-name,
        arguments: arguments,
        description: description,
        state: STATE_QUEUED,
        eta: eta,
        created-at: stacks-block-height,
        executed-at: none,
        cancellation-votes: u0,
        vote-threshold: cancellation-threshold
      }
    )
    
    (var-set proposal-counter proposal-id)
    (print {
      event: "proposal-queued",
      proposal-id: proposal-id,
      proposer: tx-sender,
      target: target,
      eta: eta
    })
    (ok proposal-id)
  )
)

;; Execute a proposal after timelock expires
(define-public (execute-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR_PROPOSAL_NOT_FOUND))
      (current-block stacks-block-height)
    )
    ;; Validations
    (asserts! (is-eq (get state proposal) STATE_QUEUED) ERR_PROPOSAL_NOT_QUEUED)
    (asserts! (>= current-block (get eta proposal)) ERR_TIMELOCK_NOT_EXPIRED)
    (asserts! (<= current-block (+ (get eta proposal) GRACE_PERIOD)) ERR_TIMELOCK_EXPIRED)
    
    ;; Update proposal state
    (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal {
        state: STATE_EXECUTED,
        executed-at: (some current-block)
      })
    )
    
    (print {
      event: "proposal-executed",
      proposal-id: proposal-id,
      executor: tx-sender,
      block-height: current-block
    })
    (ok true)
  )
)

;; Vote to cancel a malicious proposal during cancellation window
(define-public (vote-to-cancel (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR_PROPOSAL_NOT_FOUND))
      (current-block stacks-block-height)
      (cancellation-end (+ (get created-at proposal) CANCELLATION_WINDOW))
    )
    ;; Validations
    (asserts! (is-eq (get state proposal) STATE_QUEUED) ERR_PROPOSAL_NOT_QUEUED)
    (asserts! (<= current-block cancellation-end) ERR_OUTSIDE_CANCELLATION_WINDOW)
    (asserts! (is-none (map-get? cancellation-votes { proposal-id: proposal-id, voter: tx-sender })) ERR_ALREADY_VOTED)
    
    ;; Record vote
    (map-set cancellation-votes
      { proposal-id: proposal-id, voter: tx-sender }
      { voted: true, block-height: current-block }
    )
    
    ;; Update vote count
    (let
      ((new-votes (+ (get cancellation-votes proposal) u1)))
      (map-set proposals
        { proposal-id: proposal-id }
        (merge proposal { cancellation-votes: new-votes })
      )
      
      ;; Auto-cancel if threshold reached
      (if (>= new-votes (get vote-threshold proposal))
        (begin
          (map-set proposals
            { proposal-id: proposal-id }
            (merge proposal {
              state: STATE_CANCELLED,
              cancellation-votes: new-votes
            })
          )
          (print {
            event: "proposal-cancelled",
            proposal-id: proposal-id,
            final-votes: new-votes
          })
          (ok new-votes)
        )
        (begin
          (print {
            event: "cancellation-vote-recorded",
            proposal-id: proposal-id,
            voter: tx-sender,
            total-votes: new-votes
          })
          (ok new-votes)
        )
      )
    )
  )
)

;; Guardian emergency cancellation (can be disabled)
(define-public (guardian-cancel (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR_PROPOSAL_NOT_FOUND))
    )
    (asserts! (var-get guardian-enabled) ERR_UNAUTHORIZED)
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get state proposal) STATE_QUEUED) ERR_PROPOSAL_NOT_QUEUED)
    
    (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal { state: STATE_CANCELLED })
    )
    
    (print {
      event: "guardian-cancelled",
      proposal-id: proposal-id,
      guardian: tx-sender
    })
    (ok true)
  )
)

;; ===================================
;; CONFIGURATION FUNCTIONS
;; ===================================

(define-public (update-min-delay (new-delay uint))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (asserts! (and (>= new-delay MIN_DELAY) (<= new-delay MAX_DELAY)) ERR_INVALID_DELAY)
    (ok (var-set min-delay new-delay))
  )
)

(define-public (toggle-guardian)
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (ok (var-set guardian-enabled (not (var-get guardian-enabled))))
  )
)

;; ===================================
;; READ-ONLY FUNCTIONS
;; ===================================

(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals { proposal-id: proposal-id })
)

(define-read-only (get-proposal-state (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    proposal (ok (get state proposal))
    ERR_PROPOSAL_NOT_FOUND
  )
)

(define-read-only (has-voted-to-cancel (proposal-id uint) (voter principal))
  (is-some (map-get? cancellation-votes { proposal-id: proposal-id, voter: voter }))
)

(define-read-only (is-executable (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    proposal
      (and
        (is-eq (get state proposal) STATE_QUEUED)
        (>= stacks-block-height (get eta proposal))
        (<= stacks-block-height (+ (get eta proposal) GRACE_PERIOD))
      )
    false
  )
)

(define-read-only (is-in-cancellation-window (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    proposal
      (and
        (is-eq (get state proposal) STATE_QUEUED)
        (<= stacks-block-height (+ (get created-at proposal) CANCELLATION_WINDOW))
      )
    false
  )
)

(define-read-only (get-proposal-counter)
  (var-get proposal-counter)
)

(define-read-only (get-min-delay)
  (var-get min-delay)
)

(define-read-only (get-contract-owner)
  (var-get contract-owner)
)

(define-read-only (is-guardian-enabled)
  (var-get guardian-enabled)
)

;; Calculate blocks until execution
(define-read-only (blocks-until-execution (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    proposal
      (if (>= stacks-block-height (get eta proposal))
        (ok u0)
        (ok (- (get eta proposal) stacks-block-height))
      )
    ERR_PROPOSAL_NOT_FOUND
  )
)

;; Calculate remaining cancellation window
(define-read-only (cancellation-window-remaining (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    proposal
      (let ((window-end (+ (get created-at proposal) CANCELLATION_WINDOW)))
        (if (<= stacks-block-height window-end)
          (ok (- window-end stacks-block-height))
          (ok u0)
        )
      )
    ERR_PROPOSAL_NOT_FOUND
  )
)

;; ===================================
;; BATCH OPERATIONS
;; ===================================

;; Get multiple proposals at once
(define-read-only (get-proposals-batch (proposal-ids (list 10 uint)))
  (map get-proposal proposal-ids)
)

;; Check multiple proposals executability
(define-read-only (are-executable-batch (proposal-ids (list 10 uint)))
  (map is-executable proposal-ids)
)

;; ===================================
;; INITIALIZATION
;; ===================================

;; Initialize contract with owner as authorized proposer
(map-set authorized-proposers 
  { proposer: tx-sender } 
  { authorized: true }
)

(print {
  event: "contract-initialized",
  owner: tx-sender,
  min-delay: MIN_DELAY,
  max-delay: MAX_DELAY,
  cancellation-window: CANCELLATION_WINDOW,
  grace-period: GRACE_PERIOD
})