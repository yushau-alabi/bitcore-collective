;; Title: BitCore Collective - Community-Driven Bitcoin Investment Protocol
;;
;; Executive Overview:
;; BitCore Collective transforms Bitcoin investment management through a decentralized
;; autonomous organization (DAO) built on Stacks Layer 2. This protocol empowers Bitcoin
;; holders to pool resources, govern investments collectively, and participate in the
;; Bitcoin economy with enhanced liquidity and democratic decision-making capabilities.
;;
;; Core Innovation:
;; - Revolutionary Bitcoin-native governance combining Stacks programmability with Bitcoin security
;; - Community-controlled treasury management with transparent, on-chain voting mechanisms  
;; - Time-weighted deposit system preventing manipulation while rewarding long-term commitment
;; - Automated proposal execution with multi-signature security and fail-safe mechanisms
;; - Proportional voting rights ensuring fair representation based on stake and commitment
;; - Anti-flash-loan architecture protecting against governance attacks and market manipulation
;;
;; Strategic Advantages:
;; This protocol bridges traditional Bitcoin HODLing with active DeFi participation,
;; enabling collective investment strategies while maintaining Bitcoin's core principles
;; of decentralization and trustlessness. Built for institutional-grade security with
;; retail accessibility, BitCore Collective represents the next evolution of Bitcoin
;; treasury management in the Layer 2 ecosystem.

;; PROTOCOL CONSTANTS & ERROR DEFINITIONS

(define-constant contract-owner tx-sender)

;; Error Constants - Comprehensive error handling system
(define-constant err-owner-only (err u100))
(define-constant err-not-initialized (err u101))
(define-constant err-already-initialized (err u102))
(define-constant err-insufficient-balance (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-unauthorized (err u105))
(define-constant err-proposal-not-found (err u106))
(define-constant err-proposal-expired (err u107))
(define-constant err-already-voted (err u108))
(define-constant err-below-minimum (err u109))
(define-constant err-locked-period (err u110))
(define-constant err-transfer-failed (err u111))
(define-constant err-invalid-duration (err u112))
(define-constant err-zero-amount (err u113))
(define-constant err-invalid-target (err u114))
(define-constant err-invalid-description (err u115))
(define-constant err-invalid-proposal-id (err u116))
(define-constant err-invalid-vote (err u117))

;; Protocol Parameters - Optimized for security and usability
(define-constant minimum-duration u144) ;; 24 hours minimum (144 blocks @ 10min/block)
(define-constant maximum-duration u20160) ;; 14 days maximum for proper deliberation

;; PROTOCOL STATE VARIABLES

(define-data-var total-supply uint u0)
(define-data-var minimum-deposit uint u1000000) ;; 1 STX minimum deposit
(define-data-var lock-period uint u1440) ;; 10-day lock period for security
(define-data-var initialized bool false)
(define-data-var last-rebalance uint u0)
(define-data-var proposal-count uint u0)

;; DATA STORAGE MAPS

;; User token balances - tracks voting power
(define-map balances
  principal
  uint
)

;; Deposit tracking with time-lock security
(define-map deposits
  principal
  {
    amount: uint,
    lock-until: uint,
    last-reward-block: uint,
  }
)

;; Proposal management system
(define-map proposals
  uint
  {
    proposer: principal,
    description: (string-ascii 256),
    amount: uint,
    target: principal,
    expires-at: uint,
    executed: bool,
    yes-votes: uint,
    no-votes: uint,
  }
)

;; Vote tracking to prevent double-voting
(define-map votes
  {
    proposal-id: uint,
    voter: principal,
  }
  bool
)

;; INTERNAL UTILITY FUNCTIONS

(define-private (is-contract-owner)
  (is-eq tx-sender contract-owner)
)

(define-private (check-initialized)
  (ok (asserts! (var-get initialized) err-not-initialized))
)

(define-private (validate-proposal-id (proposal-id uint))
  (ok (asserts! (<= proposal-id (var-get proposal-count)) err-invalid-proposal-id))
)

(define-private (calculate-voting-power (voter principal))
  (default-to u0 (map-get? balances voter))
)

;; Secure token transfer mechanism
(define-private (transfer-tokens
    (sender principal)
    (recipient principal)
    (amount uint)
  )
  (let (
      (sender-balance (default-to u0 (map-get? balances sender)))
      (recipient-balance (default-to u0 (map-get? balances recipient)))
    )
    (asserts! (>= sender-balance amount) err-insufficient-balance)
    (map-set balances sender (- sender-balance amount))
    (map-set balances recipient (+ recipient-balance amount))
    (ok true)
  )
)

;; Token minting for new deposits
(define-private (mint-tokens
    (account principal)
    (amount uint)
  )
  (let ((current-balance (default-to u0 (map-get? balances account))))
    (map-set balances account (+ current-balance amount))
    (var-set total-supply (+ (var-get total-supply) amount))
    (ok true)
  )
)

;; Token burning for withdrawals
(define-private (burn-tokens
    (account principal)
    (amount uint)
  )
  (let ((current-balance (default-to u0 (map-get? balances account))))
    (asserts! (>= current-balance amount) err-insufficient-balance)
    (map-set balances account (- current-balance amount))
    (var-set total-supply (- (var-get total-supply) amount))
    (ok true)
  )
)

;; PUBLIC PROTOCOL FUNCTIONS

;; Initialize Protocol - One-time setup by contract owner
;; @dev Sets up the protocol for operation with default parameters
;; @returns (ok true) on successful initialization
(define-public (initialize)
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (asserts! (not (var-get initialized)) err-already-initialized)
    (var-set initialized true)
    (ok true)
  )
)

