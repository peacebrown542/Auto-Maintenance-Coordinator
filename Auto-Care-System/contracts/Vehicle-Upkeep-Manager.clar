;; Fleet Maintenance Manager - Automated Vehicle Service Tracking System
;; This smart contract provides comprehensive fleet management capabilities including
;; vehicle registration, odometer tracking, maintenance scheduling, and service history.
;; It automatically triggers maintenance alerts based on configurable mileage and time thresholds.

;; Error constants for contract validation and authorization
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-VEHICLE-NOT-FOUND (err u101))
(define-constant ERR-INVALID-VEHICLE-DATA (err u102))
(define-constant ERR-MAINTENANCE-NOT-FOUND (err u103))
(define-constant ERR-INVALID-MAINTENANCE-DATA (err u104))
(define-constant ERR-DUPLICATE-RECORD (err u105))
(define-constant ERR-INVALID-THRESHOLD (err u106))
(define-constant ERR-ALREADY-COMPLETED (err u107))
(define-constant ERR-INVALID-DATE (err u108))
(define-constant ERR-VEHICLE-IN-MAINTENANCE (err u109))
(define-constant ERR-INVALID-STATUS (err u110))
(define-constant ERR-INVALID-ID (err u111))
(define-constant ERR-INVALID-MILEAGE (err u112))

;; Contract owner who deployed the contract
(define-constant contract-owner tx-sender)

;; Business logic validation constraints
(define-constant max-vehicle-id u1000000)
(define-constant max-maintenance-id u1000000)
(define-constant max-odometer-reading u10000000)
(define-constant min-year u1900)
(define-constant max-year u2030)
(define-constant max-service-cost u1000000)
(define-constant max-mileage-interval u200000)
(define-constant max-days-interval u7300)
(define-constant max-priority u5)

;; Vehicle registry data structure
(define-map vehicles
  { vehicle-id: uint }
  {
    owner: principal,
    make: (string-ascii 50),
    model: (string-ascii 50),
    year: uint,
    current-mileage: uint,
    last-service-block: uint,
    last-service-mileage: uint,
    mileage-interval: uint,
    time-interval: uint,
    status: (string-ascii 20),
    registered-at-block: uint
  }
)

;; Maintenance records data structure
(define-map maintenance-records
  { maintenance-id: uint }
  {
    vehicle-id: uint,
    service-type: (string-ascii 50),
    scheduled-block: uint,
    completed-block: (optional uint),
    mileage-at-service: uint,
    cost: uint,
    notes: (string-ascii 500),
    status: (string-ascii 20),
    created-at-block: uint
  }
)

;; Service type configuration data structure
(define-map service-configurations
  { service-type: (string-ascii 50) }
  {
    default-mileage-interval: uint,
    default-time-interval: uint,
    priority: uint
  }
)

;; Counter for generating unique vehicle IDs
(define-data-var next-vehicle-id uint u1)

;; Counter for generating unique maintenance record IDs
(define-data-var next-maintenance-id uint u1)

;; Validates vehicle ID is within acceptable bounds
(define-private (is-valid-vehicle-id (id uint))
  (and (> id u0) (<= id max-vehicle-id))
)

;; Validates maintenance ID is within acceptable bounds
(define-private (is-valid-maintenance-id (id uint))
  (and (> id u0) (<= id max-maintenance-id))
)

;; Validates odometer reading is within acceptable bounds
(define-private (is-valid-mileage (mileage uint))
  (<= mileage max-odometer-reading)
)

;; Validates vehicle year is within acceptable range
(define-private (is-valid-year (year uint))
  (and (>= year min-year) (<= year max-year))
)

;; Validates vehicle status is an allowed value
(define-private (is-valid-status (status (string-ascii 20)))
  (or (is-eq status "active") 
      (is-eq status "maintenance") 
      (is-eq status "inactive"))
)

