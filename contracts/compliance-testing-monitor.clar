;; Compliance Testing Monitor Contract
;; Monitors compliance testing and regulatory requirements within sandbox programs

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-PROGRAM-NOT-FOUND (err u201))
(define-constant ERR-TEST-NOT-FOUND (err u202))
(define-constant ERR-INVALID-SCORE (err u203))
(define-constant ERR-TEST-EXISTS (err u204))
(define-constant ERR-REPORT-NOT-FOUND (err u205))
(define-constant ERR-INVALID-STATUS (err u206))
(define-constant ERR-INSUFFICIENT-SCORE (err u207))
(define-constant ERR-TEST-ALREADY-COMPLETED (err u208))
(define-constant ERR-INVALID-REQUIREMENT (err u209))

;; Test status enumeration
(define-constant TEST-STATUS-PENDING u1)
(define-constant TEST-STATUS-IN-PROGRESS u2)
(define-constant TEST-STATUS-COMPLETED u3)
(define-constant TEST-STATUS-FAILED u4)
(define-constant TEST-STATUS-APPROVED u5)

;; Compliance levels
(define-constant COMPLIANCE-EXCELLENT u95)
(define-constant COMPLIANCE-GOOD u85)
(define-constant COMPLIANCE-SATISFACTORY u75)
(define-constant COMPLIANCE-POOR u60)
(define-constant MIN-PASSING-SCORE u70)

;; Risk levels
(define-constant RISK-LOW u1)
(define-constant RISK-MEDIUM u2)
(define-constant RISK-HIGH u3)
(define-constant RISK-CRITICAL u4)

;; Data Maps
(define-map compliance-tests
    { program-id: (string-ascii 50), test-id: (string-ascii 50) }
    {
        name: (string-ascii 100),
        description: (string-ascii 500),
        requirements: (string-ascii 1000),
        test-type: (string-ascii 50),
        created-by: principal,
        created-at: uint,
        deadline: uint,
        status: uint,
        priority: uint,
        estimated-duration: uint
    }
)

(define-map test-results
    { program-id: (string-ascii 50), test-id: (string-ascii 50), participant: principal }
    {
        score: uint,
        status: uint,
        completion-date: uint,
        evaluator: principal,
        comments: (string-ascii 500),
        evidence: (string-ascii 200),
        risk-level: uint,
        remediation-required: bool
    }
)

(define-map compliance-reports
    { program-id: (string-ascii 50), report-id: uint }
    {
        generated-by: principal,
        generation-date: uint,
        period-start: uint,
        period-end: uint,
        total-tests: uint,
        passed-tests: uint,
        failed-tests: uint,
        overall-score: uint,
        recommendations: (string-ascii 1000),
        approved: bool
    }
)

(define-map risk-assessments
    { program-id: (string-ascii 50), participant: principal }
    {
        overall-risk: uint,
        compliance-score: uint,
        last-assessment: uint,
        assessor: principal,
        risk-factors: (list 10 (string-ascii 100)),
        mitigation-actions: (list 10 (string-ascii 200)),
        next-review: uint,
        status: (string-ascii 20)
    }
)

(define-map audit-trail
    { program-id: (string-ascii 50), action-id: uint }
    {
        actor: principal,
        action: (string-ascii 100),
        timestamp: uint,
        details: (string-ascii 500),
        affected-participant: (optional principal),
        test-id: (optional (string-ascii 50))
    }
)

;; Data Variables
(define-data-var total-tests uint u0)
(define-data-var next-report-id uint u1)
(define-data-var next-action-id uint u1)

;; Read-only functions
(define-read-only (get-test (program-id (string-ascii 50)) (test-id (string-ascii 50)))
    (map-get? compliance-tests { program-id: program-id, test-id: test-id })
)

(define-read-only (get-test-result (program-id (string-ascii 50)) (test-id (string-ascii 50)) (participant principal))
    (map-get? test-results { program-id: program-id, test-id: test-id, participant: participant })
)

(define-read-only (get-compliance-report (program-id (string-ascii 50)) (report-id uint))
    (map-get? compliance-reports { program-id: program-id, report-id: report-id })
)

