;; title: childcare-scheduling-optimization
;; version: 1.0.0
;; summary: Simple caregiver availability and parent request matching
;; description: Registry for caregiver profiles, availability slots, and parent requests.
;;              Matching validates caregiver slots against a request with deterministic rules.
;;              No cross-contract calls or traits.

;; ----------------------------------------
;; constants / errors
;; ----------------------------------------
(define-constant ERR-UNAUTHORIZED (err u200))
(define-constant ERR-NOT-FOUND (err u201))
(define-constant ERR-BAD-WINDOW (err u202))
(define-constant ERR-BAD-CAPACITY (err u203))
(define-constant ERR-ALREADY-MATCHED (err u204))
(define-constant ERR-RATE (err u205))
(define-constant ERR-REGION (err u206))
(define-constant ERR-SLOT-INACTIVE (err u207))

(define-constant MAX-REGION 48)

;; ----------------------------------------
;; storage
;; ----------------------------------------
(define-map profiles principal
  {
    region: (string-ascii 48),
    base-rate: uint
  }
)

(define-map slots uint
  {
    caregiver: principal,
    start: uint,
    end: uint,
    capacity: uint,
    active: bool
  }
)

(define-map requests uint
  {
    parent: principal,
    region: (string-ascii 48),
    start: uint,
    end: uint,
    max-rate: uint,
    matched: (optional principal),
    status: uint               ;; 0=pending, 1=matched, 2=accepted, 3=cancelled
  }
)

(define-data-var next-slot-id uint u1)
(define-data-var next-req-id uint u1)

;; ----------------------------------------
;; helpers
;; ----------------------------------------

(define-private (covers (s-start uint) (s-end uint) (r-start uint) (r-end uint))
  (and (<= s-start r-start) (>= s-end r-end))
)

;; ----------------------------------------
;; caregiver actions
;; ----------------------------------------
(define-public (upsert-profile (region (string-ascii 48)) (base-rate uint))
  (begin
    (map-set profiles tx-sender { region: region, base-rate: base-rate })
    (ok true)
  )
)

(define-public (add-slot (start uint) (end uint) (capacity uint))
  (begin
    (asserts! (< start end) ERR-BAD-WINDOW)
    (asserts! (> capacity u0) ERR-BAD-CAPACITY)
    (let ((id (var-get next-slot-id)))
      (begin
        (map-set slots id {
          caregiver: tx-sender,
          start: start,
          end: end,
          capacity: capacity,
          active: true
        })
        (var-set next-slot-id (+ id u1))
        (ok id)
      )
    )
  )
)

(define-public (deactivate-slot (id uint))
  (match (map-get? slots id)
    s
      (begin
        (asserts! (is-eq tx-sender (get caregiver s)) ERR-UNAUTHORIZED)
        (map-set slots id (merge s { active: false }))
        (ok true)
      )
    (err u201)
  )
)

;; ----------------------------------------
;; parent actions
;; ----------------------------------------
(define-public (request-care (region (string-ascii 48)) (start uint) (end uint) (max-rate uint))
  (begin
    (asserts! (< start end) ERR-BAD-WINDOW)
    (let ((id (var-get next-req-id)))
      (begin
        (map-set requests id {
          parent: tx-sender,
          region: region,
          start: start,
          end: end,
          max-rate: max-rate,
          matched: none,
          status: u0
        })
        (var-set next-req-id (+ id u1))
        (ok id)
      )
    )
  )
)

;; Deterministic validation against a specific slot-id. This keeps execution simple
;; yet ensures matching rules are enforced on-chain.
(define-public (match-request (req-id uint) (slot-id uint))
  (match (map-get? requests req-id)
    req
      (begin
        (asserts! (is-eq (get parent req) tx-sender) ERR-UNAUTHORIZED)
        (asserts! (is-eq (get status req) u0) ERR-ALREADY-MATCHED)
        (match (map-get? slots slot-id)
          s
            (begin
              (asserts! (get active s) ERR-SLOT-INACTIVE)
              (asserts! (> (get capacity s) u0) ERR-BAD-CAPACITY)
              (let
                (
                  (cg (get caregiver s))
                )
                (match (map-get? profiles cg)
                  prof
                    (begin
                      (asserts! (is-eq (get region prof) (get region req)) ERR-REGION)
                      (asserts! (<= (get base-rate prof) (get max-rate req)) ERR-RATE)
                      (asserts! (covers (get start s) (get end s) (get start req) (get end req)) ERR-BAD-WINDOW)
                      (map-set requests req-id (merge req { matched: (some cg), status: u1 }))
                      (map-set slots slot-id (merge s { capacity: (- (get capacity s) u1) }))
                      (ok cg)
                    )
                  (err u201)
                )
              )
            )
          (err u201)
        )
      )
    (err u201)
  )
)

(define-public (accept-match (req-id uint))
  (match (map-get? requests req-id)
    req
      (match (get matched req)
        cg
          (begin
            (asserts! (is-eq cg tx-sender) ERR-UNAUTHORIZED)
            (asserts! (is-eq (get status req) u1) ERR-ALREADY-MATCHED)
            (map-set requests req-id (merge req { status: u2 }))
            (ok true)
          )
        (err u204)
      )
    (err u201)
  )
)

(define-public (cancel-request (req-id uint))
  (match (map-get? requests req-id)
    req
      (begin
        (asserts! (is-eq (get parent req) tx-sender) ERR-UNAUTHORIZED)
        (asserts! (is-eq (get status req) u0) ERR-ALREADY-MATCHED)
        (map-set requests req-id (merge req { status: u3 }))
        (ok true)
      )
    (err u201)
  )
)

;; ----------------------------------------
;; read-only helpers
;; ----------------------------------------
(define-read-only (get-profile (who principal))
  (map-get? profiles who)
)

(define-read-only (get-slot (id uint))
  (map-get? slots id)
)

(define-read-only (get-request (id uint))
  (map-get? requests id)
)
