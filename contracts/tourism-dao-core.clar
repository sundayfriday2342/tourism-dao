;; Tourism DAO - Decentralized Local Tourism Promotion Platform
;; A comprehensive smart contract for community-driven tourism initiative management

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-member (err u101))
(define-constant err-already-member (err u102))
(define-constant err-insufficient-stake (err u103))
(define-constant err-insufficient-funds (err u104))
(define-constant err-proposal-not-found (err u105))
(define-constant err-invalid-proposal-state (err u106))
(define-constant err-already-voted (err u107))
(define-constant err-voting-period-ended (err u108))
(define-constant err-voting-period-active (err u109))
(define-constant err-quorum-not-met (err u110))
(define-constant err-proposal-not-approved (err u111))
(define-constant err-invalid-milestone (err u112))
(define-constant err-milestone-already-completed (err u113))
(define-constant err-invalid-category (err u114))
(define-constant err-max-proposals-reached (err u115))
(define-constant err-insufficient-deposit (err u116))

;; Configuration Constants
(define-constant minimum-stake u100)
(define-constant proposal-deposit u50)
(define-constant voting-period u1440) ;; ~10 days in blocks
(define-constant quorum-percentage u30)
(define-constant approval-threshold u60)
(define-constant max-active-proposals u20)

;; Data Variables
(define-data-var treasury-balance uint u0)
(define-data-var total-members uint u0)
(define-data-var total-proposals uint u0)
(define-data-var total-voting-power uint u0)
(define-data-var active-proposal-count uint u0)

;; Data Maps
(define-map members
  principal
  {
    stake-amount: uint,
    reputation: uint,
    joined-at: uint,
    total-votes-cast: uint,
    proposals-created: uint
  }
)

(define-map proposals
  uint
  {
    proposer: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    category: (string-ascii 20),
    budget-required: uint,
    created-at: uint,
    voting-ends-at: uint,
    status: (string-ascii 20),
    yes-votes: uint,
    no-votes: uint,
    total-votes: uint,
    funds-released: uint,
    milestones-completed: uint,
    total-milestones: uint
  }
)

(define-map proposal-votes
  { proposal-id: uint, voter: principal }
  { vote: bool, voting-power: uint, voted-at: uint }
)

(define-map proposal-milestones
  { proposal-id: uint, milestone-id: uint }
  {
    description: (string-ascii 200),
    amount: uint,
    completed: bool,
    completed-at: uint
  }
)

;; Read-only functions

(define-read-only (get-member-info (member principal))
  (map-get? members member)
)

(define-read-only (get-proposal-info (proposal-id uint))
  (map-get? proposals proposal-id)
)

(define-read-only (get-vote-info (proposal-id uint) (voter principal))
  (map-get? proposal-votes { proposal-id: proposal-id, voter: voter })
)

(define-read-only (get-milestone-info (proposal-id uint) (milestone-id uint))
  (map-get? proposal-milestones { proposal-id: proposal-id, milestone-id: milestone-id })
)

(define-read-only (get-treasury-balance)
  (ok (var-get treasury-balance))
)

(define-read-only (get-total-members)
  (ok (var-get total-members))
)

(define-read-only (get-total-proposals)
  (ok (var-get total-proposals))
)

(define-read-only (get-total-voting-power)
  (ok (var-get total-voting-power))
)

(define-read-only (get-active-proposal-count)
  (ok (var-get active-proposal-count))
)

(define-read-only (is-member (account principal))
  (ok (is-some (map-get? members account)))
)

(define-read-only (calculate-voting-power (member principal))
  (let
    (
      (member-data (unwrap! (map-get? members member) (err u0)))
      (stake (get stake-amount member-data))
      (reputation (get reputation member-data))
    )
    (ok (+ stake (/ reputation u10)))
  )
)

(define-read-only (get-proposal-result (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-proposal-not-found))
      (yes-votes (get yes-votes proposal))
      (no-votes (get no-votes proposal))
      (total-votes (get total-votes proposal))
      (required-quorum (/ (* (var-get total-voting-power) quorum-percentage) u100))
      (approval-votes (/ (* total-votes approval-threshold) u100))
    )
    (ok {
      quorum-met: (>= total-votes required-quorum),
      approved: (>= yes-votes approval-votes),
      yes-votes: yes-votes,
      no-votes: no-votes,
      total-votes: total-votes
    })
  )
)

;; Public functions

