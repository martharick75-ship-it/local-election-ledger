;; Local Election Voting Ledger
;; A transparent, tamper-proof on-chain election management system

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-timing (err u104))
(define-constant err-registration-closed (err u105))
(define-constant err-registration-not-started (err u106))
(define-constant err-voting-closed (err u107))
(define-constant err-voting-not-started (err u108))
(define-constant err-already-registered (err u109))
(define-constant err-not-registered (err u110))
(define-constant err-already-voted (err u111))
(define-constant err-invalid-candidate (err u112))
(define-constant err-election-not-active (err u113))
(define-constant err-invalid-election-id (err u114))
(define-constant err-invalid-parameters (err u115))

;; Data Variables
(define-data-var election-nonce uint u0)
(define-data-var candidate-nonce uint u0)

;; Data Maps

;; Election metadata and configuration
(define-map elections
  { election-id: uint }
  {
    title: (string-ascii 100),
    description: (string-ascii 500),
    administrator: principal,
    registration-start: uint,
    registration-end: uint,
    voting-start: uint,
    voting-end: uint,
    total-candidates: uint,
    total-registered-voters: uint,
    total-votes-cast: uint,
    is-active: bool,
    created-at-block: uint
  }
)

;; Candidate information per election
(define-map candidates
  { election-id: uint, candidate-id: uint }
  {
    name: (string-ascii 50),
    description: (string-ascii 200),
    vote-count: uint,
    is-active: bool
  }
)

;; Voter registration status per election
(define-map voter-registrations
  { election-id: uint, voter: principal }
  {
    registered: bool,
    registered-at-block: uint,
    has-voted: bool,
    voted-at-block: uint,
    voted-for-candidate: uint
  }
)

;; Track all candidates in an election
(define-map election-candidates
  { election-id: uint, index: uint }
  { candidate-id: uint }
)

;; Election results summary
(define-map election-results
  { election-id: uint }
  {
    total-votes: uint,
    total-voters: uint,
    winning-candidate-id: uint,
    winning-vote-count: uint,
    is-finalized: bool
  }
)

;; Read-only functions

;; Get current election nonce
(define-read-only (get-election-nonce)
  (ok (var-get election-nonce))
)

;; Get election details
(define-read-only (get-election (election-id uint))
  (ok (map-get? elections { election-id: election-id }))
)

;; Get candidate details
(define-read-only (get-candidate (election-id uint) (candidate-id uint))
  (ok (map-get? candidates { election-id: election-id, candidate-id: candidate-id }))
)

;; Get voter registration status
(define-read-only (get-voter-registration (election-id uint) (voter principal))
  (ok (map-get? voter-registrations { election-id: election-id, voter: voter }))
)

;; Get election results
(define-read-only (get-election-results (election-id uint))
  (ok (map-get? election-results { election-id: election-id }))
)

;; Check if voter is registered
(define-read-only (is-voter-registered (election-id uint) (voter principal))
  (match (map-get? voter-registrations { election-id: election-id, voter: voter })
    registration (ok (get registered registration))
    (ok false)
  )
)

;; Check if voter has voted
(define-read-only (has-voter-voted (election-id uint) (voter principal))
  (match (map-get? voter-registrations { election-id: election-id, voter: voter })
    registration (ok (get has-voted registration))
    (ok false)
  )
)

;; Get candidate vote count
(define-read-only (get-candidate-votes (election-id uint) (candidate-id uint))
  (match (map-get? candidates { election-id: election-id, candidate-id: candidate-id })
    candidate (ok (get vote-count candidate))
    err-not-found
  )
)

;; Check if registration is open
(define-read-only (is-registration-open (election-id uint) (current-block uint))
  (match (map-get? elections { election-id: election-id })
    election
      (let
        (
          (reg-start (get registration-start election))
          (reg-end (get registration-end election))
        )
        (ok (and (>= current-block reg-start) (<= current-block reg-end) (get is-active election)))
      )
    err-not-found
  )
)

