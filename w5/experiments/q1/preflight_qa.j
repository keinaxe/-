// Experimental example only; integrate before W5Q_Chat in a disposable QA copy.
// In W5Q_Chat add: if action == "preflight" and a == "" then call W5QP_Check()
// and change the original first if to elseif. Requires W5Q_B. Not production code.
// QA-only preflight: one bounded one-shot read of existing units; no unit changes.
function W5QP_Check takes nothing returns nothing
    local group g = CreateGroup()
    local unit u
    local integer count = 0
    local rect r = GetWorldBounds()
    call GroupEnumUnitsInRange(g,4000.00,2000.00,1100.00,null)
    loop
        set u = FirstOfGroup(g)
        exitwhen u == null or count >= 256
        set count = count + 1
        call GroupRemoveUnit(g,u)
    endloop
    call DisplayTimedTextToPlayer(Player(0),0.00,0.00,60.00,"Q1P count="+I2S(count)+" cap="+W5Q_B(count>=256)+" bounds="+R2S(GetRectMinX(r))+","+R2S(GetRectMaxX(r))+","+R2S(GetRectMinY(r))+","+R2S(GetRectMaxY(r)))
    call DestroyGroup(g)
    call RemoveRect(r)
    set u = null
    set g = null
    set r = null
endfunction

