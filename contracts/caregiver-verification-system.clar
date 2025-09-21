;; title: caregiver-verification-system
;; version: 1.0.0
;; summary: Background check verification and ongoing safety monitoring for childcare providers
;; description: On-chain caregiver registry with verification flags, background check metadata,
;;              incident reporting, and clamped safety scores. No cross-contract calls or traits.

;; ----------------------------------------
;; constants / error codes
;; ----------------------------------------
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-ALREADY-REGISTERED (err u101))
(define-constant ERR-NOT-FOUND (err u102))
(define-constant ERR-INVALID-WEIGHT (err u103))
(define-constant ERR-INVALID-CODE (err u104))
(define-constant ERR-NO-INCIDENT (err u105))
(define-constant ERR-ALREADY-VERIFIED (err u106))
(define-constant ERR-NOT-REGISTERED (err u107))

(define-constant MAX-NAME 64)
(define-constant MAX-REGION 48)
(define-constant MAX-NOTE 80)
(define-constant MAX-SCORE u100)

;; ----------------------------------------
;; storage
;; ----------------------------------------
(define-map caregivers principal
  {
    name: (string-ascii 64),
    region: (string-ascii 48),
    verified: bool,
    background-hash: (optional (buff 32)),
    last-check-height: uint,
    total-incidents: uint,
    safety-score: uint
  }
)

(define-map incidents uint
  {
    reporter: principal,
    caregiver: principal,
    code: uint,                 ;; domain-specific code u1..u100
    weight: uint,               ;; u1..u10 -> penalty scaled below
    block: uint,
    note: (string-ascii 80)
  }
)

(define-map appeals uint
  {
    appeal-note: (string-ascii 80),
    appeal-block: uint
  }
)

(define-map moderators principal bool)

(define-data-var owner (optional principal) none)
(define-data-var next-incident-id uint u1)

;; ----------------------------------------
;; helpers
;; ----------------------------------------
(define-private (is-owner (who principal))
  (match (var-get owner)
    some-owner (is-eq some-owner who)
    false
  )
)

(define-private (is-moderator (who principal))
  (is-some (map-get? moderators who))
)


(define-private (clamp-score (value uint))
  (if (> value MAX-SCORE) MAX-SCORE value)
)

;; ----------------------------------------
;; admin functions
;; ----------------------------------------
(define-public (bootstrap-owner (who principal))
  (begin
    (asserts! (is-eq tx-sender who) ERR-NOT-AUTHORIZED)
    (match (var-get owner)
      existing (ok false)
      (begin (var-set owner (some who)) (ok true))
    )
  )
)

(define-public (add-moderator (moderator principal))
  (begin
    (asserts! (is-owner tx-sender) ERR-NOT-AUTHORIZED)
    (map-set moderators moderator true)
    (ok true)
  )
)

(define-public (remove-moderator (moderator principal))
  (begin
    (asserts! (is-owner tx-sender) ERR-NOT-AUTHORIZED)
    (map-delete moderators moderator)
    (ok true)
  )
)

(define-public (set-verified (cg principal) (flag bool))
  (begin
    (asserts! (or (is-owner tx-sender) (is-moderator tx-sender)) ERR-NOT-AUTHORIZED)
    (match (map-get? caregivers cg)
      entry
        (begin
          (map-set caregivers cg (merge entry { verified: flag }))
          (ok flag)
        )
      (err u107)
    )
  )
)

;; ----------------------------------------
;; caregiver lifecycle
;; ----------------------------------------
(define-public (register-caregiver (name (string-ascii 64)) (region (string-ascii 48)))
  (begin
    (match (map-get? caregivers tx-sender)
      existing (err u101)
      (let
        (
          (entry {
            name: name,
            region: region,
            verified: false,
            background-hash: none,
            last-check-height: u0,
            total-incidents: u0,
            safety-score: u100
          })
        )
        (begin
          (map-insert caregivers tx-sender entry)
          (ok true)
        )
      )
    )
  )
)

(define-public (update-background-check (cg principal) (hash (buff 32)))
  (begin
    (let ((caller tx-sender))
      (begin
        (asserts! (or (is-eq caller cg) (is-owner caller) (is-moderator caller)) ERR-NOT-AUTHORIZED)
        (match (map-get? caregivers cg)
          entry
            (begin
              (map-set caregivers cg (merge entry {
                background-hash: (some hash),
                last-check-height: (+ (get last-check-height entry) u1)
              }))
              (ok true)
            )
          (err u107)
        )
      )
    )
  )
)

;; ----------------------------------------
;; incidents and safety monitoring
;; ----------------------------------------
(define-private (penalty-for (weight uint))
  ;; weight in [1,10] -> penalty = weight * 7 (validated by caller)
  (* weight u7)
)

(define-public (report-incident (cg principal) (code uint) (weight uint) (note (string-ascii 80)))
  (begin
    (asserts! (and (>= code u1) (<= code u100)) ERR-INVALID-CODE)
    (asserts! (and (>= weight u1) (<= weight u10)) ERR-INVALID-WEIGHT)
    (match (map-get? caregivers cg)
      entry
        (let
          (
            (id (var-get next-incident-id))
            (pen (penalty-for weight))
            (old-score (get safety-score entry))
            (new-score (if (> old-score pen) (- old-score pen) u0))
          )
          (begin
            (map-set incidents id {
              reporter: tx-sender,
              caregiver: cg,
              code: code,
              weight: weight,
              block: (var-get next-incident-id),
              note: note
            })
            (var-set next-incident-id (+ id u1))
            (map-set caregivers cg (merge entry {
              total-incidents: (+ (get total-incidents entry) u1),
              safety-score: new-score
            }))
            (ok id)
          )
        )
      (err u107)
    )
  )
)

(define-public (appeal-incident (id uint) (appeal-note (string-ascii 80)))
  (match (map-get? incidents id)
    inc
      (let
        (
          (cg (get caregiver inc))
        )
        (begin
          (asserts! (is-eq tx-sender cg) ERR-NOT-AUTHORIZED)
          (map-set appeals id {
            appeal-note: appeal-note,
            appeal-block: (var-get next-incident-id)
          })
          ;; small recovery up to +3 points
          (match (map-get? caregivers cg)
            entry
              (let
                (
                  (old (get safety-score entry))
                  (recovered (clamp-score (+ old u3)))
                )
                (begin
                  (map-set caregivers cg (merge entry { safety-score: recovered }))
                  (ok true)
                )
              )
            (err u107)
          )
        )
      )
    (err u105)
  )
)

;; ----------------------------------------
;; read-only views
;; ----------------------------------------
(define-read-only (get-caregiver (cg principal))
  (map-get? caregivers cg)
)

(define-read-only (get-incident (id uint))
  (map-get? incidents id)
)

(define-read-only (get-appeal (id uint))
  (map-get? appeals id)
)

(define-read-only (get-safety-score (cg principal))
  (match (map-get? caregivers cg)
    entry (get safety-score entry)
    u0
  )
)

(define-read-only (is-verified (cg principal))
  (match (map-get? caregivers cg)
    entry (get verified entry)
    false
  )
)