;; Check if voting is open
(define-read-only (is-voting-open (election-id uint) (current-block uint))
  (match (map-get? elections { election-id: election-id })
    election
      (let
        (
          (vote-start (get voting-start election))
          (vote-end (get voting-end election))
        )
        (ok (and (>= current-block vote-start) (<= current-block vote-end) (get is-active election)))
      )
    err-not-found
  )
)

;; Get all candidates for an election
(define-read-only (get-candidate-by-index (election-id uint) (index uint))
  (match (map-get? election-candidates { election-id: election-id, index: index })
    entry (ok (some (get candidate-id entry)))
    (ok none)
  )
)

;; Public functions

;; Create a new election
(define-public (create-election
    (title (string-ascii 100))
    (description (string-ascii 500))
    (registration-start uint)
    (registration-end uint)
    (voting-start uint)
    (voting-end uint)
  )
  (let
    (
      (election-id (var-get election-nonce))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (< registration-start registration-end) err-invalid-timing)
    (asserts! (< registration-end voting-start) err-invalid-timing)
    (asserts! (< voting-start voting-end) err-invalid-timing)
    (asserts! (>= registration-start current-block) err-invalid-timing)
    
    (map-set elections
      { election-id: election-id }
      {
        title: title,
        description: description,
        administrator: tx-sender,
        registration-start: registration-start,
        registration-end: registration-end,
        voting-start: voting-start,
        voting-end: voting-end,
        total-candidates: u0,
        total-registered-voters: u0,
        total-votes-cast: u0,
        is-active: true,
        created-at-block: current-block
      }
    )
    
    (map-set election-results
      { election-id: election-id }
      {
        total-votes: u0,
        total-voters: u0,
        winning-candidate-id: u0,
        winning-vote-count: u0,
        is-finalized: false
      }
    )
    
    (var-set election-nonce (+ election-id u1))
    (ok election-id)
  )
)

;; Add a candidate to an election
(define-public (add-candidate
    (election-id uint)
    (name (string-ascii 50))
    (description (string-ascii 200))
  )
  (let
    (
      (election (unwrap! (map-get? elections { election-id: election-id }) err-not-found))
      (candidate-id (var-get candidate-nonce))
      (current-candidates (get total-candidates election))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq tx-sender (get administrator election)) err-unauthorized)
    (asserts! (get is-active election) err-election-not-active)
    (asserts! (< current-block (get registration-start election)) err-invalid-timing)
    
    (map-set candidates
      { election-id: election-id, candidate-id: candidate-id }
      {
        name: name,
        description: description,
        vote-count: u0,
        is-active: true
      }
    )
    
    (map-set election-candidates
      { election-id: election-id, index: current-candidates }
      { candidate-id: candidate-id }
    )
    
    (map-set elections
      { election-id: election-id }
      (merge election { total-candidates: (+ current-candidates u1) })
    )
    
    (var-set candidate-nonce (+ candidate-id u1))
    (ok candidate-id)
  )
)

;; Register as a voter for an election
(define-public (register-voter (election-id uint))
  (let
    (
      (election (unwrap! (map-get? elections { election-id: election-id }) err-not-found))
      (current-block stacks-block-height)
      (existing-registration (map-get? voter-registrations { election-id: election-id, voter: tx-sender }))
    )
    (asserts! (get is-active election) err-election-not-active)
    (asserts! (>= current-block (get registration-start election)) err-registration-not-started)
    (asserts! (<= current-block (get registration-end election)) err-registration-closed)
    (asserts! (is-none existing-registration) err-already-registered)
    
    (map-set voter-registrations
      { election-id: election-id, voter: tx-sender }
      {
        registered: true,
        registered-at-block: current-block,
        has-voted: false,
        voted-at-block: u0,
        voted-for-candidate: u0
      }
    )
    
    (map-set elections
      { election-id: election-id }
      (merge election { total-registered-voters: (+ (get total-registered-voters election) u1) })
    )
    
    (ok true)
  )
)

