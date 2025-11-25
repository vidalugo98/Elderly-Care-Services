;; ElderCare Registry Smart Contract - A decentralized elderly care coordination protocol
;; Enables verified caregivers to register services, elderly clients to schedule appointments,
;; manage secure STX token payments, and collect verified service reviews with dynamic rating systems.

;; Error constants
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-INVALID-CARE-PROVIDER (err u101))
(define-constant ERR-INVALID-SERVICE-TYPE (err u102))
(define-constant ERR-APPOINTMENT-NOT-FOUND (err u103))
(define-constant ERR-APPOINTMENT-ALREADY-EXISTS (err u104))
(define-constant ERR-INSUFFICIENT-FUNDS (err u105))
(define-constant ERR-INVALID-TIMESTAMP (err u106))
(define-constant ERR-APPOINTMENT-CANNOT-BE-CANCELLED (err u107))
(define-constant ERR-INVALID-RATING (err u108))
(define-constant ERR-PAYMENT-ALREADY-PROCESSED (err u109))
(define-constant ERR-SERVICE-NOT-COMPLETED (err u110))
(define-constant ERR-INVALID-INPUT (err u111))
(define-constant ERR-INVALID-NAME (err u112))
(define-constant ERR-INVALID-RATE (err u113))
(define-constant ERR-INVALID-DURATION (err u114))

;; Protocol administrator address - set at contract deployment
(define-constant ADMIN-ADDRESS tx-sender)

;; Service category enumeration - represents available care service types
(define-constant SERVICE-MEDICAL u1)
(define-constant SERVICE-COMPANIONSHIP u2)
(define-constant SERVICE-HOUSEKEEPING u3)
(define-constant SERVICE-MEAL-PREP u4)
(define-constant SERVICE-TRANSPORTATION u5)
(define-constant SERVICE-PERSONAL-CARE u6)

;; Appointment lifecycle state enumeration
(define-constant STATUS-SCHEDULED u1)
(define-constant STATUS-IN-PROGRESS u2)
(define-constant STATUS-COMPLETED u3)
(define-constant STATUS-CANCELLED u4)

;; Input validation constraints
(define-constant MIN-HOURLY-RATE u1)
(define-constant MAX-HOURLY-RATE u10000)
(define-constant MIN-SERVICE-HOURS u1)
(define-constant MAX-SERVICE-HOURS u24)
(define-constant MIN-NAME-LENGTH u1)
(define-constant MAX-NAME-LENGTH u100)

;; Caregiver professional registry - stores verified provider credentials and qualifications
(define-map caregiver-profiles
    { caregiver-principal: principal }
    {
        name: (string-ascii 100),
        service-types: (list 10 uint),
        hourly-rate: uint,
        average-rating: uint,
        total-reviews: uint,
        is-verified: bool,
        registered-at-block: uint
    }
)

;; Senior client registry - stores elderly client profiles with emergency contacts and preferences
(define-map senior-profiles
    { senior-principal: principal }
    {
        name: (string-ascii 100),
        emergency-contact: principal,
        medical-notes: (string-ascii 500),
        preferred-services: (list 10 uint),
        registered-at-block: uint
    }
)

;; Appointment records - stores appointment details and appointment state throughout lifecycle
(define-map appointment-records
    { appointment-id: uint }
    {
        senior-principal: principal,
        caregiver-principal: principal,
        service-type: uint,
        scheduled-time: uint,
        duration-hours: uint,
        total-cost: uint,
        status: uint,
        client-notes: (string-ascii 200),
        created-at-block: uint
    }
)

;; Payment transaction records - tracks all STX token transfers for appointments
(define-map payment-records
    { payment-id: uint }
    {
        appointment-id: uint,
        payer-principal: principal,
        amount: uint,
        paid-at-block: uint,
        is-confirmed: bool
    }
)

;; Service reviews - stores verified feedback from seniors about caregiver performance
(define-map review-records
    { review-id: uint }
    {
        appointment-id: uint,
        reviewer-principal: principal,
        caregiver-principal: principal,
        rating: uint,
        review-text: (string-ascii 300),
        submitted-at-block: uint
    }
)

;; Sequential ID generators - maintains unique identifiers for appointments, payments, and reviews
(define-data-var next-appointment-id uint u1)
(define-data-var next-payment-id uint u1)
(define-data-var next-review-id uint u1)

;; Emergency contact fast lookup - denormalized index for quick emergency contact queries
(define-map emergency-contact-index
    { senior-principal: principal }
    { contact-principal: principal }
)

