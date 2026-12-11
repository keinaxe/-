// EXPERIMENTAL QA ONLY. Depends on group_compare_diagnostics.j, NOT W5.
// Compile in a disposable QA map; integrator must configure approved rawcode,
// QA_X/Y, and safe bounds, then explicitly set W5Q_enabled=true.
// Never load this wrapper against the older group_compare_probe.j.
// One short result line per chat action; no file I/O or automatic export.

globals
    boolean W5Q_enabled = false
    integer W5Q_unitRaw = 0
    real W5Q_x = 0.00
    real W5Q_y = 0.00
    real W5Q_safeMinX = 0.00
    real W5Q_safeMaxX = 0.00
    real W5Q_safeMinY = 0.00
    real W5Q_safeMaxY = 0.00
    trigger W5Q_trigger = null
endglobals

function W5Q_B takes boolean value returns string
    if value then
        return "1"
    endif
    return "0"
endfunction

function W5Q_RealIf takes boolean observed, real value returns string
    if observed then
        return R2S(value)
    endif
    return "NA"
endfunction

function W5Q_BIf takes boolean observed, boolean value returns string
    if observed then
        return W5Q_B(value)
    endif
    return "NA"
endfunction

function W5Q_IntIf takes boolean observed, integer value returns string
    if observed then
        return I2S(value)
    endif
    return "NA"
endfunction

function W5Q_Send takes string message returns nothing
    call DisplayTimedTextToPlayer(Player(0),0.00,0.00,60.00,message)
endfunction

// Digit string only; limit avoids S2I overflow and costly oversized chat inputs.
function W5Q_Digits takes string text returns boolean
    local integer i = 0
    local integer n = StringLength(text)
    local string c
    if n < 1 or n > 4 then
        return false
    endif
    loop
        exitwhen i >= n
        set c = SubString(text,i,i+1)
        if c != "0" and c != "1" and c != "2" and c != "3" and c != "4" and c != "5" and c != "6" and c != "7" and c != "8" and c != "9" then
            return false
        endif
        set i = i+1
    endloop
    return true
endfunction

// Fixed bound: callers reject input over 96 chars before extracting tokens.
function W5Q_Token takes string text, integer wanted returns string
    local integer i = 0
    local integer start = 0
    local integer index = 0
    local integer n = StringLength(text)
    loop
        exitwhen i >= n
        if SubString(text,i,i+1) == " " then
            if index == wanted then
                return SubString(text,start,i)
            endif
            set index = index+1
            set start = i+1
        endif
        set i = i+1
    endloop
    if index == wanted then
        return SubString(text,start,n)
    endif
    return ""
endfunction

// Reject empty tokens so hidden trailing arguments cannot bypass arity checks.
function W5Q_Strict takes string text returns boolean
    local integer i = 0
    local integer n = StringLength(text)
    if n < 1 or n > 96 or SubString(text,0,1) == " " or SubString(text,n-1,n) == " " then
        return false
    endif
    loop
        exitwhen i+1 >= n
        if SubString(text,i,i+2) == "  " then
            return false
        endif
        set i = i+1
    endloop
    return true
endfunction

function W5Q_SafeConfig takes nothing returns boolean
    if not W5Q_enabled or W5Q_unitRaw == 0 then
        return false
    endif
    if W5Q_safeMinX >= W5Q_safeMaxX or W5Q_safeMinY >= W5Q_safeMaxY then
        return false
    endif
    return W5Q_x-300.00 >= W5Q_safeMinX and W5Q_x+650.00 <= W5Q_safeMaxX and W5Q_y-300.00 >= W5Q_safeMinY and W5Q_y+300.00 <= W5Q_safeMaxY
endfunction

// `S` values are raw counters and flags, not a readiness or correctness claim.
function W5Q_Status takes nothing returns nothing
    call W5Q_Send("Q1|S|"+W5Q_B(W5C_done)+"|"+W5Q_B(W5C_error)+"|"+W5Q_B(W5C_cancel)+"|"+W5Q_B(W5C_timeout)+"|"+I2S(W5C_entries)+"|"+I2S(W5C_ends)+"|"+I2S(W5C_created)+"|"+I2S(W5C_removed)+"|"+I2S(W5C_groupsReleased)+"|"+I2S(W5C_eventCount)+"|"+I2S(W5C_eventOverwritten)+"|"+I2S(W5C_logCount)+"|"+I2S(W5C_logOverwritten))
endfunction