;; Sets up default service configurations for common maintenance types
(define-private (initialize-service-configs)
  (begin
    (map-set service-configurations
      { service-type: "oil-change" }
      { default-mileage-interval: u5000, default-time-interval: u90, priority: u1 }
    )
    (map-set service-configurations
      { service-type: "tire-rotation" }
      { default-mileage-interval: u7500, default-time-interval: u180, priority: u2 }
    )
    (map-set service-configurations
      { service-type: "brake-inspection" }
      { default-mileage-interval: u12000, default-time-interval: u365, priority: u1 }
    )
    (map-set service-configurations
      { service-type: "transmission-service" }
      { default-mileage-interval: u30000, default-time-interval: u730, priority: u2 }
    )
    (ok true)
  )
)

;; Registers a new vehicle in the fleet system
(define-public (register-vehicle 
  (make (string-ascii 50))
  (model (string-ascii 50))
  (year uint)
  (starting-mileage uint)
  (mileage-interval uint)
  (time-interval uint))
  (let ((vehicle-id (var-get next-vehicle-id)))
    (asserts! (> (len make) u0) ERR-INVALID-VEHICLE-DATA)
    (asserts! (> (len model) u0) ERR-INVALID-VEHICLE-DATA)
    (asserts! (is-valid-year year) ERR-INVALID-VEHICLE-DATA)
    (asserts! (is-valid-mileage starting-mileage) ERR-INVALID-MILEAGE)
    (asserts! (> mileage-interval u0) ERR-INVALID-THRESHOLD)
    (asserts! (> time-interval u0) ERR-INVALID-THRESHOLD)
    (asserts! (<= mileage-interval u100000) ERR-INVALID-THRESHOLD)
    (asserts! (<= time-interval u3650) ERR-INVALID-THRESHOLD)
    
    (map-set vehicles
      { vehicle-id: vehicle-id }
      {
        owner: tx-sender,
        make: make,
        model: model,
        year: year,
        current-mileage: starting-mileage,
        last-service-block: u0,
        last-service-mileage: u0,
        mileage-interval: mileage-interval,
        time-interval: time-interval,
        status: "active",
        registered-at-block: block-height
      }
    )
    
    (var-set next-vehicle-id (+ vehicle-id u1))
    (ok vehicle-id)
  )
)

;; Updates vehicle mileage and evaluates maintenance requirements
(define-public (update-mileage (vehicle-id uint) (new-mileage uint))
  (begin
    (asserts! (is-valid-vehicle-id vehicle-id) ERR-INVALID-ID)
    (asserts! (is-valid-mileage new-mileage) ERR-INVALID-MILEAGE)
    
    (let ((vehicle (unwrap! (map-get? vehicles { vehicle-id: vehicle-id }) ERR-VEHICLE-NOT-FOUND)))
      (asserts! (is-eq (get owner vehicle) tx-sender) ERR-UNAUTHORIZED-ACCESS)
      (asserts! (>= new-mileage (get current-mileage vehicle)) ERR-INVALID-VEHICLE-DATA)
      
      (map-set vehicles
        { vehicle-id: vehicle-id }
        (merge vehicle { current-mileage: new-mileage })
      )
      
      (try! (check-and-schedule-maintenance vehicle-id))
      (ok true)
    )
  )
)

;; Changes the operational status of a vehicle
(define-public (update-vehicle-status (vehicle-id uint) (new-status (string-ascii 20)))
  (begin
    (asserts! (is-valid-vehicle-id vehicle-id) ERR-INVALID-ID)
    (asserts! (is-valid-status new-status) ERR-INVALID-STATUS)
    
    (let ((vehicle (unwrap! (map-get? vehicles { vehicle-id: vehicle-id }) ERR-VEHICLE-NOT-FOUND)))
      (asserts! (or (is-eq tx-sender (get owner vehicle)) (is-eq tx-sender contract-owner)) ERR-UNAUTHORIZED-ACCESS)
      
      (map-set vehicles
        { vehicle-id: vehicle-id }
        (merge vehicle { status: new-status })
      )
      (ok true)
    )
  )
)

;; Evaluates if vehicle needs maintenance based on intervals
(define-private (check-and-schedule-maintenance (vehicle-id uint))
  (begin
    (let ((vehicle (unwrap! (map-get? vehicles { vehicle-id: vehicle-id }) ERR-VEHICLE-NOT-FOUND)))
      (let (
        (mileage-since-service (- (get current-mileage vehicle) (get last-service-mileage vehicle)))
        (blocks-since-service (- block-height (get last-service-block vehicle)))
      )
        (if (or 
              (>= mileage-since-service (get mileage-interval vehicle))
              (>= blocks-since-service (get time-interval vehicle)))
          (match (schedule-maintenance vehicle-id "routine-maintenance" (+ block-height u10))
            success (ok true)
            error (ok true)
          )
          (ok true)
        )
      )
    )
  )
)