(define-public (join-dao (stake-amount uint))
  (let
    (
      (sender tx-sender)
    )
    (asserts! (is-none (map-get? members sender)) err-already-member)
    (asserts! (>= stake-amount minimum-stake) err-insufficient-stake)
    
    (map-set members sender {
      stake-amount: stake-amount,
      reputation: u0,
      joined-at: stacks-block-height,
      total-votes-cast: u0,
      proposals-created: u0
    })
    
    (var-set total-members (+ (var-get total-members) u1))
    (var-set total-voting-power (+ (var-get total-voting-power) stake-amount))
    
    (ok true)
  )
)

(define-public (increase-stake (additional-amount uint))
  (let
    (
      (sender tx-sender)
      (member-data (unwrap! (map-get? members sender) err-not-member))
      (current-stake (get stake-amount member-data))
      (new-stake (+ current-stake additional-amount))
    )
    (map-set members sender
      (merge member-data { stake-amount: new-stake })
    )
    
    (var-set total-voting-power (+ (var-get total-voting-power) additional-amount))
    
    (ok new-stake)
  )
)

(define-public (contribute-to-treasury (amount uint))
  (let
    (
      (sender tx-sender)
    )
    (asserts! (> amount u0) err-insufficient-funds)
    
    (var-set treasury-balance (+ (var-get treasury-balance) amount))
    
    (ok (var-get treasury-balance))
  )
)

(define-public (create-proposal
  (title (string-ascii 100))
  (description (string-ascii 500))
  (category (string-ascii 20))
  (budget-required uint)
  (total-milestones uint)
)
  (let
    (
      (sender tx-sender)
      (member-data (unwrap! (map-get? members sender) err-not-member))
      (proposal-id (+ (var-get total-proposals) u1))
    )
    (asserts! (< (var-get active-proposal-count) max-active-proposals) err-max-proposals-reached)
    (asserts! (>= (get stake-amount member-data) proposal-deposit) err-insufficient-deposit)
    
    (map-set proposals proposal-id {
      proposer: sender,
      title: title,
      description: description,
      category: category,
      budget-required: budget-required,
      created-at: stacks-block-height,
      voting-ends-at: (+ stacks-block-height voting-period),
      status: "active",
      yes-votes: u0,
      no-votes: u0,
      total-votes: u0,
      funds-released: u0,
      milestones-completed: u0,
      total-milestones: total-milestones
    })
    
    (map-set members sender
      (merge member-data {
        proposals-created: (+ (get proposals-created member-data) u1)
      })
    )
    
    (var-set total-proposals proposal-id)
    (var-set active-proposal-count (+ (var-get active-proposal-count) u1))
    
    (ok proposal-id)
  )
)

(define-public (cast-vote (proposal-id uint) (vote-yes bool))
  (let
    (
      (sender tx-sender)
      (member-data (unwrap! (map-get? members sender) err-not-member))
      (proposal (unwrap! (map-get? proposals proposal-id) err-proposal-not-found))
      (voting-power (unwrap! (calculate-voting-power sender) err-not-member))
    )
    (asserts! (is-none (map-get? proposal-votes { proposal-id: proposal-id, voter: sender })) err-already-voted)
    (asserts! (is-eq (get status proposal) "active") err-invalid-proposal-state)
    (asserts! (<= stacks-block-height (get voting-ends-at proposal)) err-voting-period-ended)
    
    (map-set proposal-votes
      { proposal-id: proposal-id, voter: sender }
      { vote: vote-yes, voting-power: voting-power, voted-at: stacks-block-height }
    )
    
    (map-set proposals proposal-id
      (merge proposal {
        yes-votes: (if vote-yes (+ (get yes-votes proposal) voting-power) (get yes-votes proposal)),
        no-votes: (if vote-yes (get no-votes proposal) (+ (get no-votes proposal) voting-power)),
        total-votes: (+ (get total-votes proposal) voting-power)
      })
    )
    
    (map-set members sender
      (merge member-data {
        total-votes-cast: (+ (get total-votes-cast member-data) u1),
        reputation: (+ (get reputation member-data) u1)
      })
    )
    
    (ok true)
  )
)

