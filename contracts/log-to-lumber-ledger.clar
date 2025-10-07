;; log-to-lumber-ledger
;; Smart contract for tracking trees from forest to lumber with geotagged harvest records
;; Provides complete traceability from tree to processed lumber products

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_NOT_FOUND (err u201))
(define-constant ERR_ALREADY_EXISTS (err u202))
(define-constant ERR_INVALID_PARAMETERS (err u203))

;; data maps and vars
(define-map trees
  { tree-id: uint }
  {
    permit-id: uint,
    species: (string-ascii 50),
    gps-coordinates: (string-ascii 100),
    diameter-cm: uint,
    height-m: uint,
    estimated-volume-m3: uint,
    recorded-by: principal,
    recorded-at: uint,
    harvest-authorized: bool
  }
)

(define-map harvest-logs
  { log-id: uint }
  {
    tree-id: uint,
    harvester: principal,
    harvest-date: uint,
    harvest-gps: (string-ascii 100),
    actual-volume-m3: uint,
    log-grade: (string-ascii 20),
    harvest-method: (string-ascii 50),
    transport-destination: (string-ascii 256)
  }
)

(define-map lumber-products
  { product-id: uint }
  {
    log-id: uint,
    mill: principal,
    processing-date: uint,
    mill-location: (string-ascii 256),
    lumber-type: (string-ascii 50),
    dimensions: (string-ascii 50),
    volume-m3: uint,
    grade: (string-ascii 20),
    moisture-content: uint
  }
)

(define-map authorized-harvesters
  { harvester: principal }
  {
    name: (string-ascii 100),
    license-number: (string-ascii 50),
    authorized: bool,
    registered-at: uint
  }
)

(define-data-var next-tree-id uint u1)
(define-data-var next-log-id uint u1)
(define-data-var next-product-id uint u1)

;; private functions
(define-private (is-authorized-harvester (harvester principal))
  (match (map-get? authorized-harvesters { harvester: harvester })
    harvester-data (get authorized harvester-data)
    false
  )
)

;; public functions
(define-public (register-harvester (harvester principal) (name (string-ascii 100)) (license-number (string-ascii 50)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-none (map-get? authorized-harvesters { harvester: harvester })) ERR_ALREADY_EXISTS)
    (ok (map-set authorized-harvesters
      { harvester: harvester }
      {
        name: name,
        license-number: license-number,
        authorized: true,
        registered-at: block-height
      }
    ))
  )
)

(define-public (record-tree
  (permit-id uint)
  (species (string-ascii 50))
  (gps-coordinates (string-ascii 100))
  (diameter-cm uint)
  (height-m uint)
)
  (let (
    (tree-id (var-get next-tree-id))
    (estimated-volume (/ (* (* diameter-cm diameter-cm) height-m) u10000))
  )
    (begin
      (asserts! (is-authorized-harvester tx-sender) ERR_UNAUTHORIZED)
      (asserts! (> diameter-cm u0) ERR_INVALID_PARAMETERS)
      (asserts! (> height-m u0) ERR_INVALID_PARAMETERS)
      (map-set trees
        { tree-id: tree-id }
        {
          permit-id: permit-id,
          species: species,
          gps-coordinates: gps-coordinates,
          diameter-cm: diameter-cm,
          height-m: height-m,
          estimated-volume-m3: estimated-volume,
          recorded-by: tx-sender,
          recorded-at: block-height,
          harvest-authorized: false
        }
      )
      (var-set next-tree-id (+ tree-id u1))
      (ok tree-id)
    )
  )
)

(define-public (authorize-tree-harvest (tree-id uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (match (map-get? trees { tree-id: tree-id })
      tree-data (
        ok (map-set trees
          { tree-id: tree-id }
          (merge tree-data { harvest-authorized: true })
        )
      )
      ERR_NOT_FOUND
    )
  )
)

(define-public (record-harvest
  (tree-id uint)
  (harvest-gps (string-ascii 100))
  (actual-volume-m3 uint)
  (log-grade (string-ascii 20))
  (harvest-method (string-ascii 50))
  (transport-destination (string-ascii 256))
)
  (let (
    (log-id (var-get next-log-id))
  )
    (begin
      (asserts! (is-authorized-harvester tx-sender) ERR_UNAUTHORIZED)
      (asserts! (> actual-volume-m3 u0) ERR_INVALID_PARAMETERS)
      (match (map-get? trees { tree-id: tree-id })
        tree-data (
          begin
            (asserts! (get harvest-authorized tree-data) ERR_UNAUTHORIZED)
            (map-set harvest-logs
              { log-id: log-id }
              {
                tree-id: tree-id,
                harvester: tx-sender,
                harvest-date: block-height,
                harvest-gps: harvest-gps,
                actual-volume-m3: actual-volume-m3,
                log-grade: log-grade,
                harvest-method: harvest-method,
                transport-destination: transport-destination
              }
            )
            (var-set next-log-id (+ log-id u1))
            (ok log-id)
          )
        )
        ERR_NOT_FOUND
      )
    )
  )
)

(define-public (process-to-lumber
  (log-id uint)
  (mill-location (string-ascii 256))
  (lumber-type (string-ascii 50))
  (dimensions (string-ascii 50))
  (volume-m3 uint)
  (grade (string-ascii 20))
  (moisture-content uint)
)
  (let (
    (product-id (var-get next-product-id))
  )
    (begin
      (asserts! (is-some (map-get? harvest-logs { log-id: log-id })) ERR_NOT_FOUND)
      (asserts! (> volume-m3 u0) ERR_INVALID_PARAMETERS)
      (map-set lumber-products
        { product-id: product-id }
        {
          log-id: log-id,
          mill: tx-sender,
          processing-date: block-height,
          mill-location: mill-location,
          lumber-type: lumber-type,
          dimensions: dimensions,
          volume-m3: volume-m3,
          grade: grade,
          moisture-content: moisture-content
        }
      )
      (var-set next-product-id (+ product-id u1))
      (ok product-id)
    )
  )
)

;; read-only functions
(define-read-only (get-tree (tree-id uint))
  (map-get? trees { tree-id: tree-id })
)

(define-read-only (get-harvest-log (log-id uint))
  (map-get? harvest-logs { log-id: log-id })
)

(define-read-only (get-lumber-product (product-id uint))
  (map-get? lumber-products { product-id: product-id })
)

(define-read-only (get-harvester-info (harvester principal))
  (map-get? authorized-harvesters { harvester: harvester })
)

(define-read-only (trace-tree-origin (tree-id uint))
  (match (map-get? trees { tree-id: tree-id })
    tree-data (
      {
        tree-id: tree-id,
        permit-id: (get permit-id tree-data),
        species: (get species tree-data),
        location: (get gps-coordinates tree-data),
        recorded-by: (get recorded-by tree-data)
      }
    )
    { tree-id: u0, permit-id: u0, species: "", location: "", recorded-by: tx-sender }
  )
)