;; Mining Equipment Insurance Protocol Smart Contract
;; Automated insurance platform for mining operations providing risk-based coverage,
;; premium management, claim processing with independent verification, and instant
;; compensation for equipment damage through blockchain-enforced smart contracts.

;; Contract administrator wallet address
(define-constant contract-owner tx-sender)

;; Error response codes for contract operations
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-POLICY-NOT-FOUND (err u101))
(define-constant ERR-POLICY-EXISTS (err u102))
(define-constant ERR-INSUFFICIENT-FUNDS (err u103))
(define-constant ERR-POLICY-EXPIRED (err u104))
(define-constant ERR-POLICY-INACTIVE (err u105))
(define-constant ERR-CLAIM-PROCESSED (err u106))
(define-constant ERR-INVALID-CLAIM (err u107))
(define-constant ERR-PAYMENT-OVERDUE (err u108))
(define-constant ERR-INVALID-AMOUNT (err u109))
(define-constant ERR-UNAUTHORIZED (err u110))
(define-constant ERR-INVALID-INPUT (err u111))

;; Policy lifecycle status codes
(define-constant policy-status-active u1)
(define-constant policy-status-expired u2)
(define-constant policy-status-cancelled u3)

;; Claim processing status codes
(define-constant claim-status-pending u1)
(define-constant claim-status-approved u2)
(define-constant claim-status-rejected u3)
(define-constant claim-status-paid u4)

;; Equipment risk classification levels
(define-constant risk-level-low u1)
(define-constant risk-level-medium u2)
(define-constant risk-level-high u3)

;; Global state variables for tracking contract operations
(define-data-var next-policy-id uint u1)
(define-data-var next-claim-id uint u1)
(define-data-var total-fund-balance uint u0)
(define-data-var min-premium-amount uint u1000000)

;; Insurance policy records with comprehensive coverage details
(define-map insurance-policies
    { policy-identifier: uint }
    {
        policy-holder: principal,
        coverage-limit: uint,
        premium-amount: uint,
        risk-level: uint,
        start-block: uint,
        end-block: uint,
        current-status: uint,
        mining-location: (string-ascii 100),
        equipment-value: uint,
        last-payment-block: uint
    }
)

;; Claim submissions for equipment damage incidents
(define-map insurance-claims
    { claim-identifier: uint }
    {
        policy-reference: uint,
        submitter: principal,
        requested-amount: uint,
        incident-description: (string-ascii 500),
        incident-block: uint,
        submission-block: uint,
        current-status: uint,
        assessor: (optional principal),
        approved-amount: uint
    }
)

;; Premium payment transaction history
(define-map premium-payments
    { policy-ref: uint, payment-index: uint }
    {
        amount-paid: uint,
        block-number: uint,
        coverage-start: uint,
        coverage-end: uint
    }
)

;; Authorized claim assessors registry
(define-map claim-assessors
    { assessor-wallet: principal }
    { is-active: bool }
)

;; Policyholder to policies mapping
(define-map holder-policies
    { holder-wallet: principal }
    { policy-list: (list 100 uint) }
)

;; Validates that text input is non-empty
(define-private (has-content (text-value (string-ascii 500)))
    (> (len text-value) u0)
)

;; Validates mining location string format
(define-private (valid-location (location-string (string-ascii 100)))
    (and 
        (> (len location-string) u0) 
        (<= (len location-string) u100)
    )
)

;; Checks if policy ID exists in system
(define-private (policy-id-exists (policy-num uint))
    (and 
        (> policy-num u0) 
        (< policy-num (var-get next-policy-id))
    )
)

;; Checks if claim ID exists in system
(define-private (claim-id-exists (claim-num uint))
    (and 
        (> claim-num u0) 
        (< claim-num (var-get next-claim-id))
    )
)

;; Verifies account is external wallet
(define-private (valid-external-account (wallet principal))
    (not (is-eq wallet (as-contract tx-sender)))
)

;; Calculates premium based on coverage, risk, and duration
(define-private (calculate-premium-cost (coverage-amount uint) (risk-tier uint) (duration-blocks uint))
    (let
        (
            (base-calculation (/ coverage-amount u100))
            (risk-factor 
                (if (is-eq risk-tier risk-level-low) u1
                (if (is-eq risk-tier risk-level-medium) u2 u3)))
            (duration-factor duration-blocks)
        )
        (* base-calculation (* risk-factor (/ duration-factor u2100)))
    )
)

;; Determines if policy is currently active and unexpired
(define-private (policy-is-active (policy-num uint))
    (match (map-get? insurance-policies { policy-identifier: policy-num })
        policy-record 
        (and 
            (is-eq (get current-status policy-record) policy-status-active)
            (< block-height (get end-block policy-record))
        )
        false
    )
)