;; Creates a new maintenance appointment for a vehicle
(define-public (schedule-maintenance 
  (vehicle-id uint)
  (service-type (string-ascii 50))
  (scheduled-block uint))
  (begin
    (asserts! (is-valid-vehicle-id vehicle-id) ERR-INVALID-ID)
    (asserts! (> (len service-type) u0) ERR-INVALID-MAINTENANCE-DATA)
    (asserts! (<= (len service-type) u50) ERR-INVALID-MAINTENANCE-DATA)
    (asserts! (> scheduled-block block-height) ERR-INVALID-DATE)
    
    (let (
      (vehicle (unwrap! (map-get? vehicles { vehicle-id: vehicle-id }) ERR-VEHICLE-NOT-FOUND))
      (maintenance-id (var-get next-maintenance-id))
    )
      (asserts! (or (is-eq tx-sender (get owner vehicle)) (is-eq tx-sender contract-owner)) ERR-UNAUTHORIZED-ACCESS)
      (asserts! (not (is-eq (get status vehicle) "maintenance")) ERR-VEHICLE-IN-MAINTENANCE)
      
      (map-set maintenance-records
        { maintenance-id: maintenance-id }
        {
          vehicle-id: vehicle-id,
          service-type: service-type,
          scheduled-block: scheduled-block,
          completed-block: none,
          mileage-at-service: (get current-mileage vehicle),
          cost: u0,
          notes: "",
          status: "scheduled",
          created-at-block: block-height
        }
      )
      
      (var-set next-maintenance-id (+ maintenance-id u1))
      (ok maintenance-id)
    )
  )
)

;; Marks maintenance as completed with details
(define-public (complete-maintenance 
  (maintenance-id uint)
  (total-cost uint)
  (service-notes (string-ascii 500)))
  (begin
    (asserts! (is-valid-maintenance-id maintenance-id) ERR-INVALID-ID)
    (asserts! (<= total-cost max-service-cost) ERR-INVALID-MAINTENANCE-DATA)
    (asserts! (<= (len service-notes) u500) ERR-INVALID-MAINTENANCE-DATA)
    
    (let (
      (maintenance (unwrap! (map-get? maintenance-records { maintenance-id: maintenance-id }) ERR-MAINTENANCE-NOT-FOUND))
      (vehicle (unwrap! (map-get? vehicles { vehicle-id: (get vehicle-id maintenance) }) ERR-VEHICLE-NOT-FOUND))
    )
      (asserts! (or (is-eq tx-sender (get owner vehicle)) (is-eq tx-sender contract-owner)) ERR-UNAUTHORIZED-ACCESS)
      (asserts! (is-eq (get status maintenance) "scheduled") ERR-ALREADY-COMPLETED)
      
      (map-set maintenance-records
        { maintenance-id: maintenance-id }
        (merge maintenance {
          completed-block: (some block-height),
          cost: total-cost,
          notes: service-notes,
          status: "completed"
        })
      )
      
      (map-set vehicles
        { vehicle-id: (get vehicle-id maintenance) }
        (merge vehicle {
          last-service-block: block-height,
          last-service-mileage: (get current-mileage vehicle),
          status: "active"
        })
      )
      
      (ok true)
    )
  )
)

;; Cancels a scheduled maintenance appointment
(define-public (cancel-maintenance (maintenance-id uint))
  (begin
    (asserts! (is-valid-maintenance-id maintenance-id) ERR-INVALID-ID)
    
    (let (
      (maintenance (unwrap! (map-get? maintenance-records { maintenance-id: maintenance-id }) ERR-MAINTENANCE-NOT-FOUND))
      (vehicle (unwrap! (map-get? vehicles { vehicle-id: (get vehicle-id maintenance) }) ERR-VEHICLE-NOT-FOUND))
    )
      (asserts! (or (is-eq tx-sender (get owner vehicle)) (is-eq tx-sender contract-owner)) ERR-UNAUTHORIZED-ACCESS)
      (asserts! (is-eq (get status maintenance) "scheduled") ERR-ALREADY-COMPLETED)
      
      (map-set maintenance-records
        { maintenance-id: maintenance-id }
        (merge maintenance { status: "cancelled" })
      )
      (ok true)
    )
  )
)