(define-public (finalize-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-proposal-not-found))
      (result (unwrap! (get-proposal-result proposal-id) err-proposal-not-found))
      (quorum-met (get quorum-met result))
      (approved (get approved result))
    )
    (asserts! (is-eq (get status proposal) "active") err-invalid-proposal-state)
    (asserts! (> stacks-block-height (get voting-ends-at proposal)) err-voting-period-active)
    
    (let
      (
        (new-status (if (and quorum-met approved) "approved" "rejected"))
        (proposer (get proposer proposal))
        (proposer-data (unwrap! (map-get? members proposer) err-not-member))
      )
      (map-set proposals proposal-id
        (merge proposal { status: new-status })
      )
      
      (if (is-eq new-status "approved")
        (map-set members proposer
          (merge proposer-data {
            reputation: (+ (get reputation proposer-data) u10)
          })
        )
        true
      )
      
      (var-set active-proposal-count (- (var-get active-proposal-count) u1))
      
      (ok new-status)
    )
  )
)

(define-public (add-milestone
  (proposal-id uint)
  (milestone-id uint)
  (description (string-ascii 200))
  (amount uint)
)
  (let
    (
      (sender tx-sender)
      (proposal (unwrap! (map-get? proposals proposal-id) err-proposal-not-found))
    )
    (asserts! (is-eq sender (get proposer proposal)) err-owner-only)
    (asserts! (is-eq (get status proposal) "approved") err-proposal-not-approved)
    (asserts! (is-none (map-get? proposal-milestones { proposal-id: proposal-id, milestone-id: milestone-id })) err-milestone-already-completed)
    
    (map-set proposal-milestones
      { proposal-id: proposal-id, milestone-id: milestone-id }
      {
        description: description,
        amount: amount,
        completed: false,
        completed-at: u0
      }
    )
    
    (ok true)
  )
)

(define-public (complete-milestone (proposal-id uint) (milestone-id uint))
  (let
    (
      (sender tx-sender)
      (proposal (unwrap! (map-get? proposals proposal-id) err-proposal-not-found))
      (milestone (unwrap! (map-get? proposal-milestones { proposal-id: proposal-id, milestone-id: milestone-id }) err-invalid-milestone))
    )
    (asserts! (is-eq sender contract-owner) err-owner-only)
    (asserts! (is-eq (get status proposal) "approved") err-proposal-not-approved)
    (asserts! (not (get completed milestone)) err-milestone-already-completed)
    
    (let
      (
        (milestone-amount (get amount milestone))
        (current-treasury (var-get treasury-balance))
      )
      (asserts! (>= current-treasury milestone-amount) err-insufficient-funds)
      
      (map-set proposal-milestones
        { proposal-id: proposal-id, milestone-id: milestone-id }
        (merge milestone {
          completed: true,
          completed-at: stacks-block-height
        })
      )
      
      (map-set proposals proposal-id
        (merge proposal {
          funds-released: (+ (get funds-released proposal) milestone-amount),
          milestones-completed: (+ (get milestones-completed proposal) u1)
        })
      )
      
      (var-set treasury-balance (- current-treasury milestone-amount))
      
      (if (is-eq (+ (get milestones-completed proposal) u1) (get total-milestones proposal))
        (map-set proposals proposal-id
          (merge proposal { status: "completed" })
        )
        true
      )
      
      (ok milestone-amount)
    )
  )
)

(define-public (cancel-proposal (proposal-id uint))
  (let
    (
      (sender tx-sender)
      (proposal (unwrap! (map-get? proposals proposal-id) err-proposal-not-found))
    )
    (asserts! (or (is-eq sender (get proposer proposal)) (is-eq sender contract-owner)) err-owner-only)
    (asserts! (or (is-eq (get status proposal) "active") (is-eq (get status proposal) "approved")) err-invalid-proposal-state)
    
    (map-set proposals proposal-id
      (merge proposal { status: "cancelled" })
    )
    
    (if (is-eq (get status proposal) "active")
      (var-set active-proposal-count (- (var-get active-proposal-count) u1))
      true
    )
    
    (ok true)
  )
)

(define-public (update-member-reputation (member principal) (reputation-change int))
  (let
    (
      (sender tx-sender)
      (member-data (unwrap! (map-get? members member) err-not-member))
      (current-reputation (get reputation member-data))
    )
    (asserts! (is-eq sender contract-owner) err-owner-only)
    
    (let
      (
        (new-reputation
          (if (>= reputation-change 0)
            (+ current-reputation (to-uint reputation-change))
            (if (>= current-reputation (to-uint (* reputation-change -1)))
              (- current-reputation (to-uint (* reputation-change -1)))
              u0
            )
          )
        )
      )
      (map-set members member
        (merge member-data { reputation: new-reputation })
      )
      
      (ok new-reputation)
    )
  )
)

;; title: tourism-dao-core
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

