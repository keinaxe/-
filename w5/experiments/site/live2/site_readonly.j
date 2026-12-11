// SINGLEPLAYER QA ONLY: temporary observer, no units or fields created.
globals
    trigger W5R_chat=null
    real W5R_x=0.00
    real W5R_y=0.00
    real W5R_best=0.00
    integer W5R_count=0
    integer W5R_eight=0
    integer W5R_nearX=0
    integer W5R_nearY=0
    integer W5R_nearType=0
    integer W5R_wave=0
    boolean W5R_done=false
    integer W5R_runs=0
endglobals
function W5R_Count takes nothing returns nothing
    local unit u=GetEnumUnit()
    local real dx=GetUnitX(u)-W5R_x
    local real dy=GetUnitY(u)-W5R_y
    local real d2=dx*dx+dy*dy
    set W5R_count=W5R_count+1
    if GetPlayerId(GetOwningPlayer(u))==8 then
        set W5R_eight=W5R_eight+1
        if W5R_eight==1 or d2<W5R_best then
            set W5R_best=d2
            set W5R_nearX=R2I(GetUnitX(u))
            set W5R_nearY=R2I(GetUnitY(u))
            set W5R_nearType=GetUnitTypeId(u)
        endif
    endif
    set u=null
endfunction
function W5R_Send takes string s returns nothing
    call DisplayTimedTextToPlayer(Player(0),0.00,0.00,40.00,s)
endfunction
function W5R_Chat takes nothing returns nothing
    local string s=GetEventPlayerChatString()
    local unit h=udg_Hero[1]
    local group g=null
    if s=="-w5site scan" then
        if W5R_runs>=2 then
            call W5R_Send("R LIMIT")
        elseif h==null or GetUnitTypeId(h)!='HT07' then
            call W5R_Send("R NO HERO")
        else
            set g=CreateGroup()
            if g==null then
                call W5R_Send("R NO GROUP")
            else
                set W5R_done=true
                set W5R_runs=W5R_runs+1
                set W5R_count=0
                set W5R_eight=0
                set W5R_best=0.00
                set W5R_nearX=0
                set W5R_nearY=0
                set W5R_nearType=0
                call W5R_Send("R S "+I2S(W5R_runs))
                set W5R_x=GetUnitX(h)-1800.00
                set W5R_y=GetUnitY(h)
                set W5R_wave=udg_WaveNumber
                call W5R_Send("R H "+I2S(R2I(GetUnitX(h)))+" "+I2S(R2I(GetUnitY(h))))
                call GroupEnumUnitsInRange(g,W5R_x,W5R_y,2400.00,null)
                call ForGroup(g,function W5R_Count)
                call DestroyGroup(g)
                set g=null
                call W5R_Send("R C "+I2S(W5R_count)+" "+I2S(W5R_eight)+" "+I2S(W5R_wave))
            endif
        endif
    elseif s=="-w5site near" then
        if not W5R_done then
            call W5R_Send("R NOT DONE")
        elseif W5R_eight==0 then
            call W5R_Send("R NO P8")
        else
            call W5R_Send("R N "+I2S(W5R_nearX)+" "+I2S(W5R_nearY))
            call W5R_Send("R T "+I2S(W5R_nearType))
        endif
    endif
    set h=null
endfunction
function W5R_Install takes nothing returns nothing
    set W5R_chat=CreateTrigger()
    call TriggerRegisterPlayerChatEvent(W5R_chat,Player(0),"-w5site ",false)
    call TriggerAddAction(W5R_chat,function W5R_Chat)
endfunction
