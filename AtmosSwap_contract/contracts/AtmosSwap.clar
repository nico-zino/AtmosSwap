;; title: AtmosSwap
;; version: 1.0.0
;; summary: Climate-linked derivative infrastructure for decentralized position taking on atmospheric conditions
;; description: Oracle-backed synthetic instruments for weather derivatives including temperature, precipitation, and meteorological data streams

;; =====================================
;; TRAITS
;; =====================================

;; =====================================
;; CONSTANTS
;; =====================================

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-ORACLE (err u101))
(define-constant ERR-MARKET-NOT-FOUND (err u102))
(define-constant ERR-MARKET-EXPIRED (err u103))
(define-constant ERR-MARKET-NOT-SETTLED (err u104))
(define-constant ERR-INSUFFICIENT-BALANCE (err u105))
(define-constant ERR-INVALID-AMOUNT (err u106))
(define-constant ERR-POSITION-NOT-FOUND (err u107))
(define-constant ERR-MARKET-ALREADY-SETTLED (err u108))
(define-constant ERR-INVALID-STRIKE (err u109))
(define-constant ERR-ORACLE-DATA-STALE (err u110))
(define-constant ERR-MARKET-ACTIVE (err u111))
(define-constant ERR-NO-POSITION (err u112))

;; Market types
(define-constant MARKET-TYPE-TEMPERATURE u1)
(define-constant MARKET-TYPE-PRECIPITATION u2)
(define-constant MARKET-TYPE-WIND-SPEED u3)
(define-constant MARKET-TYPE-HUMIDITY u4)

;; Position types
(define-constant POSITION-LONG u1)  ;; Betting above strike
(define-constant POSITION-SHORT u2) ;; Betting below strike

;; Protocol fee (1% = 100 basis points)
(define-constant PROTOCOL-FEE-BPS u100)
(define-constant BPS-DENOMINATOR u10000)

;; Oracle data freshness threshold (in blocks, ~10 minutes)
(define-constant ORACLE-FRESHNESS-THRESHOLD u6)

;; =====================================
;; DATA VARIABLES
;; =====================================

;; Market counter for unique IDs
(define-data-var market-nonce uint u0)

;; Total protocol fees collected
(define-data-var total-fees-collected uint u0)

;; Protocol paused state
(define-data-var protocol-paused bool false)

;; =====================================
;; DATA MAPS
;; =====================================

;; Authorized oracles that can submit weather data
(define-map authorized-oracles principal bool)

;; Weather data from oracles
(define-map oracle-data
    { data-type: uint, location-id: uint }
    {
        value: int,           ;; Weather value (scaled by 100 for precision)
        timestamp: uint,      ;; Block height when data was submitted
        oracle: principal     ;; Oracle that submitted the data
    }
)

;; Derivative markets
(define-map markets uint
    {
        creator: principal,
        market-type: uint,        ;; Type of weather data
        location-id: uint,        ;; Geographic location identifier
        strike-value: int,        ;; Strike price (scaled by 100)
        expiry-block: uint,       ;; Block height at expiry
        total-long-stake: uint,   ;; Total STX staked on long positions
        total-short-stake: uint,  ;; Total STX staked on short positions
        settled: bool,            ;; Whether market has been settled
        settlement-value: int,    ;; Final settlement value from oracle
        long-won: bool            ;; True if long positions won
    }
)

;; User positions in markets
(define-map positions
    { market-id: uint, user: principal }
    {
        long-amount: uint,   ;; Amount staked on long
        short-amount: uint,  ;; Amount staked on short
        claimed: bool        ;; Whether winnings have been claimed
    }
)

;; User balances (deposited STX)
(define-map user-balances principal uint)

;; Location metadata
(define-map locations uint
    {
        name: (string-ascii 64),
        latitude: int,   ;; Scaled by 1000000
        longitude: int   ;; Scaled by 1000000
    }
)

;; =====================================
;; AUTHORIZATION FUNCTIONS
;; =====================================

(define-private (is-contract-owner)
    (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-authorized-oracle (oracle principal))
    (default-to false (map-get? authorized-oracles oracle))
)

;; =====================================
;; ADMIN FUNCTIONS
;; =====================================

;; Add an authorized oracle
(define-public (add-oracle (oracle principal))
    (begin
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (map-set authorized-oracles oracle true)
        (ok true)
    )
)

;; Remove an authorized oracle
(define-public (remove-oracle (oracle principal))
    (begin
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (map-set authorized-oracles oracle false)
        (ok true)
    )
)

;; Register a location
(define-public (register-location (location-id uint) (name (string-ascii 64)) (latitude int) (longitude int))
    (begin
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (map-set locations location-id {
            name: name,
            latitude: latitude,
            longitude: longitude
        })
        (ok true)
    )
)

;; Pause/unpause protocol
(define-public (set-protocol-paused (paused bool))
    (begin
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (var-set protocol-paused paused)
        (ok true)
    )
)

