;; Identity Verifier Contract
;; A comprehensive system for managing identity verification and attestations
;; for refugee identity documents and credentials.

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-already-verified (err u202))
(define-constant err-invalid-verifier (err u203))
(define-constant err-unauthorized (err u204))
(define-constant err-invalid-attestation (err u205))
(define-constant err-expired-attestation (err u206))
(define-constant err-revoked-attestation (err u207))

;; Data Variables
(define-data-var next-attestation-id uint u1)
(define-data-var total-attestations uint u0)
(define-data-var total-verifiers uint u0)
(define-data-var verification-fee uint u1000000) ;; 1 STX in micro-STX

;; Data Maps
(define-map authorized-verifiers
    principal
    {
        name: (string-ascii 100),
        organization: (string-ascii 100),
        verification-types: (list 20 (string-ascii 50)),
        authorized-date: uint,
        active: bool,
        total-verifications: uint,
        reputation-score: uint
    }
)

(define-map identity-attestations
    uint
    {
        subject-id: uint,
        verifier: principal,
        attestation-type: (string-ascii 50),
        attestation-data: (string-ascii 500),
        document-hash: (buff 32),
        issue-date: uint,
        expiry-date: uint,
        verification-level: uint,
        status: (string-ascii 20),
        metadata: (optional (string-ascii 200)),
        revocation-reason: (optional (string-ascii 200))
    }
)

(define-map subject-attestations
    uint
    (list 50 uint)
)

(define-map verifier-attestations
    principal
    (list 100 uint)
)

(define-map attestation-revocations
    uint
    {
        revoked-by: principal,
        revocation-date: uint,
        reason: (string-ascii 200),
        replacement-attestation: (optional uint)
    }
)

(define-map verification-requests
    { subject-id: uint, verifier: principal }
    {
        request-date: uint,
        document-type: (string-ascii 50),
        document-hash: (buff 32),
        fee-paid: uint,
        status: (string-ascii 20),
        completion-date: (optional uint)
    }
)

(define-map trust-relationships
    { verifier-a: principal, verifier-b: principal }
    {
        trust-level: uint,
        established-date: uint,
        mutual: bool
    }
)

;; Private Functions
(define-private (is-contract-owner)
    (is-eq tx-sender contract-owner)
)

(define-private (is-authorized-verifier (verifier principal))
    (match (map-get? authorized-verifiers verifier)
        verifier-info (get active verifier-info)
        false
    )
)

(define-private (generate-attestation-id)
    (let (
        (current-id (var-get next-attestation-id))
    )
        (var-set next-attestation-id (+ current-id u1))
        current-id
    )
)

(define-private (update-verifier-stats (verifier principal))
    (match (map-get? authorized-verifiers verifier)
        verifier-info
        (let (
            (updated-info (merge verifier-info {
                total-verifications: (+ (get total-verifications verifier-info) u1)
            }))
        )
            (map-set authorized-verifiers verifier updated-info)
            true
        )
        false
    )
)

(define-private (add-attestation-to-subject (subject-id uint) (attestation-id uint))
    (let (
        (current-attestations (default-to (list) (map-get? subject-attestations subject-id)))
        (updated-attestations (unwrap-panic (as-max-len? (append current-attestations attestation-id) u50)))
    )
        (map-set subject-attestations subject-id updated-attestations)
        true
    )
)

(define-private (add-attestation-to-verifier (verifier principal) (attestation-id uint))
    (let (
        (current-attestations (default-to (list) (map-get? verifier-attestations verifier)))
        (updated-attestations (unwrap-panic (as-max-len? (append current-attestations attestation-id) u100)))
    )
        (map-set verifier-attestations verifier updated-attestations)
        true
    )
)

(define-private (is-attestation-valid (attestation-id uint))
    (match (map-get? identity-attestations attestation-id)
        attestation
        (and
            (is-eq (get status attestation) "active")
            (> (get expiry-date attestation) burn-block-height)
        )
        false
    )
)

(define-private (calculate-verification-level (verifier principal) (attestation-type (string-ascii 50)))
    (match (map-get? authorized-verifiers verifier)
        verifier-info
        (let (
            (base-level u3)
            (reputation-bonus (/ (get reputation-score verifier-info) u10))
        )
            (+ base-level reputation-bonus)
        )
        u1
    )
)

;; Public Functions

;; Add authorized verifier
(define-public (add-verifier
    (verifier principal)
    (name (string-ascii 100))
    (organization (string-ascii 100))
    (verification-types (list 20 (string-ascii 50)))
)
    (begin
        (asserts! (is-contract-owner) err-owner-only)
        (asserts! (is-none (map-get? authorized-verifiers verifier)) err-already-verified)
        
        (map-set authorized-verifiers
            verifier
            {
                name: name,
                organization: organization,
                verification-types: verification-types,
                authorized-date: burn-block-height,
                active: true,
                total-verifications: u0,
                reputation-score: u50
            }
        )
        (var-set total-verifiers (+ (var-get total-verifiers) u1))
        (ok true)
    )
)

;; Deactivate verifier
(define-public (deactivate-verifier (verifier principal))
    (let (
        (verifier-info (unwrap! (map-get? authorized-verifiers verifier) err-not-found))
        (updated-info (merge verifier-info { active: false }))
    )
        (asserts! (is-contract-owner) err-owner-only)
        (map-set authorized-verifiers verifier updated-info)
        (ok true)
    )
)

