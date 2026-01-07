;; PrepDAO - Smart Disaster Preparedness DAO
;; A decentralized autonomous organization for community disaster preparedness
;; Enables communities to create emergency plans, allocate resources, and coordinate response efforts

;; ====================
;; CONSTANTS
;; ====================

(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u101))
(define-constant ERR-MEMBER-NOT-FOUND (err u102))
(define-constant ERR-PLAN-NOT-FOUND (err u103))
(define-constant ERR-RESOURCE-NOT-FOUND (err u104))
(define-constant ERR-PROPOSAL-NOT-FOUND (err u105))
(define-constant ERR-ALREADY-MEMBER (err u106))
(define-constant ERR-ALREADY-VOTED (err u107))
(define-constant ERR-VOTING-ENDED (err u108))
(define-constant ERR-PLAN-NOT-APPROVED (err u109))
(define-constant ERR-INSUFFICIENT-RESOURCES (err u110))
(define-constant ERR-EMERGENCY-ACTIVE (err u111))
(define-constant ERR-INVALID-PARAMETERS (err u112))

(define-constant VOTING-PERIOD u1440) ;; 1440 blocks (~10 days)
(define-constant MIN-VOTES-REQUIRED u3)
(define-constant PLAN-STATUS-PROPOSED u0)
(define-constant PLAN-STATUS-APPROVED u1)
(define-constant PLAN-STATUS-REJECTED u2)
(define-constant PLAN-STATUS-ACTIVE u3)

;; ====================
;; DATA STRUCTURES
;; ====================

;; Member information
(define-map members 
    { member: principal }
    { 
        name: (string-utf8 100),
        joined-at: uint,
        reputation: uint,
        active: bool,
        emergency-contact: (string-utf8 100)
    }
)

;; Emergency plans
(define-map emergency-plans
    { plan-id: uint }
    {
        title: (string-utf8 200),
        description: (string-utf8 1000),
        creator: principal,
        created-at: uint,
        status: uint,
        votes-for: uint,
        votes-against: uint,
        voting-ends-at: uint,
        disaster-type: (string-utf8 50),
        resource-requirements: (string-utf8 500)
    }
)

;; Resources available to the community
(define-map community-resources
    { resource-id: uint }
    {
        name: (string-utf8 100),
        description: (string-utf8 300),
        owner: principal,
        quantity: uint,
        location: (string-utf8 200),
        available: bool,
        verified: bool,
        resource-type: (string-utf8 50)
    }
)

;; Resource allocations to plans
(define-map resource-allocations
    { allocation-id: uint }
    {
        resource-id: uint,
        plan-id: uint,
        quantity-allocated: uint,
        allocated-by: principal,
        allocated-at: uint
    }
)

;; Governance proposals
(define-map proposals
    { proposal-id: uint }
    {
        title: (string-utf8 200),
        description: (string-utf8 1000),
        proposer: principal,
        created-at: uint,
        voting-ends-at: uint,
        votes-for: uint,
        votes-against: uint,
        executed: bool
    }
)

;; Vote tracking
(define-map plan-votes
    { voter: principal, plan-id: uint }
    { vote: bool, voted-at: uint }
)

(define-map proposal-votes
    { voter: principal, proposal-id: uint }
    { vote: bool, voted-at: uint }
)

;; Emergency status
(define-map emergency-status
    { emergency-id: uint }
    {
        plan-id: uint,
        activated-by: principal,
        activated-at: uint,
        status: (string-utf8 50),
        affected-area: (string-utf8 200),
        severity: uint,
        response-coordinator: principal
    }
)

;; ====================
;; DATA VARIABLES
;; ====================

(define-data-var next-plan-id uint u1)
(define-data-var next-resource-id uint u1)
(define-data-var next-proposal-id uint u1)
(define-data-var next-allocation-id uint u1)
(define-data-var next-emergency-id uint u1)
(define-data-var total-members uint u0)
(define-data-var dao-active bool true)
(define-data-var emergency-active bool false)

;; ====================
;; PRIVATE FUNCTIONS
;; ====================

(define-private (is-member (user principal))
    (is-some (map-get? members { member: user }))
)

(define-private (is-dao-member (user principal))
    (match (map-get? members { member: user })
        member-data (get active member-data)
        false
    )
)