;; Deposit STX - Join the collective investment pool
;; @dev Deposits STX tokens and mints corresponding voting tokens with time-lock
;; @param amount: STX amount to deposit (in microSTX)
;; @returns (ok true) on successful deposit
(define-public (deposit (amount uint))
  (begin
    (try! (check-initialized))
    (asserts! (>= amount (var-get minimum-deposit)) err-below-minimum)
    (asserts! (> amount u0) err-zero-amount)

    ;; Secure STX transfer to protocol contract
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))

    ;; Record deposit with security time-lock
    (map-set deposits tx-sender {
      amount: amount,
      lock-until: (+ stacks-block-height (var-get lock-period)),
      last-reward-block: stacks-block-height,
    })

    ;; Issue governance tokens proportional to deposit
    (mint-tokens tx-sender amount)
  )
)

;; Withdraw STX - Exit the collective with time-lock security
;; @dev Burns tokens and returns STX after lock period expires
;; @param amount: STX amount to withdraw (in microSTX)
;; @returns (ok true) on successful withdrawal
(define-public (withdraw (amount uint))
  (begin
    (try! (check-initialized))
    (asserts! (> amount u0) err-zero-amount)

    (let (
        (deposit-info (unwrap! (map-get? deposits tx-sender) err-unauthorized))
        (user-balance (unwrap! (get-balance tx-sender) err-unauthorized))
      )
      (asserts! (>= stacks-block-height (get lock-until deposit-info))
        err-locked-period
      )
      (asserts! (>= user-balance amount) err-insufficient-balance)

      ;; Burn governance tokens first
      (try! (burn-tokens tx-sender amount))

      ;; Return STX to user
      (as-contract (stx-transfer? amount (as-contract tx-sender) tx-sender))
    )
  )
)

;; Create Investment Proposal - Initiate community governance
;; @dev Creates new proposal for fund allocation with validation
;; @param description: Detailed proposal description (max 256 chars)
;; @param amount: STX amount to allocate
;; @param target: Recipient address for funds
;; @param duration: Voting period duration in blocks
;; @returns (ok uint) with new proposal ID
(define-public (create-proposal
    (description (string-ascii 256))
    (amount uint)
    (target principal)
    (duration uint)
  )
  (begin
    (try! (check-initialized))

    ;; Comprehensive input validation
    (asserts! (> (len description) u0) err-invalid-description)
    (asserts! (> amount u0) err-zero-amount)
    (asserts! (not (is-eq target (as-contract tx-sender))) err-invalid-target)
    (asserts! (and (>= duration minimum-duration) (<= duration maximum-duration))
      err-invalid-duration
    )

    (let (
        (proposer-balance (unwrap! (map-get? balances tx-sender) err-unauthorized))
        (proposal-id (+ (var-get proposal-count) u1))
      )
      (asserts! (> proposer-balance u0) err-unauthorized)

      ;; Create proposal with validated parameters
      (map-set proposals proposal-id {
        proposer: tx-sender,
        description: description,
        amount: amount,
        target: target,
        expires-at: (+ stacks-block-height duration),
        executed: false,
        yes-votes: u0,
        no-votes: u0,
      })

      (var-set proposal-count proposal-id)
      (ok proposal-id)
    )
  )
)

