// DIAGNOSTIC VARIANT of f4f42b8; NOT independently pjass-checked or game-tested.
// Do not load together with group_compare_probe.j (duplicate symbols).
// GROUP COMPARISON QA ONLY, NOT W5. ONE RUN PER FRESH GAME SESSION.
// No combat damage, no W5 pull. Never run in an original map.
// 8 independently enumerated groups (two per method), <= 3+1 owned QA units.
// GroupEnumUnitsInRange, ForGroup and DestroyGroup are indivisible native calls;
// ForGroup callback count/time is NOT bounded by the worker timer quota.
// All record generations are QA labels, not a map unit-indexer.

globals
    timer W5C_clock = null
    timer W5C_worker = null
    unit array W5C_target
    unit W5C_oldVictim = null
    unit W5C_newVictim = null
    group array W5C_group
    unit array W5C_snapshot
    integer array W5C_snapshotLabel
    integer array W5C_snapshotCount
    integer array W5C_snapshotCursor
    integer array W5C_snapshotNull
    integer array W5C_snapshotNonNull
    boolean array W5C_snapshotOverflow
    integer array W5C_enumEnter
    integer array W5C_enumExit
    real array W5C_enumStartAt
    real array W5C_enumEndAt
    boolean array W5C_memberAtEnumA
    boolean array W5C_memberAtEnumB
    real array W5C_memberAtEnumAt
    boolean array W5C_memberBeforeB
    boolean array W5C_memberAfterB
    boolean array W5C_memberAfterWalkB
    boolean array W5C_memberBefore
    boolean array W5C_memberAfter
    boolean array W5C_newMemberAfter
    boolean array W5C_memberAfterWalk
    boolean array W5C_victimBeforeHook
    boolean array W5C_victimAfterHook
    real array W5C_hookAt
    real array W5C_memberBeforeAt
    real array W5C_memberAfterAt
    integer array W5C_firstCalls
    integer array W5C_firstNull
    integer array W5C_firstNonNull
    boolean array W5C_firstCapped
    integer array W5C_forEnter
    integer array W5C_forExit
    integer array W5C_forCount
    integer array W5C_forNull
    real array W5C_forStartAt
    real array W5C_forEndAt
    integer array W5C_seenA
    integer array W5C_seenB
    integer array W5C_seenOldVictim
    integer array W5C_seenNewVictim
    integer array W5C_typeZero
    integer array W5C_destroyEnter
    integer array W5C_destroyExit
    real array W5C_destroyStartAt
    real array W5C_destroyEndAt
    real array W5C_readAX
    real array W5C_readAY
    real array W5C_readAAt
    real array W5C_readBX
    real array W5C_readBY
    real array W5C_readBAt
    real array W5C_AXEnum
    real array W5C_AYEnum
    real array W5C_BXEnum
    real array W5C_BYEnum
    // Ring of per-worker callback start/end/phase/active group; 256 entries.
    real array W5C_logStart
    real array W5C_logEnd
    integer array W5C_logPhase
    integer array W5C_logGroup
    // Limited chronological candidate events: kind 1=pre-snapshot ForGroup,
    // 2=post-removal ForGroup, 3=FirstOfGroup, 4=snapshot read.
    integer array W5C_eventKind
    integer array W5C_eventGroup
    integer array W5C_eventLabel
    integer array W5C_eventSavedLabel
    real array W5C_eventAt
    integer W5C_eventCount = 0
    integer W5C_eventOverwritten = 0
    integer W5C_logCount = 0
    integer W5C_logOverwritten = 0
    integer W5C_entries = 0
    integer W5C_ends = 0
    integer W5C_phase = 0
    integer W5C_index = 0
    integer W5C_currentGroup = -1
    integer W5C_forSlot = -1
    integer W5C_forMode = 0
    integer W5C_unitRaw = 0
    integer W5C_creationOrder = 0
    integer W5C_moveMode = 0
    integer W5C_removeMode = 0
    integer W5C_created = 0
    integer W5C_removed = 0
    integer W5C_groupsReleased = 0
    integer W5C_oldHandleId = 0
    integer W5C_newHandleId = 0
    integer W5C_oldTypeAfter = 0
    integer W5C_cleanupSlot = 0
    integer W5C_cleanupIndex = 0
    real W5C_x = 0.00
    real W5C_y = 0.00
    real W5C_AfterMoveAX = 0.00
    real W5C_AfterMoveAY = 0.00
    real W5C_AfterMoveBX = 0.00
    real W5C_AfterMoveBY = 0.00
    real W5C_AAt = -1.00
    real W5C_BAt = -1.00
    real W5C_removeAt = -1.00
    real W5C_newAt = -1.00
    real W5C_finishedAt = -1.00
    boolean W5C_oldNonNullAfter = false
    boolean W5C_recreate = false
    boolean W5C_busy = false
    boolean W5C_started = false
    boolean W5C_done = false
    boolean W5C_cancel = false
    boolean W5C_timeout = false
    boolean W5C_error = false
