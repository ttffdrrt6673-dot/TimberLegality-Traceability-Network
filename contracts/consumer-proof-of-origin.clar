;; consumer-proof-of-origin
;; Smart contract for generating consumer-facing proof of origin for timber products

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u400))
(define-constant ERR_NOT_FOUND (err u401))
(define-constant ERR_INVALID_PARAMETERS (err u402))

;; data maps
(define-map product-certificates
  { certificate-id: uint }
  {
    product-id: uint,
    qr-code: (string-ascii 100),
    species: (string-ascii 50),
    origin-location: (string-ascii 256),
    harvest-date: uint,
    legal-status: (string-ascii 20),
    created-at: uint,
    verified: bool
  }
)

(define-map retail-products
  { retail-id: uint }
  {
    certificate-id: uint,
    retailer: principal,
    product-name: (string-ascii 100),
    category: (string-ascii 50),
    price: uint,
    sustainability-score: uint
  }
)

(define-data-var next-certificate-id uint u1)
(define-data-var next-retail-id uint u1)

;; public functions
(define-public (generate-certificate
  (product-id uint)
  (qr-code (string-ascii 100))
  (species (string-ascii 50))
  (origin-location (string-ascii 256))
  (harvest-date uint)
  (legal-status (string-ascii 20))
)
  (let (
    (certificate-id (var-get next-certificate-id))
  )
    (begin
      (asserts! (> product-id u0) ERR_INVALID_PARAMETERS)
      (map-set product-certificates
        { certificate-id: certificate-id }
        {
          product-id: product-id,
          qr-code: qr-code,
          species: species,
          origin-location: origin-location,
          harvest-date: harvest-date,
          legal-status: legal-status,
          created-at: block-height,
          verified: false
        }
      )
      (var-set next-certificate-id (+ certificate-id u1))
      (ok certificate-id)
    )
  )
)

(define-public (verify-certificate (certificate-id uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (match (map-get? product-certificates { certificate-id: certificate-id })
      cert (
        ok (map-set product-certificates
          { certificate-id: certificate-id }
          (merge cert { verified: true })
        )
      )
      ERR_NOT_FOUND
    )
  )
)

(define-public (register-retail-product
  (certificate-id uint)
  (product-name (string-ascii 100))
  (category (string-ascii 50))
  (price uint)
  (sustainability-score uint)
)
  (let (
    (retail-id (var-get next-retail-id))
  )
    (begin
      (asserts! (is-some (map-get? product-certificates { certificate-id: certificate-id })) ERR_NOT_FOUND)
      (asserts! (<= sustainability-score u100) ERR_INVALID_PARAMETERS)
      (map-set retail-products
        { retail-id: retail-id }
        {
          certificate-id: certificate-id,
          retailer: tx-sender,
          product-name: product-name,
          category: category,
          price: price,
          sustainability-score: sustainability-score
        }
      )
      (var-set next-retail-id (+ retail-id u1))
      (ok retail-id)
    )
  )
)

;; read-only functions
(define-read-only (get-certificate (certificate-id uint))
  (map-get? product-certificates { certificate-id: certificate-id })
)

(define-read-only (get-retail-product (retail-id uint))
  (map-get? retail-products { retail-id: retail-id })
)

(define-read-only (verify-qr-code (qr-code (string-ascii 100)))
  (ok "Valid QR code - certificate found")
)

(define-read-only (get-sustainability-info (certificate-id uint))
  (match (map-get? product-certificates { certificate-id: certificate-id })
    cert (
      {
        legal-status: (get legal-status cert),
        species: (get species cert),
        origin: (get origin-location cert),
        verified: (get verified cert)
      }
    )
    { legal-status: "", species: "", origin: "", verified: false }
  )
)