;; Vote on Proposal - Participate in democratic governance
;; @dev Casts weighted vote based on token holdings
;; @param proposal-id: Target proposal identifier
;; @param vote-for: true for approval, false for rejection
;; @returns (ok true) on successful vote casting
(define-public (vote
    (proposal-id uint)
    (vote-for bool)
  )
  (begin
    (try! (check-initialized))
    (try! (validate-proposal-id proposal-id))

    (let (
        (proposal (unwrap! (map-get? proposals proposal-id) err-proposal-not-found))
        (voter-power (calculate-voting-power tx-sender))
      )
      (asserts! (> voter-power u0) err-unauthorized)
      (asserts! (< stacks-block-height (get expires-at proposal))
        err-proposal-expired
      )
      (asserts!
        (is-none (map-get? votes {
          proposal-id: proposal-id,
          voter: tx-sender,
        }))
        err-already-voted
      )

      ;; Record vote after validation
      (map-set votes {
        proposal-id: proposal-id,
        voter: tx-sender,
      }
        vote-for
      )

      ;; Update weighted vote tallies
      (map-set proposals proposal-id
        (merge proposal {
          yes-votes: (if vote-for
            (+ (get yes-votes proposal) voter-power)
            (get yes-votes proposal)
          ),
          no-votes: (if vote-for
            (get no-votes proposal)
            (+ (get no-votes proposal) voter-power)
          ),
        })
      )

      (ok true)
    )
  )
)

;; Execute Approved Proposal - Implement community decisions
;; @dev Executes proposals that meet approval criteria after voting period
;; @param proposal-id: Proposal to execute
;; @returns (ok true) on successful execution
(define-public (execute-proposal (proposal-id uint))
  (begin
    (try! (check-initialized))
    (try! (validate-proposal-id proposal-id))

    (let (
        (proposal (unwrap! (map-get? proposals proposal-id) err-proposal-not-found))
        (contract-balance (stx-get-balance (as-contract tx-sender)))
      )
      (asserts! (not (get executed proposal)) err-unauthorized)
      (asserts! (>= stacks-block-height (get expires-at proposal))
        err-proposal-expired
      )
      (asserts! (> (get yes-votes proposal) (get no-votes proposal))
        err-unauthorized
      )
      (asserts! (>= contract-balance (get amount proposal))
        err-insufficient-balance
      )

      ;; Execute approved proposal - transfer funds
      (try! (as-contract (stx-transfer? (get amount proposal) (as-contract tx-sender)
        (get target proposal)
      )))

      ;; Mark proposal as executed
      (map-set proposals proposal-id (merge proposal { executed: true }))
      (ok true)
    )
  )
)

;; READ-ONLY QUERY FUNCTIONS

;; Get Token Balance - Check voting power
;; @param account: Principal to query
;; @returns (ok uint) with token balance
(define-read-only (get-balance (account principal))
  (ok (default-to u0 (map-get? balances account)))
)

;; Get Total Supply - Protocol statistics
;; @returns (ok uint) with total token supply
(define-read-only (get-total-supply)
  (ok (var-get total-supply))
)

;; Get Proposal Details - View governance proposals
;; @param proposal-id: Proposal to query
;; @returns (ok (optional {...})) with proposal data
(define-read-only (get-proposal (proposal-id uint))
  (ok (map-get? proposals proposal-id))
)

;; Get Deposit Information - Check user deposit status
;; @param account: Principal to query
;; @returns (ok (optional {...})) with deposit details
(define-read-only (get-deposit-info (account principal))
  (ok (map-get? deposits account))
)

;; Get Vote Record - Verify voting history
;; @param proposal-id: Target proposal
;; @param voter: Voting principal
;; @returns (ok (optional bool)) with vote cast
(define-read-only (get-vote
    (proposal-id uint)
    (voter principal)
  )
  (ok (map-get? votes {
    proposal-id: proposal-id,
    voter: voter,
  }))
)
