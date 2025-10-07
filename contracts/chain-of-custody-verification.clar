;; chain-of-custody-verification
;; Smart contract for verifying chain of custody in timber processing
;; Documents processing, transportation, and customs verification

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u300))
(define-constant ERR_NOT_FOUND (err u301))
(define-constant ERR_ALREADY_EXISTS (err u302))
(define-constant ERR_INVALID_PARAMETERS (err u303))
(define-constant ERR_INVALID_TRANSFER (err u304))

;; data maps
(define-map custody-records
  { record-id: uint }
  {
    log-id: uint,
    from-entity: principal,
    to-entity: principal,
    transfer-date: uint,
    location: (string-ascii 256),
    verification-status: (string-ascii 20),
    customs-cleared: bool,
    documentation: (string-ascii 500)
  }
)

(define-map processing-facilities
  { facility: principal }
  {
    name: (string-ascii 100),
    facility-type: (string-ascii 50),
    location: (string-ascii 256),
    licensed: bool,
    registration-date: uint
  }
)

(define-map export-records
  { export-id: uint }
  {
    record-id: uint,
    destination-country: (string-ascii 50),
    export-permit: (string-ascii 100),
    customs-declaration: (string-ascii 100),
    shipped-date: uint,
    verified: bool
  }
)

(define-data-var next-record-id uint u1)
(define-data-var next-export-id uint u1)

;; private functions
(define-private (is-licensed-facility (facility principal))
  (match (map-get? processing-facilities { facility: facility })
    facility-data (get licensed facility-data)
    false
  )
)

;; public functions
(define-public (register-facility 
  (facility principal) 
  (name (string-ascii 100)) 
  (facility-type (string-ascii 50))
  (location (string-ascii 256))
)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-none (map-get? processing-facilities { facility: facility })) ERR_ALREADY_EXISTS)
    (ok (map-set processing-facilities
      { facility: facility }
      {
        name: name,
        facility-type: facility-type,
        location: location,
        licensed: true,
        registration-date: block-height
      }
    ))
  )
)

(define-public (record-custody-transfer
  (log-id uint)
  (to-entity principal)
  (location (string-ascii 256))
  (documentation (string-ascii 500))
)
  (let (
    (record-id (var-get next-record-id))
  )
    (begin
      (asserts! (is-licensed-facility tx-sender) ERR_UNAUTHORIZED)
      (asserts! (> log-id u0) ERR_INVALID_PARAMETERS)
      (map-set custody-records
        { record-id: record-id }
        {
          log-id: log-id,
          from-entity: tx-sender,
          to-entity: to-entity,
          transfer-date: block-height,
          location: location,
          verification-status: "pending",
          customs-cleared: false,
          documentation: documentation
        }
      )
      (var-set next-record-id (+ record-id u1))
      (ok record-id)
    )
  )
)

(define-public (verify-custody-transfer (record-id uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (match (map-get? custody-records { record-id: record-id })
      record (
        ok (map-set custody-records
          { record-id: record-id }
          (merge record { verification-status: "verified" })
        )
      )
      ERR_NOT_FOUND
    )
  )
)

(define-public (record-export
  (record-id uint)
  (destination-country (string-ascii 50))
  (export-permit (string-ascii 100))
  (customs-declaration (string-ascii 100))
)
  (let (
    (export-id (var-get next-export-id))
  )
    (begin
      (asserts! (is-licensed-facility tx-sender) ERR_UNAUTHORIZED)
      (asserts! (is-some (map-get? custody-records { record-id: record-id })) ERR_NOT_FOUND)
      (map-set export-records
        { export-id: export-id }
        {
          record-id: record-id,
          destination-country: destination-country,
          export-permit: export-permit,
          customs-declaration: customs-declaration,
          shipped-date: block-height,
          verified: false
        }
      )
      (var-set next-export-id (+ export-id u1))
      (ok export-id)
    )
  )
)

(define-public (verify-export (export-id uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (match (map-get? export-records { export-id: export-id })
      export-record (
        ok (map-set export-records
          { export-id: export-id }
          (merge export-record { verified: true })
        )
      )
      ERR_NOT_FOUND
    )
  )
)

;; read-only functions
(define-read-only (get-custody-record (record-id uint))
  (map-get? custody-records { record-id: record-id })
)

(define-read-only (get-facility-info (facility principal))
  (map-get? processing-facilities { facility: facility })
)

(define-read-only (get-export-record (export-id uint))
  (map-get? export-records { export-id: export-id })
)

(define-read-only (verify-custody-chain (record-id uint))
  (match (map-get? custody-records { record-id: record-id })
    record (
      {
        valid: (is-eq (get verification-status record) "verified"),
        log-id: (get log-id record),
        from-entity: (get from-entity record),
        to-entity: (get to-entity record),
        customs-cleared: (get customs-cleared record)
      }
    )
    { valid: false, log-id: u0, from-entity: tx-sender, to-entity: tx-sender, customs-cleared: false }
  )
)

