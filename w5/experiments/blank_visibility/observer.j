// SINGLE PLAYER QA: read-only enumeration. No units, damage or field.
globals
    integer W5B_count = 0
    trigger W5B_trigger = null
    integer W5B_runs = 0
endglobals
function W5B_Count takes nothing returns nothing
    set W5B_count = W5B_count + 1
endfunction
function W5B_Run takes nothing returns nothing
    local rect r = null
    local group g = null
    if W5B_runs >= 2 then
        call DisplayTimedTextToPlayer(Player(0), 0, 0, 45, "B LIMIT")
        return
    endif
    set W5B_runs = W5B_runs + 1
    set r = GetWorldBounds()
    set g = CreateGroup()
    if r == null or g == null then
        call DisplayTimedTextToPlayer(Player(0), 0, 0, 45, "B INCOMPLETE")
    else
        set W5B_count = 0
        call GroupEnumUnitsInRect(g, r, null)
        call ForGroup(g, function W5B_Count)
        call DisplayTimedTextToPlayer(Player(0), 0, 0, 45, "B SCAN " + I2S(W5B_runs) + " " + I2S(W5B_count))
    endif
    if g != null then
        call DestroyGroup(g)
    endif
    if r != null then
        call RemoveRect(r)
    endif
    set g = null
    set r = null
endfunction
function W5B_Install takes nothing returns nothing
    // QA ONLY: reveal terrain and remove fog globally in this singleplayer copy.
    call FogEnable(false)
    call FogMaskEnable(false)
    set W5B_trigger = CreateTrigger()
    if W5B_trigger != null then
        call TriggerRegisterPlayerChatEvent(W5B_trigger, Player(0), "-w5blank scan", true)
        call TriggerAddAction(W5B_trigger, function W5B_Run)
    else
        call DisplayTimedTextToPlayer(Player(0), 0, 0, 45, "B NO TRIGGER")
    endif
endfunction
