// QA readout for group_compare_diagnostics.j only; no triggers installed here.
// Integrator wires calls to unique QA commands or a controlled debugger.
// Read one group/event/callback per invocation, to avoid large print loops.
function W5D_Bool takes boolean flag returns string
    if flag then
        return "true"
    endif
    return "false"
endfunction

function W5D_Status takes nothing returns nothing
    local player p = Player(0)
    call DisplayTimedTextToPlayer(p,0,0,45,"W5D done/error/cancel/timeout="+W5D_Bool(W5C_done)+"/"+W5D_Bool(W5C_error)+"/"+W5D_Bool(W5C_cancel)+"/"+W5D_Bool(W5C_timeout))
    call DisplayTimedTextToPlayer(p,0,0,45,"entries/ends="+I2S(W5C_entries)+"/"+I2S(W5C_ends)+" created/removed/groups="+I2S(W5C_created)+"/"+I2S(W5C_removed)+"/"+I2S(W5C_groupsReleased))
    call DisplayTimedTextToPlayer(p,0,0,45,"old nonnull/type/id="+W5D_Bool(W5C_oldNonNullAfter)+"/"+I2S(W5C_oldTypeAfter)+"/"+I2S(W5C_oldHandleId)+" new id="+I2S(W5C_newHandleId))
    call DisplayTimedTextToPlayer(p,0,0,45,"event total/overwritten="+I2S(W5C_eventCount)+"/"+I2S(W5C_eventOverwritten)+" worker log/overwritten="+I2S(W5C_logCount)+"/"+I2S(W5C_logOverwritten))
    call DisplayTimedTextToPlayer(p,0,0,45,"move A/B, remove, recreate, finish="+R2S(W5C_AAt)+"/"+R2S(W5C_BAt)+"/"+R2S(W5C_removeAt)+"/"+R2S(W5C_newAt)+"/"+R2S(W5C_finishedAt))
    call DisplayTimedTextToPlayer(p,0,0,45,"A after XY="+R2S(W5C_AfterMoveAX)+","+R2S(W5C_AfterMoveAY)+" B="+R2S(W5C_AfterMoveBX)+","+R2S(W5C_AfterMoveBY))
    call DisplayTimedTextToPlayer(p,0,0,45,"worker/clock null="+W5D_Bool(W5C_worker==null)+"/"+W5D_Bool(W5C_clock==null))
    set p = null
endfunction

function W5D_Group takes integer f returns nothing
    local player p = Player(0)
    if f < 0 or f >= 8 then
        set p = null
        return
    endif
    call DisplayTimedTextToPlayer(p,0,0,45,"group "+I2S(f)+" enum="+I2S(W5C_enumEnter[f])+"/"+I2S(W5C_enumExit[f])+" time="+R2S(W5C_enumStartAt[f])+"/"+R2S(W5C_enumEndAt[f]))
    call DisplayTimedTextToPlayer(p,0,0,45,"A/B enum="+R2S(W5C_AXEnum[f])+","+R2S(W5C_AYEnum[f])+" / "+R2S(W5C_BXEnum[f])+","+R2S(W5C_BYEnum[f]))
    call DisplayTimedTextToPlayer(p,0,0,45,"A member enum/before/after/walk="+W5D_Bool(W5C_memberAtEnumA[f])+"/"+W5D_Bool(W5C_memberBefore[f])+"/"+W5D_Bool(W5C_memberAfter[f])+"/"+W5D_Bool(W5C_memberAfterWalk[f]))
    call DisplayTimedTextToPlayer(p,0,0,45,"B member enum/before/after/walk="+W5D_Bool(W5C_memberAtEnumB[f])+"/"+W5D_Bool(W5C_memberBeforeB[f])+"/"+W5D_Bool(W5C_memberAfterB[f])+"/"+W5D_Bool(W5C_memberAfterWalkB[f]))
    call DisplayTimedTextToPlayer(p,0,0,45,"member sample enum/before/after="+R2S(W5C_memberAtEnumAt[f])+"/"+R2S(W5C_memberBeforeAt[f])+"/"+R2S(W5C_memberAfterAt[f]))
    call DisplayTimedTextToPlayer(p,0,0,45,"V hook before/after/time="+W5D_Bool(W5C_victimBeforeHook[f])+"/"+W5D_Bool(W5C_victimAfterHook[f])+"/"+R2S(W5C_hookAt[f])+" new member="+W5D_Bool(W5C_newMemberAfter[f]))
    call DisplayTimedTextToPlayer(p,0,0,45,"First calls/null/non/cap="+I2S(W5C_firstCalls[f])+"/"+I2S(W5C_firstNull[f])+"/"+I2S(W5C_firstNonNull[f])+"/"+W5D_Bool(W5C_firstCapped[f]))
    call DisplayTimedTextToPlayer(p,0,0,45,"For enter/exit/cb/null="+I2S(W5C_forEnter[f])+"/"+I2S(W5C_forExit[f])+"/"+I2S(W5C_forCount[f])+"/"+I2S(W5C_forNull[f])+" time="+R2S(W5C_forStartAt[f])+"/"+R2S(W5C_forEndAt[f]))
    call DisplayTimedTextToPlayer(p,0,0,45,"snap count/cursor/null/non/over="+I2S(W5C_snapshotCount[f])+"/"+I2S(W5C_snapshotCursor[f])+"/"+I2S(W5C_snapshotNull[f])+"/"+I2S(W5C_snapshotNonNull[f])+"/"+W5D_Bool(W5C_snapshotOverflow[f]))
    call DisplayTimedTextToPlayer(p,0,0,45,"seen A/B/old/new/type0="+I2S(W5C_seenA[f])+"/"+I2S(W5C_seenB[f])+"/"+I2S(W5C_seenOldVictim[f])+"/"+I2S(W5C_seenNewVictim[f])+"/"+I2S(W5C_typeZero[f]))
    call DisplayTimedTextToPlayer(p,0,0,45,"A read XY/time="+R2S(W5C_readAX[f])+","+R2S(W5C_readAY[f])+"/"+R2S(W5C_readAAt[f])+" B="+R2S(W5C_readBX[f])+","+R2S(W5C_readBY[f])+"/"+R2S(W5C_readBAt[f]))
    call DisplayTimedTextToPlayer(p,0,0,45,"destroy enter/exit="+I2S(W5C_destroyEnter[f])+"/"+I2S(W5C_destroyExit[f])+" time="+R2S(W5C_destroyStartAt[f])+"/"+R2S(W5C_destroyEndAt[f])+" group null="+W5D_Bool(W5C_group[f]==null))
    set p = null