(define-read-only (get-risk-assessment (program-id (string-ascii 50)) (participant principal))
    (map-get? risk-assessments { program-id: program-id, participant: participant })
)

(define-read-only (get-total-tests)
    (var-get total-tests)
)

(define-read-only (calculate-compliance-level (score uint))
    (if (>= score COMPLIANCE-EXCELLENT)
        "excellent"
        (if (>= score COMPLIANCE-GOOD)
            "good"
            (if (>= score COMPLIANCE-SATISFACTORY)
                "satisfactory"
                (if (>= score COMPLIANCE-POOR)
                    "poor"
                    "failing"
                )
            )
        )
    )
)

(define-read-only (is-test-passing (score uint))
    (>= score MIN-PASSING-SCORE)
)

(define-read-only (get-risk-level-description (risk-level uint))
    (if (is-eq risk-level RISK-LOW)
        "low"
        (if (is-eq risk-level RISK-MEDIUM)
            "medium"
            (if (is-eq risk-level RISK-HIGH)
                "high"
                "critical"
            )
        )
    )
)

;; Public functions
(define-public (create-compliance-test
    (program-id (string-ascii 50))
    (test-id (string-ascii 50))
    (name (string-ascii 100))
    (description (string-ascii 500))
    (requirements (string-ascii 1000))
    (test-type (string-ascii 50))
    (deadline uint)
    (priority uint)
    (estimated-duration uint)
)
    (let
        (
            (existing-test (map-get? compliance-tests { program-id: program-id, test-id: test-id }))
        )
        (asserts! (is-none existing-test) ERR-TEST-EXISTS)
        (asserts! (> deadline block-height) ERR-INVALID-REQUIREMENT)
        (asserts! (and (>= priority u1) (<= priority u5)) ERR-INVALID-REQUIREMENT)
        
        (map-set compliance-tests
            { program-id: program-id, test-id: test-id }
            {
                name: name,
                description: description,
                requirements: requirements,
                test-type: test-type,
                created-by: tx-sender,
                created-at: block-height,
                deadline: deadline,
                status: TEST-STATUS-PENDING,
                priority: priority,
                estimated-duration: estimated-duration
            }
        )
        
        (var-set total-tests (+ (var-get total-tests) u1))
        (ok test-id)
    )
)

(define-public (submit-test-result
    (program-id (string-ascii 50))
    (test-id (string-ascii 50))
    (participant principal)
    (score uint)
    (comments (string-ascii 500))
    (evidence (string-ascii 200))
)
    (let
        (
            (test-data (unwrap! (map-get? compliance-tests { program-id: program-id, test-id: test-id }) ERR-TEST-NOT-FOUND))
            (existing-result (map-get? test-results { program-id: program-id, test-id: test-id, participant: participant }))
            (risk-level (calculate-risk-level score))
            (test-status (if (is-test-passing score) TEST-STATUS-COMPLETED TEST-STATUS-FAILED))
        )
        (asserts! (<= score u100) ERR-INVALID-SCORE)
        (asserts! (is-none existing-result) ERR-TEST-ALREADY-COMPLETED)
        
        (map-set test-results
            { program-id: program-id, test-id: test-id, participant: participant }
            {
                score: score,
                status: test-status,
                completion-date: block-height,
                evaluator: tx-sender,
                comments: comments,
                evidence: evidence,
                risk-level: risk-level,
                remediation-required: (< score MIN-PASSING-SCORE)
            }
        )
        
        ;; Update test status if completed
        (map-set compliance-tests
            { program-id: program-id, test-id: test-id }
            (merge test-data { status: test-status })
        )
        
        ;; Update participant risk assessment
        (unwrap-panic (update-risk-assessment program-id participant))
        (ok test-status)
    )
)

(define-public (approve-test-result
    (program-id (string-ascii 50))
    (test-id (string-ascii 50))
    (participant principal)
)
    (let
        (
            (result-data (unwrap! (map-get? test-results { program-id: program-id, test-id: test-id, participant: participant }) ERR-TEST-NOT-FOUND))
        )
        (asserts! (is-eq (get status result-data) TEST-STATUS-COMPLETED) ERR-INVALID-STATUS)
        (asserts! (>= (get score result-data) MIN-PASSING-SCORE) ERR-INSUFFICIENT-SCORE)
        
        (map-set test-results
            { program-id: program-id, test-id: test-id, participant: participant }
            (merge result-data { status: TEST-STATUS-APPROVED })
        )
        (ok true)
    )
)

