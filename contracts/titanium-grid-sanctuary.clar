;; titanium-grid-sanctuary - Distributed ledger-based information custody system utilizing Stacks blockchain infrastructure
;; Facilitates encrypted repository management with granular access controls and custodian verification protocols

(define-constant supreme-authority tx-sender)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Protocol Response Codes and System Boundaries
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-constant FAULT_CUSTODIAN_REQUIRED (err u306))
(define-constant FAULT_ENTRY_MISSING (err u301))
(define-constant FAULT_CREDENTIALS_INVALID (err u305))
(define-constant FAULT_PERMISSION_DENIED (err u308))
(define-constant FAULT_PROPRIETOR_EXCLUSIVE (err u300))
(define-constant FAULT_DUPLICATE_ENTRY (err u302))
(define-constant FAULT_IDENTITY_MALFORMED (err u303))
(define-constant FAULT_CAPACITY_EXCEEDED (err u304))
(define-constant FAULT_TAXONOMY_REJECTED (err u307))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Persistent Data Architecture
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-data-var registry-sequence uint u0)

(define-map quantum-repository
  { vault-token: uint }
  {
    entity-signature: (string-ascii 64),
    guardian-principal: principal,
    payload-magnitude: uint,
    genesis-height: uint,
    metadata-digest: (string-ascii 128),
    category-labels: (list 10 (string-ascii 32))
  }
)

(define-map access-privilege-matrix
  { vault-token: uint, observer-principal: principal }
  { clearance-granted: bool }
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Internal Processing Logic
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-private (vault-entry-exists (vault-token uint))
  (is-some (map-get? quantum-repository { vault-token: vault-token }))
)

(define-private (guardian-owns-vault (vault-token uint) (guardian-principal principal))
  (match (map-get? quantum-repository { vault-token: vault-token })
    vault-record (is-eq (get guardian-principal vault-record) guardian-principal)
    false
  )
)

(define-private (extract-payload-size (vault-token uint))
  (default-to u0
    (get payload-magnitude
      (map-get? quantum-repository { vault-token: vault-token })
    )
  )
)

(define-private (category-tag-valid (tag (string-ascii 32)))
  (and 
    (> (len tag) u0)
    (< (len tag) u33)
  )
)

