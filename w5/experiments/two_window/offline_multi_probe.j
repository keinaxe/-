// OFFLINE JASS SKETCH ONLY — multi-field shared-quota; never controls the game.
// No units, events, timers, map hooks, or damage. Inputs are synthetic integers/reals.
// ids are not engine handles. Supports up to 4 fields with a shared log cap.
// All per-field/per-role data uses flat indexing: idx = field*3 + role.
globals
    integer W5M_fieldCount=0
    integer array W5M_fieldPhase     // per field: 0 idle 1 setup 2 w1 3 gap 4 w2 5 pass 6 fail 7 incomplete 8 abort
    integer array W5M_fieldReason
    integer array W5M_fieldCap       // shared log cap per field
    boolean array W5M_fieldCleaned
    real  array W5M_fieldStarted
    real  array W5M_fieldLast
    integer array W5M_fieldIds   // flat: [field*3+role]
    integer array W5M_fieldGen   // flat: [field*3+role]
    real  array W5M_fieldBefore  // flat: [field*3+role]
    real  array W5M_fieldAfter   // flat: [field*3+role]
    boolean array W5M_fieldChanged
    integer array W5M_fieldEvents // flat: [field*3+role]
    integer array W5M_early
    integer array W5M_gap
    integer array W5M_overflow
    integer array W5M_unknownTarget
    integer array W5M_unknownSource
    integer array W5M_lastTarget
    integer array W5M_lastSource
    // Round-robin service order (indices into fields, -1 = empty)
    integer array W5M_order
    integer W5M_orderLen=0
endglobals

// ---------- helpers ----------

function W5M_Idx takes integer field, integer role returns integer
    return field*3+role
endfunction

function W5M_ValidRefs takes integer field, integer a, integer b, integer c, integer ga, integer gb, integer gc, real ha, real hb, real hc returns boolean
    local integer i0
    local integer i1
    local integer i2
    set i0=W5M_Idx(field,0)
    set i1=W5M_Idx(field,1)
    set i2=W5M_Idx(field,2)
    return a==W5M_fieldIds[i0] and b==W5M_fieldIds[i1] and c==W5M_fieldIds[i2] and ga==W5M_fieldGen[i0] and gb==W5M_fieldGen[i1] and gc==W5M_fieldGen[i2] and ha>0.405 and hb>0.405 and hc>0.405
endfunction

// ---------- lifecycle ----------

function W5M_Reset takes nothing returns nothing
    local integer f=0
    local integer r=0
    set W5M_fieldCount=0
    set W5M_orderLen=0
    loop
        exitwhen f>=8
        set W5M_order[f]=-1
        set f=f+1
    endloop
    loop
        exitwhen f>=4
        set W5M_fieldPhase[f]=0
        set W5M_fieldReason[f]=0
        set W5M_fieldCap[f]=16
        set W5M_fieldCleaned[f]=false
        set W5M_fieldStarted[f]=0.00
        set W5M_fieldLast[f]=0.00
        set W5M_early[f]=0
        set W5M_gap[f]=0
        set W5M_overflow[f]=0
        set W5M_unknownTarget[f]=0
        set W5M_unknownSource[f]=0
        set W5M_lastTarget[f]=-1
        set W5M_lastSource[f]=-1
        set r=0
        loop
            exitwhen r>=3
            set W5M_fieldIds[W5M_Idx(f,r)]=0
            set W5M_fieldGen[W5M_Idx(f,r)]=0
            set W5M_fieldBefore[W5M_Idx(f,r)]=0.00
            set W5M_fieldAfter[W5M_Idx(f,r)]=0.00
            set W5M_fieldChanged[W5M_Idx(f,r)]=false
            set W5M_fieldEvents[W5M_Idx(f,r)]=0
            set r=r+1
        endloop
        set f=f+1
    endloop
endfunction

function W5M_AddField takes nothing returns boolean
    local integer f=0
    loop
        exitwhen f>=4
        if W5M_fieldPhase[f]==0 and W5M_fieldCount<4 then
            set W5M_fieldCount=W5M_fieldCount+1
            set W5M_order[W5M_orderLen]=f
            set W5M_orderLen=W5M_orderLen+1
            return true
        endif
        set f=f+1
    endloop
    return false
endfunction