endfunction

// n is an absolute event index (starting at 0), not a ring slot.
function W5D_Event takes integer n returns nothing
    local integer slot
    local player p = Player(0)
    if n < 0 or n >= W5C_eventCount or n < W5C_eventCount-128 then
        call DisplayTimedTextToPlayer(p,0,0,45,"W5D event unavailable or overwritten")
    else
        set slot = ModuloInteger(n,128)
        call DisplayTimedTextToPlayer(p,0,0,45,"event="+I2S(n)+" t="+R2S(W5C_eventAt[slot])+" kind/group/observed/saved="+I2S(W5C_eventKind[slot])+"/"+I2S(W5C_eventGroup[slot])+"/"+I2S(W5C_eventLabel[slot])+"/"+I2S(W5C_eventSavedLabel[slot]))
    endif
    set p = null
endfunction

// n is an absolute worker callback number (starting at 1).
function W5D_Worker takes integer n returns nothing
    local integer slot
    local player p = Player(0)
    if n < 1 or n > W5C_entries or n <= W5C_entries-256 then
        call DisplayTimedTextToPlayer(p,0,0,45,"W5D worker unavailable or overwritten")
    else
        set slot = ModuloInteger(n-1,256)
        call DisplayTimedTextToPlayer(p,0,0,45,"worker="+I2S(n)+" start/end="+R2S(W5C_logStart[slot])+"/"+R2S(W5C_logEnd[slot])+" phase/group="+I2S(W5C_logPhase[slot])+"/"+I2S(W5C_logGroup[slot]))
    endif
    set p = null
endfunction

// One reference per call; only diagnostic groups 6/7 have snapshots.
function W5D_SnapshotRef takes integer f, integer i returns nothing
    local player p = Player(0)
    if f < 6 or f > 7 or i < 0 or i >= 16 then
        call DisplayTimedTextToPlayer(p,0,0,45,"W5D invalid snapshot index")
    else
        call DisplayTimedTextToPlayer(p,0,0,45,"snapshot group/index="+I2S(f)+"/"+I2S(i)+" null="+W5D_Bool(W5C_snapshot[f*16+i]==null))
    endif
    set p = null
endfunction

function W5D_OwnedRefs takes nothing returns nothing
    local player p = Player(0)
    call DisplayTimedTextToPlayer(p,0,0,45,"A/B/V/old/new null="+W5D_Bool(W5C_target[0]==null)+"/"+W5D_Bool(W5C_target[1]==null)+"/"+W5D_Bool(W5C_target[2]==null)+"/"+W5D_Bool(W5C_oldVictim==null)+"/"+W5D_Bool(W5C_newVictim==null))
    set p = null
endfunction
