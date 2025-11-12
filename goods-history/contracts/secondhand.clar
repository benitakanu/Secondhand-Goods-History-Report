;; Secondhand Goods History Report Smart Contract
;; A system to track ownership and condition history of secondhand goods

;; Define the contract owner
(define-constant OWNER tx-sender)

;; Error constants
(define-constant ERR-UNAUTHORIZED u401)
(define-constant ERR-INVALID-GOOD u402)
(define-constant ERR-INVALID-STATUS u403)
(define-constant ERR-ALREADY-EXISTS u404)
(define-constant ERR-NOT-OWNER u405)
(define-constant ERR-INVALID-INPUT u406)

;; Data structures
(define-map goods
  { good-id: uint }
  {
    title: (string-ascii 100),
    description: (string-ascii 256),
    current-owner: principal,
    current-status: (string-ascii 20),
    condition: uint,
    registration-block: uint
  }
)

(define-map ownership-history
  { good-id: uint, history-index: uint }
  {
    previous-owner: principal,
    new-owner: principal,
    transfer-block: uint,
    transfer-reason: (string-ascii 64)
  }
)

(define-map status-history
  { good-id: uint, status-index: uint }
  {
    old-status: (string-ascii 20),
    new-status: (string-ascii 20),
    condition-rating: uint,
    update-block: uint
  }
)

(define-data-var next-good-id uint u1)
(define-data-var total-goods-tracked uint u0)

;; Validate non-empty string (ascii)
(define-private (is-valid-title (title (string-ascii 100)))
  (> (len title) u0)
)

(define-private (is-valid-description (description (string-ascii 256)))
  (> (len description) u0)
)

(define-private (is-valid-reason (reason (string-ascii 64)))
  (> (len reason) u0)
)

(define-private (is-valid-status (status (string-ascii 20)))
  (> (len status) u0)
)

;; Validate good ID is positive
(define-private (is-valid-good-id (good-id uint))
  (> good-id u0)
)

;; Register a new secondhand good
(define-public (register-good (title (string-ascii 100)) (description (string-ascii 256)))
  (let ((good-id (var-get next-good-id)))
    (asserts! (is-valid-title title) (err ERR-INVALID-INPUT))
    (asserts! (is-valid-description description) (err ERR-INVALID-INPUT))
    (asserts! (not (is-some (map-get? goods { good-id: good-id }))) (err ERR-ALREADY-EXISTS))
    (map-set goods
      { good-id: good-id }
      {
        title: title,
        description: description,
        current-owner: tx-sender,
        current-status: "registered",
        condition: u10,
        registration-block: block-height
      }
    )
    (var-set next-good-id (+ good-id u1))
    (var-set total-goods-tracked (+ (var-get total-goods-tracked) u1))
    (ok good-id)
  )
)

;; Transfer ownership with history tracking
(define-public (transfer-ownership (good-id uint) (new-owner principal) (reason (string-ascii 64)))
  (let (
    (good (unwrap! (map-get? goods { good-id: good-id }) (err ERR-INVALID-GOOD)))
    (history-index good-id)
    (current-owner (get current-owner good))
  )
    (asserts! (is-valid-good-id good-id) (err ERR-INVALID-INPUT))
    (asserts! (is-valid-reason reason) (err ERR-INVALID-INPUT))
    (asserts! (is-eq tx-sender current-owner) (err ERR-NOT-OWNER))
    (asserts! (not (is-eq new-owner current-owner)) (err ERR-INVALID-GOOD))
    (map-set ownership-history
      { good-id: good-id, history-index: history-index }
      {
        previous-owner: current-owner,
        new-owner: new-owner,
        transfer-block: block-height,
        transfer-reason: reason
      }
    )
    (map-set goods
      { good-id: good-id }
      (merge good { current-owner: new-owner })
    )
    (ok true)
  )
)

;; Update good condition and status
(define-public (update-condition (good-id uint) (new-status (string-ascii 20)) (condition-rating uint))
  (let (
    (good (unwrap! (map-get? goods { good-id: good-id }) (err ERR-INVALID-GOOD)))
  )
    (asserts! (is-valid-good-id good-id) (err ERR-INVALID-INPUT))
    (asserts! (is-valid-status new-status) (err ERR-INVALID-INPUT))
    (asserts! (is-eq tx-sender (get current-owner good)) (err ERR-NOT-OWNER))
    (asserts! (<= condition-rating u10) (err ERR-INVALID-STATUS))
    (asserts! (> condition-rating u0) (err ERR-INVALID-STATUS))
    (map-set status-history
      { good-id: good-id, status-index: good-id }
      {
        old-status: (get current-status good),
        new-status: new-status,
        condition-rating: condition-rating,
        update-block: block-height
      }
    )
    (map-set goods
      { good-id: good-id }
      (merge good { current-status: new-status, condition: condition-rating })
    )
    (ok true)
  )
)

;; Get good details
(define-read-only (get-good-details (good-id uint))
  (let ((validated-id (asserts! (is-valid-good-id good-id) (err ERR-INVALID-INPUT))))
    (ok (unwrap! (map-get? goods { good-id: good-id }) (err ERR-INVALID-GOOD)))
  )
)

;; Get ownership history
(define-read-only (get-ownership-record (good-id uint) (history-index uint))
  (let (
    (validated-id (asserts! (is-valid-good-id good-id) (err ERR-INVALID-INPUT)))
    (validated-index (asserts! (is-valid-good-id history-index) (err ERR-INVALID-INPUT)))
  )
    (ok (unwrap! (map-get? ownership-history { good-id: good-id, history-index: history-index }) (err ERR-INVALID-GOOD)))
  )
)

;; Get status history
(define-read-only (get-status-record (good-id uint) (status-index uint))
  (let (
    (validated-id (asserts! (is-valid-good-id good-id) (err ERR-INVALID-INPUT)))
    (validated-index (asserts! (is-valid-good-id status-index) (err ERR-INVALID-INPUT)))
  )
    (ok (unwrap! (map-get? status-history { good-id: good-id, status-index: status-index }) (err ERR-INVALID-GOOD)))
  )
)

;; Get total goods tracked
(define-read-only (get-total-goods)
  (ok (var-get total-goods-tracked))
)

;; Get next good ID
(define-read-only (get-next-good-id)
  (ok (var-get next-good-id))
)

;; Verify good ownership
(define-read-only (verify-ownership (good-id uint) (owner principal))
  (let (
    (validated-id (asserts! (is-valid-good-id good-id) (err ERR-INVALID-INPUT)))
    (good (unwrap! (map-get? goods { good-id: good-id }) (err ERR-INVALID-GOOD)))
  )
    (ok (is-eq owner (get current-owner good)))
  )
)

;; Get good condition score
(define-read-only (get-condition-score (good-id uint))
  (let (
    (validated-id (asserts! (is-valid-good-id good-id) (err ERR-INVALID-INPUT)))
    (good (unwrap! (map-get? goods { good-id: good-id }) (err ERR-INVALID-GOOD)))
  )
    (ok (get condition good))
  )
)