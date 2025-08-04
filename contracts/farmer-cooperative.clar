;; Farmer Cooperative Verification Contract
;; Validates that farmers are organized into democratic cooperatives

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-INPUT (err u101))
(define-constant ERR-NOT-FOUND (err u102))
(define-constant ERR-ALREADY-EXISTS (err u103))
(define-constant ERR-INVALID-COOPERATIVE (err u104))

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Data structures
(define-map cooperatives
  { cooperative-id: uint }
  {
    name: (string-ascii 100),
    leader: principal,
    member-count: uint,
    registration-date: uint,
    is-verified: bool,
    democratic-score: uint,
    total-votes-cast: uint
  }
)

(define-map cooperative-members
  { cooperative-id: uint, member: principal }
  {
    join-date: uint,
    voting-power: uint,
    is-active: bool
  }
)

(define-map member-cooperatives
  { member: principal }
  { cooperative-id: uint }
)

(define-map cooperative-votes
  { cooperative-id: uint, proposal-id: uint, voter: principal }
  {
    vote: bool,
    timestamp: uint
  }
)

;; Data variables
(define-data-var next-cooperative-id uint u1)
(define-data-var next-proposal-id uint u1)
(define-data-var min-members-required uint u5)
(define-data-var min-democratic-score uint u70)

;; Read-only functions
(define-read-only (get-cooperative (cooperative-id uint))
  (map-get? cooperatives { cooperative-id: cooperative-id })
)

(define-read-only (get-member-info (cooperative-id uint) (member principal))
  (map-get? cooperative-members { cooperative-id: cooperative-id, member: member })
)

(define-read-only (get-member-cooperative (member principal))
  (map-get? member-cooperatives { member: member })
)

(define-read-only (is-cooperative-verified (cooperative-id uint))
  (match (get-cooperative cooperative-id)
    cooperative (get is-verified cooperative)
    false
  )
)

(define-read-only (get-cooperative-member-count (cooperative-id uint))
  (match (get-cooperative cooperative-id)
    cooperative (get member-count cooperative)
    u0
  )
)

(define-read-only (calculate-democratic-score (cooperative-id uint))
  (match (get-cooperative cooperative-id)
    cooperative
    (let
      (
        (member-count (get member-count cooperative))
        (votes-cast (get total-votes-cast cooperative))
      )
      (if (> member-count u0)
        (/ (* votes-cast u100) member-count)
        u0
      )
    )
    u0
  )
)

;; Public functions
(define-public (register-cooperative (name (string-ascii 100)) (leader principal))
  (let
    (
      (cooperative-id (var-get next-cooperative-id))
      (current-block-height block-height)
    )
    (asserts! (> (len name) u0) ERR-INVALID-INPUT)
    (asserts! (is-none (map-get? cooperatives { cooperative-id: cooperative-id })) ERR-ALREADY-EXISTS)

    (map-set cooperatives
      { cooperative-id: cooperative-id }
      {
        name: name,
        leader: leader,
        member-count: u1,
        registration-date: current-block-height,
        is-verified: false,
        democratic-score: u0,
        total-votes-cast: u0
      }
    )

    (map-set cooperative-members
      { cooperative-id: cooperative-id, member: leader }
      {
        join-date: current-block-height,
        voting-power: u1,
        is-active: true
      }
    )

    (map-set member-cooperatives
      { member: leader }
      { cooperative-id: cooperative-id }
    )

    (var-set next-cooperative-id (+ cooperative-id u1))
    (ok cooperative-id)
  )
)

(define-public (join-cooperative (cooperative-id uint) (member principal))
  (let
    (
      (cooperative (unwrap! (get-cooperative cooperative-id) ERR-NOT-FOUND))
      (current-member-count (get member-count cooperative))
      (current-block-height block-height)
    )
    (asserts! (is-none (get-member-cooperative member)) ERR-ALREADY-EXISTS)
    (asserts! (is-none (get-member-info cooperative-id member)) ERR-ALREADY-EXISTS)

    (map-set cooperative-members
      { cooperative-id: cooperative-id, member: member }
      {
        join-date: current-block-height,
        voting-power: u1,
        is-active: true
      }
    )

    (map-set member-cooperatives
      { member: member }
      { cooperative-id: cooperative-id }
    )

    (map-set cooperatives
      { cooperative-id: cooperative-id }
      (merge cooperative { member-count: (+ current-member-count u1) })
    )

    (ok true)
  )
)

(define-public (cast-vote (cooperative-id uint) (proposal-id uint) (vote bool))
  (let
    (
      (cooperative (unwrap! (get-cooperative cooperative-id) ERR-NOT-FOUND))
      (member-info (unwrap! (get-member-info cooperative-id tx-sender) ERR-NOT-AUTHORIZED))
      (current-votes (get total-votes-cast cooperative))
    )
    (asserts! (get is-active member-info) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? cooperative-votes
      { cooperative-id: cooperative-id, proposal-id: proposal-id, voter: tx-sender })) ERR-ALREADY-EXISTS)

    (map-set cooperative-votes
      { cooperative-id: cooperative-id, proposal-id: proposal-id, voter: tx-sender }
      {
        vote: vote,
        timestamp: block-height
      }
    )

    (map-set cooperatives
      { cooperative-id: cooperative-id }
      (merge cooperative { total-votes-cast: (+ current-votes u1) })
    )

    (ok true)
  )
)

(define-public (verify-cooperative (cooperative-id uint))
  (let
    (
      (cooperative (unwrap! (get-cooperative cooperative-id) ERR-NOT-FOUND))
      (member-count (get member-count cooperative))
      (democratic-score (calculate-democratic-score cooperative-id))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (>= member-count (var-get min-members-required)) ERR-INVALID-COOPERATIVE)
    (asserts! (>= democratic-score (var-get min-democratic-score)) ERR-INVALID-COOPERATIVE)

    (map-set cooperatives
      { cooperative-id: cooperative-id }
      (merge cooperative {
        is-verified: true,
        democratic-score: democratic-score
      })
    )

    (ok true)
  )
)

(define-public (update-min-requirements (min-members uint) (min-score uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> min-members u0) ERR-INVALID-INPUT)
    (asserts! (<= min-score u100) ERR-INVALID-INPUT)

    (var-set min-members-required min-members)
    (var-set min-democratic-score min-score)
    (ok true)
  )
)

(define-public (remove-member (cooperative-id uint) (member principal))
  (let
    (
      (cooperative (unwrap! (get-cooperative cooperative-id) ERR-NOT-FOUND))
      (member-info (unwrap! (get-member-info cooperative-id member) ERR-NOT-FOUND))
      (current-member-count (get member-count cooperative))
    )
    (asserts! (or (is-eq tx-sender (get leader cooperative)) (is-eq tx-sender CONTRACT-OWNER)) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active member-info) ERR-NOT-FOUND)

    (map-set cooperative-members
      { cooperative-id: cooperative-id, member: member }
      (merge member-info { is-active: false })
    )

    (map-delete member-cooperatives { member: member })

    (map-set cooperatives
      { cooperative-id: cooperative-id }
      (merge cooperative { member-count: (- current-member-count u1) })
    )

    (ok true)
  )
)