endglobals

function W5C_Valid takes unit u returns boolean
    if u == null then
        return false
    endif
    return GetUnitTypeId(u) != 0
endfunction

function W5C_ClockTimeout takes nothing returns nothing
    set W5C_timeout = true
    set W5C_cancel = true
endfunction

function W5C_Cancel takes nothing returns nothing
    set W5C_cancel = true
endfunction

// Limited event ring; label -1=null, 0=other, 1=A, 2=B, 3=old V, 4=new V.
function W5C_Record takes integer f, unit u, integer kind returns nothing
    local integer p = ModuloInteger(W5C_eventCount,128)
    local integer label = 0
    if W5C_eventCount >= 128 then
        set W5C_eventOverwritten = W5C_eventOverwritten+1
    endif
    if u == null then
        set label = -1
    elseif u == W5C_target[0] then
        set label = 1
    elseif u == W5C_target[1] then
        set label = 2
    elseif u == W5C_oldVictim then
        set label = 3
    elseif u == W5C_newVictim and W5C_newVictim != null then
        set label = 4
    endif
    set W5C_eventKind[p] = kind
    set W5C_eventGroup[p] = f
    set W5C_eventLabel[p] = label
    set W5C_eventSavedLabel[p] = -1
    set W5C_eventAt[p] = TimerGetElapsed(W5C_clock)
    set W5C_eventCount = W5C_eventCount+1
endfunction

// One record per observed candidate. Never changes group membership.
function W5C_Observe takes integer f, unit u returns nothing
    if u == null then
        return
    endif
    if u == W5C_target[0] then
        set W5C_seenA[f] = W5C_seenA[f] + 1
        if W5C_Valid(u) then
            set W5C_readAX[f] = GetUnitX(u)
            set W5C_readAY[f] = GetUnitY(u)
            set W5C_readAAt[f] = TimerGetElapsed(W5C_clock)
        endif
    endif
    if u == W5C_target[1] then
        set W5C_seenB[f] = W5C_seenB[f] + 1
        if W5C_Valid(u) then
            set W5C_readBX[f] = GetUnitX(u)
            set W5C_readBY[f] = GetUnitY(u)
            set W5C_readBAt[f] = TimerGetElapsed(W5C_clock)
        endif
    endif
    if u == W5C_oldVictim then
        set W5C_seenOldVictim[f] = W5C_seenOldVictim[f] + 1
    endif
    if u == W5C_newVictim and W5C_newVictim != null then
        set W5C_seenNewVictim[f] = W5C_seenNewVictim[f] + 1
    endif
    if GetUnitTypeId(u) == 0 then
        set W5C_typeZero[f] = W5C_typeZero[f] + 1
    endif
endfunction

// ForGroup calls this synchronously on tested engine assumptions only; if it
// doesn't, globals/measurements are invalid. No way here to stop native traversal.
function W5C_ForCallback takes nothing returns nothing
    local unit u = GetEnumUnit()
    local integer f = W5C_forSlot
    local integer p
    local integer label = 0
    set W5C_forCount[f] = W5C_forCount[f] + 1
    call W5C_Record(f,u,W5C_forMode)
    if u == null then
        set W5C_forNull[f] = W5C_forNull[f] + 1
    elseif W5C_forMode == 1 then
        if W5C_snapshotCount[f] < 16 then
            set p = f*16 + W5C_snapshotCount[f]
            if u == W5C_target[0] then
                set label = 1
            elseif u == W5C_target[1] then
                set label = 2
            elseif u == W5C_oldVictim then
                set label = 3
            endif
            set W5C_snapshot[p] = u
            set W5C_snapshotLabel[p] = label
            set W5C_snapshotCount[f] = W5C_snapshotCount[f] + 1
        else
            set W5C_snapshotOverflow[f] = true
        endif
    else
        call W5C_Observe(f, u)
    endif
    set u = null
