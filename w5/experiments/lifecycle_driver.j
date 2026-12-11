// FRESH QA SESSION ONLY. No timers; invoke W5T_Driver once manually.
// Prints 0 failed assertions if this toy runs as expected; not W5 validation.
globals
    integer W5D_failures = 0
endglobals
function W5D_Assert takes boolean condition returns nothing
    if not condition then
        set W5D_failures = W5D_failures + 1
    endif
endfunction
function W5T_Driver takes nothing returns nothing
    local integer a = W5T_Open()
    local integer b = W5T_Open()
    local integer ga = W5T_gen[a]
    local integer gb = W5T_gen[b]
    local integer i = 0
    local boolean ok
    call W5D_Assert(a == 0 and b == 1)
    call W5D_Assert(W5T_Begin(a, ga, 1))
    call W5D_Assert(W5T_Begin(b, gb, 1))
    call W5D_Assert(W5T_Offer(a, ga, 1, 101, 1, 99))
    call W5D_Assert(not W5T_Offer(a, ga, 1, 101, 1, 99))
    call W5D_Assert(W5T_Offer(b, gb, 1, 202, 1, 0))
    call W5T_Step()
    call W5D_Assert(W5T_entries == 1 and W5T_ends == 1 and W5T_visits == 4)
    call W5D_Assert(W5T_returned == 1 and W5T_expired == 1 and W5T_reject == 1)
    call W5D_Assert(not W5T_Begin(a, ga, 1))
    call W5D_Assert(not W5T_Offer(a, ga, 1, 101, 1, 99))
    set ok = W5T_Close(a, ga)
    call W5D_Assert(ok)
    loop
        exitwhen i >= 25
        call W5T_Step()
        set i = i + 1
    endloop
    call W5D_Assert(not W5T_active[a])
    set a = W5T_Open()
    call W5D_Assert(a == 0 and W5T_gen[a] == ga + 1)
    call W5D_Assert(not W5T_Begin(a, ga, 2))
    // Simulates a stuck claim; does not demonstrate real VM abort/recovery.
    set W5T_busy = true
    set W5T_claim = true
    call W5T_Watchdog()
    call W5D_Assert(W5T_failed and not W5T_busy and W5T_unknown == 1)
    call W5D_Assert(W5T_Open() == -1)
    call DisplayTextToPlayer(Player(0), 0.00, 0.00, "W5T driver failed assertions: " + I2S(W5D_failures))
endfunction