;; Caregiver availability calendar - tracks hourly availability slots for caregiver scheduling
(define-map caregiver-availability
    { caregiver-principal: principal, calendar-date: uint }
    { available-hours: (list 24 bool) }
)

;; Appointment payment state tracker - prevents duplicate payment processing
(define-map appointment-payment-state
    { appointment-id: uint }
    { payment-id: uint, is-paid: bool }
)

;; Validates service type against supported service categories
(define-private (is-valid-service-type (service-type-param uint))
    (or 
        (is-eq service-type-param SERVICE-MEDICAL)
        (or (is-eq service-type-param SERVICE-COMPANIONSHIP)
            (or (is-eq service-type-param SERVICE-HOUSEKEEPING)
                (or (is-eq service-type-param SERVICE-MEAL-PREP)
                    (or (is-eq service-type-param SERVICE-TRANSPORTATION)
                        (is-eq service-type-param SERVICE-PERSONAL-CARE))))))
)

;; Validates rating is within acceptable 1-5 star scale
(define-private (is-valid-rating (rating-param uint))
    (and (>= rating-param u1) (<= rating-param u5))
)

;; Validates appointment timestamp is in future relative to current block height
(define-private (is-future-timestamp (timestamp-param uint))
    (> timestamp-param block-height)
)

;; Validates name string meets minimum and maximum length requirements
(define-private (is-valid-name-length (name-param (string-ascii 100)))
    (and (>= (len name-param) MIN-NAME-LENGTH) (<= (len name-param) MAX-NAME-LENGTH))
)

;; Validates hourly rate is within protocol-defined acceptable range
(define-private (is-valid-hourly-rate (rate-param uint))
    (and (>= rate-param MIN-HOURLY-RATE) (<= rate-param MAX-HOURLY-RATE))
)

;; Validates service duration is within minimum and maximum hour limits
(define-private (is-valid-duration (duration-param uint))
    (and (>= duration-param MIN-SERVICE-HOURS) (<= duration-param MAX-SERVICE-HOURS))
)

;; Validates appointment ID exists within current ID counter range
(define-private (is-existing-appointment (appointment-id-param uint))
    (and (>= appointment-id-param u1) (< appointment-id-param (var-get next-appointment-id)))
)

;; Validates caregiver exists in the provider registry
(define-private (is-registered-caregiver (caregiver-param principal))
    (is-some (map-get? caregiver-profiles { caregiver-principal: caregiver-param }))
)

;; Validates senior exists in the client registry
(define-private (is-registered-senior (senior-param principal))
    (is-some (map-get? senior-profiles { senior-principal: senior-param }))
)

;; Validates medical notes string does not exceed maximum length
(define-private (is-valid-medical-notes (notes-param (string-ascii 500)))
    (<= (len notes-param) u500)
)

;; Validates appointment notes string does not exceed maximum length
(define-private (is-valid-appointment-notes (notes-param (string-ascii 200)))
    (<= (len notes-param) u200)
)

;; Validates review text is within acceptable length boundaries
(define-private (is-valid-review-text (review-param (string-ascii 300)))
    (and (>= (len review-param) u1) (<= (len review-param) u300))
)

;; Validates each service specialty in caregiver specialty list
(define-private (validate-specialty-type (specialty-param uint) (accumulator-param bool))
    (and accumulator-param (is-valid-service-type specialty-param))
)

;; Registers new caregiver with professional credentials and service specialties
(define-public (register-caregiver
    (provider-name (string-ascii 100))
    (service-specialties (list 10 uint))
    (hourly-rate-param uint))
    (let 
        ((provider-address tx-sender))
        (asserts! (is-valid-name-length provider-name) ERR-INVALID-NAME)
        (asserts! (is-valid-hourly-rate hourly-rate-param) ERR-INVALID-RATE)
        (asserts! (fold validate-specialty-type service-specialties true) ERR-INVALID-SERVICE-TYPE)
        
        (map-set caregiver-profiles
            { caregiver-principal: provider-address }
            {
                name: provider-name,
                service-types: service-specialties,
                hourly-rate: hourly-rate-param,
                average-rating: u0,
                total-reviews: u0,
                is-verified: false,
                registered-at-block: block-height
            }
        )
        (ok provider-address)
    )
)

