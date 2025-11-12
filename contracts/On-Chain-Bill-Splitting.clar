(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-BILL-NOT-FOUND (err u101))
(define-constant ERR-PARTICIPANT-NOT-FOUND (err u102))
(define-constant ERR-INVALID-AMOUNT (err u103))
(define-constant ERR-BILL-ALREADY-SETTLED (err u104))
(define-constant ERR-INSUFFICIENT-BALANCE (err u105))
(define-constant ERR-BILL-NOT-SETTLED (err u106))

(define-constant ERR-TEMPLATE-NOT-FOUND (err u201))
(define-constant ERR-TEMPLATE-INACTIVE (err u202))
(define-constant ERR-TEMPLATE-LIMIT-EXCEEDED (err u203))

(define-constant ERR-RECURRING-NOT-FOUND (err u301))
(define-constant ERR-RECURRING-INACTIVE (err u302))
(define-constant ERR-NOT-DUE (err u303))
(define-constant ERR-INVALID-FREQUENCY (err u304))

(define-constant ERR-DISPUTE-EXISTS (err u401))
(define-constant ERR-DISPUTE-NOT-FOUND (err u402))
(define-constant ERR-ALREADY-VOTED (err u403))
(define-constant ERR-UNRESOLVED-DISPUTES (err u404))

(define-data-var recurring-counter uint u0)


(define-data-var template-counter uint u0)

(define-data-var bill-counter uint u0)

(define-map bills uint {
    creator: principal,
    title: (string-ascii 100),
    total-amount: uint,
    participants: (list 10 principal),
    settled: bool,
    created-at: uint
})

(define-map bill-expenses uint (list 20 {
    payer: principal,
    amount: uint,
    description: (string-ascii 200)
}))

(define-map participant-balances {bill-id: uint, participant: principal} int)

(define-map bill-payments {bill-id: uint, from: principal, to: principal} uint)

(define-private (get-next-bill-id)
    (begin
        (var-set bill-counter (+ (var-get bill-counter) u1))
        (var-get bill-counter)
    )
)

(define-private (is-participant (bill-id uint) (user principal))
    (let ((bill-data (unwrap! (map-get? bills bill-id) false)))
        (is-some (index-of (get participants bill-data) user))
    )
)

(define-private (calculate-split-amount (total-amount uint) (participant-count uint))
    (/ total-amount participant-count)
)

(define-public (create-bill (title (string-ascii 100)) (participants (list 10 principal)))
    (let (
        (bill-id (get-next-bill-id))
        (creator tx-sender)
        (current-height stacks-block-height)
    )
        (map-set bills bill-id {
            creator: creator,
            title: title,
            total-amount: u0,
            participants: participants,
            settled: false,
            created-at: current-height
        })
        (map-set bill-expenses bill-id (list))
        (ok bill-id)
    )
)

(define-public (add-expense (bill-id uint) (amount uint) (description (string-ascii 200)))
    (let (
        (bill-data (unwrap! (map-get? bills bill-id) ERR-BILL-NOT-FOUND))
        (payer tx-sender)
        (current-expenses (default-to (list) (map-get? bill-expenses bill-id)))
    )
        (asserts! (is-participant bill-id payer) ERR-PARTICIPANT-NOT-FOUND)
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (asserts! (not (get settled bill-data)) ERR-BILL-ALREADY-SETTLED)
        
        (let (
            (new-total (+ (get total-amount bill-data) amount))
            (new-expense {payer: payer, amount: amount, description: description})
            (updated-expenses (unwrap! (as-max-len? (append current-expenses new-expense) u20) ERR-INVALID-AMOUNT))
        )
            (map-set bills bill-id (merge bill-data {total-amount: new-total}))
            (map-set bill-expenses bill-id updated-expenses)
            (ok true)
        )
    )
)

