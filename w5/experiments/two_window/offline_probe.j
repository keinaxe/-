// OFFLINE JASS SKETCH ONLY. No units, events, timers, map hooks, or damage.
// Inputs are synthetic integers/reals; ids are not engine handles.
globals
    integer W5O_phase=0 // 0 idle 1 setup 2 window1 3 gap 4 window2 5 pass 6 fail 7 incomplete 8 abort
    integer W5O_reason=0
    integer array W5O_ids
    integer array W5O_gen
    real array W5O_before
    real array W5O_after
    boolean array W5O_changed
    integer array W5O_events
    integer W5O_early=0
    integer W5O_gap=0
    integer W5O_overflow=0
    integer W5O_unknownSource=0
    integer W5O_unknownTarget=0
    integer W5O_lastSource=-1
    integer W5O_lastTarget=-1
    integer W5O_cap=16
    boolean W5O_cleaned=false
    real W5O_started=0.00
    real W5O_last=0.00
endglobals
function W5O_Reset takes nothing returns nothing
    // Synthetic test-driver reset only, never an in-game session restart.
    local integer i=0
    set W5O_phase=0
    set W5O_reason=0
    set W5O_early=0
    set W5O_gap=0
    set W5O_overflow=0
    set W5O_unknownSource=0
    set W5O_unknownTarget=0
    set W5O_lastSource=-1
    set W5O_lastTarget=-1
    set W5O_cap=16
    set W5O_cleaned=false
    set W5O_started=0.00
    set W5O_last=0.00
    loop
        exitwhen i>=6
        set W5O_ids[i]=0
        set W5O_gen[i]=0
        set W5O_before[i]=0.00
        set W5O_after[i]=0.00
        set W5O_changed[i]=false
        set W5O_events[i]=0
        set i=i+1
    endloop
endfunction
function W5O_Start takes boolean preflight, integer a, integer b, integer c, integer ga, integer gb, integer gc returns boolean
    if W5O_phase!=0 then
        return false
    endif
    if not preflight or a<=0 or b<=0 or c<=0 or a==b or a==c or b==c or ga<0 or gb<0 or gc<0 then
        set W5O_phase=7
        set W5O_reason=1
        return false
    endif
    set W5O_ids[0]=a
    set W5O_ids[1]=b
    set W5O_ids[2]=c
    set W5O_gen[0]=ga
    set W5O_gen[1]=gb
    set W5O_gen[2]=gc
    set W5O_phase=1
    return true
endfunction
function W5O_Valid takes integer a, integer b, integer c, integer ga, integer gb, integer gc, real ha, real hb, real hc returns boolean
    return a==W5O_ids[0] and b==W5O_ids[1] and c==W5O_ids[2] and ga==W5O_gen[0] and gb==W5O_gen[1] and gc==W5O_gen[2] and ha>0.405 and hb>0.405 and hc>0.405
endfunction
function W5O_Begin takes integer a, integer b, integer c, integer ga, integer gb, integer gc, real ha, real hb, real hc, real at returns boolean
    local integer base=0
    if W5O_phase!=1 and W5O_phase!=3 then
        return false
    endif
    if at<W5O_last or not W5O_Valid(a,b,c,ga,gb,gc,ha,hb,hc) then
        set W5O_phase=7
        set W5O_reason=2
        return false
    endif
    if W5O_phase==3 then
        // Synthetic limit only, NOT measured or approved for Warcraft.
        if at-W5O_last>0.25 then
            set W5O_phase=7
            set W5O_reason=10
            return false
        endif
        if ha!=W5O_after[0] or hb!=W5O_after[1] or hc!=W5O_after[2] then
            set W5O_phase=6
            set W5O_reason=3
            return false
        endif
        set base=3
    endif
    set W5O_before[base]=ha
    set W5O_before[base+1]=hb
    set W5O_before[base+2]=hc
    set W5O_started=at
    set W5O_last=at
    if base==0 then
        set W5O_phase=2
    else
        set W5O_phase=4
    endif
    return true
endfunction
function W5O_Events takes integer role, integer source, integer count, real at returns nothing
    local integer index=0
    local boolean truncated=false
    if W5O_phase!=1 and W5O_phase!=2 and W5O_phase!=3 and W5O_phase!=4 then
        return
    endif
    if at<W5O_last or count<=0 or role < -1 or role > 2 or source < -1 or source > 3 then
        set W5O_phase=7
        set W5O_reason=4
        return
    endif
    // The synthetic sketch only supports a fixed limit and one terminal batch.
    // Clamp before adding so an oversized positive count is never added to counters.
    if W5O_cap!=16 then
        set W5O_phase=7
        set W5O_reason=4
        return
    endif
    if count>W5O_cap then
        set W5O_overflow=count-W5O_cap
        set count=W5O_cap
        set truncated=true
    endif
    set W5O_last=at
    set W5O_lastTarget=role
    set W5O_lastSource=source
    if role==-1 then
        set W5O_unknownTarget=W5O_unknownTarget+count
    endif
    if source==-1 or source==3 then
        set W5O_unknownSource=W5O_unknownSource+count
    endif
    if W5O_phase==1 then
        set W5O_early=W5O_early+count
    elseif W5O_phase==3 then
        set W5O_gap=W5O_gap+count
    elseif role>=0 and role<3 then
        if W5O_phase==4 then
            set index=3
        endif
        set W5O_events[index+role]=W5O_events[index+role]+count
    endif
    if truncated then
        set W5O_phase=7
        set W5O_reason=5
    else
        set W5O_phase=6
        set W5O_reason=6
    endif
endfunction
function W5O_End takes integer a, integer b, integer c, integer ga, integer gb, integer gc, real ha, real hb, real hc, real at returns boolean
    local integer base=0
    if W5O_phase!=2 and W5O_phase!=4 then
        return false
    endif
    if W5O_phase==4 then
        set base=3
    endif
    if at<W5O_last or at-W5O_started<3.00 or at-W5O_started>3.25 or not W5O_Valid(a,b,c,ga,gb,gc,ha,hb,hc) then
        set W5O_phase=7
        set W5O_reason=7
        return false
    endif
    set W5O_last=at
    set W5O_after[base]=ha
    set W5O_after[base+1]=hb
    set W5O_after[base+2]=hc
    set W5O_changed[base]=W5O_before[base]!=ha
    set W5O_changed[base+1]=W5O_before[base+1]!=hb
    set W5O_changed[base+2]=W5O_before[base+2]!=hc
    if W5O_changed[base] or W5O_changed[base+1] or W5O_changed[base+2] then
        set W5O_phase=6
        set W5O_reason=8
        return false
    endif
    if base==0 then
        set W5O_phase=3
    else
        set W5O_phase=5
    endif
    return true
endfunction
function W5O_Timeout takes nothing returns nothing
    if W5O_phase<5 then
        set W5O_phase=7
        set W5O_reason=9
    endif
endfunction
function W5O_Abort takes nothing returns nothing
    if W5O_phase>0 and W5O_phase<5 then
        set W5O_phase=8
    endif
endfunction
function W5O_Clean takes nothing returns boolean
    // No engine resources exist in this sketch; tests only idempotent bookkeeping.
    if W5O_phase<5 or W5O_cleaned then
        return false
    endif
    set W5O_cleaned=true
    return true
endfunction