;; Updates caregiver's hourly service rate
(define-public (update-caregiver-rate (new-hourly-rate uint))
    (let 
        ((provider-address tx-sender)
         (profile-data (unwrap! (map-get? caregiver-profiles { caregiver-principal: provider-address }) ERR-INVALID-CARE-PROVIDER)))
        
        (asserts! (is-valid-hourly-rate new-hourly-rate) ERR-INVALID-RATE)
        
        (map-set caregiver-profiles
            { caregiver-principal: provider-address }
            (merge profile-data { hourly-rate: new-hourly-rate })
        )
        (ok true)
    )
)

;; Admin function to verify caregiver credentials and set verified status
(define-public (verify-caregiver (caregiver-param principal))
    (let 
        ((profile-data (unwrap! (map-get? caregiver-profiles { caregiver-principal: caregiver-param }) ERR-INVALID-CARE-PROVIDER)))
        
        (asserts! (is-eq tx-sender ADMIN-ADDRESS) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (is-registered-caregiver caregiver-param) ERR-INVALID-CARE-PROVIDER)
        
        (map-set caregiver-profiles
            { caregiver-principal: caregiver-param }
            (merge profile-data { is-verified: true })
        )
        (ok true)
    )
)

;; Registers elderly client with medical profile and emergency contact authorization
(define-public (register-senior
    (client-name (string-ascii 100))
    (emergency-contact-param principal)
    (medical-notes-param (string-ascii 500))
    (preferred-services (list 10 uint)))
    (let 
        ((client-address tx-sender))
        (asserts! (is-valid-name-length client-name) ERR-INVALID-NAME)
        (asserts! (not (is-eq emergency-contact-param tx-sender)) ERR-INVALID-INPUT)
        (asserts! (is-valid-medical-notes medical-notes-param) ERR-INVALID-INPUT)
        (asserts! (fold validate-specialty-type preferred-services true) ERR-INVALID-SERVICE-TYPE)
        
        (map-set senior-profiles
            { senior-principal: client-address }
            {
                name: client-name,
                emergency-contact: emergency-contact-param,
                medical-notes: medical-notes-param,
                preferred-services: preferred-services,
                registered-at-block: block-height
            }
        )
        
        (map-set emergency-contact-index
            { senior-principal: client-address }
            { contact-principal: emergency-contact-param }
        )
        (ok client-address)
    )
)

;; Updates emergency contact for senior client profile
(define-public (update-emergency-contact (new-contact-param principal))
    (let 
        ((client-address tx-sender)
         (profile-data (unwrap! (map-get? senior-profiles { senior-principal: client-address }) ERR-UNAUTHORIZED-ACCESS)))
        
        (asserts! (not (is-eq new-contact-param tx-sender)) ERR-INVALID-INPUT)
        
        (map-set senior-profiles
            { senior-principal: client-address }
            (merge profile-data { emergency-contact: new-contact-param })
        )
        
        (map-set emergency-contact-index
            { senior-principal: client-address }
            { contact-principal: new-contact-param }
        )
        (ok true)
    )
)

;; Books care appointment with caregiver for specified service and date
(define-public (book-appointment
    (caregiver-param principal)
    (service-type-param uint)
    (scheduled-timestamp uint)
    (duration-hours-param uint)
    (notes-param (string-ascii 200)))
    (let 
        ((client-address tx-sender)
         (appointment-id (var-get next-appointment-id))
         (profile-data (unwrap! (map-get? caregiver-profiles { caregiver-principal: caregiver-param }) ERR-INVALID-CARE-PROVIDER))
         (appointment-cost (* (get hourly-rate profile-data) duration-hours-param)))
        
        (asserts! (is-registered-caregiver caregiver-param) ERR-INVALID-CARE-PROVIDER)
        (asserts! (is-valid-service-type service-type-param) ERR-INVALID-SERVICE-TYPE)
        (asserts! (is-future-timestamp scheduled-timestamp) ERR-INVALID-TIMESTAMP)
        (asserts! (is-valid-duration duration-hours-param) ERR-INVALID-DURATION)
        (asserts! (is-valid-appointment-notes notes-param) ERR-INVALID-INPUT)
        (asserts! (is-none (map-get? appointment-records { appointment-id: appointment-id })) ERR-APPOINTMENT-ALREADY-EXISTS)
        
        (map-set appointment-records
            { appointment-id: appointment-id }
            {
                senior-principal: client-address,
                caregiver-principal: caregiver-param,
                service-type: service-type-param,
                scheduled-time: scheduled-timestamp,
                duration-hours: duration-hours-param,
                total-cost: appointment-cost,
                status: STATUS-SCHEDULED,
                client-notes: notes-param,
                created-at-block: block-height
            }
        )
        
        (var-set next-appointment-id (+ appointment-id u1))
        (ok appointment-id)
    )
)

