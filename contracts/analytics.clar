;; Analytics and Performance Monitoring Contract
;; Tracks API usage, performance metrics, and health monitoring

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u401))
(define-constant ERR-NOT-FOUND (err u404))
(define-constant ERR-INVALID-INPUT (err u400))

;; Data Variables
(define-data-var total-api-calls uint u0)
(define-data-var total-errors uint u0)

;; Data Maps
(define-map api-usage
  { api-id: uint, user: principal, day: uint }
  {
    call-count: uint,
    total-response-time: uint,
    error-count: uint,
    last-call: uint
  }
)

(define-map performance-metrics
  { api-id: uint, endpoint-hash: (buff 32), day: uint }
  {
    call-count: uint,
    avg-response-time: uint,
    min-response-time: uint,
    max-response-time: uint,
    error-rate: uint,
    success-count: uint
  }
)

(define-map health-status
  { api-id: uint }
  {
    status: (string-ascii 16),
    last-check: uint,
    uptime-percentage: uint,
    error-rate: uint,
    avg-response-time: uint
  }
)

(define-map alert-thresholds
  { api-id: uint }
  {
    max-response-time: uint,
    max-error-rate: uint,
    min-uptime: uint,
    alert-enabled: bool
  }
)

(define-map daily-stats
  { day: uint }
  {
    total-calls: uint,
    total-errors: uint,
    unique-users: uint,
    active-apis: uint
  }
)

;; Public Functions

;; Record an API call with performance data
(define-public (record-api-call
  (api-id uint)
  (user principal)
  (endpoint-hash (buff 32))
  (response-time uint)
  (status-code uint))

  (let ((today (/ block-height u144))  ;; Approximate daily blocks
        (is-error (>= status-code u400))
        (current-usage (default-to
          { call-count: u0, total-response-time: u0, error-count: u0, last-call: u0 }
          (map-get? api-usage { api-id: api-id, user: user, day: today })))
        (current-metrics (default-to
          { call-count: u0, avg-response-time: u0, min-response-time: u999999, max-response-time: u0, error-rate: u0, success-count: u0 }
          (map-get? performance-metrics { api-id: api-id, endpoint-hash: endpoint-hash, day: today }))))

    (asserts! (> response-time u0) ERR-INVALID-INPUT)
    (asserts! (>= status-code u100) ERR-INVALID-INPUT)
    (asserts! (< status-code u600) ERR-INVALID-INPUT)

    ;; Update user usage stats
    (map-set api-usage
      { api-id: api-id, user: user, day: today }
      {
        call-count: (+ (get call-count current-usage) u1),
        total-response-time: (+ (get total-response-time current-usage) response-time),
        error-count: (if is-error (+ (get error-count current-usage) u1) (get error-count current-usage)),
        last-call: block-height
      }
    )

    ;; Update performance metrics
    (let ((new-call-count (+ (get call-count current-metrics) u1))
          (new-success-count (if is-error (get success-count current-metrics) (+ (get success-count current-metrics) u1)))
          (new-min-time (if (< response-time (get min-response-time current-metrics)) response-time (get min-response-time current-metrics)))
          (new-max-time (if (> response-time (get max-response-time current-metrics)) response-time (get max-response-time current-metrics))))

      (map-set performance-metrics
        { api-id: api-id, endpoint-hash: endpoint-hash, day: today }
        {
          call-count: new-call-count,
          avg-response-time: (/ (+ (* (get avg-response-time current-metrics) (get call-count current-metrics)) response-time) new-call-count),
          min-response-time: new-min-time,
          max-response-time: new-max-time,
          error-rate: (if (> new-call-count u0) (/ (* (- new-call-count new-success-count) u100) new-call-count) u0),
          success-count: new-success-count
        }
      )
    )

    ;; Update global counters
    (var-set total-api-calls (+ (var-get total-api-calls) u1))
    (if is-error (var-set total-errors (+ (var-get total-errors) u1)) true)

    (ok true)
  )
)

;; Update health status for an API
(define-public (update-health-status (api-id uint) (status (string-ascii 16)) (uptime-percentage uint) (error-rate uint) (avg-response-time uint))
  (begin
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER) (is-eq tx-sender (as-contract tx-sender))) ERR-NOT-AUTHORIZED)
    (asserts! (<= uptime-percentage u100) ERR-INVALID-INPUT)
    (asserts! (<= error-rate u100) ERR-INVALID-INPUT)

    (map-set health-status
      { api-id: api-id }
      {
        status: status,
        last-check: block-height,
        uptime-percentage: uptime-percentage,
        error-rate: error-rate,
        avg-response-time: avg-response-time
      }
    )
    (ok true)
  )
)

;; Set alert thresholds for an API
(define-public (set-alert-thresholds (api-id uint) (max-response-time uint) (max-error-rate uint) (min-uptime uint))
  (begin
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER) (is-eq tx-sender (as-contract tx-sender))) ERR-NOT-AUTHORIZED)
    (asserts! (<= max-error-rate u100) ERR-INVALID-INPUT)
    (asserts! (<= min-uptime u100) ERR-INVALID-INPUT)

    (map-set alert-thresholds
      { api-id: api-id }
      {
        max-response-time: max-response-time,
        max-error-rate: max-error-rate,
        min-uptime: min-uptime,
        alert-enabled: true
      }
    )
    (ok true)
  )
)

;; Read-only functions

(define-read-only (get-usage-stats (api-id uint) (user principal) (day uint))
  (map-get? api-usage { api-id: api-id, user: user, day: day })
)

(define-read-only (get-performance-metrics (api-id uint) (endpoint-hash (buff 32)) (day uint))
  (map-get? performance-metrics { api-id: api-id, endpoint-hash: endpoint-hash, day: day })
)

(define-read-only (get-health-status (api-id uint))
  (map-get? health-status { api-id: api-id })
)

(define-read-only (get-alert-thresholds (api-id uint))
  (map-get? alert-thresholds { api-id: api-id })
)

(define-read-only (check-alert-conditions (api-id uint))
  (match (map-get? health-status { api-id: api-id })
    health (match (map-get? alert-thresholds { api-id: api-id })
      thresholds (and
        (get alert-enabled thresholds)
        (or
          (> (get avg-response-time health) (get max-response-time thresholds))
          (> (get error-rate health) (get max-error-rate thresholds))
          (< (get uptime-percentage health) (get min-uptime thresholds))
        )
      )
      false
    )
    false
  )
)

(define-read-only (get-total-stats)
  {
    total-calls: (var-get total-api-calls),
    total-errors: (var-get total-errors),
    error-rate: (if (> (var-get total-api-calls) u0)
      (/ (* (var-get total-errors) u100) (var-get total-api-calls))
      u0)
  }
)
