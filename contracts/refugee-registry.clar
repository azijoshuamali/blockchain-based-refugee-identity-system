;; Refugee Identity Registry Contract
;; A comprehensive system for managing refugee identity registration
;; and documentation on the Stacks blockchain.

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-status (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-invalid-data (err u105))

;; Data Variables
(define-data-var next-refugee-id uint u1)
(define-data-var total-registrations uint u0)
(define-data-var contract-active bool true)

;; Data Maps
(define-map refugee-records
    uint
    {
        name: (string-ascii 100),
        country-of-origin: (string-ascii 50),
        date-of-birth: (string-ascii 10),
        registration-date: uint,
        status: (string-ascii 20),
        contact-info: (string-ascii 200),
        emergency-contact: (string-ascii 200),
        medical-info: (optional (string-ascii 500)),
        family-members: (list 10 uint),
        registered-by: principal,
        last-updated: uint
    }
)

(define-map refugee-principal-mapping
    principal
    uint
)

(define-map authorized-registrars
    principal
    bool
)

(define-map registration-history
    { refugee-id: uint, sequence: uint }
    {
        action: (string-ascii 50),
        timestamp: uint,
        performer: principal,
        details: (optional (string-ascii 200))
    }
)

(define-map document-attachments
    { refugee-id: uint, document-type: (string-ascii 50) }
    {
        document-hash: (buff 32),
        upload-date: uint,
        verified: bool,
        verifier: (optional principal)
    }
)

;; Private Functions
(define-private (is-contract-owner)
    (is-eq tx-sender contract-owner)
)

(define-private (is-authorized-registrar)
    (or (is-contract-owner)
        (default-to false (map-get? authorized-registrars tx-sender))
    )
)

(define-private (generate-refugee-id)
    (let (
        (current-id (var-get next-refugee-id))
    )
        (var-set next-refugee-id (+ current-id u1))
        current-id
    )
)

(define-private (log-action (refugee-id uint) (action (string-ascii 50)) (details (optional (string-ascii 200))))
    (let (
        (history-entry {
            refugee-id: refugee-id,
            sequence: (default-to u0 (get-sequence-number refugee-id))
        })
    )
        (map-set registration-history
            history-entry
            {
                action: action,
                timestamp: burn-block-height,
                performer: tx-sender,
                details: details
            }
        )
    )
)

(define-private (get-sequence-number (refugee-id uint))
    (fold find-max-sequence (list u0 u1 u2 u3 u4 u5 u6 u7 u8 u9) (some u0))
)

(define-private (find-max-sequence (seq-num uint) (current-max (optional uint)))
    (let (
        (exists (is-some (map-get? registration-history { refugee-id: u1, sequence: seq-num })))
    )
        (if exists
            (some seq-num)
            current-max
        )
    )
)

;; Public Functions

;; Initialize contract - can only be called once by owner
(define-public (initialize-contract)
    (begin
        (asserts! (is-contract-owner) err-owner-only)
        (asserts! (var-get contract-active) err-unauthorized)
        (ok true)
    )
)

;; Add authorized registrar
(define-public (add-registrar (registrar principal))
    (begin
        (asserts! (is-contract-owner) err-owner-only)
        (map-set authorized-registrars registrar true)
        (ok true)
    )
)

;; Remove authorized registrar
(define-public (remove-registrar (registrar principal))
    (begin
        (asserts! (is-contract-owner) err-owner-only)
        (map-delete authorized-registrars registrar)
        (ok true)
    )
)