(define-private (get-member-reputation (user principal))
    (match (map-get? members { member: user })
        member-data (get reputation member-data)
        u0
    )
)

(define-private (increment-reputation (user principal) (amount uint))
    (match (map-get? members { member: user })
        member-data 
        (map-set members { member: user }
            (merge member-data { reputation: (+ (get reputation member-data) amount) })
        )
        false
    )
)

(define-private (is-voting-active (voting-ends-at uint))
    (< stacks-block-height voting-ends-at)
)

(define-private (has-voted-on-plan (voter principal) (plan-id uint))
    (is-some (map-get? plan-votes { voter: voter, plan-id: plan-id }))
)

(define-private (has-voted-on-proposal (voter principal) (proposal-id uint))
    (is-some (map-get? proposal-votes { voter: voter, proposal-id: proposal-id }))
)

;; ====================
;; PUBLIC FUNCTIONS
;; ====================

;; Register as a DAO member
(define-public (register-member (name (string-utf8 100)) (emergency-contact (string-utf8 100)))
    (let 
        (
            (user tx-sender)
        )
        (asserts! (not (is-member user)) ERR-ALREADY-MEMBER)
        (asserts! (> (len name) u0) ERR-INVALID-PARAMETERS)
        (asserts! (> (len emergency-contact) u0) ERR-INVALID-PARAMETERS)
        
        (map-set members { member: user }
            {
                name: name,
                joined-at: stacks-block-height,
                reputation: u10, ;; Starting reputation
                active: true,
                emergency-contact: emergency-contact
            }
        )
        (var-set total-members (+ (var-get total-members) u1))
        (ok true)
    )
)

;; Create a new emergency plan
(define-public (create-emergency-plan 
    (title (string-utf8 200))
    (description (string-utf8 1000))
    (disaster-type (string-utf8 50))
    (resource-requirements (string-utf8 500))
)
    (let 
        (
            (plan-id (var-get next-plan-id))
            (creator tx-sender)
        )
        (asserts! (is-dao-member creator) ERR-NOT-AUTHORIZED)
        (asserts! (> (len title) u0) ERR-INVALID-PARAMETERS)
        (asserts! (> (len description) u0) ERR-INVALID-PARAMETERS)
        
        (map-set emergency-plans { plan-id: plan-id }
            {
                title: title,
                description: description,
                creator: creator,
                created-at: stacks-block-height,
                status: PLAN-STATUS-PROPOSED,
                votes-for: u0,
                votes-against: u0,
                voting-ends-at: (+ stacks-block-height VOTING-PERIOD),
                disaster-type: disaster-type,
                resource-requirements: resource-requirements
            }
        )
        (var-set next-plan-id (+ plan-id u1))
        (increment-reputation creator u5)
        (ok plan-id)
    )
)

;; Vote on an emergency plan
(define-public (vote-on-plan (plan-id uint) (vote bool))
    (let 
        (
            (voter tx-sender)
            (plan-data (unwrap! (map-get? emergency-plans { plan-id: plan-id }) ERR-PLAN-NOT-FOUND))
        )
        (asserts! (is-dao-member voter) ERR-NOT-AUTHORIZED)
        (asserts! (is-voting-active (get voting-ends-at plan-data)) ERR-VOTING-ENDED)
        (asserts! (not (has-voted-on-plan voter plan-id)) ERR-ALREADY-VOTED)
        
        ;; Record the vote
        (map-set plan-votes { voter: voter, plan-id: plan-id }
            { vote: vote, voted-at: stacks-block-height }
        )
        
        ;; Update plan vote counts
        (if vote
            (map-set emergency-plans { plan-id: plan-id }
                (merge plan-data { votes-for: (+ (get votes-for plan-data) u1) })
            )
            (map-set emergency-plans { plan-id: plan-id }
                (merge plan-data { votes-against: (+ (get votes-against plan-data) u1) })
            )
        )
        
        ;; Increase voter reputation for participation
        (increment-reputation voter u2)
        (ok true)
    )
)

