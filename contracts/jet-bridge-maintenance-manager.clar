;; Jet Bridge Maintenance Manager Smart Contract
;; Manages equipment maintenance scheduling, repair history tracking, service coordination, and functionality testing

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-status (err u103))
(define-constant err-equipment-exists (err u104))
(define-constant err-invalid-input (err u105))
(define-constant err-maintenance-not-found (err u106))
(define-constant err-already-completed (err u107))
(define-constant err-invalid-test-result (err u108))

;; Equipment status constants
(define-constant status-operational u1)
(define-constant status-under-maintenance u2)
(define-constant status-out-of-service u3)
(define-constant status-testing u4)

;; Maintenance type constants
(define-constant maintenance-preventive u1)
(define-constant maintenance-corrective u2)
(define-constant maintenance-emergency u3)

;; Service status constants
(define-constant service-scheduled u1)
(define-constant service-in-progress u2)
(define-constant service-completed u3)
(define-constant service-delayed u4)

;; Data Variables
(define-data-var equipment-nonce uint u0)
(define-data-var maintenance-nonce uint u0)
(define-data-var repair-nonce uint u0)
(define-data-var test-nonce uint u0)

;; Data Maps

;; Equipment registry - stores all jet bridge equipment details
(define-map equipment-registry
  { equipment-id: uint }
  {
    bridge-number: (string-ascii 50),
    gate-location: (string-ascii 100),
    manufacturer: (string-ascii 100),
    model: (string-ascii 100),
    installation-date: uint,
    status: uint,
    last-maintenance: uint,
    total-cycles: uint,
    registered-by: principal,
    registration-time: uint
  }
)

;; Maintenance schedule - tracks scheduled maintenance activities
(define-map maintenance-schedule
  { maintenance-id: uint }
  {
    equipment-id: uint,
    maintenance-type: uint,
    scheduled-date: uint,
    assigned-technician: principal,
    description: (string-utf8 500),
    priority: uint,
    estimated-duration: uint,
    service-status: uint,
    scheduled-by: principal,
    created-at: uint
  }
)

;; Repair history - immutable records of all maintenance performed
(define-map repair-history
  { repair-id: uint }
  {
    equipment-id: uint,
    maintenance-id: uint,
    repair-date: uint,
    technician: principal,
    work-performed: (string-utf8 500),
    parts-replaced: (string-utf8 500),
    labor-hours: uint,
    completion-time: uint,
    notes: (string-utf8 500)
  }
)

;; Functionality test results
(define-map test-results
  { test-id: uint }
  {
    equipment-id: uint,
    repair-id: uint,
    test-date: uint,
    extension-cycles: uint,
    retraction-cycles: uint,
    safety-systems-ok: bool,
    alignment-ok: bool,
    passed: bool,
    tested-by: principal,
    notes: (string-utf8 500)
  }
)

;; Maintenance personnel authorization
(define-map authorized-personnel
  { technician: principal }
  { authorized: bool, role: (string-ascii 50), authorized-at: uint }
)

;; Equipment maintenance counter - tracks total maintenance performed per equipment
(define-map equipment-maintenance-count
  { equipment-id: uint }
  { count: uint }
)

;; Private Functions

(define-private (is-authorized (technician principal))
  (default-to false (get authorized (map-get? authorized-personnel { technician: technician })))
)

(define-private (is-valid-status (status uint))
  (or (is-eq status status-operational)
      (is-eq status status-under-maintenance)
      (is-eq status status-out-of-service)
      (is-eq status status-testing))
)

(define-private (is-valid-maintenance-type (m-type uint))
  (or (is-eq m-type maintenance-preventive)
      (is-eq m-type maintenance-corrective)
      (is-eq m-type maintenance-emergency))
)

(define-private (increment-maintenance-count (equipment-id uint))
  (let
    (
      (current-count (default-to { count: u0 } (map-get? equipment-maintenance-count { equipment-id: equipment-id })))
      (new-count (+ (get count current-count) u1))
    )
    (map-set equipment-maintenance-count
      { equipment-id: equipment-id }
      { count: new-count }
    )
    (ok new-count)
  )
)

;; Public Functions

;; Administrative Functions

(define-public (authorize-personnel (technician principal) (role (string-ascii 50)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-personnel
      { technician: technician }
      { authorized: true, role: role, authorized-at: block-height }
    ))
  )
)