;; Cancels scheduled appointment only if it hasn't started
(define-public (cancel-appointment (appointment-id-param uint))
    (let 
        ((appointment-data (unwrap! (map-get? appointment-records { appointment-id: appointment-id-param }) ERR-APPOINTMENT-NOT-FOUND)))
        
        (asserts! (is-existing-appointment appointment-id-param) ERR-APPOINTMENT-NOT-FOUND)
        
        (asserts! (or (is-eq tx-sender (get senior-principal appointment-data))
                     (is-eq tx-sender (get caregiver-principal appointment-data))) ERR-UNAUTHORIZED-ACCESS)
        
        (asserts! (is-eq (get status appointment-data) STATUS-SCHEDULED) ERR-APPOINTMENT-CANNOT-BE-CANCELLED)
        
        (map-set appointment-records
            { appointment-id: appointment-id-param }
            (merge appointment-data { status: STATUS-CANCELLED })
        )
        (ok true)
    )
)

;; Updates appointment status through care lifecycle by authorized caregiver
(define-public (advance-appointment-status (appointment-id-param uint) (new-status uint))
    (let 
        ((appointment-data (unwrap! (map-get? appointment-records { appointment-id: appointment-id-param }) ERR-APPOINTMENT-NOT-FOUND)))
        
        (asserts! (is-existing-appointment appointment-id-param) ERR-APPOINTMENT-NOT-FOUND)
        (asserts! (or (is-eq new-status STATUS-SCHEDULED)
                     (or (is-eq new-status STATUS-IN-PROGRESS)
                         (or (is-eq new-status STATUS-COMPLETED)
                             (is-eq new-status STATUS-CANCELLED)))) ERR-INVALID-INPUT)
        
        (asserts! (is-eq tx-sender (get caregiver-principal appointment-data)) ERR-UNAUTHORIZED-ACCESS)
        
        (map-set appointment-records
            { appointment-id: appointment-id-param }
            (merge appointment-data { status: new-status })
        )
        (ok true)
    )
)

;; Processes STX token payment from senior client to caregiver
(define-public (pay-for-appointment (appointment-id-param uint))
    (let 
        ((appointment-data (unwrap! (map-get? appointment-records { appointment-id: appointment-id-param }) ERR-APPOINTMENT-NOT-FOUND))
         (payment-id (var-get next-payment-id))
         (payment-amount (get total-cost appointment-data)))
        
        (asserts! (is-existing-appointment appointment-id-param) ERR-APPOINTMENT-NOT-FOUND)
        (asserts! (is-eq tx-sender (get senior-principal appointment-data)) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (is-none (map-get? appointment-payment-state { appointment-id: appointment-id-param })) ERR-PAYMENT-ALREADY-PROCESSED)
        
        (try! (stx-transfer? payment-amount tx-sender (get caregiver-principal appointment-data)))
        
        (map-set payment-records
            { payment-id: payment-id }
            {
                appointment-id: appointment-id-param,
                payer-principal: tx-sender,
                amount: payment-amount,
                paid-at-block: block-height,
                is-confirmed: true
            }
        )
        
        (map-set appointment-payment-state
            { appointment-id: appointment-id-param }
            { payment-id: payment-id, is-paid: true }
        )
        
        (var-set next-payment-id (+ payment-id u1))
        (ok payment-id)
    )
)

;; Allows designated emergency contact to process payment on behalf of senior
(define-public (pay-for-appointment-as-emergency (appointment-id-param uint) (senior-param principal))
    (let 
        ((appointment-data (unwrap! (map-get? appointment-records { appointment-id: appointment-id-param }) ERR-APPOINTMENT-NOT-FOUND))
         (emergency-data (unwrap! (map-get? emergency-contact-index { senior-principal: senior-param }) ERR-UNAUTHORIZED-ACCESS))
         (payment-id (var-get next-payment-id))
         (payment-amount (get total-cost appointment-data)))
        
        (asserts! (is-existing-appointment appointment-id-param) ERR-APPOINTMENT-NOT-FOUND)
        (asserts! (is-registered-senior senior-param) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (is-eq tx-sender (get contact-principal emergency-data)) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (is-eq (get senior-principal appointment-data) senior-param) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (is-none (map-get? appointment-payment-state { appointment-id: appointment-id-param })) ERR-PAYMENT-ALREADY-PROCESSED)
        
        (try! (stx-transfer? payment-amount tx-sender (get caregiver-principal appointment-data)))
        
        (map-set payment-records
            { payment-id: payment-id }
            {
                appointment-id: appointment-id-param,
                payer-principal: tx-sender,
                amount: payment-amount,
                paid-at-block: block-height,
                is-confirmed: true
            }
        )
        
        (map-set appointment-payment-state
            { appointment-id: appointment-id-param }
            { payment-id: payment-id, is-paid: true }
        )
        
        (var-set next-payment-id (+ payment-id u1))
        (ok payment-id)
    )
)