;; Finalize voting on a plan
(define-public (finalize-plan-voting (plan-id uint))
    (let 
        (
            (plan-data (unwrap! (map-get? emergency-plans { plan-id: plan-id }) ERR-PLAN-NOT-FOUND))
            (votes-for (get votes-for plan-data))
            (votes-against (get votes-against plan-data))
            (total-votes (+ votes-for votes-against))
        )
        (asserts! (not (is-voting-active (get voting-ends-at plan-data))) ERR-VOTING-ENDED)
        (asserts! (>= total-votes MIN-VOTES-REQUIRED) ERR-INVALID-PARAMETERS)
        
        (let 
            (
                (new-status (if (> votes-for votes-against) PLAN-STATUS-APPROVED PLAN-STATUS-REJECTED))
            )
            (map-set emergency-plans { plan-id: plan-id }
                (merge plan-data { status: new-status })
            )
            
            ;; Reward plan creator if approved
            (if (is-eq new-status PLAN-STATUS-APPROVED)
                (increment-reputation (get creator plan-data) u15)
                true
            )
            
            (ok new-status)
        )
    )
)

;; Register a community resource
(define-public (register-resource 
    (name (string-utf8 100))
    (description (string-utf8 300))
    (quantity uint)
    (location (string-utf8 200))
    (resource-type (string-utf8 50))
)
    (let 
        (
            (resource-id (var-get next-resource-id))
            (owner tx-sender)
        )
        (asserts! (is-dao-member owner) ERR-NOT-AUTHORIZED)
        (asserts! (> (len name) u0) ERR-INVALID-PARAMETERS)
        (asserts! (> quantity u0) ERR-INVALID-PARAMETERS)
        
        (map-set community-resources { resource-id: resource-id }
            {
                name: name,
                description: description,
                owner: owner,
                quantity: quantity,
                location: location,
                available: true,
                verified: false,
                resource-type: resource-type
            }
        )
        (var-set next-resource-id (+ resource-id u1))
        (increment-reputation owner u3)
        (ok resource-id)
    )
)

;; Allocate resource to an emergency plan
(define-public (allocate-resource (resource-id uint) (plan-id uint) (quantity-allocated uint))
    (let 
        (
            (allocator tx-sender)
            (resource-data (unwrap! (map-get? community-resources { resource-id: resource-id }) ERR-RESOURCE-NOT-FOUND))
            (plan-data (unwrap! (map-get? emergency-plans { plan-id: plan-id }) ERR-PLAN-NOT-FOUND))
            (allocation-id (var-get next-allocation-id))
        )
        (asserts! (is-dao-member allocator) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status plan-data) PLAN-STATUS-APPROVED) ERR-PLAN-NOT-APPROVED)
        (asserts! (get available resource-data) ERR-INSUFFICIENT-RESOURCES)
        (asserts! (<= quantity-allocated (get quantity resource-data)) ERR-INSUFFICIENT-RESOURCES)
        
        ;; Create allocation record
        (map-set resource-allocations { allocation-id: allocation-id }
            {
                resource-id: resource-id,
                plan-id: plan-id,
                quantity-allocated: quantity-allocated,
                allocated-by: allocator,
                allocated-at: stacks-block-height
            }
        )
        
        ;; Update resource availability
        (map-set community-resources { resource-id: resource-id }
            (merge resource-data { quantity: (- (get quantity resource-data) quantity-allocated) })
        )
        
        (var-set next-allocation-id (+ allocation-id u1))
        (increment-reputation allocator u3)
        (ok allocation-id)
    )
)

;; Activate emergency response
(define-public (activate-emergency 
    (plan-id uint)
    (affected-area (string-utf8 200))
    (severity uint)
    (response-coordinator principal)
)
    (let 
        (
            (activator tx-sender)
            (plan-data (unwrap! (map-get? emergency-plans { plan-id: plan-id }) ERR-PLAN-NOT-FOUND))
            (emergency-id (var-get next-emergency-id))
        )
        (asserts! (is-dao-member activator) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status plan-data) PLAN-STATUS-APPROVED) ERR-PLAN-NOT-APPROVED)
        (asserts! (>= (get-member-reputation activator) u20) ERR-NOT-AUTHORIZED) ;; High reputation required
        (asserts! (is-dao-member response-coordinator) ERR-MEMBER-NOT-FOUND)
        
        ;; Create emergency record
        (map-set emergency-status { emergency-id: emergency-id }
            {
                plan-id: plan-id,
                activated-by: activator,
                activated-at: stacks-block-height,
                status: u"active",
                affected-area: affected-area,
                severity: severity,
                response-coordinator: response-coordinator
            }
        )
        
        ;; Update plan status to active
        (map-set emergency-plans { plan-id: plan-id }
            (merge plan-data { status: PLAN-STATUS-ACTIVE })
        )
        
        (var-set emergency-active true)
        (var-set next-emergency-id (+ emergency-id u1))
        (increment-reputation activator u10)
        (ok emergency-id)
    )
)

