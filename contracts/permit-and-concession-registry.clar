;; permit-and-concession-registry
;; Smart contract for managing forest concessions, harvest permits, and legality verification
;; This contract prevents illegal logging by ensuring all harvests are properly documented

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_ALREADY_EXISTS (err u102))
(define-constant ERR_INVALID_PARAMETERS (err u103))
(define-constant ERR_PERMIT_EXPIRED (err u104))
(define-constant ERR_QUOTA_EXCEEDED (err u105))
(define-constant ERR_PERMIT_REVOKED (err u106))

;; data maps and vars
(define-map concessions 
  { concession-id: uint }
  { 
    owner: principal,
    location: (string-ascii 256),
    area-hectares: uint,
    granted-at: uint,
    expires-at: uint,
    status: (string-ascii 20),
    government-authority: principal,
    species-allowed: (list 20 (string-ascii 50)),
    max-annual-harvest: uint
  }
)

(define-map harvest-permits
  { permit-id: uint }
  {
    concession-id: uint,
    permit-holder: principal,
    species: (string-ascii 50),
    location: (string-ascii 256),
    estimated-volume: uint,
    issued-at: uint,
    valid-until: uint,
    status: (string-ascii 20),
    issuing-authority: principal,
    harvest-method: (string-ascii 50)
  }
)

(define-map permit-usage
  { permit-id: uint }
  {
    harvested-volume: uint,
    harvest-events: uint,
    last-updated: uint
  }
)

(define-map government-authorities
  { authority: principal }
  {
    name: (string-ascii 100),
    jurisdiction: (string-ascii 100),
    authorized: bool,
    registered-at: uint
  }
)

(define-data-var next-concession-id uint u1)
(define-data-var next-permit-id uint u1)

;; private functions
(define-private (is-authorized-authority (authority principal))
  (match (map-get? government-authorities { authority: authority })
    auth-data (get authorized auth-data)
    false
  )
)

(define-private (is-permit-valid (permit-id uint))
  (match (map-get? harvest-permits { permit-id: permit-id })
    permit (
      and 
        (is-eq (get status permit) "active")
        (> (get valid-until permit) block-height)
      )
    false
  )
)

(define-private (check-quota-compliance (permit-id uint) (additional-volume uint))
  (match (map-get? harvest-permits { permit-id: permit-id })
    permit (
      match (map-get? permit-usage { permit-id: permit-id })
        usage (
          let (
            (current-harvested (get harvested-volume usage))
            (max-allowed (get estimated-volume permit))
            (projected-total (+ current-harvested additional-volume))
          )
          (<= projected-total max-allowed)
        )
        true ;; No usage recorded yet, so within quota
    )
    false
  )
)

;; public functions
(define-public (register-government-authority (authority principal) (name (string-ascii 100)) (jurisdiction (string-ascii 100)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-none (map-get? government-authorities { authority: authority })) ERR_ALREADY_EXISTS)
    (ok (map-set government-authorities 
      { authority: authority }
      {
        name: name,
        jurisdiction: jurisdiction,
        authorized: true,
        registered-at: block-height
      }
    ))
  )
)

(define-public (revoke-government-authority (authority principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-some (map-get? government-authorities { authority: authority })) ERR_NOT_FOUND)
    (ok (map-set government-authorities 
      { authority: authority }
      {
        name: "",
        jurisdiction: "",
        authorized: false,
        registered-at: u0
      }
    ))
  )
)

(define-public (grant-concession 
  (owner principal) 
  (location (string-ascii 256)) 
  (area-hectares uint) 
  (duration-blocks uint)
  (species-allowed (list 20 (string-ascii 50)))
  (max-annual-harvest uint)
)
  (let 
    (
      (concession-id (var-get next-concession-id))
      (expires-at (+ block-height duration-blocks))
    )
    (begin
      (asserts! (is-authorized-authority tx-sender) ERR_UNAUTHORIZED)
      (asserts! (> area-hectares u0) ERR_INVALID_PARAMETERS)
      (asserts! (> duration-blocks u0) ERR_INVALID_PARAMETERS)
      (asserts! (> max-annual-harvest u0) ERR_INVALID_PARAMETERS)
      (map-set concessions
        { concession-id: concession-id }
        {
          owner: owner,
          location: location,
          area-hectares: area-hectares,
          granted-at: block-height,
          expires-at: expires-at,
          status: "active",
          government-authority: tx-sender,
          species-allowed: species-allowed,
          max-annual-harvest: max-annual-harvest
        }
      )
      (var-set next-concession-id (+ concession-id u1))
      (ok concession-id)
    )
  )
)

