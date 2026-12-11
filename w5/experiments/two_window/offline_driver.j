// Synthetic driver only; calls no game API and has not been run in Warcraft.
function W5O_Driver takes nothing returns integer
    local integer errors=0
    call W5O_Reset()
    if not W5O_Start(true,1,2,3,1,1,1) then
        set errors=errors+1
    endif
    if not W5O_Begin(1,2,3,1,1,1,100.00,5000.00,5000.00,1.00) then
        set errors=errors+1
    endif
    if not W5O_End(1,2,3,1,1,1,100.00,5000.00,5000.00,4.00) then
        set errors=errors+1
    endif
    if not W5O_Begin(1,2,3,1,1,1,100.00,5000.00,5000.00,4.10) then
        set errors=errors+1
    endif
    if not W5O_End(1,2,3,1,1,1,100.00,5000.00,5000.00,7.10) or W5O_phase!=5 then
        set errors=errors+1
    endif
    call W5O_Reset()
    if not W5O_Start(true,1,2,3,1,1,1) then
        set errors=errors+1
    endif
    if not W5O_Begin(1,2,3,1,1,1,100.00,5000.00,5000.00,1.00) then
        set errors=errors+1
    endif
    if W5O_End(1,2,3,1,1,1,100.00,4999.75,5000.00,4.00) or W5O_phase!=6 then
        set errors=errors+1
    endif
    call W5O_Reset()
    if not W5O_Start(true,1,2,3,1,1,1) then
        set errors=errors+1
    endif
    call W5O_Events(1,-1,1,0.10)
    if W5O_phase!=6 or W5O_early!=1 then
        set errors=errors+1
    endif
    if not W5O_Clean() or W5O_Clean() then
        set errors=errors+1
    endif
    call W5O_Reset()
    if not W5O_Start(true,1,2,3,1,1,1) or not W5O_Begin(1,2,3,1,1,1,100.00,5000.00,5000.00,1.00) or not W5O_End(1,2,3,1,1,1,100.00,5000.00,5000.00,4.00) then
        set errors=errors+1
    endif
    if W5O_Begin(1,2,3,1,1,1,100.00,5000.00,5000.00,5.00) or W5O_phase!=7 or W5O_reason!=10 then
        set errors=errors+1
    endif
    call W5O_Reset()
    if not W5O_Start(true,1,2,3,1,1,1) then
        set errors=errors+1
    endif
    call W5O_Events(-1,3,17,0.10)
    if W5O_phase!=7 or W5O_overflow!=1 or W5O_unknownTarget!=16 or W5O_unknownSource!=16 then
        set errors=errors+1
    endif
    call W5O_Reset()
    if not W5O_Start(true,1,2,3,1,1,1) then
        set errors=errors+1
    endif
    call W5O_Events(-1,-1,2147483647,0.10)
    if W5O_phase!=7 or W5O_overflow!=2147483631 or W5O_unknownTarget!=16 or W5O_unknownSource!=16 then
        set errors=errors+1
    endif
    call W5O_Reset()
    if not W5O_Start(true,1,2,3,1,1,1) then
        set errors=errors+1
    endif
    call W5O_Abort()
    if W5O_phase!=8 or not W5O_Clean() or W5O_Clean() then
        set errors=errors+1
    endif
    return errors
endfunction
