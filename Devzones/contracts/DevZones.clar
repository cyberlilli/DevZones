;; DevZones - Land Development Smart Contract
;; A decentralized land development platform with infrastructure and urban planning

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-insufficient-funds (err u104))
(define-constant err-invalid-zone (err u105))
(define-constant err-development-in-progress (err u106))

;; Data Variables
(define-data-var next-zone-id uint u1)
(define-data-var next-parcel-id uint u1)

;; Zone types
(define-constant ZONE-RESIDENTIAL u1)
(define-constant ZONE-COMMERCIAL u2)
(define-constant ZONE-INDUSTRIAL u3)
(define-constant ZONE-MIXED-USE u4)

;; Infrastructure types
(define-constant INFRA-ROADS u1)
(define-constant INFRA-UTILITIES u2)
(define-constant INFRA-PARKS u3)
(define-constant INFRA-SCHOOLS u4)

;; Data Maps

;; Development Zones
(define-map zones
    { zone-id: uint }
    {
        name: (string-ascii 50),
        zone-type: uint,
        total-area: uint,
        developed-area: uint,
        owner: principal,
        status: (string-ascii 20),
        created-at: uint
    }
)

;; Land Parcels
(define-map parcels
    { parcel-id: uint }
    {
        zone-id: uint,
        owner: principal,
        area: uint,
        price: uint,
        coordinates: { x: uint, y: uint },
        is-developed: bool,
        zone-type: uint,
        created-at: uint
    }
)

;; Infrastructure Projects
(define-map infrastructure
    { zone-id: uint, infra-type: uint }
    {
        name: (string-ascii 50),
        cost: uint,
        completion-percentage: uint,
        contractor: (optional principal),
        status: (string-ascii 20),
        started-at: (optional uint)
    }
)

;; Development Permits
(define-map permits
    { parcel-id: uint }
    {
        permit-type: (string-ascii 30),
        issued-to: principal,
        issued-at: uint,
        expires-at: uint,
        status: (string-ascii 20)
    }
)

;; Zone ownership tracking
(define-map zone-owners
    { owner: principal }
    { zone-count: uint }
)

;; Public Functions

;; Create a new development zone
(define-public (create-zone (name (string-ascii 50)) (zone-type uint) (total-area uint))
    (let
        (
            (zone-id (var-get next-zone-id))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (or (is-eq zone-type ZONE-RESIDENTIAL)
                     (or (is-eq zone-type ZONE-COMMERCIAL)
                         (or (is-eq zone-type ZONE-INDUSTRIAL)
                             (is-eq zone-type ZONE-MIXED-USE)))) err-invalid-zone)
        
        (map-set zones
            { zone-id: zone-id }
            {
                name: name,
                zone-type: zone-type,
                total-area: total-area,
                developed-area: u0,
                owner: tx-sender,
                status: "planned",
                created-at: stacks-block-height
            }
        )
        
        (var-set next-zone-id (+ zone-id u1))
        (ok zone-id)
    )
)

;; Create a land parcel within a zone
(define-public (create-parcel (zone-id uint) (area uint) (price uint) (x uint) (y uint))
    (let
        (
            (parcel-id (var-get next-parcel-id))
            (zone (unwrap! (map-get? zones { zone-id: zone-id }) err-not-found))
        )
        (asserts! (is-eq tx-sender (get owner zone)) err-unauthorized)
        
        (map-set parcels
            { parcel-id: parcel-id }
            {
                zone-id: zone-id,
                owner: tx-sender,
                area: area,
                price: price,
                coordinates: { x: x, y: y },
                is-developed: false,
                zone-type: (get zone-type zone),
                created-at: stacks-block-height
            }
        )
        
        (var-set next-parcel-id (+ parcel-id u1))
        (ok parcel-id)
    )
)

;; Purchase a land parcel
(define-public (purchase-parcel (parcel-id uint))
    (let
        (
            (parcel (unwrap! (map-get? parcels { parcel-id: parcel-id }) err-not-found))
            (price (get price parcel))
            (current-owner (get owner parcel))
        )
        (asserts! (not (is-eq tx-sender current-owner)) err-unauthorized)
        
        ;; Transfer STX payment
        (try! (stx-transfer? price tx-sender current-owner))
        
        ;; Update parcel ownership
        (map-set parcels
            { parcel-id: parcel-id }
            (merge parcel { owner: tx-sender })
        )
        
        (ok true)
    )
)