;; Cast a vote
(define-public (cast-vote (election-id uint) (candidate-id uint))
  (let
    (
      (election (unwrap! (map-get? elections { election-id: election-id }) err-not-found))
      (voter-reg (unwrap! (map-get? voter-registrations { election-id: election-id, voter: tx-sender }) err-not-registered))
      (candidate (unwrap! (map-get? candidates { election-id: election-id, candidate-id: candidate-id }) err-invalid-candidate))
      (current-block stacks-block-height)
      (results (unwrap! (map-get? election-results { election-id: election-id }) err-not-found))
    )
    (asserts! (get is-active election) err-election-not-active)
    (asserts! (get registered voter-reg) err-not-registered)
    (asserts! (not (get has-voted voter-reg)) err-already-voted)
    (asserts! (>= current-block (get voting-start election)) err-voting-not-started)
    (asserts! (<= current-block (get voting-end election)) err-voting-closed)
    (asserts! (get is-active candidate) err-invalid-candidate)
    
    ;; Update voter record
    (map-set voter-registrations
      { election-id: election-id, voter: tx-sender }
      (merge voter-reg {
        has-voted: true,
        voted-at-block: current-block,
        voted-for-candidate: candidate-id
      })
    )
    
    ;; Increment candidate vote count
    (map-set candidates
      { election-id: election-id, candidate-id: candidate-id }
      (merge candidate { vote-count: (+ (get vote-count candidate) u1) })
    )
    
    ;; Update election totals
    (map-set elections
      { election-id: election-id }
      (merge election { total-votes-cast: (+ (get total-votes-cast election) u1) })
    )
    
    ;; Update results with new vote count
    (let
      (
        (new-vote-count (+ (get vote-count candidate) u1))
        (current-winning-count (get winning-vote-count results))
      )
      (if (> new-vote-count current-winning-count)
        (map-set election-results
          { election-id: election-id }
          (merge results {
            total-votes: (+ (get total-votes results) u1),
            winning-candidate-id: candidate-id,
            winning-vote-count: new-vote-count
          })
        )
        (map-set election-results
          { election-id: election-id }
          (merge results { total-votes: (+ (get total-votes results) u1) })
        )
      )
    )
    
    (ok true)
  )
)

;; Finalize election results
(define-public (finalize-election (election-id uint))
  (let
    (
      (election (unwrap! (map-get? elections { election-id: election-id }) err-not-found))
      (results (unwrap! (map-get? election-results { election-id: election-id }) err-not-found))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq tx-sender (get administrator election)) err-unauthorized)
    (asserts! (> current-block (get voting-end election)) err-voting-not-started)
    (asserts! (not (get is-finalized results)) err-already-exists)
    
    (map-set election-results
      { election-id: election-id }
      (merge results {
        is-finalized: true,
        total-voters: (get total-registered-voters election)
      })
    )
    
    (ok true)
  )
)

;; Deactivate an election (emergency function)
(define-public (deactivate-election (election-id uint))
  (let
    (
      (election (unwrap! (map-get? elections { election-id: election-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (get is-active election) err-election-not-active)
    
    (map-set elections
      { election-id: election-id }
      (merge election { is-active: false })
    )
    
    (ok true)
  )
)

;; Get voter participation rate
(define-read-only (get-participation-rate (election-id uint))
  (match (map-get? elections { election-id: election-id })
    election
      (let
        (
          (total-voters (get total-registered-voters election))
          (total-votes (get total-votes-cast election))
        )
        (if (> total-voters u0)
          (ok (/ (* total-votes u100) total-voters))
          (ok u0)
        )
      )
    err-not-found
  )
)

;; Verify election integrity
(define-read-only (verify-election-integrity (election-id uint))
  (match (map-get? elections { election-id: election-id })
    election
      (match (map-get? election-results { election-id: election-id })
        results
          (ok {
            election-id: election-id,
            total-candidates: (get total-candidates election),
            registered-voters: (get total-registered-voters election),
            votes-cast: (get total-votes-cast election),
            results-total: (get total-votes results),
            is-consistent: (is-eq (get total-votes-cast election) (get total-votes results)),
            is-finalized: (get is-finalized results)
          })
        err-not-found
      )
    err-not-found
  )
)

;; title: voting-ledger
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