(define-public (issue-harvest-permit
  (concession-id uint)
  (permit-holder principal)
  (species (string-ascii 50))
  (location (string-ascii 256))
  (estimated-volume uint)
  (validity-blocks uint)
  (harvest-method (string-ascii 50))
)
  (let 
    (
      (permit-id (var-get next-permit-id))
      (valid-until (+ block-height validity-blocks))
    )
    (begin
      (asserts! (is-authorized-authority tx-sender) ERR_UNAUTHORIZED)
      (asserts! (is-some (map-get? concessions { concession-id: concession-id })) ERR_NOT_FOUND)
      (asserts! (> estimated-volume u0) ERR_INVALID_PARAMETERS)
      (asserts! (> validity-blocks u0) ERR_INVALID_PARAMETERS)
      (map-set harvest-permits
        { permit-id: permit-id }
        {
          concession-id: concession-id,
          permit-holder: permit-holder,
          species: species,
          location: location,
          estimated-volume: estimated-volume,
          issued-at: block-height,
          valid-until: valid-until,
          status: "active",
          issuing-authority: tx-sender,
          harvest-method: harvest-method
        }
      )
      (map-set permit-usage
        { permit-id: permit-id }
        {
          harvested-volume: u0,
          harvest-events: u0,
          last-updated: block-height
        }
      )
      (var-set next-permit-id (+ permit-id u1))
      (ok permit-id)
    )
  )
)

(define-public (update-permit-usage (permit-id uint) (harvested-volume uint))
  (begin
    (asserts! (is-permit-valid permit-id) ERR_PERMIT_EXPIRED)
    (asserts! (check-quota-compliance permit-id harvested-volume) ERR_QUOTA_EXCEEDED)
    (match (map-get? permit-usage { permit-id: permit-id })
      current-usage (
        let 
          (
            (new-total (+ (get harvested-volume current-usage) harvested-volume))
            (new-events (+ (get harvest-events current-usage) u1))
          )
          (ok (map-set permit-usage
            { permit-id: permit-id }
            {
              harvested-volume: new-total,
              harvest-events: new-events,
              last-updated: block-height
            }
          ))
        )
      ERR_NOT_FOUND
    )
  )
)

(define-public (revoke-permit (permit-id uint) (reason (string-ascii 256)))
  (begin
    (asserts! (is-authorized-authority tx-sender) ERR_UNAUTHORIZED)
    (match (map-get? harvest-permits { permit-id: permit-id })
      permit (
        ok (map-set harvest-permits
          { permit-id: permit-id }
          (merge permit { status: "revoked" })
        )
      )
      ERR_NOT_FOUND
    )
  )
)

;; read-only functions
(define-read-only (get-concession (concession-id uint))
  (map-get? concessions { concession-id: concession-id })
)

(define-read-only (get-permit (permit-id uint))
  (map-get? harvest-permits { permit-id: permit-id })
)

(define-read-only (get-permit-usage (permit-id uint))
  (map-get? permit-usage { permit-id: permit-id })
)

(define-read-only (get-authority-info (authority principal))
  (map-get? government-authorities { authority: authority })
)

(define-read-only (verify-permit-validity (permit-id uint))
  (is-permit-valid permit-id)
)

(define-read-only (check-harvest-authorization (permit-id uint) (harvester principal))
  (match (map-get? harvest-permits { permit-id: permit-id })
    permit (
      and
        (is-eq (get permit-holder permit) harvester)
        (is-permit-valid permit-id)
    )
    false
  )
)