endfunction

function W5C_RunFor takes integer f, integer mode returns nothing
    set W5C_forSlot = f
    set W5C_forMode = mode
    set W5C_forEnter[f] = W5C_forEnter[f] + 1
    set W5C_forStartAt[f] = TimerGetElapsed(W5C_clock)
    call ForGroup(W5C_group[f], function W5C_ForCallback)
    set W5C_forEndAt[f] = TimerGetElapsed(W5C_clock)
    set W5C_forExit[f] = W5C_forExit[f] + 1
    set W5C_forSlot = -1
    set W5C_forMode = 0
endfunction

function W5C_MoveOne takes integer label returns nothing
    if label == 0 then
        call SetUnitX(W5C_target[0], W5C_x+650.00)
        call SetUnitY(W5C_target[0], W5C_y)
        set W5C_AfterMoveAX = GetUnitX(W5C_target[0])
        set W5C_AfterMoveAY = GetUnitY(W5C_target[0])
        set W5C_AAt = TimerGetElapsed(W5C_clock)
    else
        call SetUnitX(W5C_target[1], W5C_x+50.00)
        call SetUnitY(W5C_target[1], W5C_y)
        set W5C_AfterMoveBX = GetUnitX(W5C_target[1])
        set W5C_AfterMoveBY = GetUnitY(W5C_target[1])
        set W5C_BAt = TimerGetElapsed(W5C_clock)
    endif
endfunction

function W5C_RemoveVictim takes nothing returns nothing
    if W5C_Valid(W5C_target[2]) then
        set W5C_oldHandleId = GetHandleId(W5C_target[2])
        call RemoveUnit(W5C_target[2])
        set W5C_target[2] = null
        set W5C_removed = W5C_removed + 1
        set W5C_removeAt = TimerGetElapsed(W5C_clock)
        set W5C_oldNonNullAfter = W5C_oldVictim != null
        if W5C_oldNonNullAfter then
            set W5C_oldTypeAfter = GetUnitTypeId(W5C_oldVictim)
        endif
    else
        set W5C_error = true
        set W5C_cancel = true
    endif
endfunction