// One group, one page, one record. Pages 0..7.
function W5Q_Group takes integer f, integer page returns nothing
    local string prefix = "Q1|G|"+I2S(f)+"|"+I2S(page)+"|"
    if f < 0 or f > 7 or page < 0 or page > 7 then
        call W5Q_Send("Q1|ERR|RANGE")
    elseif not W5C_done then
        call W5Q_Send("Q1|ERR|NOT_DONE")
    elseif W5C_error or W5C_cancel or W5C_timeout then
        call W5Q_Send("Q1|ERR|INCOMPLETE")
    elseif page == 0 then
        call W5Q_Send(prefix+I2S(W5C_enumEnter[f])+"|"+I2S(W5C_enumExit[f])+"|"+I2S(W5C_destroyEnter[f])+"|"+I2S(W5C_destroyExit[f])+"|"+W5Q_B(W5C_group[f]==null))
    elseif page == 1 then
        call W5Q_Send(prefix+W5Q_B(W5C_memberAtEnumA[f])+"|"+W5Q_B(W5C_memberAtEnumB[f])+"|"+W5Q_B(W5C_memberBefore[f])+"|"+W5Q_B(W5C_memberBeforeB[f])+"|"+W5Q_B(W5C_memberAfter[f])+"|"+W5Q_B(W5C_memberAfterB[f])+"|"+W5Q_B(W5C_memberAfterWalk[f])+"|"+W5Q_B(W5C_memberAfterWalkB[f]))
    elseif page == 2 then
        if f == 0 or f == 1 or f == 4 or f == 5 then
            call W5Q_Send(prefix+I2S(W5C_firstCalls[f])+"|"+I2S(W5C_firstNull[f])+"|"+I2S(W5C_firstNonNull[f])+"|"+W5Q_B(W5C_firstCapped[f])+"|NA|NA|NA|NA")
        else
            call W5Q_Send(prefix+"NA|NA|NA|NA|"+I2S(W5C_forEnter[f])+"|"+I2S(W5C_forExit[f])+"|"+I2S(W5C_forCount[f])+"|"+I2S(W5C_forNull[f]))
        endif
    elseif page == 3 then
        if f == 6 or f == 7 then
            set prefix = prefix+I2S(W5C_snapshotCount[f])+"|"+I2S(W5C_snapshotCursor[f])+"|"+I2S(W5C_snapshotNull[f])+"|"+I2S(W5C_snapshotNonNull[f])+"|"+W5Q_B(W5C_snapshotOverflow[f])+"|"
        else
            set prefix = prefix+"NA|NA|NA|NA|NA|"
        endif
        call W5Q_Send(prefix+I2S(W5C_seenA[f])+"|"+I2S(W5C_seenB[f])+"|"+I2S(W5C_seenOldVictim[f])+"|"+I2S(W5C_seenNewVictim[f])+"|"+I2S(W5C_typeZero[f]))
    elseif page == 4 then
        call W5Q_Send(prefix+W5Q_RealIf(W5C_enumEnter[f]>0,W5C_enumStartAt[f])+"|"+W5Q_RealIf(W5C_enumExit[f]>0,W5C_enumEndAt[f])+"|"+W5Q_RealIf(W5C_enumExit[f]>0,W5C_memberAtEnumAt[f])+"|"+W5Q_RealIf(W5C_enumExit[f]>0,W5C_memberBeforeAt[f])+"|"+W5Q_RealIf(W5C_enumExit[f]>0,W5C_memberAfterAt[f])+"|"+W5Q_RealIf(W5C_forEnter[f]>0,W5C_forStartAt[f])+"|"+W5Q_RealIf(W5C_forExit[f]>0,W5C_forEndAt[f])+"|"+W5Q_RealIf(W5C_destroyEnter[f]>0,W5C_destroyStartAt[f])+"|"+W5Q_RealIf(W5C_destroyExit[f]>0,W5C_destroyEndAt[f]))
    elseif page == 5 then
        call W5Q_Send(prefix+W5Q_RealIf(W5C_enumExit[f]>0,W5C_AXEnum[f])+"|"+W5Q_RealIf(W5C_enumExit[f]>0,W5C_AYEnum[f])+"|"+W5Q_RealIf(W5C_enumExit[f]>0,W5C_BXEnum[f])+"|"+W5Q_RealIf(W5C_enumExit[f]>0,W5C_BYEnum[f])+"|"+W5Q_RealIf(W5C_readAAt[f]>0.00,W5C_readAX[f])+"|"+W5Q_RealIf(W5C_readAAt[f]>0.00,W5C_readAY[f])+"|"+W5Q_RealIf(W5C_readBAt[f]>0.00,W5C_readBX[f])+"|"+W5Q_RealIf(W5C_readBAt[f]>0.00,W5C_readBY[f]))
    elseif page == 6 then
        call W5Q_Send(prefix+W5Q_BIf(W5C_hookAt[f]>0.00,W5C_victimBeforeHook[f])+"|"+W5Q_BIf(W5C_hookAt[f]>0.00,W5C_victimAfterHook[f])+"|"+W5Q_RealIf(W5C_hookAt[f]>0.00,W5C_hookAt[f])+"|"+W5Q_BIf(W5C_newAt>=0.00,W5C_newMemberAfter[f])+"|"+W5Q_RealIf(W5C_readAAt[f]>0.00,W5C_readAAt[f])+"|"+W5Q_RealIf(W5C_readBAt[f]>0.00,W5C_readBAt[f]))
    else
        call W5Q_Send(prefix+W5Q_RealIf(W5C_AAt>=0.00,W5C_AfterMoveAX)+"|"+W5Q_RealIf(W5C_AAt>=0.00,W5C_AfterMoveAY)+"|"+W5Q_RealIf(W5C_BAt>=0.00,W5C_AfterMoveBX)+"|"+W5Q_RealIf(W5C_BAt>=0.00,W5C_AfterMoveBY)+"|"+W5Q_RealIf(W5C_AAt>=0.00,W5C_AAt)+"|"+W5Q_RealIf(W5C_BAt>=0.00,W5C_BAt)+"|"+W5Q_RealIf(W5C_removeAt>=0.00,W5C_removeAt)+"|"+W5Q_RealIf(W5C_newAt>=0.00,W5C_newAt)+"|"+W5Q_RealIf(W5C_finishedAt>=0.00,W5C_finishedAt))
    endif
