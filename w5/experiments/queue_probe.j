// EXPERIMENT ONLY: scheduler probe, NOT W5. Do not integrate in a map.
// Requires common.j / Warcraft III 1.26 natives. No Blz-natives.
// Up to 16 permanent slots, 64 pre-admitted unit handles per slot.
// Manual admission ONLY: no enumeration, no damage, no movement, no collisions.
// No duplicate/epoch tracking, no field expiry, no watchdog: NOT at-most-once W5.

globals
    timer TVW5P_timer = null
    unit array TVW5P_units
    integer array TVW5P_head
    integer array TVW5P_count
    boolean array TVW5P_cancelled
    integer TVW5P_fields = 0
    integer TVW5P_cursor = 0
    integer TVW5P_entries = 0
    integer TVW5P_ends = 0
    integer TVW5P_admissions = 0
    integer TVW5P_rejected = 0
    integer TVW5P_probes = 0
    integer TVW5P_drained = 0
    boolean TVW5P_busy = false
endglobals

// Slots are never recycled by this toy. Returns -1 after 16 registrations.
function TVW5P_NewField takes nothing returns integer
    local integer f = TVW5P_fields
    if f >= 16 then
        return -1
    endif
    set TVW5P_fields = f + 1
    return f
endfunction

// Pre-admission source controls time/membership. Does not reject duplicates.
function TVW5P_Offer takes integer f, unit target returns boolean
    local integer p
    if f < 0 or f >= TVW5P_fields or target == null then
        return false
    endif
    if TVW5P_cancelled[f] or TVW5P_count[f] >= 64 then
        set TVW5P_rejected = TVW5P_rejected + 1
        return false
    endif
    set p = f * 64 + ModuloInteger(TVW5P_head[f] + TVW5P_count[f], 64)
    set TVW5P_units[p] = target
    set TVW5P_count[f] = TVW5P_count[f] + 1
    set TVW5P_admissions = TVW5P_admissions + 1
    return true
endfunction

// Cancellation merely marks. The scheduler releases one unit per visit.
function TVW5P_Cancel takes integer f returns nothing
    if f >= 0 and f < TVW5P_fields then
        set TVW5P_cancelled[f] = true
    endif
endfunction

function TVW5P_Tick takes nothing returns nothing
    local integer n = 0
    local integer f
    local integer p
    local unit target
    if TVW5P_busy then
        return
    endif
    set TVW5P_busy = true
    set TVW5P_entries = TVW5P_entries + 1
    loop
        exitwhen n >= 16 or TVW5P_fields == 0
        set f = TVW5P_cursor
        set TVW5P_cursor = ModuloInteger(TVW5P_cursor + 1, TVW5P_fields)
        if TVW5P_count[f] > 0 then
            set p = f * 64 + TVW5P_head[f]
            set target = TVW5P_units[p]
            set TVW5P_units[p] = null
            set TVW5P_head[f] = ModuloInteger(TVW5P_head[f] + 1, 64)
            set TVW5P_count[f] = TVW5P_count[f] - 1
            if TVW5P_cancelled[f] then
                set TVW5P_drained = TVW5P_drained + 1
            else
                // Deliberately no side-effect on target; just a local probe count.
                set TVW5P_probes = TVW5P_probes + 1
            endif
        endif
        set n = n + 1
    endloop
    set TVW5P_ends = TVW5P_ends + 1
    set TVW5P_busy = false
    set target = null
endfunction

function TVW5P_Start takes nothing returns nothing
    if TVW5P_timer == null then
        set TVW5P_timer = CreateTimer()
        call TimerStart(TVW5P_timer, 0.05, true, function TVW5P_Tick)
    endif
endfunction

// Only use after all admitted references have drained. No reset/restart contract.
function TVW5P_StopTimerOnly takes nothing returns nothing
    if TVW5P_timer != null then
        call PauseTimer(TVW5P_timer)
        call DestroyTimer(TVW5P_timer)
        set TVW5P_timer = null
    endif
endfunction
