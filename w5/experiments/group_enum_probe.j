// ISOLATED QA ONLY. Not W5; no damage or pull. One run per fresh session.
// Caller supplies approved test-unit rawcode and safe in-bounds QA coordinates.
// This stand creates only 3 paused artificial test units, then deletes them.
// Two independent groups; no assumptions about GroupEnum membership/order.
// GroupEnumUnitsInRange and DestroyGroup are indivisible natives of unknown cost.
// No automatic recovery if the VM terminates a callback before it returns.

globals
    timer W5E_worker = null
    timer W5E_clock = null
    unit array W5E_target
    unit W5E_victimSaved = null
    group array W5E_group
    integer array W5E_gstate
    integer array W5E_enumEnter
    integer array W5E_enumExit
    integer array W5E_destroyEnter
    integer array W5E_destroyExit
    integer array W5E_extract
    integer array W5E_nullExit
    boolean array W5E_capped
    real array W5E_enumBeginAt
    real array W5E_enumReturnAt
    real array W5E_destroyBeginAt
    real array W5E_destroyReturnAt
    real array W5E_AXEnum
    real array W5E_AYEnum
    real array W5E_BXEnum
    real array W5E_BYEnum
    real array W5E_AXRead
    real array W5E_AYRead
    real array W5E_BXRead
    real array W5E_BYRead
    real array W5E_AReadAt
    real array W5E_BReadAt
    boolean array W5E_seenA
    boolean array W5E_seenB
    boolean array W5E_seenVictim
    integer array W5E_removedHandleObserved
    // Ring holds last 256 callbacks; each record has start/end/phase/group mask.
    real array W5E_logStart
    real array W5E_logEnd
    integer array W5E_logPhase
    integer array W5E_logGroups
    integer W5E_logOverwritten = 0
    integer W5E_logCount = 0
    integer W5E_entries = 0
    integer W5E_ends = 0
    integer W5E_phase = 0
    integer W5E_index = 0
    integer W5E_cursor = 0
    integer W5E_unitRaw = 0
    integer W5E_createCount = 0
    integer W5E_removeCount = 0
    integer W5E_firstCalls = 0
    integer W5E_removeFromGroupCalls = 0
    integer W5E_nullHandles = 0
    integer W5E_releaseGroups = 0
    real W5E_x = 0.00
    real W5E_y = 0.00
    real W5E_AMovedAt = -1.00
    real W5E_BMovedAt = -1.00
    real W5E_victimRemovedAt = -1.00
    real W5E_AXAfter = 0.00
    real W5E_AYAfter = 0.00
    real W5E_BXAfter = 0.00
    real W5E_BYAfter = 0.00
    real W5E_finishedAt = -1.00
    real W5E_firstExtractAt = -1.00
    boolean W5E_removeVictim = false
    boolean W5E_cancel = false
    boolean W5E_timedOut = false
    boolean W5E_busy = false
    boolean W5E_started = false
    boolean W5E_done = false
    boolean W5E_error = false
    boolean W5E_visit0 = false
    boolean W5E_visit1 = false
endglobals

function W5E_ClockTimeout takes nothing returns nothing
    set W5E_timedOut = true
    set W5E_cancel = true
endfunction

function W5E_ValidUnit takes unit u returns boolean
    if u == null then
        return false
    endif
    return GetUnitTypeId(u) != 0
endfunction

function W5E_RequestCancel takes nothing returns nothing
    set W5E_cancel = true
endfunction