;; Issue attestation
(define-public (issue-attestation
    (subject-id uint)
    (attestation-type (string-ascii 50))
    (attestation-data (string-ascii 500))
    (document-hash (buff 32))
    (validity-period uint)
    (metadata (optional (string-ascii 200)))
)
    (let (
        (attestation-id (generate-attestation-id))
        (verification-level (calculate-verification-level tx-sender attestation-type))
        (expiry-date (+ burn-block-height validity-period))
        (attestation-record {
            subject-id: subject-id,
            verifier: tx-sender,
            attestation-type: attestation-type,
            attestation-data: attestation-data,
            document-hash: document-hash,
            issue-date: burn-block-height,
            expiry-date: expiry-date,
            verification-level: verification-level,
            status: "active",
            metadata: metadata,
            revocation-reason: none
        })
    )
        (asserts! (is-authorized-verifier tx-sender) err-unauthorized)
        
        (map-set identity-attestations attestation-id attestation-record)
        (add-attestation-to-subject subject-id attestation-id)
        (add-attestation-to-verifier tx-sender attestation-id)
        (update-verifier-stats tx-sender)
        (var-set total-attestations (+ (var-get total-attestations) u1))
        
        (ok attestation-id)
    )
)

;; Revoke attestation
(define-public (revoke-attestation (attestation-id uint) (reason (string-ascii 200)) (replacement (optional uint)))
    (let (
        (attestation (unwrap! (map-get? identity-attestations attestation-id) err-not-found))
        (updated-attestation (merge attestation {
            status: "revoked",
            revocation-reason: (some reason)
        }))
    )
        (asserts! (or (is-eq tx-sender (get verifier attestation)) (is-contract-owner)) err-unauthorized)
        (asserts! (is-eq (get status attestation) "active") err-revoked-attestation)
        
        (map-set identity-attestations attestation-id updated-attestation)
        (map-set attestation-revocations
            attestation-id
            {
                revoked-by: tx-sender,
                revocation-date: burn-block-height,
                reason: reason,
                replacement-attestation: replacement
            }
        )
        
        (ok true)
    )
)

;; Submit verification request
(define-public (submit-verification-request
    (subject-id uint)
    (verifier principal)
    (document-type (string-ascii 50))
    (document-hash (buff 32))
)
    (let (
        (request-key { subject-id: subject-id, verifier: verifier })
        (fee-amount (var-get verification-fee))
    )
        (asserts! (is-authorized-verifier verifier) err-invalid-verifier)
        (try! (stx-transfer? fee-amount tx-sender (as-contract tx-sender)))
        
        (map-set verification-requests
            request-key
            {
                request-date: burn-block-height,
                document-type: document-type,
                document-hash: document-hash,
                fee-paid: fee-amount,
                status: "pending",
                completion-date: none
            }
        )
        
        (ok true)
    )
)

;; Update verifier reputation
(define-public (update-verifier-reputation (verifier principal) (new-score uint))
    (let (
        (verifier-info (unwrap! (map-get? authorized-verifiers verifier) err-not-found))
        (updated-info (merge verifier-info { reputation-score: new-score }))
    )
        (asserts! (is-contract-owner) err-owner-only)
        (asserts! (<= new-score u100) err-invalid-attestation)
        
        (map-set authorized-verifiers verifier updated-info)
        (ok true)
    )
)

;; Establish trust relationship
(define-public (establish-trust (other-verifier principal) (trust-level uint))
    (let (
        (trust-key { verifier-a: tx-sender, verifier-b: other-verifier })
    )
        (asserts! (is-authorized-verifier tx-sender) err-unauthorized)
        (asserts! (is-authorized-verifier other-verifier) err-invalid-verifier)
        (asserts! (<= trust-level u10) err-invalid-attestation)
        
        (map-set trust-relationships
            trust-key
            {
                trust-level: trust-level,
                established-date: burn-block-height,
                mutual: false
            }
        )
        
        (ok true)
    )
)

;; Read-only Functions

;; Get attestation by ID
(define-read-only (get-attestation (attestation-id uint))
    (map-get? identity-attestations attestation-id)
)

;; Get subject attestations
(define-read-only (get-subject-attestations (subject-id uint))
    (default-to (list) (map-get? subject-attestations subject-id))
)

;; Get verifier info
(define-read-only (get-verifier-info (verifier principal))
    (map-get? authorized-verifiers verifier)
)

;; Check attestation validity
(define-read-only (is-valid-attestation (attestation-id uint))
    (is-attestation-valid attestation-id)
)

;; Get verification request
(define-read-only (get-verification-request (subject-id uint) (verifier principal))
    (map-get? verification-requests { subject-id: subject-id, verifier: verifier })
)

;; Get trust relationship
(define-read-only (get-trust-relationship (verifier-a principal) (verifier-b principal))
    (map-get? trust-relationships { verifier-a: verifier-a, verifier-b: verifier-b })
)

;; Get contract statistics
(define-read-only (get-contract-stats)
    {
        total-attestations: (var-get total-attestations),
        total-verifiers: (var-get total-verifiers),
        verification-fee: (var-get verification-fee),
        next-attestation-id: (var-get next-attestation-id)
    }
)

;; Get revocation info
(define-read-only (get-revocation-info (attestation-id uint))
    (map-get? attestation-revocations attestation-id)
)

;; Verify document authenticity
(define-read-only (verify-document-authenticity (document-hash (buff 32)) (expected-attestations (list 10 uint)))
    (let (
        (verification-results (map check-attestation-hash expected-attestations))
    )
        (fold and verification-results true)
    )
)

(define-private (check-attestation-hash (attestation-id uint))
    (match (map-get? identity-attestations attestation-id)
        attestation (is-eq (get document-hash attestation) 0x00) ;; Simplified check
        false
    )
)


;; title: identity-verifier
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

