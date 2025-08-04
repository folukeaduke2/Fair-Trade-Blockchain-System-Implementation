;; Community Development Investment Contract
;; Directs a portion of profits to community development projects in farming regions

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-INPUT (err u101))
(define-constant ERR-NOT-FOUND (err u102))
(define-constant ERR-ALREADY-EXISTS (err u103))
(define-constant ERR-INSUFFICIENT-FUNDS (err u104))

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Data structures
(define-map community-projects
  { project-id: uint }
  {
    name: (string-ascii 100),
    description: (string-ascii 500),
    region: (string-ascii 50),
    project-type: (string-ascii 30),
    target-amount: uint,
    raised-amount: uint,
    start-date: uint,
    end-date: uint,
    status: (string-ascii 20),
    beneficiaries: uint,
    project-manager: principal,
    cooperative-id: uint
  }
)

(define-map project-contributions
  { project-id: uint, contributor: principal }
  {
    amount: uint,
    contribution-date: uint,
    source-type: (string-ascii 20)
  }
)

(define-map community-funds
  { region: (string-ascii 50) }
  {
    total-collected: uint,
    total-allocated: uint,
    available-balance: uint,
    last-distribution: uint,
    active-projects: uint
  }
)

(define-map profit-sharing-rules
  { cooperative-id: uint }
  {
    community-percentage: uint,
    education-percentage: uint,
    infrastructure-percentage: uint,
    healthcare-percentage: uint,
    environmental-percentage: uint,
    last-updated: uint
  }
)

(define-map transaction-fees
  { transaction-id: uint }
  {
    amount: uint,
    fee-percentage: uint,
    community-portion: uint,
    transaction-date: uint,
    cooperative-id: uint,
    region: (string-ascii 50)
  }
)

(define-map project-milestones
  { project-id: uint, milestone-id: uint }
  {
    description: (string-ascii 200),
    target-date: uint,
    completion-date: (optional uint),
    budget-allocated: uint,
    budget-spent: uint,
    is-completed: bool
  }
)

;; Data variables
(define-data-var next-project-id uint u1)
(define-data-var next-transaction-id uint u1)
(define-data-var next-milestone-id uint u1)
(define-data-var default-community-fee uint u5)
(define-data-var minimum-project-amount uint u1000)

;; Read-only functions
(define-read-only (get-community-project (project-id uint))
  (map-get? community-projects { project-id: project-id })
)

(define-read-only (get-project-contribution (project-id uint) (contributor principal))
  (map-get? project-contributions { project-id: project-id, contributor: contributor })
)

(define-read-only (get-community-funds (region (string-ascii 50)))
  (map-get? community-funds { region: region })
)

(define-read-only (get-profit-sharing-rules (cooperative-id uint))
  (map-get? profit-sharing-rules { cooperative-id: cooperative-id })
)

(define-read-only (get-transaction-fee (transaction-id uint))
  (map-get? transaction-fees { transaction-id: transaction-id })
)

(define-read-only (get-project-milestone (project-id uint) (milestone-id uint))
  (map-get? project-milestones { project-id: project-id, milestone-id: milestone-id })
)

(define-read-only (calculate-community-contribution (transaction-amount uint) (cooperative-id uint))
  (match (get-profit-sharing-rules cooperative-id)
    rules
    (let
      (
        (community-percentage (get community-percentage rules))
      )
      (/ (* transaction-amount community-percentage) u100)
    )
    (/ (* transaction-amount (var-get default-community-fee)) u100)
  )
)

(define-read-only (get-project-funding-status (project-id uint))
  (match (get-community-project project-id)
    project
    {
      target-amount: (get target-amount project),
      raised-amount: (get raised-amount project),
      funding-percentage: (if (> (get target-amount project) u0)
        (/ (* (get raised-amount project) u100) (get target-amount project))
        u0),
      remaining-needed: (if (> (get target-amount project) (get raised-amount project))
        (- (get target-amount project) (get raised-amount project))
        u0),
      is-fully-funded: (>= (get raised-amount project) (get target-amount project))
    }
    {
      target-amount: u0,
      raised-amount: u0,
      funding-percentage: u0,
      remaining-needed: u0,
      is-fully-funded: false
    }
  )
)

(define-read-only (get-region-impact-summary (region (string-ascii 50)))
  (match (get-community-funds region)
    funds
    {
      total-invested: (get total-allocated funds),
      available-funds: (get available-balance funds),
      active-projects: (get active-projects funds),
      investment-efficiency: (if (> (get total-collected funds) u0)
        (/ (* (get total-allocated funds) u100) (get total-collected funds))
        u0)
    }
    {
      total-invested: u0,
      available-funds: u0,
      active-projects: u0,
      investment-efficiency: u0
    }
  )
)