;; Withdraw protocol fees
(define-public (withdraw-fees (amount uint) (recipient principal))
    (begin
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (asserts! (<= amount (var-get total-fees-collected)) ERR-INSUFFICIENT-BALANCE)
        (var-set total-fees-collected (- (var-get total-fees-collected) amount))
        (try! (as-contract (stx-transfer? amount tx-sender recipient)))
        (ok amount)
    )
)

;; =====================================
;; ORACLE FUNCTIONS
;; =====================================

;; Submit weather data (only authorized oracles)
(define-public (submit-oracle-data (data-type uint) (location-id uint) (value int))
    (begin
        (asserts! (is-authorized-oracle tx-sender) ERR-INVALID-ORACLE)
        (map-set oracle-data
            { data-type: data-type, location-id: location-id }
            {
                value: value,
                timestamp: stacks-block-height,
                oracle: tx-sender
            }
        )
        (ok true)
    )
)

;; =====================================
;; USER DEPOSIT/WITHDRAW
;; =====================================

;; Deposit STX to contract
(define-public (deposit (amount uint))
    (begin
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (asserts! (not (var-get protocol-paused)) ERR-NOT-AUTHORIZED)
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        (map-set user-balances
            tx-sender
            (+ (default-to u0 (map-get? user-balances tx-sender)) amount)
        )
        (ok amount)
    )
)