endfunction

function W5Q_Config takes nothing returns nothing
    call W5Q_Send("Q1|C|"+W5Q_B(W5Q_enabled)+"|"+I2S(W5Q_unitRaw)+"|"+R2S(W5Q_x)+"|"+R2S(W5Q_y)+"|"+R2S(W5Q_safeMinX)+"|"+R2S(W5Q_safeMaxX)+"|"+R2S(W5Q_safeMinY)+"|"+R2S(W5Q_safeMaxY)+"|"+W5Q_B(W5Q_SafeConfig()))
endfunction

function W5Q_Event takes integer n returns nothing
    local integer k
    if not W5C_done then
        call W5Q_Send("Q1|ERR|NOT_DONE")
    elseif n < 0 or n >= W5C_eventCount then
        call W5Q_Send("Q1|ERR|RANGE")
    elseif n < W5C_eventCount-128 then
        call W5Q_Send("Q1|ERR|OVERWRITTEN")
    else
        set k = ModuloInteger(n,128)
        call W5Q_Send("Q1|E|"+I2S(n)+"|"+I2S(W5C_eventKind[k])+"|"+I2S(W5C_eventGroup[k])+"|"+I2S(W5C_eventLabel[k])+"|"+I2S(W5C_eventSavedLabel[k])+"|"+R2S(W5C_eventAt[k]))
    endif
endfunction

function W5Q_Worker takes integer n returns nothing
    local integer k
    if not W5C_done then
        call W5Q_Send("Q1|ERR|NOT_DONE")
    elseif n < 1 or n > W5C_entries then
        call W5Q_Send("Q1|ERR|RANGE")
    elseif n <= W5C_entries-256 then
        call W5Q_Send("Q1|ERR|OVERWRITTEN")
    else
        set k = ModuloInteger(n-1,256)
        call W5Q_Send("Q1|W|"+I2S(n)+"|"+I2S(W5C_logPhase[k])+"|"+I2S(W5C_logGroup[k])+"|"+R2S(W5C_logStart[k])+"|"+R2S(W5C_logEnd[k]))
    endif
endfunction

function W5Q_Ref takes integer f, integer i returns nothing
    if not W5C_done then
        call W5Q_Send("Q1|ERR|NOT_DONE")
    elseif (f != 6 and f != 7) or i < 0 or i >= 16 then
        call W5Q_Send("Q1|ERR|RANGE")
    else
        call W5Q_Send("Q1|R|"+I2S(f)+"|"+I2S(i)+"|"+W5Q_B(W5C_snapshot[f*16+i]==null))
    endif
endfunction

function W5Q_Meta takes nothing returns nothing
    if not W5C_done then
        call W5Q_Send("Q1|ERR|NOT_DONE")
    elseif W5C_error or W5C_cancel or W5C_timeout then
        call W5Q_Send("Q1|ERR|INCOMPLETE")
    else
        call W5Q_Send("Q1|M|"+W5Q_BIf(W5C_removeAt>=0.00,W5C_oldNonNullAfter)+"|"+W5Q_IntIf(W5C_removeAt>=0.00 and W5C_oldNonNullAfter,W5C_oldTypeAfter)+"|"+W5Q_IntIf(W5C_removeAt>=0.00,W5C_oldHandleId)+"|"+W5Q_IntIf(W5C_newAt>=0.00,W5C_newHandleId))
    endif