;; Public functions
(define-public (create-community-project
  (name (string-ascii 100))
  (description (string-ascii 500))
  (region (string-ascii 50))
  (project-type (string-ascii 30))
  (target-amount uint)
  (end-date uint)
  (beneficiaries uint)
  (cooperative-id uint))
  (let
    (
      (project-id (var-get next-project-id))
      (current-block-height block-height)
    )
    (asserts! (> (len name) u0) ERR-INVALID-INPUT)
    (asserts! (> (len description) u0) ERR-INVALID-INPUT)
    (asserts! (> (len region) u0) ERR-INVALID-INPUT)
    (asserts! (>= target-amount (var-get minimum-project-amount)) ERR-INVALID-INPUT)
    (asserts! (> end-date current-block-height) ERR-INVALID-INPUT)
    (asserts! (> beneficiaries u0) ERR-INVALID-INPUT)

    (map-set community-projects
      { project-id: project-id }
      {
        name: name,
        description: description,
        region: region,
        project-type: project-type,
        target-amount: target-amount,
        raised-amount: u0,
        start-date: current-block-height,
        end-date: end-date,
        status: "active",
        beneficiaries: beneficiaries,
        project-manager: tx-sender,
        cooperative-id: cooperative-id
      }
    )

    ;; Update region active projects count
    (match (get-community-funds region)
      funds
      (map-set community-funds
        { region: region }
        (merge funds { active-projects: (+ (get active-projects funds) u1) }))
      (map-set community-funds
        { region: region }
        {
          total-collected: u0,
          total-allocated: u0,
          available-balance: u0,
          last-distribution: current-block-height,
          active-projects: u1
        })
    )

    (var-set next-project-id (+ project-id u1))
    (ok project-id)
  )
)

(define-public (contribute-to-project (project-id uint) (amount uint))
  (let
    (
      (project (unwrap! (get-community-project project-id) ERR-NOT-FOUND))
      (current-block-height block-height)
    )
    (asserts! (is-eq (get status project) "active") ERR-INVALID-INPUT)
    (asserts! (< current-block-height (get end-date project)) ERR-INVALID-INPUT)
    (asserts! (> amount u0) ERR-INVALID-INPUT)

    ;; Record contribution
    (match (get-project-contribution project-id tx-sender)
      existing-contribution
      (map-set project-contributions
        { project-id: project-id, contributor: tx-sender }
        (merge existing-contribution {
          amount: (+ (get amount existing-contribution) amount),
          contribution-date: current-block-height
        }))
      (map-set project-contributions
        { project-id: project-id, contributor: tx-sender }
        {
          amount: amount,
          contribution-date: current-block-height,
          source-type: "direct"
        })
    )

    ;; Update project raised amount
    (map-set community-projects
      { project-id: project-id }
      (merge project { raised-amount: (+ (get raised-amount project) amount) })
    )

    (ok true)
  )
)

(define-public (process-transaction-fee
  (transaction-amount uint)
  (cooperative-id uint)
  (region (string-ascii 50)))
  (let
    (
      (transaction-id (var-get next-transaction-id))
      (community-contribution (calculate-community-contribution transaction-amount cooperative-id))
      (fee-percentage (match (get-profit-sharing-rules cooperative-id)
        rules (get community-percentage rules)
        (var-get default-community-fee)))
      (current-block-height block-height)
    )
    (asserts! (> transaction-amount u0) ERR-INVALID-INPUT)
    (asserts! (> (len region) u0) ERR-INVALID-INPUT)

    ;; Record transaction fee
    (map-set transaction-fees
      { transaction-id: transaction-id }
      {
        amount: transaction-amount,
        fee-percentage: fee-percentage,
        community-portion: community-contribution,
        transaction-date: current-block-height,
        cooperative-id: cooperative-id,
        region: region
      }
    )

    ;; Update community funds
    (match (get-community-funds region)
      funds
      (map-set community-funds
        { region: region }
        (merge funds {
          total-collected: (+ (get total-collected funds) community-contribution),
          available-balance: (+ (get available-balance funds) community-contribution)
        }))
      (map-set community-funds
        { region: region }
        {
          total-collected: community-contribution,
          total-allocated: u0,
          available-balance: community-contribution,
          last-distribution: current-block-height,
          active-projects: u0
        })
    )

    (var-set next-transaction-id (+ transaction-id u1))
    (ok transaction-id)
  )
)