;; Configures default intervals for a service type
(define-public (set-service-config 
  (service-type (string-ascii 50))
  (mileage-interval uint)
  (time-interval uint)
  (priority uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (> (len service-type) u0) ERR-INVALID-MAINTENANCE-DATA)
    (asserts! (<= (len service-type) u50) ERR-INVALID-MAINTENANCE-DATA)
    (asserts! (> mileage-interval u0) ERR-INVALID-THRESHOLD)
    (asserts! (> time-interval u0) ERR-INVALID-THRESHOLD)
    (asserts! (<= mileage-interval max-mileage-interval) ERR-INVALID-THRESHOLD)
    (asserts! (<= time-interval max-days-interval) ERR-INVALID-THRESHOLD)
    (asserts! (<= priority max-priority) ERR-INVALID-THRESHOLD)
    
    (map-set service-configurations
      { service-type: service-type }
      {
        default-mileage-interval: mileage-interval,
        default-time-interval: time-interval,
        priority: priority
      }
    )
    (ok true)
  )
)

;; Retrieves vehicle information by ID
(define-read-only (get-vehicle (vehicle-id uint))
  (if (is-valid-vehicle-id vehicle-id)
    (map-get? vehicles { vehicle-id: vehicle-id })
    none
  )
)

;; Retrieves maintenance record by ID
(define-read-only (get-maintenance (maintenance-id uint))
  (if (is-valid-maintenance-id maintenance-id)
    (map-get? maintenance-records { maintenance-id: maintenance-id })
    none
  )
)

;; Retrieves service configuration by type
(define-read-only (get-service-config (service-type (string-ascii 50)))
  (if (and (> (len service-type) u0) (<= (len service-type) u50))
    (map-get? service-configurations { service-type: service-type })
    none
  )
)

;; Checks if vehicle requires maintenance based on intervals
(define-read-only (needs-maintenance (vehicle-id uint))
  (if (is-valid-vehicle-id vehicle-id)
    (match (map-get? vehicles { vehicle-id: vehicle-id })
      vehicle
      (let (
        (mileage-since-service (- (get current-mileage vehicle) (get last-service-mileage vehicle)))
        (blocks-since-service (- block-height (get last-service-block vehicle)))
      )
        (or 
          (>= mileage-since-service (get mileage-interval vehicle))
          (>= blocks-since-service (get time-interval vehicle))
        )
      )
      false
    )
    false
  )
)

;; Returns message for off-chain indexing of vehicles needing service
(define-read-only (get-vehicles-needing-service)
  (ok "Use off-chain indexing to query vehicles needing maintenance")
)

;; Returns message for off-chain indexing of vehicle service history
(define-read-only (get-vehicle-history (vehicle-id uint))
  (if (is-valid-vehicle-id vehicle-id)
    (ok "Use off-chain indexing to query maintenance history")
    ERR-INVALID-ID
  )
)

;; Estimates service cost based on type
(define-read-only (estimate-cost (vehicle-id uint) (service-type (string-ascii 50)))
  (if (and (is-valid-vehicle-id vehicle-id) (> (len service-type) u0) (<= (len service-type) u50))
    (match (map-get? vehicles { vehicle-id: vehicle-id })
      vehicle
      (match (map-get? service-configurations { service-type: service-type })
        config
        (let ((base-cost (if (is-eq service-type "oil-change") u50
                            (if (is-eq service-type "tire-rotation") u80
                               (if (is-eq service-type "brake-inspection") u150
                                  (if (is-eq service-type "transmission-service") u300 u100))))))
          (ok base-cost))
        (ok u100))
      ERR-VEHICLE-NOT-FOUND)
    ERR-INVALID-ID
  )
)

;; Initialize default service configurations on deployment
(initialize-service-configs)