function W5M_RemoveField takes integer field returns boolean
    local integer i=0
    local integer found=0
    if field<0 or field>=4 or W5M_fieldPhase[field]==0 then
        return false
    endif
    if W5M_fieldPhase[field]<5 then
        return false
    endif
    set W5M_fieldCleaned[field]=true
    // remove from order
    set found=0
    set i=0
    loop
        exitwhen i>=W5M_orderLen or found!=0
        if W5M_order[i]==field then
            set W5M_order[i]=-1
            set found=1
        endif
        set i=i+1
    endloop
    if found!=0 then
        set i=0
        loop
            exitwhen i>=W5M_orderLen-1
            set W5M_order[i]=W5M_order[i+1]
            set i=i+1
        endloop
        set W5M_orderLen=W5M_orderLen-1
        set W5M_order[W5M_orderLen]=-1
    endif
    set W5M_fieldCount=W5M_fieldCount-1
    return true
endfunction

function W5M_Start takes integer field, boolean preflight, integer a, integer b, integer c, integer ga, integer gb, integer gc returns boolean
    if field<0 or field>=4 then
        return false
    endif
    if W5M_fieldPhase[field]!=0 then
        return false
    endif
    if not preflight or a<=0 or b<=0 or c<=0 or a==b or a==c or b==c or ga<0 or gb<0 or gc<0 then
        set W5M_fieldPhase[field]=7
        set W5M_fieldReason[field]=1
        return false
    endif
    set W5M_fieldIds[W5M_Idx(field,0)]=a
    set W5M_fieldIds[W5M_Idx(field,1)]=b
    set W5M_fieldIds[W5M_Idx(field,2)]=c
    set W5M_fieldGen[W5M_Idx(field,0)]=ga
    set W5M_fieldGen[W5M_Idx(field,1)]=gb
    set W5M_fieldGen[W5M_Idx(field,2)]=gc
    set W5M_fieldPhase[field]=1
    return true
endfunction

function W5M_Begin takes integer field, integer a, integer b, integer c, integer ga, integer gb, integer gc, real ha, real hb, real hc, real at returns boolean
    local integer base=0
    local integer i0=W5M_Idx(field,0)
    local integer i1=W5M_Idx(field,1)
    local integer i2=W5M_Idx(field,2)
    if field<0 or field>=4 then
        return false
    endif
    if W5M_fieldPhase[field]!=1 and W5M_fieldPhase[field]!=3 then
        return false
    endif
    if at<W5M_fieldLast[field] or not W5M_ValidRefs(field,a,b,c,ga,gb,gc,ha,hb,hc) then
        set W5M_fieldPhase[field]=7
        set W5M_fieldReason[field]=2
        return false
    endif
    if W5M_fieldPhase[field]==3 then
        if at-W5M_fieldLast[field]>0.25 then
            set W5M_fieldPhase[field]=7
            set W5M_fieldReason[field]=10
            return false
        endif
        if ha!=W5M_fieldAfter[i0] or hb!=W5M_fieldAfter[i1] or hc!=W5M_fieldAfter[i2] then
            set W5M_fieldPhase[field]=6
            set W5M_fieldReason[field]=3
            return false
        endif
        set base=3
    endif
    set W5M_fieldBefore[W5M_Idx(field,0)]=ha
    set W5M_fieldBefore[W5M_Idx(field,1)]=hb
    set W5M_fieldBefore[W5M_Idx(field,2)]=hc
    set W5M_fieldStarted[field]=at
    set W5M_fieldLast[field]=at
    if base==0 then
        set W5M_fieldPhase[field]=2
    else
        set W5M_fieldPhase[field]=4
    endif
    return true
endfunction