endfunction

function W5Q_Owned takes nothing returns nothing
    if not W5C_done then
        call W5Q_Send("Q1|ERR|NOT_DONE")
    else
        call W5Q_Send("Q1|O|"+W5Q_B(W5C_target[0]==null)+"|"+W5Q_B(W5C_target[1]==null)+"|"+W5Q_B(W5C_target[2]==null)+"|"+W5Q_B(W5C_oldVictim==null)+"|"+W5Q_B(W5C_newVictim==null)+"|"+W5Q_B(W5C_worker==null)+"|"+W5Q_B(W5C_clock==null))
    endif
endfunction

// Prefix syntax, exactly one ASCII space between tokens:
// -w5q1 cfg | status | meta | owned | cancel
// -w5q1 run ORDER MOVE REMOVE RECREATE  (all one digit, allowed 0/1,0/1,0/1/2,0/1)
// -w5q1 g FIELD PAGE | event INDEX | worker INDEX | ref FIELD INDEX
function W5Q_Chat takes nothing returns nothing
    local string s = GetEventPlayerChatString()
    local string action
    local string a
    local string b
    local string c
    local string d
    local integer x
    local integer y
    local integer z
    local integer w
    local boolean started
    if not W5Q_Strict(s) or W5Q_Token(s,0) != "-w5q1" then
        call W5Q_Send("Q1|ERR|SYNTAX")
        return
    endif
    set action = W5Q_Token(s,1)
    set a = W5Q_Token(s,2)
    set b = W5Q_Token(s,3)
    set c = W5Q_Token(s,4)
    set d = W5Q_Token(s,5)
    if action == "cfg" and a == "" then
        call W5Q_Config()
    elseif action == "status" and a == "" then
        call W5Q_Status()
    elseif action == "meta" and a == "" then
        call W5Q_Meta()
    elseif action == "owned" and a == "" then
        call W5Q_Owned()
    elseif action == "cancel" and a == "" then
        if not W5C_started or W5C_done then
            call W5Q_Send("Q1|ERR|NOT_RUNNING")
        else
            call W5C_Cancel()
            call W5Q_Send("Q1|CANCEL|1")
        endif
    elseif action == "run" then
        if not W5Q_Digits(a) or not W5Q_Digits(b) or not W5Q_Digits(c) or not W5Q_Digits(d) or W5Q_Token(s,6) != "" or StringLength(a) != 1 or StringLength(b) != 1 or StringLength(c) != 1 or StringLength(d) != 1 then
            call W5Q_Send("Q1|ERR|SYNTAX")
        else
            set x = S2I(a)
            set y = S2I(b)
            set z = S2I(c)
            set w = S2I(d)
            if x > 1 or y > 1 or z > 2 or w > 1 then
                call W5Q_Send("Q1|ERR|RANGE")
            elseif W5C_started then
                call W5Q_Send("Q1|ERR|ALREADY_STARTED")
            elseif not W5Q_SafeConfig() then
                call W5Q_Send("Q1|ERR|CONFIG")
            else
                set started = W5C_Start(W5Q_unitRaw,W5Q_x,W5Q_y,x,y,z,w==1)
                call W5Q_Send("Q1|RUN|"+W5Q_B(started)+"|"+I2S(x)+"|"+I2S(y)+"|"+I2S(z)+"|"+I2S(w))
            endif
        endif
    elseif action == "g" or action == "ref" then
        if not W5Q_Digits(a) or not W5Q_Digits(b) or c != "" then
            call W5Q_Send("Q1|ERR|SYNTAX")
        elseif action == "g" then
            call W5Q_Group(S2I(a),S2I(b))
        else
            call W5Q_Ref(S2I(a),S2I(b))
        endif
    elseif action == "event" or action == "worker" then
        if not W5Q_Digits(a) or b != "" then
            call W5Q_Send("Q1|ERR|SYNTAX")
        elseif action == "event" then
            call W5Q_Event(S2I(a))
        else
            call W5Q_Worker(S2I(a))
        endif
    else
        call W5Q_Send("Q1|ERR|SYNTAX")
    endif
endfunction

// Call once from test-only initialization. This trigger persists until uninstall.
function W5Q_Install takes nothing returns nothing
    if W5Q_trigger == null then
        set W5Q_trigger = CreateTrigger()
        call TriggerRegisterPlayerChatEvent(W5Q_trigger,Player(0),"-w5q1 ",false)
        call TriggerAddAction(W5Q_trigger,function W5Q_Chat)
    endif
endfunction

function W5Q_Uninstall takes nothing returns nothing
    if W5Q_trigger != null then
        call DestroyTrigger(W5Q_trigger)
        set W5Q_trigger = null
    endif
endfunction
