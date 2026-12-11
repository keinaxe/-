// ISOLATED QA PROBE ONLY, NOT W5; not wired into a map, does not move or damage.
// Proposed for 1.26 common.j; NOT checked by pjass in this environment.
// 4 fixed slots x 8 queued records, up to 8 distinct pairs per pulse.
// "Work" = one slot visit, not a bound on native cost or elapsed time.
// Target IDs and their generations are supplied externally, not unit handles.
// Expiry discards are artificial QA semantics, not an approved game policy.

globals
    integer array W5T_gen
    boolean array W5T_active
    boolean array W5T_closing
    integer array W5T_cleanup
    boolean array W5T_pulse
    integer array W5T_seenId
    integer array W5T_seenGen
    integer array W5T_seenCount
    integer array W5T_head
    integer array W5T_count
    integer array W5T_target
    integer array W5T_targetGen
    integer array W5T_deadline
    integer W5T_cursor = 0
    integer W5T_clock = 0
    integer W5T_visits = 0
    integer W5T_entries = 0
    integer W5T_ends = 0
    integer W5T_returned = 0
    integer W5T_expired = 0
    integer W5T_reject = 0
    integer W5T_unknown = 0
    integer W5T_drain = 0
    boolean W5T_busy = false
    boolean W5T_claim = false
    boolean W5T_failed = false
    timer W5T_worker = null
    timer W5T_watch = null
endglobals

function W5T_Valid takes integer f, integer generation returns boolean
    if f < 0 or f >= 4 then
        return false
    endif
    return W5T_active[f] and not W5T_closing[f] and W5T_gen[f] == generation
endfunction

// Bounded four-slot search. Generations never wrap; exhausted slots stay unused.
function W5T_Open takes nothing returns integer
    local integer f = 0
    if W5T_failed then
        return -1
    endif
    loop
        exitwhen f >= 4
        if not W5T_active[f] and W5T_gen[f] < 2147483646 then
            set W5T_gen[f] = W5T_gen[f] + 1
            set W5T_active[f] = true
            set W5T_closing[f] = false
            set W5T_cleanup[f] = 0
            set W5T_head[f] = 0
            set W5T_count[f] = 0
            return f
        endif
        set f = f + 1
    endloop
    return -1
endfunction

// Each pulse number is admitted once per field generation, including after drain.
function W5T_Begin takes integer f, integer generation, integer pulseNo returns boolean
    local integer k
    if not W5T_Valid(f, generation) or W5T_failed or pulseNo < 1 or pulseNo > 3 then
        return false
    endif
    set k = f * 3 + pulseNo - 1
    if W5T_pulse[k] then
        return false
    endif
    set W5T_pulse[k] = true
    return true
endfunction

// Synchronous bounded scan: <= 8 comparisons. Producer and native costs excluded.
// deadline uses logical worker ticks, not wall-clock seconds.
function W5T_Offer takes integer f, integer generation, integer pulseNo, integer ident, integer targetGeneration, integer deadline returns boolean
    local integer pk
    local integer base
    local integer i = 0
    local integer q
    if not W5T_Valid(f, generation) or W5T_failed or pulseNo < 1 or pulseNo > 3 or ident <= 0 or targetGeneration <= 0 then
        set W5T_reject = W5T_reject + 1
        return false
    endif
    set pk = f * 3 + pulseNo - 1
    if not W5T_pulse[pk] or W5T_count[f] >= 8 or W5T_seenCount[pk] >= 8 then
        set W5T_reject = W5T_reject + 1
        return false
    endif
    set base = pk * 8
    loop
        exitwhen i >= W5T_seenCount[pk]
        if W5T_seenId[base+i] == ident and W5T_seenGen[base+i] == targetGeneration then
            set W5T_reject = W5T_reject + 1
            return false
        endif
        set i = i + 1
    endloop
    set W5T_seenId[base+i] = ident
    set W5T_seenGen[base+i] = targetGeneration
    set W5T_seenCount[pk] = i + 1
    set q = f * 8 + ModuloInteger(W5T_head[f] + W5T_count[f], 8)
    set W5T_target[q] = ident
    set W5T_targetGen[q] = targetGeneration
    set W5T_deadline[q] = deadline
    set W5T_count[f] = W5T_count[f] + 1
    return true
