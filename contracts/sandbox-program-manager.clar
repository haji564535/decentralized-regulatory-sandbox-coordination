;; Sandbox Program Manager Contract
;; Manages fintech regulatory sandbox programs and participant coordination

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-PROGRAM-NOT-FOUND (err u101))
(define-constant ERR-PARTICIPANT-NOT-FOUND (err u102))
(define-constant ERR-INVALID-PHASE (err u103))
(define-constant ERR-PROGRAM-EXISTS (err u104))
(define-constant ERR-PARTICIPANT-EXISTS (err u105))
(define-constant ERR-PROGRAM-EXPIRED (err u106))
(define-constant ERR-INVALID-DURATION (err u107))
(define-constant ERR-INVALID-SCORE (err u108))

;; Program status enumeration
(define-constant STATUS-PENDING u1)
(define-constant STATUS-ACTIVE u2)
(define-constant STATUS-SUSPENDED u3)
(define-constant STATUS-COMPLETED u4)
(define-constant STATUS-CANCELLED u5)

;; Testing phase enumeration
(define-constant PHASE-PLANNING u1)
(define-constant PHASE-DEVELOPMENT u2)
(define-constant PHASE-TESTING u3)
(define-constant PHASE-EVALUATION u4)
(define-constant PHASE-DEPLOYMENT u5)

;; Data Maps
(define-map programs
    { program-id: (string-ascii 50) }
    {
        name: (string-ascii 100),
        description: (string-ascii 500),
        owner: principal,
        regulators: (list 10 principal),
        start-block: uint,
        duration: uint,
        status: uint,
        current-phase: uint,
        participants-count: uint,
        compliance-score: uint,
        created-at: uint
    }
)

(define-map participants
    { program-id: (string-ascii 50), participant: principal }
    {
        name: (string-ascii 100),
        company-type: (string-ascii 50),
        registration-date: uint,
        status: uint,
        current-phase: uint,
        compliance-score: uint,
        test-results: (list 20 uint),
        approved-by: (list 10 principal)
    }
)

(define-map program-milestones
    { program-id: (string-ascii 50), phase: uint }
    {
        description: (string-ascii 200),
        requirements: (string-ascii 500),
        deadline-block: uint,
        completed: bool,
        completion-date: uint,
        approved-by: principal
    }
)

(define-map program-communications
    { program-id: (string-ascii 50), message-id: uint }
    {
        sender: principal,
        recipients: (list 20 principal),
        message: (string-ascii 1000),
        timestamp: uint,
        message-type: (string-ascii 20)
    }
)

;; Data Variables
(define-data-var total-programs uint u0)
(define-data-var next-message-id uint u1)

;; Read-only functions
(define-read-only (get-program (program-id (string-ascii 50)))
    (map-get? programs { program-id: program-id })
)

(define-read-only (get-participant (program-id (string-ascii 50)) (participant principal))
    (map-get? participants { program-id: program-id, participant: participant })
)

(define-read-only (get-milestone (program-id (string-ascii 50)) (phase uint))
    (map-get? program-milestones { program-id: program-id, phase: phase })
)

(define-read-only (get-total-programs)
    (var-get total-programs)
)

(define-read-only (is-program-active (program-id (string-ascii 50)))
    (match (map-get? programs { program-id: program-id })
        program-data (
            and
                (is-eq (get status program-data) STATUS-ACTIVE)
                (<= (+ (get start-block program-data) (get duration program-data)) block-height)
        )
        false
    )
)

(define-read-only (get-program-status (program-id (string-ascii 50)))
    (match (map-get? programs { program-id: program-id })
        program-data (ok (get status program-data))
        ERR-PROGRAM-NOT-FOUND
    )
)

(define-read-only (is-regulator (program-id (string-ascii 50)) (user principal))
    (match (map-get? programs { program-id: program-id })
        program-data (is-some (index-of (get regulators program-data) user))
        false
    )
)

;; Public functions
(define-public (register-program 
    (program-id (string-ascii 50))
    (name (string-ascii 100))
    (description (string-ascii 500))
    (regulators (list 10 principal))
    (duration uint)
)
    (let
        (
            (existing-program (map-get? programs { program-id: program-id }))
        )
        (asserts! (is-none existing-program) ERR-PROGRAM-EXISTS)
        (asserts! (> duration u0) ERR-INVALID-DURATION)
        (asserts! (> (len regulators) u0) ERR-NOT-AUTHORIZED)
        
        (map-set programs
            { program-id: program-id }
            {
                name: name,
                description: description,
                owner: tx-sender,
                regulators: regulators,
                start-block: block-height,
                duration: duration,
                status: STATUS-PENDING,
                current-phase: PHASE-PLANNING,
                participants-count: u0,
                compliance-score: u0,
                created-at: block-height
            }
        )
        
        (var-set total-programs (+ (var-get total-programs) u1))
        (ok program-id)
    )
)

(define-public (add-participant
    (program-id (string-ascii 50))
    (participant principal)
    (name (string-ascii 100))
    (company-type (string-ascii 50))
)
    (let
        (
            (program-data (unwrap! (map-get? programs { program-id: program-id }) ERR-PROGRAM-NOT-FOUND))
            (existing-participant (map-get? participants { program-id: program-id, participant: participant }))
        )
        (asserts! (is-none existing-participant) ERR-PARTICIPANT-EXISTS)
        (asserts! (or (is-eq tx-sender (get owner program-data)) (is-regulator program-id tx-sender)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status program-data) STATUS-PENDING) ERR-INVALID-PHASE)
        
        (map-set participants
            { program-id: program-id, participant: participant }
            {
                name: name,
                company-type: company-type,
                registration-date: block-height,
                status: STATUS-PENDING,
                current-phase: PHASE-PLANNING,
                compliance-score: u0,
                test-results: (list),
                approved-by: (list)
            }
        )
        
        (map-set programs
            { program-id: program-id }
            (merge program-data { participants-count: (+ (get participants-count program-data) u1) })
        )
        
        (ok participant)
    )
)