function W5M_Events takes integer field, integer role, integer source, integer count, real at returns nothing
    local integer base=0
    local integer ridx=W5M_Idx(field,role)
    local boolean truncated=false
    if field<0 or field>=4 then
        return
    endif
    if W5M_fieldPhase[field]!=1 and W5M_fieldPhase[field]!=2 and W5M_fieldPhase[field]!=3 and W5M_fieldPhase[field]!=4 then
        return
    endif
    if at<W5M_fieldLast[field] or count<=0 or role < -1 or role > 2 or source < -1 or source > 3 then
        set W5M_fieldPhase[field]=7
        set W5M_fieldReason[field]=4
        return
    endif
    if W5M_fieldCap[field]!=16 then
        set W5M_fieldPhase[field]=7
        set W5M_fieldReason[field]=4
        return
    endif
    if count>W5M_fieldCap[field] then
        set W5M_overflow[field]=count-W5M_fieldCap[field]
        set count=W5M_fieldCap[field]
        set truncated=true
    endif
    set W5M_fieldLast[field]=at
    set W5M_lastTarget[field]=role
    set W5M_lastSource[field]=source
    if role==-1 then
        set W5M_unknownTarget[field]=W5M_unknownTarget[field]+count
    endif
    if source==-1 or source==3 then
        set W5M_unknownSource[field]=W5M_unknownSource[field]+count
    endif
    if W5M_fieldPhase[field]==1 then
        set W5M_early[field]=W5M_early[field]+count
    elseif W5M_fieldPhase[field]==3 then
        set W5M_gap[field]=W5M_gap[field]+count
    elseif role>=0 and role<3 then
        if W5M_fieldPhase[field]==4 then
            set base=3
        endif
        set W5M_fieldEvents[W5M_Idx(field,base+role)]=W5M_fieldEvents[W5M_Idx(field,base+role)]+count
    endif
    if truncated then
        set W5M_fieldPhase[field]=7
        set W5M_fieldReason[field]=5
    else
        set W5M_fieldPhase[field]=6
        set W5M_fieldReason[field]=6
    endif
endfunction

function W5M_End takes integer field, integer a, integer b, integer c, integer ga, integer gb, integer gc, real ha, real hb, real hc, real at returns boolean
    local integer base=0
    local integer i0=W5M_Idx(field,0)
    local integer i1=W5M_Idx(field,1)
    local integer i2=W5M_Idx(field,2)
    if field<0 or field>=4 then
        return false
    endif
    if W5M_fieldPhase[field]!=2 and W5M_fieldPhase[field]!=4 then
        return false
    endif
    if W5M_fieldPhase[field]==4 then
        set base=3
    endif
    if at<W5M_fieldLast[field] or at-W5M_fieldStarted[field]<3.00 or at-W5M_fieldStarted[field]>3.25 or not W5M_ValidRefs(field,a,b,c,ga,gb,gc,ha,hb,hc) then
        set W5M_fieldPhase[field]=7
        set W5M_fieldReason[field]=7
        return false
    endif
    set W5M_fieldLast[field]=at
    set W5M_fieldAfter[i0]=ha
    set W5M_fieldAfter[i1]=hb
    set W5M_fieldAfter[i2]=hc
    set W5M_fieldChanged[i0]=W5M_fieldBefore[i0]!=ha
    set W5M_fieldChanged[i1]=W5M_fieldBefore[i1]!=hb
    set W5M_fieldChanged[i2]=W5M_fieldBefore[i2]!=hc
    if W5M_fieldChanged[i0] or W5M_fieldChanged[i1] or W5M_fieldChanged[i2] then
        set W5M_fieldPhase[field]=6
        set W5M_fieldReason[field]=8
        return false
    endif
    if base==0 then
        set W5M_fieldPhase[field]=3
    else
        set W5M_fieldPhase[field]=5
    endif
    return true
endfunction

function W5M_Timeout takes integer field returns nothing
    if field>=0 and field<4 and W5M_fieldPhase[field]<5 then
        set W5M_fieldPhase[field]=7
        set W5M_fieldReason[field]=9
    endif
endfunction

function W5M_Abort takes integer field returns nothing
    if field>=0 and field<4 and W5M_fieldPhase[field]>0 and W5M_fieldPhase[field]<5 then
        set W5M_fieldPhase[field]=8
    endif
endfunction

function W5M_Clean takes integer field returns boolean
    if field<0 or field>=4 or W5M_fieldPhase[field]<5 or W5M_fieldCleaned[field] then
        return false
    endif
    set W5M_fieldCleaned[field]=true
    return true
endfunction

// Round-robin: return index of next field to service, or -1 if none.
function W5M_NextOrder takes nothing returns integer
    if W5M_orderLen<=0 then
        return -1
    endif
    return W5M_order[0]
endfunction

// Advance round-robin: move current head to tail.
function W5M_AdvanceOrder takes nothing returns nothing
    local integer first=0
    local integer i=0
    if W5M_orderLen<=0 then
        return
    endif
    set first=W5M_order[0]
    loop
        exitwhen i>=W5M_orderLen-1
        set W5M_order[i]=W5M_order[i+1]
        set i=i+1
    endloop
    set W5M_order[W5M_orderLen-1]=first
endfunction