;; Verifies premium payments are up to date
(define-private (premium-is-current (policy-num uint))
    (match (map-get? insurance-policies { policy-identifier: policy-num })
        policy-record
        (let
            (
                (monthly-blocks u4320)
                (last-paid (get last-payment-block policy-record))
                (grace-blocks u1440)
            )
            (< (- block-height last-paid) (+ monthly-blocks grace-blocks))
        )
        false
    )
)

;; Associates new policy with holder's account
(define-private (register-policy-to-holder (holder-address principal) (policy-num uint))
    (let
        (
            (existing-policies 
                (default-to 
                    (list) 
                    (get policy-list (map-get? holder-policies { holder-wallet: holder-address }))
                )
            )
            (updated-list (unwrap! (as-max-len? (append existing-policies policy-num) u100) (err u999)))
        )
        (begin
            (map-set holder-policies 
                { holder-wallet: holder-address }
                { policy-list: updated-list }
            )
            (ok true)
        )
    )
)

;; Creates new insurance policy with specified parameters
(define-public (create-insurance-policy 
    (coverage-amount uint) 
    (risk-classification uint) 
    (duration-blocks uint) 
    (location-description (string-ascii 100))
    (total-equipment-value uint)
)
    (let
        (
            (sanitized-location location-description)
            (current-policy-id (var-get next-policy-id))
            (calculated-premium (calculate-premium-cost coverage-amount risk-classification duration-blocks))
            (activation-block block-height)
            (termination-block (+ block-height duration-blocks))
        )
        ;; Validate all input parameters
        (asserts! (> coverage-amount u0) ERR-INVALID-AMOUNT)
        (asserts! (>= total-equipment-value u0) ERR-INVALID-AMOUNT)
        (asserts! (>= calculated-premium (var-get min-premium-amount)) ERR-INVALID-AMOUNT)
        (asserts! (or (is-eq risk-classification risk-level-low) 
                     (or (is-eq risk-classification risk-level-medium) 
                         (is-eq risk-classification risk-level-high))) 
                 ERR-INVALID-AMOUNT)
        (asserts! (valid-location sanitized-location) ERR-INVALID-INPUT)
        (asserts! (> duration-blocks u0) ERR-INVALID-AMOUNT)
        
        ;; Transfer initial premium payment
        (try! (stx-transfer? calculated-premium tx-sender (as-contract tx-sender)))
        
        ;; Store policy record
        (map-set insurance-policies
            { policy-identifier: current-policy-id }
            {
                policy-holder: tx-sender,
                coverage-limit: coverage-amount,
                premium-amount: calculated-premium,
                risk-level: risk-classification,
                start-block: activation-block,
                end-block: termination-block,
                current-status: policy-status-active,
                mining-location: sanitized-location,
                equipment-value: total-equipment-value,
                last-payment-block: block-height
            }
        )
        
        ;; Link policy to holder
        (try! (register-policy-to-holder tx-sender current-policy-id))
        
        ;; Update contract state
        (var-set total-fund-balance (+ (var-get total-fund-balance) calculated-premium))
        (var-set next-policy-id (+ current-policy-id u1))
        
        (ok current-policy-id)
    )
)

;; Processes monthly premium payment for active policy
(define-public (pay-policy-premium (policy-num uint))
    (let
        (
            (validated-policy-id policy-num)
        )
        (asserts! (policy-id-exists validated-policy-id) ERR-INVALID-INPUT)
        
        (match (map-get? insurance-policies { policy-identifier: validated-policy-id })
            policy-record
            (let
                (
                    (payment-amount (get premium-amount policy-record))
                    (policy-owner (get policy-holder policy-record))
                )
                ;; Verify caller authorization and policy status
                (asserts! (is-eq tx-sender policy-owner) ERR-UNAUTHORIZED)
                (asserts! (is-eq (get current-status policy-record) policy-status-active) ERR-POLICY-INACTIVE)
                (asserts! (< block-height (get end-block policy-record)) ERR-POLICY-EXPIRED)
                
                ;; Process payment transfer
                (try! (stx-transfer? payment-amount tx-sender (as-contract tx-sender)))
                
                ;; Update payment timestamp
                (map-set insurance-policies
                    { policy-identifier: validated-policy-id }
                    (merge policy-record { last-payment-block: block-height })
                )
                
                ;; Update fund balance
                (var-set total-fund-balance (+ (var-get total-fund-balance) payment-amount))
                
                (ok true)
            )
            ERR-POLICY-NOT-FOUND
        )
    )
)