// A per-visit bound, not a wall time or native-operation bound.
function W5E_Visit takes integer f returns nothing
    local unit u
    local real now
    if f == 0 then
        set W5E_visit0 = true
    else
        set W5E_visit1 = true
    endif
    if W5E_gstate[f] == 1 then
        if W5E_extract[f] >= 128 then
            set W5E_capped[f] = true
            set W5E_gstate[f] = 2
        else
            set W5E_firstCalls = W5E_firstCalls + 1
            set u = FirstOfGroup(W5E_group[f])
            if u == null then
                set W5E_nullExit[f] = W5E_nullExit[f] + 1
                set W5E_gstate[f] = 2
            else
                call GroupRemoveUnit(W5E_group[f], u)
                set W5E_removeFromGroupCalls = W5E_removeFromGroupCalls + 1
                set W5E_extract[f] = W5E_extract[f] + 1
                set now = TimerGetElapsed(W5E_clock)
                if W5E_firstExtractAt < 0.00 then
                    set W5E_firstExtractAt = now
                endif
                if u == W5E_victimSaved then
                    set W5E_seenVictim[f] = true
                endif
                if GetUnitTypeId(u) == 0 then
                    set W5E_removedHandleObserved[f] = W5E_removedHandleObserved[f] + 1
                elseif u == W5E_target[0] then
                    set W5E_seenA[f] = true
                    set W5E_AXRead[f] = GetUnitX(u)
                    set W5E_AYRead[f] = GetUnitY(u)
                    set W5E_AReadAt[f] = now
                elseif u == W5E_target[1] then
                    set W5E_seenB[f] = true
                    set W5E_BXRead[f] = GetUnitX(u)
                    set W5E_BYRead[f] = GetUnitY(u)
                    set W5E_BReadAt[f] = now
                endif
            endif
        endif
    elseif W5E_gstate[f] == 2 then
        set W5E_destroyEnter[f] = W5E_destroyEnter[f] + 1
        set W5E_destroyBeginAt[f] = TimerGetElapsed(W5E_clock)
        call DestroyGroup(W5E_group[f])
        set W5E_destroyReturnAt[f] = TimerGetElapsed(W5E_clock)
        set W5E_destroyExit[f] = W5E_destroyExit[f] + 1
        set W5E_group[f] = null
        set W5E_gstate[f] = 3
        set W5E_releaseGroups = W5E_releaseGroups + 1
    endif
    set u = null
endfunction