;; Withdraw STX from contract
(define-public (withdraw (amount uint))
    (let ((current-balance (default-to u0 (map-get? user-balances tx-sender))))
        (asserts! (>= current-balance amount) ERR-INSUFFICIENT-BALANCE)
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (map-set user-balances tx-sender (- current-balance amount))
        (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
        (ok amount)
    )
)

;; =====================================
;; MARKET FUNCTIONS
;; =====================================

;; Create a new derivative market
(define-public (create-market
    (market-type uint)
    (location-id uint)
    (strike-value int)
    (duration-blocks uint)
)
    (let (
        (market-id (var-get market-nonce))
        (expiry (+ stacks-block-height duration-blocks))
    )
        (asserts! (not (var-get protocol-paused)) ERR-NOT-AUTHORIZED)
        (asserts! (> duration-blocks u0) ERR-INVALID-AMOUNT)
        (asserts! (or
            (is-eq market-type MARKET-TYPE-TEMPERATURE)
            (is-eq market-type MARKET-TYPE-PRECIPITATION)
            (is-eq market-type MARKET-TYPE-WIND-SPEED)
            (is-eq market-type MARKET-TYPE-HUMIDITY)
        ) ERR-INVALID-STRIKE)

        (map-set markets market-id {
            creator: tx-sender,
            market-type: market-type,
            location-id: location-id,
            strike-value: strike-value,
            expiry-block: expiry,
            total-long-stake: u0,
            total-short-stake: u0,
            settled: false,
            settlement-value: 0,
            long-won: false
        })

        (var-set market-nonce (+ market-id u1))
        (ok market-id)
    )
)

;; Take a position in a market
(define-public (take-position (market-id uint) (position-type uint) (amount uint))
    (let (
        (market (unwrap! (map-get? markets market-id) ERR-MARKET-NOT-FOUND))
        (user-balance (default-to u0 (map-get? user-balances tx-sender)))
        (current-position (default-to
            { long-amount: u0, short-amount: u0, claimed: false }
            (map-get? positions { market-id: market-id, user: tx-sender })
        ))
    )
        (asserts! (not (var-get protocol-paused)) ERR-NOT-AUTHORIZED)
        (asserts! (< stacks-block-height (get expiry-block market)) ERR-MARKET-EXPIRED)
        (asserts! (not (get settled market)) ERR-MARKET-ALREADY-SETTLED)
        (asserts! (>= user-balance amount) ERR-INSUFFICIENT-BALANCE)
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (asserts! (or (is-eq position-type POSITION-LONG) (is-eq position-type POSITION-SHORT)) ERR-INVALID-AMOUNT)

        ;; Deduct from user balance
        (map-set user-balances tx-sender (- user-balance amount))

        ;; Update position and market totals
        (if (is-eq position-type POSITION-LONG)
            (begin
                (map-set positions
                    { market-id: market-id, user: tx-sender }
                    (merge current-position { long-amount: (+ (get long-amount current-position) amount) })
                )
                (map-set markets market-id
                    (merge market { total-long-stake: (+ (get total-long-stake market) amount) })
                )
            )
            (begin
                (map-set positions
                    { market-id: market-id, user: tx-sender }
                    (merge current-position { short-amount: (+ (get short-amount current-position) amount) })
                )
                (map-set markets market-id
                    (merge market { total-short-stake: (+ (get total-short-stake market) amount) })
                )
            )
        )
        (ok true)
    )
)

;; Settle a market using oracle data
(define-public (settle-market (market-id uint))
    (let (
        (market (unwrap! (map-get? markets market-id) ERR-MARKET-NOT-FOUND))
        (oracle-reading (unwrap!
            (map-get? oracle-data { data-type: (get market-type market), location-id: (get location-id market) })
            ERR-INVALID-ORACLE
        ))
    )
        (asserts! (>= stacks-block-height (get expiry-block market)) ERR-MARKET-ACTIVE)
        (asserts! (not (get settled market)) ERR-MARKET-ALREADY-SETTLED)
        (asserts!
            (< (- stacks-block-height (get timestamp oracle-reading)) ORACLE-FRESHNESS-THRESHOLD)
            ERR-ORACLE-DATA-STALE
        )

        (let (
            (settlement-val (get value oracle-reading))
            (long-wins (>= settlement-val (get strike-value market)))
            (total-pool (+ (get total-long-stake market) (get total-short-stake market)))
            (protocol-fee (/ (* total-pool PROTOCOL-FEE-BPS) BPS-DENOMINATOR))
        )
            ;; Collect protocol fee
            (var-set total-fees-collected (+ (var-get total-fees-collected) protocol-fee))

            ;; Update market as settled
            (map-set markets market-id
                (merge market {
                    settled: true,
                    settlement-value: settlement-val,
                    long-won: long-wins
                })
            )
            (ok { settlement-value: settlement-val, long-won: long-wins })
        )
    )
)

;; Claim winnings from a settled market
(define-public (claim-winnings (market-id uint))
    (let (
        (market (unwrap! (map-get? markets market-id) ERR-MARKET-NOT-FOUND))
        (position (unwrap!
            (map-get? positions { market-id: market-id, user: tx-sender })
            ERR-POSITION-NOT-FOUND
        ))
    )
        (asserts! (get settled market) ERR-MARKET-NOT-SETTLED)
        (asserts! (not (get claimed position)) ERR-NO-POSITION)

        (let (
            (long-won (get long-won market))
            (user-stake (if long-won
                (get long-amount position)
                (get short-amount position)
            ))
            (total-winning-stake (if long-won
                (get total-long-stake market)
                (get total-short-stake market)
            ))
            (total-pool (+ (get total-long-stake market) (get total-short-stake market)))
            (protocol-fee (/ (* total-pool PROTOCOL-FEE-BPS) BPS-DENOMINATOR))
            (distributable-pool (- total-pool protocol-fee))
        )
            (asserts! (> user-stake u0) ERR-NO-POSITION)
            (asserts! (> total-winning-stake u0) ERR-NO-POSITION)

            (let (
                (winnings (/ (* user-stake distributable-pool) total-winning-stake))
            )
                ;; Mark as claimed
                (map-set positions
                    { market-id: market-id, user: tx-sender }
                    (merge position { claimed: true })
                )

                ;; Credit winnings to user balance
                (map-set user-balances
                    tx-sender
                    (+ (default-to u0 (map-get? user-balances tx-sender)) winnings)
                )

                (ok winnings)
            )
        )
    )
)

;; =====================================
;; READ-ONLY FUNCTIONS
;; =====================================

;; Get market details
(define-read-only (get-market (market-id uint))
    (map-get? markets market-id)
)

;; Get user position in a market
(define-read-only (get-position (market-id uint) (user principal))
    (map-get? positions { market-id: market-id, user: user })
)

;; Get user balance
(define-read-only (get-balance (user principal))
    (default-to u0 (map-get? user-balances user))
)

;; Get oracle data
(define-read-only (get-oracle-data (data-type uint) (location-id uint))
    (map-get? oracle-data { data-type: data-type, location-id: location-id })
)

;; Get location info
(define-read-only (get-location (location-id uint))
    (map-get? locations location-id)
)

;; Check if oracle is authorized
(define-read-only (is-oracle-authorized (oracle principal))
    (is-authorized-oracle oracle)
)

;; Get total markets created
(define-read-only (get-total-markets)
    (var-get market-nonce)
)

;; Get protocol fees collected
(define-read-only (get-protocol-fees)
    (var-get total-fees-collected)
)

;; Get protocol paused state
(define-read-only (is-protocol-paused)
    (var-get protocol-paused)
)

;; Calculate potential payout for a position
(define-read-only (calculate-potential-payout (market-id uint) (position-type uint) (amount uint))
    (match (map-get? markets market-id)
        market
        (let (
            (total-long (get total-long-stake market))
            (total-short (get total-short-stake market))
            (new-total-long (if (is-eq position-type POSITION-LONG) (+ total-long amount) total-long))
            (new-total-short (if (is-eq position-type POSITION-SHORT) (+ total-short amount) total-short))
            (total-pool (+ new-total-long new-total-short))
            (protocol-fee (/ (* total-pool PROTOCOL-FEE-BPS) BPS-DENOMINATOR))
            (distributable (- total-pool protocol-fee))
            (winning-pool (if (is-eq position-type POSITION-LONG) new-total-long new-total-short))
        )
            (if (> winning-pool u0)
                (ok (/ (* amount distributable) winning-pool))
                (ok u0)
            )
        )
        (err ERR-MARKET-NOT-FOUND)
    )
)

;; Get market type constants
(define-read-only (get-market-types)
    {
        temperature: MARKET-TYPE-TEMPERATURE,
        precipitation: MARKET-TYPE-PRECIPITATION,
        wind-speed: MARKET-TYPE-WIND-SPEED,
        humidity: MARKET-TYPE-HUMIDITY
    }
)