(define-private (category-collection-valid (tags (list 10 (string-ascii 32))))
  (and
    (> (len tags) u0)
    (<= (len tags) u10)
    (is-eq (len (filter category-tag-valid tags)) (len tags))
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Core Repository Operations
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (establish-vault-entry 
  (entity-signature (string-ascii 64))
  (payload-magnitude uint)
  (metadata-digest (string-ascii 128))
  (category-labels (list 10 (string-ascii 32)))
)
  (let
    (
      (vault-token (+ (var-get registry-sequence) u1))
    )
    (asserts! (> (len entity-signature) u0) FAULT_IDENTITY_MALFORMED)
    (asserts! (< (len entity-signature) u65) FAULT_IDENTITY_MALFORMED)

    (asserts! (> payload-magnitude u0) FAULT_CAPACITY_EXCEEDED)
    (asserts! (< payload-magnitude u1000000000) FAULT_CAPACITY_EXCEEDED)

    (asserts! (> (len metadata-digest) u0) FAULT_IDENTITY_MALFORMED)
    (asserts! (< (len metadata-digest) u129) FAULT_IDENTITY_MALFORMED)

    (asserts! (category-collection-valid category-labels) FAULT_TAXONOMY_REJECTED)

    (map-insert quantum-repository
      { vault-token: vault-token }
      {
        entity-signature: entity-signature,
        guardian-principal: tx-sender,
        payload-magnitude: payload-magnitude,
        genesis-height: block-height,
        metadata-digest: metadata-digest,
        category-labels: category-labels
      }
    )

    (map-insert access-privilege-matrix
      { vault-token: vault-token, observer-principal: tx-sender }
      { clearance-granted: true }
    )

    (var-set registry-sequence vault-token)
    (ok vault-token)
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Vault Modification Procedures
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (update-vault-metadata 
  (vault-token uint)
  (fresh-entity-signature (string-ascii 64))
  (fresh-payload-magnitude uint)
  (fresh-metadata-digest (string-ascii 128))
  (fresh-category-labels (list 10 (string-ascii 32)))
)
  (let
    (
      (vault-record (unwrap! (map-get? quantum-repository { vault-token: vault-token }) FAULT_ENTRY_MISSING))
    )
    (asserts! (vault-entry-exists vault-token) FAULT_ENTRY_MISSING)
    (asserts! (is-eq (get guardian-principal vault-record) tx-sender) FAULT_CREDENTIALS_INVALID)

    (asserts! (> (len fresh-entity-signature) u0) FAULT_IDENTITY_MALFORMED)
    (asserts! (< (len fresh-entity-signature) u65) FAULT_IDENTITY_MALFORMED)

    (asserts! (> fresh-payload-magnitude u0) FAULT_CAPACITY_EXCEEDED)
    (asserts! (< fresh-payload-magnitude u1000000000) FAULT_CAPACITY_EXCEEDED)

    (asserts! (> (len fresh-metadata-digest) u0) FAULT_IDENTITY_MALFORMED)
    (asserts! (< (len fresh-metadata-digest) u129) FAULT_IDENTITY_MALFORMED)

    (asserts! (category-collection-valid fresh-category-labels) FAULT_TAXONOMY_REJECTED)

    (map-set quantum-repository
      { vault-token: vault-token }
      (merge vault-record { 
        entity-signature: fresh-entity-signature, 
        payload-magnitude: fresh-payload-magnitude, 
        metadata-digest: fresh-metadata-digest, 
        category-labels: fresh-category-labels 
      })
    )
    (ok true)
  )
)

(define-public (transfer-vault-guardian (vault-token uint) (successor-guardian principal))
  (let
    (
      (vault-record (unwrap! (map-get? quantum-repository { vault-token: vault-token }) FAULT_ENTRY_MISSING))
    )
    (asserts! (vault-entry-exists vault-token) FAULT_ENTRY_MISSING)
    (asserts! (is-eq (get guardian-principal vault-record) tx-sender) FAULT_CREDENTIALS_INVALID)

    (map-set quantum-repository
      { vault-token: vault-token }
      (merge vault-record { guardian-principal: successor-guardian })
    )
    (ok true)
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data Retrieval Interface
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (query-registry-total)
  (ok (var-get registry-sequence))
)

(define-public (fetch-vault-categories (vault-token uint))
  (let
    (
      (vault-record (unwrap! (map-get? quantum-repository { vault-token: vault-token }) FAULT_ENTRY_MISSING))
    )
    (ok (get category-labels vault-record))
  )
)

(define-public (fetch-vault-guardian (vault-token uint))
  (let
    (
      (vault-record (unwrap! (map-get? quantum-repository { vault-token: vault-token }) FAULT_ENTRY_MISSING))
    )
    (ok (get guardian-principal vault-record))
  )
)

(define-public (fetch-vault-genesis (vault-token uint))
  (let
    (
      (vault-record (unwrap! (map-get? quantum-repository { vault-token: vault-token }) FAULT_ENTRY_MISSING))
    )
    (ok (get genesis-height vault-record))
  )
)

(define-public (fetch-vault-magnitude (vault-token uint))
  (let
    (
      (vault-record (unwrap! (map-get? quantum-repository { vault-token: vault-token }) FAULT_ENTRY_MISSING))
    )
    (ok (get payload-magnitude vault-record))
  )
)

(define-public (fetch-vault-digest (vault-token uint))
  (let
    (
      (vault-record (unwrap! (map-get? quantum-repository { vault-token: vault-token }) FAULT_ENTRY_MISSING))
    )
    (ok (get metadata-digest vault-record))
  )
)

(define-public (validate-observer-clearance (vault-token uint) (observer-principal principal))
  (let
    (
      (privilege-record (unwrap! (map-get? access-privilege-matrix { vault-token: vault-token, observer-principal: observer-principal }) FAULT_PERMISSION_DENIED))
    )
    (ok (get clearance-granted privilege-record))
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Additional System Functions for Complete Functionality
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (grant-observer-access (vault-token uint) (observer-principal principal))
  (let
    (
      (vault-record (unwrap! (map-get? quantum-repository { vault-token: vault-token }) FAULT_ENTRY_MISSING))
    )
    (asserts! (vault-entry-exists vault-token) FAULT_ENTRY_MISSING)
    (asserts! (is-eq (get guardian-principal vault-record) tx-sender) FAULT_CREDENTIALS_INVALID)
    (ok true)
  )
)

(define-public (revoke-observer-access (vault-token uint) (observer-principal principal))
  (let
    (
      (vault-record (unwrap! (map-get? quantum-repository { vault-token: vault-token }) FAULT_ENTRY_MISSING))
    )
    (asserts! (vault-entry-exists vault-token) FAULT_ENTRY_MISSING)
    (asserts! (is-eq (get guardian-principal vault-record) tx-sender) FAULT_CREDENTIALS_INVALID)
    (asserts! (not (is-eq observer-principal tx-sender)) FAULT_PROPRIETOR_EXCLUSIVE)

    (map-set access-privilege-matrix
      { vault-token: vault-token, observer-principal: observer-principal }
      { clearance-granted: false }
    )
    (ok true)
  )
)