endfunction

function W5T_Close takes integer f, integer generation returns boolean
    if not W5T_Valid(f, generation) then
        return false
    endif
    set W5T_closing[f] = true
    set W5T_cleanup[f] = 0
    return true
endfunction

function W5T_Step takes nothing returns nothing
    local integer n = 0
    local integer f
    local integer q
    local integer k
    if W5T_busy then
        return
    endif
    set W5T_busy = true
    set W5T_entries = W5T_entries + 1
    set W5T_clock = W5T_clock + 1
    loop
        exitwhen n >= 4
        set f = W5T_cursor
        set W5T_cursor = ModuloInteger(W5T_cursor + 1, 4)
        set W5T_visits = W5T_visits + 1
        if W5T_active[f] then
            if W5T_closing[f] then
                if W5T_count[f] > 0 then
                    set q = f * 8 + W5T_head[f]
                    set W5T_target[q] = 0
                    set W5T_targetGen[q] = 0
                    set W5T_deadline[q] = 0
                    set W5T_head[f] = ModuloInteger(W5T_head[f] + 1, 8)
                    set W5T_count[f] = W5T_count[f] - 1
                    set W5T_drain = W5T_drain + 1
                elseif W5T_cleanup[f] < 24 then
                    set k = f * 24 + W5T_cleanup[f]
                    set W5T_seenId[k] = 0
                    set W5T_seenGen[k] = 0
                    set W5T_cleanup[f] = W5T_cleanup[f] + 1
                else
                    set k = f * 3
                    set W5T_pulse[k] = false
                    set W5T_pulse[k+1] = false
                    set W5T_pulse[k+2] = false
                    set W5T_seenCount[k] = 0
                    set W5T_seenCount[k+1] = 0
                    set W5T_seenCount[k+2] = 0
                    set W5T_active[f] = false
                    set W5T_closing[f] = false
                endif
            elseif W5T_count[f] > 0 then
                set q = f * 8 + W5T_head[f]
                set W5T_head[f] = ModuloInteger(W5T_head[f] + 1, 8)
                set W5T_count[f] = W5T_count[f] - 1
                if W5T_deadline[q] < W5T_clock then
                    set W5T_expired = W5T_expired + 1
                else
                    // Simulated action only; there is NO external call here.
                    set W5T_claim = true
                    set W5T_returned = W5T_returned + 1
                    set W5T_claim = false
                endif
                set W5T_target[q] = 0
                set W5T_targetGen[q] = 0
                set W5T_deadline[q] = 0
            endif
        endif
        set n = n + 1
    endloop
    set W5T_ends = W5T_ends + 1
    set W5T_busy = false
endfunction

// Fail-stop recovery experiment; single-threaded timer ordering/latency not proven.
// Global abort and staged cleanup; it does not restart the affected field.
function W5T_Watchdog takes nothing returns nothing
    local integer f = 0
    if W5T_busy then
        set W5T_failed = true
        if W5T_claim then
            set W5T_unknown = W5T_unknown + 1
        endif
        set W5T_claim = false
        set W5T_busy = false
        loop
            exitwhen f >= 4
            if W5T_active[f] then
                set W5T_closing[f] = true
                set W5T_cleanup[f] = 0
            endif
            set f = f + 1
        endloop
    endif
endfunction

// Never start timers and manual driver simultaneously.
function W5T_StartTimers takes nothing returns nothing
    if W5T_worker == null and W5T_watch == null then
        set W5T_worker = CreateTimer()
        set W5T_watch = CreateTimer()
        call TimerStart(W5T_worker, 0.05, true, function W5T_Step)
        call TimerStart(W5T_watch, 0.20, true, function W5T_Watchdog)
    endif
endfunction

// Call only after all slots have finished staged cleanup; not a reset operation.
function W5T_StopTimers takes nothing returns nothing
    if W5T_worker != null then
        call PauseTimer(W5T_worker)
        call DestroyTimer(W5T_worker)
        set W5T_worker = null
    endif
    if W5T_watch != null then
        call PauseTimer(W5T_watch)
        call DestroyTimer(W5T_watch)
        set W5T_watch = null
    endif
endfunction