;; Submits new claim for equipment damage
(define-public (submit-equipment-claim 
    (policy-num uint) 
    (claim-amount uint) 
    (damage-details (string-ascii 500))
    (damage-block uint)
)
    (let
        (
            (validated-policy-id policy-num)
            (validated-description damage-details)
            (current-claim-id (var-get next-claim-id))
        )
        ;; Validate claim inputs
        (asserts! (policy-id-exists validated-policy-id) ERR-INVALID-INPUT)
        (asserts! (has-content validated-description) ERR-INVALID-INPUT)
        (asserts! (> claim-amount u0) ERR-INVALID-AMOUNT)
        (asserts! (<= damage-block block-height) ERR-INVALID-CLAIM)
        
        ;; Verify policy exists and is valid
        (asserts! (is-some (map-get? insurance-policies { policy-identifier: validated-policy-id })) ERR-POLICY-NOT-FOUND)
        (asserts! (policy-is-active validated-policy-id) ERR-POLICY-INACTIVE)
        (asserts! (premium-is-current validated-policy-id) ERR-PAYMENT-OVERDUE)
        
        (let
            (
                (policy-record (unwrap! (map-get? insurance-policies { policy-identifier: validated-policy-id }) ERR-POLICY-NOT-FOUND))
            )
            ;; Verify claim authorization and validity
            (asserts! (is-eq tx-sender (get policy-holder policy-record)) ERR-UNAUTHORIZED)
            (asserts! (<= claim-amount (get coverage-limit policy-record)) ERR-INVALID-AMOUNT)
            (asserts! (>= damage-block (get start-block policy-record)) ERR-INVALID-CLAIM)
            (asserts! (<= damage-block (get end-block policy-record)) ERR-INVALID-CLAIM)
            
            ;; Create claim record
            (map-set insurance-claims
                { claim-identifier: current-claim-id }
                {
                    policy-reference: validated-policy-id,
                    submitter: tx-sender,
                    requested-amount: claim-amount,
                    incident-description: validated-description,
                    incident-block: damage-block,
                    submission-block: block-height,
                    current-status: claim-status-pending,
                    assessor: none,
                    approved-amount: u0
                }
            )
            
            ;; Increment claim counter
            (var-set next-claim-id (+ current-claim-id u1))
            (ok current-claim-id)
        )
    )
)

;; Grants claim assessment authority to specified account
(define-public (add-claim-assessor (assessor-address principal))
    (let
        (
            (validated-assessor assessor-address)
        )
        ;; Verify administrator privileges
        (asserts! (is-eq tx-sender contract-owner) ERR-OWNER-ONLY)
        (asserts! (valid-external-account validated-assessor) ERR-INVALID-INPUT)
        
        ;; Register assessor
        (map-set claim-assessors { assessor-wallet: validated-assessor } { is-active: true })
        (ok true)
    )
)

;; Processes claim review and approval decision
(define-public (process-claim-decision (claim-num uint) (should-approve bool) (payout-amount uint))
    (let
        (
            (validated-claim-id claim-num)
        )
        (asserts! (claim-id-exists validated-claim-id) ERR-INVALID-INPUT)
        (asserts! (>= payout-amount u0) ERR-INVALID-AMOUNT)
        
        (match (map-get? insurance-claims { claim-identifier: validated-claim-id })
            claim-record
            (begin
                ;; Verify assessor authorization
                (asserts! (default-to false (get is-active (map-get? claim-assessors { assessor-wallet: tx-sender }))) ERR-UNAUTHORIZED)
                (asserts! (is-eq (get current-status claim-record) claim-status-pending) ERR-CLAIM-PROCESSED)
                
                (let
                    (
                        (updated-status (if should-approve claim-status-approved claim-status-rejected))
                        (final-payout (if should-approve payout-amount u0))
                    )
                    ;; Validate payout amount
                    (asserts! (<= payout-amount (get requested-amount claim-record)) ERR-INVALID-AMOUNT)
                    
                    ;; Update claim record
                    (map-set insurance-claims
                        { claim-identifier: validated-claim-id }
                        (merge claim-record {
                            current-status: updated-status,
                            assessor: (some tx-sender),
                            approved-amount: final-payout
                        })
                    )
                    
                    ;; Process payment if approved
                    (if (and should-approve (> final-payout u0))
                        (execute-claim-payment validated-claim-id)
                        (ok true)
                    )
                )
            )
            ERR-POLICY-NOT-FOUND
        )
    )
)

