// Synthetic JASS driver for offline_multi_probe.j — never run in Warcraft.
// Tests: two independent fields, shared-cap isolation, overflow,
// clock boundaries, ref replacement, round-robin order, cleanup idempotency.
function W5M_Driver takes nothing returns integer
    local integer errors=0
    call W5M_Reset()

    // --- Test 1: two fields independent PASS ------------------------------
    if not W5M_AddField() then
        set errors=errors+1
    endif
    if not W5M_AddField() then
        set errors=errors+1
    endif
    // field 0 = A, field 1 = B
    if not W5M_Start(0,true,101,102,103,1,1,1) then
        set errors=errors+1
    endif
    if not W5M_Start(1,true,201,202,203,1,1,1) then
        set errors=errors+1
    endif
    // A: W1/W2 pass
    if not W5M_Begin(0,101,102,103,1,1,1,100.00,5000.00,5000.00,0.00) then
        set errors=errors+1
    endif
    if not W5M_End(0,101,102,103,1,1,1,100.00,5000.00,5000.00,3.00) then
        set errors=errors+1
    endif
    if not W5M_Begin(0,101,102,103,1,1,1,100.00,5000.00,5000.00,3.125) then
        set errors=errors+1
    endif
    if not W5M_End(0,101,102,103,1,1,1,100.00,5000.00,5000.00,6.125) then
        set errors=errors+1
    endif
    if W5M_fieldPhase[0]!= 5 then
        set errors=errors+1
    endif
    // B: W1/W2 pass
    if not W5M_Begin(1,201,202,203,1,1,1,100.00,5000.00,5000.00,0.00) then
        set errors=errors+1
    endif
    if not W5M_End(1,201,202,203,1,1,1,100.00,5000.00,5000.00,3.00) then
        set errors=errors+1
    endif
    if not W5M_Begin(1,201,202,203,1,1,1,100.00,5000.00,5000.00,3.125) then
        set errors=errors+1
    endif
    if not W5M_End(1,201,202,203,1,1,1,100.00,5000.00,5000.00,6.125) then
        set errors=errors+1
    endif
    if W5M_fieldPhase[1]!= 5 then
        set errors=errors+1
    endif
    if not W5M_Clean(0) then
        set errors=errors+1
    endif
    if not W5M_Clean(1) then
        set errors=errors+1
    endif
    // second clean must return false (idempotent)
    if W5M_Clean(0) then
        set errors=errors+1
    endif
    if W5M_Clean(1) then
        set errors=errors+1
    endif

    // --- Test 2: overflow isolation ---------------------------------------
    call W5M_Reset()
    if not W5M_AddField() then
        set errors=errors+1
    endif
    if not W5M_AddField() then
        set errors=errors+1
    endif
    if not W5M_Start(0,true,101,102,103,1,1,1) then
        set errors=errors+1
    endif
    if not W5M_Start(1,true,201,202,203,1,1,1) then
        set errors=errors+1
    endif
    // A: batch of 17 with cap 16 -> overflow
    if not W5M_Begin(0,101,102,103,1,1,1,100.00,5000.00,5000.00,0.00) then
        set errors=errors+1
    endif
    call W5M_Events(0,0,-1,17,0.10)  // 17 > cap 16 -> overflow
    if W5M_fieldPhase[0]!= 7 then
        set errors=errors+1
    endif
    if W5M_overflow[0]!= 1 then
        set errors=errors+1
    endif
    // B unaffected: batch of 3 fits
    if not W5M_Begin(1,201,202,203,1,1,1,100.00,5000.00,5000.00,0.20) then
        set errors=errors+1
    endif
    call W5M_Events(1,0,-1,3,0.30)
    if W5M_fieldPhase[1]!= 6 then
        set errors=errors+1
    endif
    if W5M_overflow[1]!= 0 then
        set errors=errors+1
    endif

    // --- Test 3: clock boundaries -----------------------------------------
    call W5M_Reset()
    if not W5M_AddField() then
        set errors=errors+1
    endif
    if not W5M_Start(0,true,101,102,103,1,1,1) then
        set errors=errors+1
    endif
    if not W5M_Begin(0,101,102,103,1,1,1,100.00,5000.00,5000.00,0.00) then
        set errors=errors+1
    endif
    // short window: 2.99 < 3.00
    if W5M_End(0,101,102,103,1,1,1,100.00,5000.00,5000.00,2.99) then
        set errors=errors+1
    endif
    if W5M_fieldPhase[0]!= 7 then
        set errors=errors+1
    endif
    call W5M_Reset()
    if not W5M_AddField() then
        set errors=errors+1
    endif
    if not W5M_Start(0,true,101,102,103,1,1,1) then
        set errors=errors+1
    endif
    if not W5M_Begin(0,101,102,103,1,1,1,100.00,5000.00,5000.00,0.00) then
        set errors=errors+1
    endif
    if not W5M_End(0,101,102,103,1,1,1,100.00,5000.00,5000.00,3.00) then
        set errors=errors+1
    endif
    if not W5M_Begin(0,101,102,103,1,1,1,100.00,5000.00,5000.00,3.125) then
        set errors=errors+1
    endif
    // late window: 6.38 - 3.125 = 3.255 > 3.25
    if W5M_End(0,101,102,103,1,1,1,100.00,5000.00,5000.00,6.38) then
        set errors=errors+1
    endif
    if W5M_fieldPhase[0]!= 7 then
        set errors=errors+1
    endif

    // --- Test 4: ref replacement ------------------------------------------
    call W5M_Reset()
    if not W5M_AddField() then
        set errors=errors+1
    endif
    if not W5M_Start(0,true,101,102,103,1,1,1) then
        set errors=errors+1
    endif
    if not W5M_Begin(0,101,102,103,1,1,1,100.00,5000.00,5000.00,0.00) then
        set errors=errors+1
    endif
    // replaced gen for role 2 (c=999, gc=2)
    if W5M_End(0,101,102,999,1,1,2,100.00,5000.00,5000.00,3.00) then
        set errors=errors+1
    endif
    if W5M_fieldPhase[0]!= 7 then
        set errors=errors+1
    endif

    // --- Test 5: round-robin order ----------------------------------------
    call W5M_Reset()
    if not W5M_AddField() then
        set errors=errors+1
    endif
    if not W5M_AddField() then
        set errors=errors+1
    endif
    if W5M_NextOrder()!= 0 then
        set errors=errors+1
    endif
    call W5M_AdvanceOrder()
    if W5M_NextOrder()!= 1 then
        set errors=errors+1
    endif
    call W5M_AdvanceOrder()
    if W5M_NextOrder()!= 0 then
        set errors=errors+1
    endif

    // --- Test 6: abort/timeout --------------------------------------------
    call W5M_Reset()
    if not W5M_AddField() then
        set errors=errors+1
    endif
    if not W5M_Start(0,true,101,102,103,1,1,1) then
        set errors=errors+1
    endif
    call W5M_Abort(0)
    if W5M_fieldPhase[0]!= 8 then
        set errors=errors+1
    endif
    call W5M_Reset()
    if not W5M_AddField() then
        set errors=errors+1
    endif
    if not W5M_Start(0,true,101,102,103,1,1,1) then
        set errors=errors+1
    endif
    call W5M_Timeout(0)
    if W5M_fieldPhase[0]!= 7 then
        set errors=errors+1
    endif

    return errors
endfunction