;; Submits service review and rating after appointment completion
(define-public (submit-service-review
    (appointment-id-param uint)
    (rating-param uint)
    (review-text-param (string-ascii 300)))
    (let 
        ((appointment-data (unwrap! (map-get? appointment-records { appointment-id: appointment-id-param }) ERR-APPOINTMENT-NOT-FOUND))
         (review-id (var-get next-review-id))
         (caregiver-being-reviewed (get caregiver-principal appointment-data)))
        
        (asserts! (is-existing-appointment appointment-id-param) ERR-APPOINTMENT-NOT-FOUND)
        (asserts! (is-valid-rating rating-param) ERR-INVALID-RATING)
        (asserts! (is-valid-review-text review-text-param) ERR-INVALID-INPUT)
        (asserts! (is-eq tx-sender (get senior-principal appointment-data)) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (is-eq (get status appointment-data) STATUS-COMPLETED) ERR-SERVICE-NOT-COMPLETED)
        
        (map-set review-records
            { review-id: review-id }
            {
                appointment-id: appointment-id-param,
                reviewer-principal: tx-sender,
                caregiver-principal: caregiver-being-reviewed,
                rating: rating-param,
                review-text: review-text-param,
                submitted-at-block: block-height
            }
        )
        
        (try! (recalculate-caregiver-average-rating caregiver-being-reviewed rating-param))
        
        (var-set next-review-id (+ review-id u1))
        (ok review-id)
    )
)

;; Recalculates caregiver average rating with newly submitted review
(define-private (recalculate-caregiver-average-rating (caregiver-param principal) (new-rating-param uint))
    (let 
        ((profile-data (unwrap! (map-get? caregiver-profiles { caregiver-principal: caregiver-param }) ERR-INVALID-CARE-PROVIDER))
         (previous-average (get average-rating profile-data))
         (previous-count (get total-reviews profile-data))
         (new-count (+ previous-count u1))
         (new-average (/ (+ (* previous-average previous-count) new-rating-param) new-count)))
        
        (map-set caregiver-profiles
            { caregiver-principal: caregiver-param }
            (merge profile-data 
                { 
                    average-rating: new-average,
                    total-reviews: new-count 
                })
        )
        (ok true)
    )
)

;; Retrieves complete caregiver profile information
(define-read-only (get-caregiver-profile (caregiver-param principal))
    (map-get? caregiver-profiles { caregiver-principal: caregiver-param })
)

;; Retrieves complete senior client profile information
(define-read-only (get-senior-profile (senior-param principal))
    (map-get? senior-profiles { senior-principal: senior-param })
)

;; Retrieves full appointment record details
(define-read-only (get-appointment (appointment-id-param uint))
    (map-get? appointment-records { appointment-id: appointment-id-param })
)

;; Retrieves payment transaction record details
(define-read-only (get-payment-record (payment-id-param uint))
    (map-get? payment-records { payment-id: payment-id-param })
)

;; Retrieves service review and rating details
(define-read-only (get-service-review (review-id-param uint))
    (map-get? review-records { review-id: review-id-param })
)

;; Retrieves payment status for specific appointment
(define-read-only (get-appointment-payment-status (appointment-id-param uint))
    (map-get? appointment-payment-state { appointment-id: appointment-id-param })
)

;; Retrieves emergency contact information for senior client
(define-read-only (get-senior-emergency-contact (senior-param principal))
    (map-get? emergency-contact-index { senior-principal: senior-param })
)

;; Retrieves aggregate platform statistics and metrics
(define-read-only (get-platform-statistics)
    {
        total-appointments: (- (var-get next-appointment-id) u1),
        total-payments: (- (var-get next-payment-id) u1),
        total-reviews: (- (var-get next-review-id) u1),
        admin-principal: ADMIN-ADDRESS
    }
)