function W5E_Tick takes nothing returns nothing
    local integer record
    local integer n
    local integer f
    local real px
    if W5E_busy then
        return
    endif
    set W5E_busy = true
    set W5E_entries = W5E_entries + 1
    set record = ModuloInteger(W5E_entries-1, 256)
    if W5E_logCount >= 256 then
        set W5E_logOverwritten = W5E_logOverwritten + 1
    else
        set W5E_logCount = W5E_logCount + 1
    endif
    set W5E_logStart[record] = TimerGetElapsed(W5E_clock)
    set W5E_logPhase[record] = W5E_phase
    set W5E_logGroups[record] = 0
    set W5E_visit0 = false
    set W5E_visit1 = false
    if TimerGetElapsed(W5E_clock) >= 20.00 then
        set W5E_timedOut = true
        set W5E_cancel = true
    endif
    // Cancel destroys any existing group incrementally, then removes test units.
    if (W5E_phase == 1 or W5E_phase == 2) and (not W5E_ValidUnit(W5E_target[0]) or not W5E_ValidUnit(W5E_target[1])) then
        set W5E_error = true
        set W5E_cancel = true
    endif
    if W5E_cancel and W5E_phase < 4 then
        set W5E_phase = 4
        set W5E_index = 0
    endif
    if W5E_phase == 0 then
        // One owned unit creation per callback. Labels 0=A, 1=B, 2=victim.
        if W5E_index == 0 then
            set px = W5E_x + 100.00
        elseif W5E_index == 1 then
            set px = W5E_x + 600.00
        else
            set px = W5E_x - 100.00
        endif
        set W5E_target[W5E_index] = CreateUnit(Player(PLAYER_NEUTRAL_PASSIVE), W5E_unitRaw, px, W5E_y, 0.00)
        if W5E_target[W5E_index] == null then
            set W5E_error = true
            set W5E_cancel = true
        else
            set W5E_createCount = W5E_createCount + 1
            if W5E_index == 2 then
                set W5E_victimSaved = W5E_target[2]
            endif
            call PauseUnit(W5E_target[W5E_index], true)
            call SetUnitInvulnerable(W5E_target[W5E_index], true)
            set W5E_index = W5E_index + 1
            if W5E_index >= 3 then
                set W5E_index = 0
                set W5E_phase = 1
            endif
        endif
    elseif W5E_phase == 1 then
        // One group created and one indivisible enum per callback.
        set f = W5E_index
        if f == 0 then
            set W5E_visit0 = true
        else
            set W5E_visit1 = true
        endif
        set W5E_group[f] = CreateGroup()
        if W5E_group[f] == null then
            set W5E_error = true
            set W5E_cancel = true
        else
            set W5E_gstate[f] = 1
            set W5E_enumEnter[f] = W5E_enumEnter[f] + 1
            set W5E_enumBeginAt[f] = TimerGetElapsed(W5E_clock)
            call GroupEnumUnitsInRange(W5E_group[f], W5E_x + 30.00*I2R(f), W5E_y, 300.00, null)
            set W5E_enumReturnAt[f] = TimerGetElapsed(W5E_clock)
            set W5E_enumExit[f] = W5E_enumExit[f] + 1
            set W5E_AXEnum[f] = GetUnitX(W5E_target[0])
            set W5E_AYEnum[f] = GetUnitY(W5E_target[0])
            set W5E_BXEnum[f] = GetUnitX(W5E_target[1])
            set W5E_BYEnum[f] = GetUnitY(W5E_target[1])
            set W5E_index = W5E_index + 1
            if W5E_index >= 2 then
                set W5E_index = 0
                set W5E_phase = 2
            endif
        endif
    elseif W5E_phase == 2 then
        // These moves touch only QA-created units, before any extraction.
        if W5E_index == 0 then
            call SetUnitX(W5E_target[0], W5E_x + 650.00)
            call SetUnitY(W5E_target[0], W5E_y)
            set W5E_AXAfter = GetUnitX(W5E_target[0])
            set W5E_AYAfter = GetUnitY(W5E_target[0])
            set W5E_AMovedAt = TimerGetElapsed(W5E_clock)
        elseif W5E_index == 1 then
            call SetUnitX(W5E_target[1], W5E_x + 50.00)
            call SetUnitY(W5E_target[1], W5E_y)
            set W5E_BXAfter = GetUnitX(W5E_target[1])
            set W5E_BYAfter = GetUnitY(W5E_target[1])
            set W5E_BMovedAt = TimerGetElapsed(W5E_clock)
        elseif W5E_removeVictim and W5E_ValidUnit(W5E_target[2]) then
            call RemoveUnit(W5E_target[2])
            set W5E_target[2] = null
            set W5E_removeCount = W5E_removeCount + 1
            set W5E_victimRemovedAt = TimerGetElapsed(W5E_clock)
        endif
        set W5E_index = W5E_index + 1
        if W5E_index >= 3 then
            set W5E_phase = 3
        endif
    elseif W5E_phase == 3 then
        // Four total visits, round-robin over the two independent groups.
        set n = 0
        loop
            exitwhen n >= 4
            set f = W5E_cursor
            set W5E_cursor = ModuloInteger(W5E_cursor+1, 2)
            call W5E_Visit(f)
            set n = n + 1
        endloop
        if W5E_gstate[0] == 3 and W5E_gstate[1] == 3 then
            set W5E_index = 0
            set W5E_phase = 5
        endif
    elseif W5E_phase == 4 then
        // On cancellation do not enumerate; destroy one existing group/visit.
        set f = W5E_index
        if W5E_gstate[f] == 1 then
            set W5E_gstate[f] = 2
        endif
        call W5E_Visit(f)
        set W5E_index = W5E_index + 1
        if W5E_index >= 2 then
            set W5E_index = 0
            set W5E_phase = 5
        endif
    elseif W5E_phase == 5 then
        // Release at most one owned test unit per callback.
        if W5E_ValidUnit(W5E_target[W5E_index]) then
            call RemoveUnit(W5E_target[W5E_index])
            set W5E_removeCount = W5E_removeCount + 1
        endif
        set W5E_target[W5E_index] = null
        set W5E_index = W5E_index + 1
        if W5E_index >= 3 then
            set W5E_phase = 6
        endif
    endif
    if W5E_visit0 then
        set W5E_logGroups[record] = W5E_logGroups[record] + 1
    endif
    if W5E_visit1 then
        set W5E_logGroups[record] = W5E_logGroups[record] + 2
    endif
    set W5E_logEnd[record] = TimerGetElapsed(W5E_clock)
    set W5E_ends = W5E_ends + 1
    set W5E_busy = false
    if W5E_phase == 6 then
        set W5E_finishedAt = TimerGetElapsed(W5E_clock)
        set W5E_victimSaved = null
        set W5E_done = true
        call PauseTimer(W5E_worker)
        call DestroyTimer(W5E_worker)
        set W5E_worker = null
        call PauseTimer(W5E_clock)
        call DestroyTimer(W5E_clock)
        set W5E_clock = null
    endif
endfunction

// rawcode must be a valid, approved artificial test unit; x+650 must be safe.
function W5E_Start takes integer rawcode, real x, real y, boolean removeVictim returns boolean
    if W5E_started or rawcode == 0 then
        return false
    endif
    set W5E_started = true
    set W5E_unitRaw = rawcode
    set W5E_x = x
    set W5E_y = y
    set W5E_removeVictim = removeVictim
    set W5E_clock = CreateTimer()
    set W5E_worker = CreateTimer()
    call TimerStart(W5E_clock, 30.00, false, function W5E_ClockTimeout)
    call TimerStart(W5E_worker, 0.05, true, function W5E_Tick)
    return true
endfunction