(define-public (activate-program (program-id (string-ascii 50)))
    (let
        (
            (program-data (unwrap! (map-get? programs { program-id: program-id }) ERR-PROGRAM-NOT-FOUND))
        )
        (asserts! (or (is-eq tx-sender (get owner program-data)) (is-regulator program-id tx-sender)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status program-data) STATUS-PENDING) ERR-INVALID-PHASE)
        (asserts! (> (get participants-count program-data) u0) ERR-PARTICIPANT-NOT-FOUND)
        
        (map-set programs
            { program-id: program-id }
            (merge program-data { 
                status: STATUS-ACTIVE,
                current-phase: PHASE-DEVELOPMENT
            })
        )
        
        (ok true)
    )
)

(define-public (update-program-phase
    (program-id (string-ascii 50))
    (new-phase uint)
)
    (let
        (
            (program-data (unwrap! (map-get? programs { program-id: program-id }) ERR-PROGRAM-NOT-FOUND))
        )
        (asserts! (or (is-eq tx-sender (get owner program-data)) (is-regulator program-id tx-sender)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status program-data) STATUS-ACTIVE) ERR-INVALID-PHASE)
        (asserts! (and (>= new-phase PHASE-PLANNING) (<= new-phase PHASE-DEPLOYMENT)) ERR-INVALID-PHASE)
        
        (map-set programs
            { program-id: program-id }
            (merge program-data { current-phase: new-phase })
        )
        
        (ok new-phase)
    )
)

(define-public (set-milestone
    (program-id (string-ascii 50))
    (phase uint)
    (description (string-ascii 200))
    (requirements (string-ascii 500))
    (deadline-block uint)
)
    (let
        (
            (program-data (unwrap! (map-get? programs { program-id: program-id }) ERR-PROGRAM-NOT-FOUND))
        )
        (asserts! (or (is-eq tx-sender (get owner program-data)) (is-regulator program-id tx-sender)) ERR-NOT-AUTHORIZED)
        (asserts! (> deadline-block block-height) ERR-INVALID-DURATION)
        
        (map-set program-milestones
            { program-id: program-id, phase: phase }
            {
                description: description,
                requirements: requirements,
                deadline-block: deadline-block,
                completed: false,
                completion-date: u0,
                approved-by: tx-sender
            }
        )
        
        (ok phase)
    )
)

(define-public (complete-milestone
    (program-id (string-ascii 50))
    (phase uint)
)
    (let
        (
            (program-data (unwrap! (map-get? programs { program-id: program-id }) ERR-PROGRAM-NOT-FOUND))
            (milestone-data (unwrap! (map-get? program-milestones { program-id: program-id, phase: phase }) ERR-PROGRAM-NOT-FOUND))
        )
        (asserts! (or (is-eq tx-sender (get owner program-data)) (is-regulator program-id tx-sender)) ERR-NOT-AUTHORIZED)
        (asserts! (not (get completed milestone-data)) ERR-INVALID-PHASE)
        
        (map-set program-milestones
            { program-id: program-id, phase: phase }
            (merge milestone-data {
                completed: true,
                completion-date: block-height
            })
        )
        
        (ok true)
    )
)

(define-public (send-communication
    (program-id (string-ascii 50))
    (recipients (list 20 principal))
    (message (string-ascii 1000))
    (message-type (string-ascii 20))
)
    (let
        (
            (program-data (unwrap! (map-get? programs { program-id: program-id }) ERR-PROGRAM-NOT-FOUND))
            (message-id (var-get next-message-id))
        )
        (asserts! (or (is-eq tx-sender (get owner program-data)) (is-regulator program-id tx-sender)) ERR-NOT-AUTHORIZED)
        
        (map-set program-communications
            { program-id: program-id, message-id: message-id }
            {
                sender: tx-sender,
                recipients: recipients,
                message: message,
                timestamp: block-height,
                message-type: message-type
            }
        )
        
        (var-set next-message-id (+ message-id u1))
        (ok message-id)
    )
)

(define-public (suspend-program (program-id (string-ascii 50)))
    (let
        (
            (program-data (unwrap! (map-get? programs { program-id: program-id }) ERR-PROGRAM-NOT-FOUND))
        )
        (asserts! (is-regulator program-id tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status program-data) STATUS-ACTIVE) ERR-INVALID-PHASE)
        
        (map-set programs
            { program-id: program-id }
            (merge program-data { status: STATUS-SUSPENDED })
        )
        
        (ok true)
    )
)

(define-public (complete-program (program-id (string-ascii 50)))
    (let
        (
            (program-data (unwrap! (map-get? programs { program-id: program-id }) ERR-PROGRAM-NOT-FOUND))
        )
        (asserts! (or (is-eq tx-sender (get owner program-data)) (is-regulator program-id tx-sender)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status program-data) STATUS-ACTIVE) ERR-INVALID-PHASE)
        
        (map-set programs
            { program-id: program-id }
            (merge program-data { 
                status: STATUS-COMPLETED,
                current-phase: PHASE-DEPLOYMENT
            })
        )
        
        (ok true)
    )
)


;; title: sandbox-program-manager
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

