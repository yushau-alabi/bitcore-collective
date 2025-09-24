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