(define-public (revoke-authorization (technician principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-delete authorized-personnel { technician: technician }))
  )
)

;; Equipment Management

(define-public (register-equipment
  (bridge-number (string-ascii 50))
  (gate-location (string-ascii 100))
  (manufacturer (string-ascii 100))
  (model (string-ascii 100))
  (installation-date uint)
  )
  (let
    (
      (equipment-id (+ (var-get equipment-nonce) u1))
    )
    (asserts! (or (is-eq tx-sender contract-owner) (is-authorized tx-sender)) err-unauthorized)
    (asserts! (> installation-date u0) err-invalid-input)
    
    (map-set equipment-registry
      { equipment-id: equipment-id }
      {
        bridge-number: bridge-number,
        gate-location: gate-location,
        manufacturer: manufacturer,
        model: model,
        installation-date: installation-date,
        status: status-operational,
        last-maintenance: u0,
        total-cycles: u0,
        registered-by: tx-sender,
        registration-time: block-height
      }
    )
    (var-set equipment-nonce equipment-id)
    (ok equipment-id)
  )
)

(define-public (update-equipment-status (equipment-id uint) (new-status uint))
  (let
    (
      (equipment (unwrap! (map-get? equipment-registry { equipment-id: equipment-id }) err-not-found))
    )
    (asserts! (or (is-eq tx-sender contract-owner) (is-authorized tx-sender)) err-unauthorized)
    (asserts! (is-valid-status new-status) err-invalid-status)
    
    (map-set equipment-registry
      { equipment-id: equipment-id }
      (merge equipment { status: new-status })
    )
    (ok true)
  )
)

(define-public (update-equipment-cycles (equipment-id uint) (cycles uint))
  (let
    (
      (equipment (unwrap! (map-get? equipment-registry { equipment-id: equipment-id }) err-not-found))
    )
    (asserts! (or (is-eq tx-sender contract-owner) (is-authorized tx-sender)) err-unauthorized)
    
    (map-set equipment-registry
      { equipment-id: equipment-id }
      (merge equipment { total-cycles: cycles })
    )
    (ok true)
  )
)

;; Maintenance Scheduling

(define-public (schedule-maintenance
  (equipment-id uint)
  (maintenance-type uint)
  (scheduled-date uint)
  (assigned-technician principal)
  (description (string-utf8 500))
  (priority uint)
  (estimated-duration uint)
  )
  (let
    (
      (maintenance-id (+ (var-get maintenance-nonce) u1))
      (equipment (unwrap! (map-get? equipment-registry { equipment-id: equipment-id }) err-not-found))
    )
    (asserts! (or (is-eq tx-sender contract-owner) (is-authorized tx-sender)) err-unauthorized)
    (asserts! (is-valid-maintenance-type maintenance-type) err-invalid-input)
    (asserts! (> scheduled-date block-height) err-invalid-input)
    
    (map-set maintenance-schedule
      { maintenance-id: maintenance-id }
      {
        equipment-id: equipment-id,
        maintenance-type: maintenance-type,
        scheduled-date: scheduled-date,
        assigned-technician: assigned-technician,
        description: description,
        priority: priority,
        estimated-duration: estimated-duration,
        service-status: service-scheduled,
        scheduled-by: tx-sender,
        created-at: block-height
      }
    )
    (var-set maintenance-nonce maintenance-id)
    (ok maintenance-id)
  )
)

(define-public (update-service-status (maintenance-id uint) (new-status uint))
  (let
    (
      (maintenance (unwrap! (map-get? maintenance-schedule { maintenance-id: maintenance-id }) err-maintenance-not-found))
    )
    (asserts! (or (is-eq tx-sender contract-owner) (is-authorized tx-sender)) err-unauthorized)
    (asserts! (<= new-status service-delayed) err-invalid-status)
    
    (map-set maintenance-schedule
      { maintenance-id: maintenance-id }
      (merge maintenance { service-status: new-status })
    )
    (ok true)
  )
)

;; Repair History Recording