;; Submit a governance proposal
(define-public (submit-proposal 
    (title (string-utf8 200))
    (description (string-utf8 1000))
)
    (let 
        (
            (proposer tx-sender)
            (proposal-id (var-get next-proposal-id))
        )
        (asserts! (is-dao-member proposer) ERR-NOT-AUTHORIZED)
        (asserts! (>= (get-member-reputation proposer) u10) ERR-NOT-AUTHORIZED)
        (asserts! (> (len title) u0) ERR-INVALID-PARAMETERS)
        
        (map-set proposals { proposal-id: proposal-id }
            {
                title: title,
                description: description,
                proposer: proposer,
                created-at: stacks-block-height,
                voting-ends-at: (+ stacks-block-height VOTING-PERIOD),
                votes-for: u0,
                votes-against: u0,
                executed: false
            }
        )
        (var-set next-proposal-id (+ proposal-id u1))
        (increment-reputation proposer u3)
        (ok proposal-id)
    )
)

;; Vote on a governance proposal
(define-public (vote-on-proposal (proposal-id uint) (vote bool))
    (let 
        (
            (voter tx-sender)
            (proposal-data (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
        )
        (asserts! (is-dao-member voter) ERR-NOT-AUTHORIZED)
        (asserts! (is-voting-active (get voting-ends-at proposal-data)) ERR-VOTING-ENDED)
        (asserts! (not (has-voted-on-proposal voter proposal-id)) ERR-ALREADY-VOTED)
        
        ;; Record the vote
        (map-set proposal-votes { voter: voter, proposal-id: proposal-id }
            { vote: vote, voted-at: stacks-block-height }
        )
        
        ;; Update proposal vote counts
        (if vote
            (map-set proposals { proposal-id: proposal-id }
                (merge proposal-data { votes-for: (+ (get votes-for proposal-data) u1) })
            )
            (map-set proposals { proposal-id: proposal-id }
                (merge proposal-data { votes-against: (+ (get votes-against proposal-data) u1) })
            )
        )
        
        (increment-reputation voter u2)
        (ok true)
    )
)

;; ====================
;; READ-ONLY FUNCTIONS
;; ====================

;; Get member information
(define-read-only (get-member-info (member principal))
    (map-get? members { member: member })
)

;; Get emergency plan details
(define-read-only (get-plan-details (plan-id uint))
    (map-get? emergency-plans { plan-id: plan-id })
)

;; Get resource information
(define-read-only (get-resource-info (resource-id uint))
    (map-get? community-resources { resource-id: resource-id })
)

;; Get proposal status
(define-read-only (get-proposal-status (proposal-id uint))
    (map-get? proposals { proposal-id: proposal-id })
)

;; Get emergency status
(define-read-only (get-emergency-info (emergency-id uint))
    (map-get? emergency-status { emergency-id: emergency-id })
)

;; Get resource allocation details
(define-read-only (get-allocation-info (allocation-id uint))
    (map-get? resource-allocations { allocation-id: allocation-id })
)

;; Get DAO statistics
(define-read-only (get-dao-stats)
    {
        total-members: (var-get total-members),
        total-plans: (- (var-get next-plan-id) u1),
        total-resources: (- (var-get next-resource-id) u1),
        total-proposals: (- (var-get next-proposal-id) u1),
        dao-active: (var-get dao-active),
        emergency-active: (var-get emergency-active)
    }
)

;; Check if user has voting rights
(define-read-only (has-voting-rights (user principal))
    (and (is-dao-member user) (>= (get-member-reputation user) u5))
)

;; Get vote status for a plan
(define-read-only (get-plan-vote (voter principal) (plan-id uint))
    (map-get? plan-votes { voter: voter, plan-id: plan-id })
)

;; Get vote status for a proposal
(define-read-only (get-proposal-vote (voter principal) (proposal-id uint))
    (map-get? proposal-votes { voter: voter, proposal-id: proposal-id })
)