(define-public (generate-compliance-report
    (program-id (string-ascii 50))
    (period-start uint)
    (period-end uint)
    (report-total-tests uint)
    (passed-tests uint)
    (failed-tests uint)
    (overall-score uint)
    (recommendations (string-ascii 1000))
)
    (let
        (
            (report-id (var-get next-report-id))
        )
        (asserts! (< period-start period-end) ERR-INVALID-REQUIREMENT)
        (asserts! (<= overall-score u100) ERR-INVALID-SCORE)
        (asserts! (is-eq (+ passed-tests failed-tests) report-total-tests) ERR-INVALID-REQUIREMENT)
        
        (map-set compliance-reports
            { program-id: program-id, report-id: report-id }
            {
                generated-by: tx-sender,
                generation-date: block-height,
                period-start: period-start,
                period-end: period-end,
                total-tests: report-total-tests,
                passed-tests: passed-tests,
                failed-tests: failed-tests,
                overall-score: overall-score,
                recommendations: recommendations,
                approved: false
            }
        )
        
        (var-set next-report-id (+ report-id u1))
        (ok report-id)
    )
)

(define-public (approve-compliance-report
    (program-id (string-ascii 50))
    (report-id uint)
)
    (let
        (
            (report-data (unwrap! (map-get? compliance-reports { program-id: program-id, report-id: report-id }) ERR-REPORT-NOT-FOUND))
        )
        (asserts! (not (get approved report-data)) ERR-INVALID-STATUS)
        
        (map-set compliance-reports
            { program-id: program-id, report-id: report-id }
            (merge report-data { approved: true })
        )
        (ok true)
    )
)

;; Private functions
(define-private (calculate-risk-level (score uint))
    (if (>= score COMPLIANCE-EXCELLENT)
        RISK-LOW
        (if (>= score COMPLIANCE-GOOD)
            RISK-LOW
            (if (>= score COMPLIANCE-SATISFACTORY)
                RISK-MEDIUM
                (if (>= score COMPLIANCE-POOR)
                    RISK-HIGH
                    RISK-CRITICAL
                )
            )
        )
    )
)

(define-private (update-risk-assessment (program-id (string-ascii 50)) (participant principal))
    (let
        (
            (current-assessment (map-get? risk-assessments { program-id: program-id, participant: participant }))
            (overall-risk (calculate-participant-risk program-id participant))
            (compliance-score (calculate-participant-compliance program-id participant))
        )
        (map-set risk-assessments
            { program-id: program-id, participant: participant }
            {
                overall-risk: overall-risk,
                compliance-score: compliance-score,
                last-assessment: block-height,
                assessor: tx-sender,
                risk-factors: (list),
                mitigation-actions: (list),
                next-review: (+ block-height u1000),
                status: "active"
            }
        )
        (ok true)
    )
)

(define-private (calculate-participant-risk (program-id (string-ascii 50)) (participant principal))
    ;; Simplified risk calculation - in practice would be more complex
    RISK-MEDIUM
)

(define-private (calculate-participant-compliance (program-id (string-ascii 50)) (participant principal))
    ;; Simplified compliance calculation - in practice would aggregate test results
    u80
)

(define-private (log-action 
    (program-id (string-ascii 50))
    (action (string-ascii 100))
    (details (string-ascii 500))
    (affected-participant (optional principal))
    (test-id (optional (string-ascii 50)))
)
    (let
        (
            (action-id (var-get next-action-id))
        )
        (map-set audit-trail
            { program-id: program-id, action-id: action-id }
            {
                actor: tx-sender,
                action: action,
                timestamp: block-height,
                details: details,
                affected-participant: affected-participant,
                test-id: test-id
            }
        )
        
        (var-set next-action-id (+ action-id u1))
        (ok action-id)
    )
)

;; Helper function to convert uint to string (simplified)
(define-private (uint-to-ascii (value uint))
    ;; In practice, would implement proper uint to string conversion
    "value"
)