;; Executes approved claim payout to policyholder
(define-private (execute-claim-payment (claim-num uint))
    (match (map-get? insurance-claims { claim-identifier: claim-num })
        claim-record
        (begin
            ;; Verify claim is approved and funds available
            (asserts! (is-eq (get current-status claim-record) claim-status-approved) ERR-INVALID-CLAIM)
            (asserts! (>= (var-get total-fund-balance) (get approved-amount claim-record)) ERR-INSUFFICIENT-FUNDS)
            
            ;; Transfer payout
            (try! (as-contract (stx-transfer? (get approved-amount claim-record) tx-sender (get submitter claim-record))))
            
            ;; Update claim status
            (map-set insurance-claims
                { claim-identifier: claim-num }
                (merge claim-record { current-status: claim-status-paid })
            )
            
            ;; Deduct from fund balance
            (var-set total-fund-balance (- (var-get total-fund-balance) (get approved-amount claim-record)))
            
            (ok true)
        )
        ERR-POLICY-NOT-FOUND
    )
)

;; Cancels active insurance policy
(define-public (cancel-insurance-policy (policy-num uint))
    (let
        (
            (validated-policy-id policy-num)
        )
        (asserts! (policy-id-exists validated-policy-id) ERR-INVALID-INPUT)
        
        (match (map-get? insurance-policies { policy-identifier: validated-policy-id })
            policy-record
            (begin
                ;; Verify authorization and status
                (asserts! (is-eq tx-sender (get policy-holder policy-record)) ERR-UNAUTHORIZED)
                (asserts! (is-eq (get current-status policy-record) policy-status-active) ERR-POLICY-INACTIVE)
                
                ;; Update policy status
                (map-set insurance-policies
                    { policy-identifier: validated-policy-id }
                    (merge policy-record { current-status: policy-status-cancelled })
                )
                
                (ok true)
            )
            ERR-POLICY-NOT-FOUND
        )
    )
)

;; Retrieves complete policy information
(define-read-only (get-policy-details (policy-num uint))
    (map-get? insurance-policies { policy-identifier: policy-num })
)

;; Retrieves complete claim information
(define-read-only (get-claim-details (claim-num uint))
    (map-get? insurance-claims { claim-identifier: claim-num })
)

;; Returns list of policies owned by account
(define-read-only (get-account-policies (holder-address principal))
    (get policy-list (map-get? holder-policies { holder-wallet: holder-address }))
)

;; Checks if account has assessor privileges
(define-read-only (is-authorized-assessor (assessor-address principal))
    (default-to false (get is-active (map-get? claim-assessors { assessor-wallet: assessor-address })))
)

;; Returns current insurance fund balance
(define-read-only (get-fund-balance)
    (var-get total-fund-balance)
)

;; Returns next available policy identifier
(define-read-only (get-next-policy-id)
    (var-get next-policy-id)
)

;; Returns next available claim identifier
(define-read-only (get-next-claim-id)
    (var-get next-claim-id)
)

;; Verifies if policy is active with current payments
(define-read-only (check-policy-status (policy-num uint))
    (let
        (
            (validated-policy-id policy-num)
        )
        (and (policy-is-active validated-policy-id) (premium-is-current validated-policy-id))
    )
)

;; Calculates estimated premium for coverage parameters
(define-read-only (get-premium-estimate (coverage-amount uint) (risk-tier uint) (duration-blocks uint))
    (calculate-premium-cost coverage-amount risk-tier duration-blocks)
)

;; Withdraws funds from insurance reserves (owner only)
(define-public (withdraw-contract-funds (withdrawal-amount uint))
    (begin
        ;; Verify owner authorization
        (asserts! (is-eq tx-sender contract-owner) ERR-OWNER-ONLY)
        (asserts! (> withdrawal-amount u0) ERR-INVALID-AMOUNT)
        (asserts! (<= withdrawal-amount (var-get total-fund-balance)) ERR-INSUFFICIENT-FUNDS)
        
        ;; Execute withdrawal
        (try! (as-contract (stx-transfer? withdrawal-amount tx-sender contract-owner)))
        (var-set total-fund-balance (- (var-get total-fund-balance) withdrawal-amount))
        
        (ok withdrawal-amount)
    )
)

;; Updates minimum premium threshold (owner only)
(define-public (update-minimum-premium (new-minimum uint))
    (let
        (
            (validated-minimum new-minimum)
        )
        ;; Verify owner authorization
        (asserts! (is-eq tx-sender contract-owner) ERR-OWNER-ONLY)
        (asserts! (> validated-minimum u0) ERR-INVALID-AMOUNT)
        
        ;; Update threshold
        (var-set min-premium-amount validated-minimum)
        (ok true)
    )
)