(define-public (settle-bill (bill-id uint))
    (let (
        (bill-data (unwrap! (map-get? bills bill-id) ERR-BILL-NOT-FOUND))
        (participants (get participants bill-data))
        (total-amount (get total-amount bill-data))
        (participant-count (len participants))
        (share-per-person (calculate-split-amount total-amount participant-count))
    )
        (asserts! (is-eq (get creator bill-data) tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (not (get settled bill-data)) ERR-BILL-ALREADY-SETTLED)
        (asserts! (not (has-unresolved-disputes bill-id)) ERR-UNRESOLVED-DISPUTES)
        
        (calculate-all-balances bill-id participants share-per-person)
        (map-set bills bill-id (merge bill-data {settled: true}))
        (ok true)
    )
)

(define-private (calculate-all-balances (bill-id uint) (participants (list 10 principal)) (share-per-person uint))
    (let (
        (expenses (default-to (list) (map-get? bill-expenses bill-id)))
    )
        (fold calculate-participant-balance participants {bill-id: bill-id, expenses: expenses, share: share-per-person})
    )
)

(define-private (calculate-participant-balance 
    (participant principal) 
    (acc {bill-id: uint, expenses: (list 20 {payer: principal, amount: uint, description: (string-ascii 200)}), share: uint}))
    (let (
        (bill-id (get bill-id acc))
        (expenses (get expenses acc))
        (share (get share acc))
        (total-paid (fold sum-participant-expenses expenses {participant: participant, total: u0}))
        (final-balance (- (to-int (get total total-paid)) (to-int share)))
    )
        (map-set participant-balances {bill-id: bill-id, participant: participant} final-balance)
        acc
    )
)

(define-private (sum-participant-expenses 
    (expense {payer: principal, amount: uint, description: (string-ascii 200)})
    (acc {participant: principal, total: uint}))
    (if (is-eq (get payer expense) (get participant acc))
        {participant: (get participant acc), total: (+ (get total acc) (get amount expense))}
        acc
    )
)

(define-public (pay-debt (bill-id uint) (to principal) (amount uint))
    (let (
        (bill-data (unwrap! (map-get? bills bill-id) ERR-BILL-NOT-FOUND))
        (from tx-sender)
        (from-balance (default-to 0 (map-get? participant-balances {bill-id: bill-id, participant: from})))
        (to-balance (default-to 0 (map-get? participant-balances {bill-id: bill-id, participant: to})))
    )
        (asserts! (get settled bill-data) ERR-BILL-NOT-SETTLED)
        (asserts! (is-participant bill-id from) ERR-PARTICIPANT-NOT-FOUND)
        (asserts! (is-participant bill-id to) ERR-PARTICIPANT-NOT-FOUND)
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (asserts! (<= (- 0 from-balance) (to-int amount)) ERR-INSUFFICIENT-BALANCE)
        
        (try! (stx-transfer? amount from to))
        
        (map-set participant-balances {bill-id: bill-id, participant: from} (+ from-balance (to-int amount)))
        (map-set participant-balances {bill-id: bill-id, participant: to} (- to-balance (to-int amount)))
        
        (let (
            (current-payment (default-to u0 (map-get? bill-payments {bill-id: bill-id, from: from, to: to})))
            (new-payment (+ current-payment amount))
        )
            (map-set bill-payments {bill-id: bill-id, from: from, to: to} new-payment)
        )
        
        (ok true)
    )
)

(define-read-only (get-bill (bill-id uint))
    (map-get? bills bill-id)
)

(define-read-only (get-bill-expenses (bill-id uint))
    (map-get? bill-expenses bill-id)
)

(define-read-only (get-participant-balance (bill-id uint) (participant principal))
    (map-get? participant-balances {bill-id: bill-id, participant: participant})
)

(define-read-only (get-payment-record (bill-id uint) (from principal) (to principal))
    (map-get? bill-payments {bill-id: bill-id, from: from, to: to})
)

(define-read-only (get-total-bills)
    (var-get bill-counter)
)

(define-read-only (calculate-debt (bill-id uint) (participant principal))
    (let (
        (balance (default-to 0 (get-participant-balance bill-id participant)))
    )
        (if (< balance 0) 
            (some (to-uint (* balance -1)))
            none
        )
    )
)

(define-read-only (calculate-credit (bill-id uint) (participant principal))
    (let (
        (balance (default-to 0 (get-participant-balance bill-id participant)))
    )
        (if (> balance 0) 
            (some (to-uint balance))
            none
        )
    )
)


(define-map bill-templates uint {
    creator: principal,
    name: (string-ascii 50),
    default-title: (string-ascii 100),
    default-participants: (list 10 principal),
    expense-categories: (list 5 (string-ascii 50)),
    active: bool,
    created-at: uint,
    usage-count: uint
})

(define-map user-templates principal (list 20 uint))

(define-private (get-next-template-id)
    (begin
        (var-set template-counter (+ (var-get template-counter) u1))
        (var-get template-counter)
    )
)

(define-public (create-template 
    (name (string-ascii 50))
    (default-title (string-ascii 100))
    (default-participants (list 10 principal))
    (expense-categories (list 5 (string-ascii 50))))
    (let (
        (template-id (get-next-template-id))
        (creator tx-sender)
        (current-height stacks-block-height)
        (current-templates (default-to (list) (map-get? user-templates creator)))
    )
        (asserts! (< (len current-templates) u20) ERR-TEMPLATE-LIMIT-EXCEEDED)
        
        (map-set bill-templates template-id {
            creator: creator,
            name: name,
            default-title: default-title,
            default-participants: default-participants,
            expense-categories: expense-categories,
            active: true,
            created-at: current-height,
            usage-count: u0
        })
        
        (map-set user-templates creator 
            (unwrap! (as-max-len? (append current-templates template-id) u20) ERR-TEMPLATE-LIMIT-EXCEEDED))
        
        (ok template-id)
    )
)

(define-public (create-bill-from-template (template-id uint))
    (let (
        (template-data (unwrap! (map-get? bill-templates template-id) ERR-TEMPLATE-NOT-FOUND))
        (bill-id (get-next-bill-id))
        (creator tx-sender)
        (current-height stacks-block-height)
    )
        (asserts! (get active template-data) ERR-TEMPLATE-INACTIVE)
        
        (map-set bills bill-id {
            creator: creator,
            title: (get default-title template-data),
            total-amount: u0,
            participants: (get default-participants template-data),
            settled: false,
            created-at: current-height
        })
        
        (map-set bill-expenses bill-id (list))
        
        (map-set bill-templates template-id 
            (merge template-data {usage-count: (+ (get usage-count template-data) u1)}))
        
        (ok bill-id)
    )
)

(define-public (toggle-template (template-id uint))
    (let (
        (template-data (unwrap! (map-get? bill-templates template-id) ERR-TEMPLATE-NOT-FOUND))
    )
        (asserts! (is-eq (get creator template-data) tx-sender) ERR-NOT-AUTHORIZED)
        
        (map-set bill-templates template-id 
            (merge template-data {active: (not (get active template-data))}))
        
        (ok true)
    )
)

(define-read-only (get-template (template-id uint))
    (map-get? bill-templates template-id)
)

(define-read-only (get-user-templates (user principal))
    (map-get? user-templates user)
)

(define-read-only (get-total-templates)
    (var-get template-counter)
)

(define-map recurring-bills uint {
    creator: principal,
    title: (string-ascii 100),
    participants: (list 10 principal),
    frequency: uint,
    next-due-date: uint,
    active: bool,
    created-at: uint,
    total-executions: uint
})

(define-map user-recurring-bills principal (list 15 uint))

(define-private (get-next-recurring-id)
    (begin
        (var-set recurring-counter (+ (var-get recurring-counter) u1))
        (var-get recurring-counter)
    )
)

(define-private (calculate-next-due-date (current-date uint) (frequency uint))
    (+ current-date frequency)
)

(define-public (create-recurring-bill 
    (title (string-ascii 100))
    (participants (list 10 principal))
    (frequency uint))
    (let (
        (recurring-id (get-next-recurring-id))
        (creator tx-sender)
        (current-height stacks-block-height)
        (user-recurring (default-to (list) (map-get? user-recurring-bills creator)))
    )
        (asserts! (>= frequency u144) ERR-INVALID-FREQUENCY)
        (asserts! (< (len user-recurring) u15) ERR-TEMPLATE-LIMIT-EXCEEDED)
        
        (map-set recurring-bills recurring-id {
            creator: creator,
            title: title,
            participants: participants,
            frequency: frequency,
            next-due-date: (+ current-height frequency),
            active: true,
            created-at: current-height,
            total-executions: u0
        })
        
        (map-set user-recurring-bills creator 
            (unwrap! (as-max-len? (append user-recurring recurring-id) u15) ERR-TEMPLATE-LIMIT-EXCEEDED))
        
        (ok recurring-id)
    )
)

(define-public (execute-recurring-bill (recurring-id uint))
    (let (
        (recurring-data (unwrap! (map-get? recurring-bills recurring-id) ERR-RECURRING-NOT-FOUND))
        (current-height stacks-block-height)
    )
        (asserts! (get active recurring-data) ERR-RECURRING-INACTIVE)
        (asserts! (>= current-height (get next-due-date recurring-data)) ERR-NOT-DUE)
        
        (let (
            (bill-id (unwrap! (create-bill (get title recurring-data) (get participants recurring-data)) ERR-RECURRING-NOT-FOUND))
            (new-due-date (calculate-next-due-date current-height (get frequency recurring-data)))
        )
            (map-set recurring-bills recurring-id 
                (merge recurring-data {
                    next-due-date: new-due-date,
                    total-executions: (+ (get total-executions recurring-data) u1)
                }))
            (ok bill-id)
        )
    )
)

(define-public (toggle-recurring-bill (recurring-id uint))
    (let (
        (recurring-data (unwrap! (map-get? recurring-bills recurring-id) ERR-RECURRING-NOT-FOUND))
    )
        (asserts! (is-eq (get creator recurring-data) tx-sender) ERR-NOT-AUTHORIZED)
        (map-set recurring-bills recurring-id 
            (merge recurring-data {active: (not (get active recurring-data))}))
        (ok true)
    )
)

(define-read-only (get-recurring-bill (recurring-id uint))
    (map-get? recurring-bills recurring-id)
)

(define-read-only (get-user-recurring-bills (user principal))
    (map-get? user-recurring-bills user)
)

(define-read-only (get-total-recurring-bills)
    (var-get recurring-counter)
)

(define-map expense-disputes {bill-id: uint, expense-index: uint} {
    disputer: principal,
    reason: (string-ascii 200),
    created-at: uint,
    votes-approve: uint,
    votes-reject: uint,
    resolved: bool,
    approved: bool
})

(define-map dispute-votes {bill-id: uint, expense-index: uint, voter: principal} bool)

(define-private (has-unresolved-disputes (bill-id uint))
    (let (
        (expenses (default-to (list) (map-get? bill-expenses bill-id)))
        (result (fold check-dispute-status expenses {bill-id: bill-id, index: u0, has-dispute: false}))
    )
        (get has-dispute result)
    )
)

(define-private (check-dispute-status 
    (expense {payer: principal, amount: uint, description: (string-ascii 200)})
    (acc {bill-id: uint, index: uint, has-dispute: bool}))
    (let (
        (current-dispute (map-get? expense-disputes {bill-id: (get bill-id acc), expense-index: (get index acc)}))
    )
        {
            bill-id: (get bill-id acc),
            index: (+ (get index acc) u1),
            has-dispute: (or (get has-dispute acc) 
                (match current-dispute dispute-data (and (not (get resolved dispute-data)) true) false))
        }
    )
)

(define-public (dispute-expense (bill-id uint) (expense-index uint) (reason (string-ascii 200)))
    (let (
        (bill-data (unwrap! (map-get? bills bill-id) ERR-BILL-NOT-FOUND))
        (disputer tx-sender)
        (current-height stacks-block-height)
    )
        (asserts! (is-participant bill-id disputer) ERR-PARTICIPANT-NOT-FOUND)
        (asserts! (not (get settled bill-data)) ERR-BILL-ALREADY-SETTLED)
        (asserts! (is-none (map-get? expense-disputes {bill-id: bill-id, expense-index: expense-index})) ERR-DISPUTE-EXISTS)
        
        (map-set expense-disputes {bill-id: bill-id, expense-index: expense-index} {
            disputer: disputer,
            reason: reason,
            created-at: current-height,
            votes-approve: u0,
            votes-reject: u0,
            resolved: false,
            approved: false
        })
        (ok true)
    )
)

(define-public (vote-on-dispute (bill-id uint) (expense-index uint) (approve bool))
    (let (
        (dispute-data (unwrap! (map-get? expense-disputes {bill-id: bill-id, expense-index: expense-index}) ERR-DISPUTE-NOT-FOUND))
        (voter tx-sender)
        (bill-data (unwrap! (map-get? bills bill-id) ERR-BILL-NOT-FOUND))
        (participant-count (len (get participants bill-data)))
    )
        (asserts! (is-participant bill-id voter) ERR-PARTICIPANT-NOT-FOUND)
        (asserts! (not (get resolved dispute-data)) ERR-DISPUTE-NOT-FOUND)
        (asserts! (is-none (map-get? dispute-votes {bill-id: bill-id, expense-index: expense-index, voter: voter})) ERR-ALREADY-VOTED)
        
        (let (
            (new-approve (if approve (+ (get votes-approve dispute-data) u1) (get votes-approve dispute-data)))
            (new-reject (if (not approve) (+ (get votes-reject dispute-data) u1) (get votes-reject dispute-data)))
            (majority (/ participant-count u2))
        )
            (map-set dispute-votes {bill-id: bill-id, expense-index: expense-index, voter: voter} approve)
            
            (if (> new-approve majority)
                (map-set expense-disputes {bill-id: bill-id, expense-index: expense-index}
                    (merge dispute-data {votes-approve: new-approve, resolved: true, approved: true}))
                (if (> new-reject majority)
                    (map-set expense-disputes {bill-id: bill-id, expense-index: expense-index}
                        (merge dispute-data {votes-reject: new-reject, resolved: true, approved: false}))
                    (map-set expense-disputes {bill-id: bill-id, expense-index: expense-index}
                        (merge dispute-data {votes-approve: new-approve, votes-reject: new-reject}))
                )
            )
            (ok true)
        )
    )
)