(define-public (record-repair
  (equipment-id uint)
  (maintenance-id uint)
  (work-performed (string-utf8 500))
  (parts-replaced (string-utf8 500))
  (labor-hours uint)
  (notes (string-utf8 500))
  )
  (let
    (
      (repair-id (+ (var-get repair-nonce) u1))
      (equipment (unwrap! (map-get? equipment-registry { equipment-id: equipment-id }) err-not-found))
      (maintenance (unwrap! (map-get? maintenance-schedule { maintenance-id: maintenance-id }) err-maintenance-not-found))
    )
    (asserts! (is-authorized tx-sender) err-unauthorized)
    (asserts! (is-eq (get equipment-id maintenance) equipment-id) err-invalid-input)
    
    (map-set repair-history
      { repair-id: repair-id }
      {
        equipment-id: equipment-id,
        maintenance-id: maintenance-id,
        repair-date: block-height,
        technician: tx-sender,
        work-performed: work-performed,
        parts-replaced: parts-replaced,
        labor-hours: labor-hours,
        completion-time: block-height,
        notes: notes
      }
    )
    
    ;; Update equipment last maintenance
    (map-set equipment-registry
      { equipment-id: equipment-id }
      (merge equipment { last-maintenance: block-height })
    )
    
    ;; Increment maintenance counter
    (unwrap! (increment-maintenance-count equipment-id) err-invalid-input)
    
    (var-set repair-nonce repair-id)
    (ok repair-id)
  )
)

;; Functionality Testing

(define-public (log-functionality-test
  (equipment-id uint)
  (repair-id uint)
  (extension-cycles uint)
  (retraction-cycles uint)
  (safety-systems-ok bool)
  (alignment-ok bool)
  (notes (string-utf8 500))
  )
  (let
    (
      (test-id (+ (var-get test-nonce) u1))
      (equipment (unwrap! (map-get? equipment-registry { equipment-id: equipment-id }) err-not-found))
      (repair (unwrap! (map-get? repair-history { repair-id: repair-id }) err-not-found))
      (test-passed (and (and safety-systems-ok alignment-ok) (and (>= extension-cycles u3) (>= retraction-cycles u3))))
    )
    (asserts! (is-authorized tx-sender) err-unauthorized)
    (asserts! (is-eq (get equipment-id repair) equipment-id) err-invalid-input)
    
    (map-set test-results
      { test-id: test-id }
      {
        equipment-id: equipment-id,
        repair-id: repair-id,
        test-date: block-height,
        extension-cycles: extension-cycles,
        retraction-cycles: retraction-cycles,
        safety-systems-ok: safety-systems-ok,
        alignment-ok: alignment-ok,
        passed: test-passed,
        tested-by: tx-sender,
        notes: notes
      }
    )
    
    ;; Update equipment status based on test result
    (if test-passed
      (map-set equipment-registry
        { equipment-id: equipment-id }
        (merge equipment { status: status-operational })
      )
      (map-set equipment-registry
        { equipment-id: equipment-id }
        (merge equipment { status: status-testing })
      )
    )
    
    (var-set test-nonce test-id)
    (ok test-id)
  )
)

;; Read-only Functions

(define-read-only (get-equipment-details (equipment-id uint))
  (ok (map-get? equipment-registry { equipment-id: equipment-id }))
)

(define-read-only (get-maintenance-schedule (maintenance-id uint))
  (ok (map-get? maintenance-schedule { maintenance-id: maintenance-id }))
)

(define-read-only (get-repair-history (repair-id uint))
  (ok (map-get? repair-history { repair-id: repair-id }))
)

(define-read-only (get-test-results (test-id uint))
  (ok (map-get? test-results { test-id: test-id }))
)

(define-read-only (get-equipment-maintenance-count (equipment-id uint))
  (ok (default-to { count: u0 } (map-get? equipment-maintenance-count { equipment-id: equipment-id })))
)

(define-read-only (is-personnel-authorized (technician principal))
  (ok (is-authorized technician))
)

(define-read-only (get-personnel-info (technician principal))
  (ok (map-get? authorized-personnel { technician: technician }))
)

(define-read-only (get-equipment-nonce)
  (ok (var-get equipment-nonce))
)

(define-read-only (get-maintenance-nonce)
  (ok (var-get maintenance-nonce))
)

(define-read-only (get-repair-nonce)
  (ok (var-get repair-nonce))
)

(define-read-only (get-test-nonce)
  (ok (var-get test-nonce))
)

(define-read-only (get-contract-owner)
  (ok contract-owner)
)


;; title: jet-bridge-maintenance-manager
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