;; Plan infrastructure for a zone
(define-public (plan-infrastructure (zone-id uint) (infra-type uint) (name (string-ascii 50)) (cost uint))
    (let
        (
            (zone (unwrap! (map-get? zones { zone-id: zone-id }) err-not-found))
        )
        (asserts! (is-eq tx-sender (get owner zone)) err-unauthorized)
        (asserts! (or (is-eq infra-type INFRA-ROADS)
                     (or (is-eq infra-type INFRA-UTILITIES)
                         (or (is-eq infra-type INFRA-PARKS)
                             (is-eq infra-type INFRA-SCHOOLS)))) err-invalid-zone)
        
        (asserts! (is-none (map-get? infrastructure { zone-id: zone-id, infra-type: infra-type })) err-already-exists)
        
        (map-set infrastructure
            { zone-id: zone-id, infra-type: infra-type }
            {
                name: name,
                cost: cost,
                completion-percentage: u0,
                contractor: none,
                status: "planned",
                started-at: none
            }
        )
        
        (ok true)
    )
)

;; Start infrastructure development
(define-public (start-infrastructure (zone-id uint) (infra-type uint) (contractor principal))
    (let
        (
            (zone (unwrap! (map-get? zones { zone-id: zone-id }) err-not-found))
            (infra (unwrap! (map-get? infrastructure { zone-id: zone-id, infra-type: infra-type }) err-not-found))
        )
        (asserts! (is-eq tx-sender (get owner zone)) err-unauthorized)
        
        (map-set infrastructure
            { zone-id: zone-id, infra-type: infra-type }
            (merge infra {
                contractor: (some contractor),
                status: "in-progress",
                started-at: (some stacks-block-height)
            })
        )
        
        (ok true)
    )
)

;; Update infrastructure progress
(define-public (update-infrastructure-progress (zone-id uint) (infra-type uint) (completion-percentage uint))
    (let
        (
            (infra (unwrap! (map-get? infrastructure { zone-id: zone-id, infra-type: infra-type }) err-not-found))
            (contractor (unwrap! (get contractor infra) err-unauthorized))
        )
        (asserts! (is-eq tx-sender contractor) err-unauthorized)
        (asserts! (<= completion-percentage u100) err-invalid-zone)
        
        (map-set infrastructure
            { zone-id: zone-id, infra-type: infra-type }
            (merge infra {
                completion-percentage: completion-percentage,
                status: (if (is-eq completion-percentage u100) "completed" "in-progress")
            })
        )
        
        (ok true)
    )
)

;; Issue development permit
(define-public (issue-permit (parcel-id uint) (permit-type (string-ascii 30)) (duration uint))
    (let
        (
            (parcel (unwrap! (map-get? parcels { parcel-id: parcel-id }) err-not-found))
            (zone-id (get zone-id parcel))
            (zone (unwrap! (map-get? zones { zone-id: zone-id }) err-not-found))
        )
        (asserts! (is-eq tx-sender (get owner zone)) err-unauthorized)
        
        (map-set permits
            { parcel-id: parcel-id }
            {
                permit-type: permit-type,
                issued-to: (get owner parcel),
                issued-at: stacks-block-height,
                expires-at: (+ stacks-block-height duration),
                status: "active"
            }
        )
        
        (ok true)
    )
)

;; Develop a parcel
(define-public (develop-parcel (parcel-id uint))
    (let
        (
            (parcel (unwrap! (map-get? parcels { parcel-id: parcel-id }) err-not-found))
            (permit (map-get? permits { parcel-id: parcel-id }))
        )
        (asserts! (is-eq tx-sender (get owner parcel)) err-unauthorized)
        (asserts! (is-some permit) err-unauthorized)
        (asserts! (not (get is-developed parcel)) err-development-in-progress)
        
        ;; Mark parcel as developed
        (map-set parcels
            { parcel-id: parcel-id }
            (merge parcel { is-developed: true })
        )
        
        ;; Update zone developed area
        (let
            (
                (zone-id (get zone-id parcel))
                (zone (unwrap! (map-get? zones { zone-id: zone-id }) err-not-found))
                (new-developed-area (+ (get developed-area zone) (get area parcel)))
            )
            (map-set zones
                { zone-id: zone-id }
                (merge zone { developed-area: new-developed-area })
            )
        )
        
        (ok true)
    )
)

;; Read-only functions

;; Get zone information
(define-read-only (get-zone (zone-id uint))
    (map-get? zones { zone-id: zone-id })
)

;; Get parcel information
(define-read-only (get-parcel (parcel-id uint))
    (map-get? parcels { parcel-id: parcel-id })
)

;; Get infrastructure information
(define-read-only (get-infrastructure (zone-id uint) (infra-type uint))
    (map-get? infrastructure { zone-id: zone-id, infra-type: infra-type })
)

;; Get permit information
(define-read-only (get-permit (parcel-id uint))
    (map-get? permits { parcel-id: parcel-id })
)

;; Get next zone ID
(define-read-only (get-next-zone-id)
    (var-get next-zone-id)
)

;; Get next parcel ID
(define-read-only (get-next-parcel-id)
    (var-get next-parcel-id)
)

;; Check if user owns a parcel
(define-read-only (owns-parcel (user principal) (parcel-id uint))
    (match (map-get? parcels { parcel-id: parcel-id })
        parcel (is-eq user (get owner parcel))
        false
    )
)