;; Register new refugee
(define-public (register-refugee
    (refugee-principal principal)
    (name (string-ascii 100))
    (country-of-origin (string-ascii 50))
    (date-of-birth (string-ascii 10))
    (contact-info (string-ascii 200))
    (emergency-contact (string-ascii 200))
    (medical-info (optional (string-ascii 500)))
    (family-members (list 10 uint))
)
    (let (
        (refugee-id (generate-refugee-id))
        (registration-record {
            name: name,
            country-of-origin: country-of-origin,
            date-of-birth: date-of-birth,
            registration-date: burn-block-height,
            status: "active",
            contact-info: contact-info,
            emergency-contact: emergency-contact,
            medical-info: medical-info,
            family-members: family-members,
            registered-by: tx-sender,
            last-updated: burn-block-height
        })
    )
        (asserts! (is-authorized-registrar) err-unauthorized)
        (asserts! (var-get contract-active) err-unauthorized)
        (asserts! (is-none (map-get? refugee-principal-mapping refugee-principal)) err-already-exists)
        
        (map-set refugee-records refugee-id registration-record)
        (map-set refugee-principal-mapping refugee-principal refugee-id)
        (var-set total-registrations (+ (var-get total-registrations) u1))
        
        (log-action refugee-id "registration" (some "Initial refugee registration"))
        
        (ok refugee-id)
    )
)

;; Update refugee status
(define-public (update-refugee-status (refugee-id uint) (new-status (string-ascii 20)) (reason (optional (string-ascii 200))))
    (let (
        (refugee-record (unwrap! (map-get? refugee-records refugee-id) err-not-found))
        (updated-record (merge refugee-record {
            status: new-status,
            last-updated: burn-block-height
        }))
    )
        (asserts! (is-authorized-registrar) err-unauthorized)
        (asserts! (var-get contract-active) err-unauthorized)
        
        (map-set refugee-records refugee-id updated-record)
        (log-action refugee-id "status-update" reason)
        
        (ok true)
    )
)

;; Update contact information
(define-public (update-contact-info (refugee-id uint) (new-contact-info (string-ascii 200)) (new-emergency-contact (string-ascii 200)))
    (let (
        (refugee-record (unwrap! (map-get? refugee-records refugee-id) err-not-found))
        (updated-record (merge refugee-record {
            contact-info: new-contact-info,
            emergency-contact: new-emergency-contact,
            last-updated: burn-block-height
        }))
    )
        (asserts! (is-authorized-registrar) err-unauthorized)
        (asserts! (var-get contract-active) err-unauthorized)
        
        (map-set refugee-records refugee-id updated-record)
        (log-action refugee-id "contact-update" (some "Contact information updated"))
        
        (ok true)
    )
)

;; Attach document
(define-public (attach-document (refugee-id uint) (document-type (string-ascii 50)) (document-hash (buff 32)))
    (let (
        (document-key { refugee-id: refugee-id, document-type: document-type })
        (document-record {
            document-hash: document-hash,
            upload-date: burn-block-height,
            verified: false,
            verifier: none
        })
    )
        (asserts! (is-authorized-registrar) err-unauthorized)
        (asserts! (var-get contract-active) err-unauthorized)
        (asserts! (is-some (map-get? refugee-records refugee-id)) err-not-found)
        
        (map-set document-attachments document-key document-record)
        (log-action refugee-id "document-attached" (some document-type))
        
        (ok true)
    )
)

;; Read-only Functions

;; Get refugee record by ID
(define-read-only (get-refugee-record (refugee-id uint))
    (map-get? refugee-records refugee-id)
)

;; Get refugee ID by principal
(define-read-only (get-refugee-id-by-principal (refugee-principal principal))
    (map-get? refugee-principal-mapping refugee-principal)
)

;; Get total registrations
(define-read-only (get-total-registrations)
    (var-get total-registrations)
)

;; Check if registrar is authorized
(define-read-only (is-registrar-authorized (registrar principal))
    (or (is-eq registrar contract-owner)
        (default-to false (map-get? authorized-registrars registrar))
    )
)

;; Get contract stats
(define-read-only (get-contract-stats)
    {
        total-registrations: (var-get total-registrations),
        next-id: (var-get next-refugee-id),
        contract-active: (var-get contract-active),
        contract-owner: contract-owner
    }
)

;; Get document attachment
(define-read-only (get-document (refugee-id uint) (document-type (string-ascii 50)))
    (map-get? document-attachments { refugee-id: refugee-id, document-type: document-type })
)

;; Get registration history
(define-read-only (get-registration-history (refugee-id uint) (sequence uint))
    (map-get? registration-history { refugee-id: refugee-id, sequence: sequence })
)


;; title: refugee-registry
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