function W5C_Tick takes nothing returns nothing
    local integer record
    local integer f
    local integer label
    local integer p
    local real px
    local unit u
    if W5C_busy then
        return
    endif
    set W5C_busy = true
    set W5C_entries = W5C_entries + 1
    set record = ModuloInteger(W5C_entries-1,256)
    if W5C_logCount < 256 then
        set W5C_logCount = W5C_logCount+1
    else
        set W5C_logOverwritten = W5C_logOverwritten+1
    endif
    set W5C_logStart[record] = TimerGetElapsed(W5C_clock)
    set W5C_logPhase[record] = W5C_phase
    set W5C_currentGroup = -1
    if TimerGetElapsed(W5C_clock) >= 25.00 then
        set W5C_timeout = true
        set W5C_cancel = true
    endif
    if W5C_phase > 0 and W5C_phase < 13 and (not W5C_Valid(W5C_target[0]) or not W5C_Valid(W5C_target[1])) then
        set W5C_error = true
        set W5C_cancel = true
    endif
    if W5C_cancel and W5C_phase < 13 then
        set W5C_phase = 13
        set W5C_index = 0
    endif
    if W5C_phase == 0 then
        // Alternate A/B/V and V/B/A creation order, always one unit/callback.
        if W5C_creationOrder == 0 then
            set label = W5C_index
        else
            set label = 2-W5C_index
        endif
        if label == 0 then
            set px = W5C_x+100.00
        elseif label == 1 then
            set px = W5C_x+600.00
        else
            set px = W5C_x-100.00
        endif
        set W5C_target[label] = CreateUnit(Player(PLAYER_NEUTRAL_PASSIVE),W5C_unitRaw,px,W5C_y,0.00)
        if W5C_target[label] == null then
            set W5C_error = true
            set W5C_cancel = true
        else
            call PauseUnit(W5C_target[label],true)
            call SetUnitInvulnerable(W5C_target[label],true)
            set W5C_created = W5C_created+1
            if label == 2 then
                set W5C_oldVictim = W5C_target[2]
            endif
            set W5C_index = W5C_index+1
            if W5C_index >= 3 then
                set W5C_index = 0
                set W5C_phase = 1
            endif
        endif
    elseif W5C_phase == 1 then
        // Optional moves before enumeration.
        if W5C_moveMode == 1 then
            call W5C_MoveOne(W5C_index)
            set W5C_index = W5C_index+1
        else
            set W5C_index = 2
        endif
        if W5C_index >= 2 then
            set W5C_index = 0
            set W5C_phase = 2
        endif
    elseif W5C_phase == 2 then
        // removeMode 2 means removal before group creation/enumeration.
        if W5C_removeMode == 2 then
            call W5C_RemoveVictim()
        endif
        set W5C_phase = 3
        set W5C_index = 0
    elseif W5C_phase == 3 then
        // One group enumeration per worker callback. Centers alternate 0/+30.
        set f = W5C_index
        set W5C_currentGroup = f
        set W5C_group[f] = CreateGroup()
        if W5C_group[f] == null then
            set W5C_error = true
            set W5C_cancel = true
        else
            set W5C_enumEnter[f] = W5C_enumEnter[f]+1
            set W5C_enumStartAt[f] = TimerGetElapsed(W5C_clock)
            call GroupEnumUnitsInRange(W5C_group[f],W5C_x+30.00*I2R(ModuloInteger(f,2)),W5C_y,300.00,null)
            set W5C_enumEndAt[f] = TimerGetElapsed(W5C_clock)
            set W5C_enumExit[f] = W5C_enumExit[f]+1
            set W5C_AXEnum[f] = GetUnitX(W5C_target[0])
            set W5C_AYEnum[f] = GetUnitY(W5C_target[0])
            set W5C_BXEnum[f] = GetUnitX(W5C_target[1])
            set W5C_BYEnum[f] = GetUnitY(W5C_target[1])
            // Sequential samples after enum, not an atomic engine snapshot.
            set W5C_memberAtEnumA[f] = IsUnitInGroup(W5C_target[0],W5C_group[f])
            set W5C_memberAtEnumB[f] = IsUnitInGroup(W5C_target[1],W5C_group[f])
            set W5C_memberAtEnumAt[f] = TimerGetElapsed(W5C_clock)
            set W5C_index = W5C_index+1
            if W5C_index >= 8 then
                set W5C_index = 6
                set W5C_phase = 4
            endif
        endif
    elseif W5C_phase == 4 then
        // Groups 6/7: pre-removal snapshot using atomic ForGroup; 16 slots max.
        set f = W5C_index
        set W5C_currentGroup = f
        call W5C_RunFor(f,1)
        set W5C_index = W5C_index+1
        if W5C_index >= 8 then
            set W5C_index = 0
            set W5C_phase = 5
        endif
    elseif W5C_phase == 5 then
        if W5C_moveMode == 0 then
            call W5C_MoveOne(W5C_index)
            set W5C_index = W5C_index+1
        else
            set W5C_index = 2
        endif
        if W5C_index >= 2 then
            set W5C_index = 0
            set W5C_phase = 6
        endif
    elseif W5C_phase == 6 then
        // Membership before removal (or at equivalent point for other modes).
        set f = W5C_index
        set W5C_currentGroup = f
        set W5C_memberBefore[f] = IsUnitInGroup(W5C_target[0],W5C_group[f])
        set W5C_memberBeforeB[f] = IsUnitInGroup(W5C_target[1],W5C_group[f])
        set W5C_memberBeforeAt[f] = TimerGetElapsed(W5C_clock)
        set W5C_index = W5C_index+1
        if W5C_index >= 8 then
            set W5C_index = 4
            set W5C_phase = 7
        endif
    elseif W5C_phase == 7 then
        // Only 4/5 remove V from the saved groups before RemoveUnit(V).
        set f = W5C_index
        set W5C_currentGroup = f
        if W5C_removeMode == 1 and W5C_Valid(W5C_target[2]) then
            set W5C_victimBeforeHook[f] = IsUnitInGroup(W5C_target[2],W5C_group[f])
            call GroupRemoveUnit(W5C_group[f],W5C_target[2])
            set W5C_victimAfterHook[f] = IsUnitInGroup(W5C_target[2],W5C_group[f])
            set W5C_hookAt[f] = TimerGetElapsed(W5C_clock)
        endif
        set W5C_index = W5C_index+1
        if W5C_index >= 6 then
            set W5C_phase = 8
        endif
    elseif W5C_phase == 8 then
        if W5C_removeMode == 1 then
            call W5C_RemoveVictim()
        endif
        set W5C_phase = 9
    elseif W5C_phase == 9 then
        // Optional new owned unit after deletion; ID reuse is observed, not forced.
        if W5C_recreate and W5C_removeMode != 0 then
            set W5C_newVictim = CreateUnit(Player(PLAYER_NEUTRAL_PASSIVE),W5C_unitRaw,W5C_x-100.00,W5C_y,0.00)
            if W5C_newVictim == null then
                set W5C_error = true
                set W5C_cancel = true
            else
                call PauseUnit(W5C_newVictim,true)
                call SetUnitInvulnerable(W5C_newVictim,true)
                set W5C_created = W5C_created+1
                set W5C_newHandleId = GetHandleId(W5C_newVictim)
                set W5C_newAt = TimerGetElapsed(W5C_clock)
            endif
        endif
        set W5C_index = 0
        set W5C_phase = 10
    elseif W5C_phase == 10 then
        set f = W5C_index
        set W5C_currentGroup = f
        set W5C_memberAfter[f] = IsUnitInGroup(W5C_target[0],W5C_group[f])
        set W5C_memberAfterB[f] = IsUnitInGroup(W5C_target[1],W5C_group[f])
        if W5C_newVictim != null then
            set W5C_newMemberAfter[f] = IsUnitInGroup(W5C_newVictim,W5C_group[f])
        endif
        set W5C_memberAfterAt[f] = TimerGetElapsed(W5C_clock)
        set W5C_index = W5C_index+1
        if W5C_index >= 8 then
            set W5C_index = 0
            set W5C_phase = 11
        endif
    elseif W5C_phase == 11 then
        set f = W5C_index
        set W5C_currentGroup = f
        if f == 0 or f == 1 or f == 4 or f == 5 then
            // Bounded one FirstOfGroup per callback. Null is recorded, not trusted.
            if W5C_firstNonNull[f] >= 128 then
                set W5C_firstCapped[f] = true
                set W5C_memberAfterWalk[f] = IsUnitInGroup(W5C_target[0],W5C_group[f])
                set W5C_memberAfterWalkB[f] = IsUnitInGroup(W5C_target[1],W5C_group[f])
                set W5C_phase = 12
            else
                set W5C_firstCalls[f] = W5C_firstCalls[f]+1
                set u = FirstOfGroup(W5C_group[f])
                call W5C_Record(f,u,3)
                if u == null then
                    set W5C_firstNull[f] = W5C_firstNull[f]+1
                    set W5C_memberAfterWalk[f] = IsUnitInGroup(W5C_target[0],W5C_group[f])
                    set W5C_memberAfterWalkB[f] = IsUnitInGroup(W5C_target[1],W5C_group[f])
                    set W5C_phase = 12
                else
                    call GroupRemoveUnit(W5C_group[f],u)
                    set W5C_firstNonNull[f] = W5C_firstNonNull[f]+1
                    call W5C_Observe(f,u)
                endif
            endif
        elseif f == 2 or f == 3 then
            call W5C_RunFor(f,2)
            set W5C_memberAfterWalk[f] = IsUnitInGroup(W5C_target[0],W5C_group[f])
            set W5C_memberAfterWalkB[f] = IsUnitInGroup(W5C_target[1],W5C_group[f])
            set W5C_phase = 12
        else
            // Snapshot items remain unit references; QA labels do not validate epochs.
            if W5C_snapshotCursor[f] < W5C_snapshotCount[f] then
                set p = f*16 + W5C_snapshotCursor[f]
                set u = W5C_snapshot[p]
                call W5C_Record(f,u,4)
                set W5C_eventSavedLabel[ModuloInteger(W5C_eventCount-1,128)] = W5C_snapshotLabel[p]
                if u == null then
                    set W5C_snapshotNull[f] = W5C_snapshotNull[f]+1
                else
                    set W5C_snapshotNonNull[f] = W5C_snapshotNonNull[f]+1
                endif
                call W5C_Observe(f,u)
                set W5C_snapshot[p] = null
                set W5C_snapshotCursor[f] = W5C_snapshotCursor[f]+1
            else
                set W5C_memberAfterWalk[f] = IsUnitInGroup(W5C_target[0],W5C_group[f])
                set W5C_memberAfterWalkB[f] = IsUnitInGroup(W5C_target[1],W5C_group[f])
                set W5C_phase = 12
            endif
        endif
    elseif W5C_phase == 12 then
        set W5C_index = W5C_index+1
        if W5C_index >= 8 then
            set W5C_index = 0
            set W5C_phase = 13
        else
            set W5C_phase = 11
        endif
    elseif W5C_phase == 13 then
        // One group destruction per callback, including cancellation cleanup.
        set f = W5C_index
        set W5C_currentGroup = f
        if W5C_group[f] != null then
            set W5C_destroyEnter[f] = W5C_destroyEnter[f]+1
            set W5C_destroyStartAt[f] = TimerGetElapsed(W5C_clock)
            call DestroyGroup(W5C_group[f])
            set W5C_destroyEndAt[f] = TimerGetElapsed(W5C_clock)
            set W5C_destroyExit[f] = W5C_destroyExit[f]+1
            set W5C_group[f] = null
            set W5C_groupsReleased = W5C_groupsReleased+1
        endif
        set W5C_index = W5C_index+1
        if W5C_index >= 8 then
            set W5C_cleanupSlot = 6
            set W5C_cleanupIndex = 0
            set W5C_phase = 14
        endif
    elseif W5C_phase == 14 then
        // At most one retained snapshot reference released each callback.
        set f = W5C_cleanupSlot
        if W5C_cleanupIndex < W5C_snapshotCount[f] then
            set p = f*16+W5C_cleanupIndex
            set W5C_snapshot[p] = null
            set W5C_cleanupIndex = W5C_cleanupIndex+1
        else
            set W5C_cleanupSlot = W5C_cleanupSlot+1
            set W5C_cleanupIndex = 0
            if W5C_cleanupSlot >= 8 then
                set W5C_index = 0
                set W5C_phase = 15
            endif
        endif
    elseif W5C_phase == 15 then
        // Cleanup one owned QA unit per callback, including recreated target.
        if W5C_index < 3 then
            if W5C_Valid(W5C_target[W5C_index]) then
                call RemoveUnit(W5C_target[W5C_index])
                set W5C_removed = W5C_removed+1
            endif
            set W5C_target[W5C_index] = null
        elseif W5C_Valid(W5C_newVictim) then
            call RemoveUnit(W5C_newVictim)
            set W5C_removed = W5C_removed+1
        endif
        set W5C_index = W5C_index+1
        if W5C_index >= 4 then
            set W5C_oldVictim = null
            set W5C_newVictim = null
            set W5C_phase = 16
        endif
    endif
    set W5C_logGroup[record] = W5C_currentGroup
    set W5C_logEnd[record] = TimerGetElapsed(W5C_clock)
    set W5C_ends = W5C_ends+1
    set W5C_busy = false
    set u = null
    if W5C_phase == 16 then
        set W5C_finishedAt = TimerGetElapsed(W5C_clock)
        set W5C_done = true
        call PauseTimer(W5C_worker)
        call DestroyTimer(W5C_worker)
        set W5C_worker = null
        call PauseTimer(W5C_clock)
        call DestroyTimer(W5C_clock)
        set W5C_clock = null
    endif
endfunction

// creationOrder 0=A/B/V, 1=V/B/A; moveMode 0=after enum, 1=before;
// removeMode 0=control, 1=after enum, 2=before enum; recreate optionally.
function W5C_Start takes integer rawcode, real x, real y, integer creationOrder, integer moveMode, integer removeMode, boolean recreate returns boolean
    if W5C_started or rawcode == 0 or creationOrder < 0 or creationOrder > 1 or moveMode < 0 or moveMode > 1 or removeMode < 0 or removeMode > 2 then
        return false
    endif
    set W5C_started = true
    set W5C_unitRaw = rawcode
    set W5C_x = x
    set W5C_y = y
    set W5C_creationOrder = creationOrder
    set W5C_moveMode = moveMode
    set W5C_removeMode = removeMode
    set W5C_recreate = recreate
    set W5C_clock = CreateTimer()
    set W5C_worker = CreateTimer()
    call TimerStart(W5C_clock,30.00,false,function W5C_ClockTimeout)
    call TimerStart(W5C_worker,0.05,true,function W5C_Tick)
    return true
endfunction