(define-public (allocate-funds-to-project (project-id uint) (amount uint))
  (let
    (
      (project (unwrap! (get-community-project project-id) ERR-NOT-FOUND))
      (region (get region project))
      (funds (unwrap! (get-community-funds region) ERR-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status project) "active") ERR-INVALID-INPUT)
    (asserts! (<= amount (get available-balance funds)) ERR-INSUFFICIENT-FUNDS)
    (asserts! (> amount u0) ERR-INVALID-INPUT)

    ;; Update project funding
    (map-set community-projects
      { project-id: project-id }
      (merge project { raised-amount: (+ (get raised-amount project) amount) })
    )

    ;; Update community funds
    (map-set community-funds
      { region: region }
      (merge funds {
        total-allocated: (+ (get total-allocated funds) amount),
        available-balance: (- (get available-balance funds) amount),
        last-distribution: block-height
      })
    )

    (ok true)
  )
)

(define-public (set-profit-sharing-rules
  (cooperative-id uint)
  (community-percentage uint)
  (education-percentage uint)
  (infrastructure-percentage uint)
  (healthcare-percentage uint)
  (environmental-percentage uint))
  (let
    (
      (total-percentage (+ community-percentage education-percentage infrastructure-percentage healthcare-percentage environmental-percentage))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq total-percentage u100) ERR-INVALID-INPUT)
    (asserts! (> community-percentage u0) ERR-INVALID-INPUT)

    (map-set profit-sharing-rules
      { cooperative-id: cooperative-id }
      {
        community-percentage: community-percentage,
        education-percentage: education-percentage,
        infrastructure-percentage: infrastructure-percentage,
        healthcare-percentage: healthcare-percentage,
        environmental-percentage: environmental-percentage,
        last-updated: block-height
      }
    )

    (ok true)
  )
)

(define-public (add-project-milestone
  (project-id uint)
  (description (string-ascii 200))
  (target-date uint)
  (budget-allocated uint))
  (let
    (
      (project (unwrap! (get-community-project project-id) ERR-NOT-FOUND))
      (milestone-id (var-get next-milestone-id))
    )
    (asserts! (is-eq tx-sender (get project-manager project)) ERR-NOT-AUTHORIZED)
    (asserts! (> (len description) u0) ERR-INVALID-INPUT)
    (asserts! (> target-date block-height) ERR-INVALID-INPUT)
    (asserts! (> budget-allocated u0) ERR-INVALID-INPUT)

    (map-set project-milestones
      { project-id: project-id, milestone-id: milestone-id }
      {
        description: description,
        target-date: target-date,
        completion-date: none,
        budget-allocated: budget-allocated,
        budget-spent: u0,
        is-completed: false
      }
    )

    (var-set next-milestone-id (+ milestone-id u1))
    (ok milestone-id)
  )
)

(define-public (complete-milestone
  (project-id uint)
  (milestone-id uint)
  (budget-spent uint))
  (let
    (
      (project (unwrap! (get-community-project project-id) ERR-NOT-FOUND))
      (milestone (unwrap! (get-project-milestone project-id milestone-id) ERR-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get project-manager project)) ERR-NOT-AUTHORIZED)
    (asserts! (not (get is-completed milestone)) ERR-INVALID-INPUT)
    (asserts! (<= budget-spent (get budget-allocated milestone)) ERR-INVALID-INPUT)

    (map-set project-milestones
      { project-id: project-id, milestone-id: milestone-id }
      (merge milestone {
        completion-date: (some block-height),
        budget-spent: budget-spent,
        is-completed: true
      })
    )

    (ok true)
  )
)

(define-public (close-project (project-id uint) (final-status (string-ascii 20)))
  (let
    (
      (project (unwrap! (get-community-project project-id) ERR-NOT-FOUND))
      (region (get region project))
      (funds (unwrap! (get-community-funds region) ERR-NOT-FOUND))
    )
    (asserts! (or
      (is-eq tx-sender (get project-manager project))
      (is-eq tx-sender CONTRACT-OWNER)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status project) "active") ERR-INVALID-INPUT)

    (map-set community-projects
      { project-id: project-id }
      (merge project { status: final-status })
    )

    ;; Update region active projects count
    (map-set community-funds
      { region: region }
      (merge funds { active-projects: (- (get active-projects funds) u1) })
    )

    (ok true)
  )
)

(define-public (update-fee-settings (new-default-fee uint) (new-minimum-amount uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (<= new-default-fee u20) ERR-INVALID-INPUT)
    (asserts! (> new-minimum-amount u0) ERR-INVALID-INPUT)

    (var-set default-community-fee new-default-fee)
    (var-set minimum-project-amount new-minimum-amount)
    (ok true)
  )
)
