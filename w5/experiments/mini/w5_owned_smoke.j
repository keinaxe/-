// Experimental disposable QA map ONLY; not production W5.
// Must also apply the documented tagged-target guard + accounting to TV_VoidTick.
// Existing map must provide udg_BY_Timers, udg_Hero, TV_VoidTick and timer support.
globals
    unit W5M_enemy=null
    unit W5M_ally=null
    boolean W5M_started=false
    boolean W5M_done=false
    integer W5M_count=0
    integer W5M_ticks=0
    integer W5M_calls=0
    integer W5M_near=0
    integer W5M_wave=0
    integer W5M_loss=0
    integer W5M_allyLoss=0
    integer W5M_dx=0
    integer W5M_allyDx=0
    real W5M_centerX=0.00
    real W5M_centerY=0.00
    real W5M_hp0=0.00
    real W5M_allyHp0=0.00
    trigger W5M_chat=null
endglobals

function W5M_Count takes nothing returns nothing
    set W5M_near=W5M_near+1
endfunction

function W5M_Send takes string s returns nothing
    call DisplayTimedTextToPlayer(Player(0),0.00,0.00,30.00,s)
endfunction

function W5M_Start takes nothing returns nothing
    local unit h=udg_Hero[1]
    local group g
    local rect r
    local timer t
    local integer k
    local effect fx
    local real x
    local real y
    if W5M_started then
        call W5M_Send("M ONCE")
    elseif h==null or GetUnitTypeId(h)!='HT07' or GetWidgetLife(h)<=0.405 then
        call W5M_Send("M NO HERO")
    else
        set x=GetUnitX(h)-1800.00
        set y=GetUnitY(h)
        set r=GetWorldBounds()
        if x-400.00<GetRectMinX(r) or x+400.00>GetRectMaxX(r) or y-400.00<GetRectMinY(r) or y+400.00>GetRectMaxY(r) or IsTerrainPathable(x+180.00,y,PATHING_TYPE_WALKABILITY) or IsTerrainPathable(x-180.00,y,PATHING_TYPE_WALKABILITY) then
            call W5M_Send("M BAD SITE")
        else
            set g=CreateGroup()
            set W5M_near=0
            call GroupEnumUnitsInRange(g,x,y,400.00,null)
            call ForGroup(g,function W5M_Count)
            call DestroyGroup(g)
            set g=null
            if W5M_near!=0 then
                call W5M_Send("M OCC "+I2S(W5M_near))
            else
                // tvDT is the explicitly inspected QA-only object in this exact base.
                set W5M_enemy=CreateUnit(Player(10),'tvDT',x+180.00,y,0.00)
                set W5M_ally=CreateUnit(Player(0),'tvDT',x-180.00,y,0.00)
                if W5M_enemy==null or W5M_ally==null then
                    if W5M_enemy!=null then
                        call RemoveUnit(W5M_enemy)
                    endif
                    if W5M_ally!=null then
                        call RemoveUnit(W5M_ally)
                    endif
                    set W5M_enemy=null
                    set W5M_ally=null
                    call W5M_Send("M CREATE FAIL")
                elseif not IsUnitEnemy(W5M_enemy,Player(0)) or not IsUnitAlly(W5M_ally,Player(0)) then
                    call RemoveUnit(W5M_enemy)
                    call RemoveUnit(W5M_ally)
                    set W5M_enemy=null
                    set W5M_ally=null
                    call W5M_Send("M OWNER FAIL")
                else
                    set W5M_started=true
                    call PauseUnit(W5M_enemy,true)
                    call PauseUnit(W5M_ally,true)
                    call SetUnitPathing(W5M_enemy,false)
                    call SetUnitPathing(W5M_ally,false)
                    call SetUnitX(W5M_enemy,x+180.00)
                    call SetUnitY(W5M_enemy,y)
                    call SetUnitX(W5M_ally,x-180.00)
                    call SetUnitY(W5M_ally,y)
                    set W5M_centerX=x
                    set W5M_centerY=y
                    set W5M_hp0=GetWidgetLife(W5M_enemy)
                    set W5M_allyHp0=GetWidgetLife(W5M_ally)
                    set t=CreateTimer()
                    set k=GetHandleId(t)
                    set fx=AddSpecialEffect("Abilities\\Spells\\Human\\FlameStrike\\FlameStrike1.mdl",x,y)
                    call SaveUnitHandle(udg_BY_Timers,k,0,h)
                    call SaveReal(udg_BY_Timers,k,1,x)
                    call SaveReal(udg_BY_Timers,k,2,y)
                    call SaveReal(udg_BY_Timers,k,3,120.00+0.30*I2R(GetHeroAgi(h,true)))
                    call SaveInteger(udg_BY_Timers,k,6,0)
                    call SaveEffectHandle(udg_BY_Timers,k,5,fx)
                    call SaveBoolean(udg_BY_Timers,k,78991,true)
                    call TimerStart(t,0.05,true,function TV_VoidTick)
                    call W5M_Send("M START")
                endif
            endif
        endif
        call RemoveRect(r)
    endif
    set r=null
    set t=null
    set h=null
    set fx=null
endfunction

function W5M_Chat takes nothing returns nothing
    local string s=GetEventPlayerChatString()
    if s=="-w5mini go" then
        call W5M_Start()
    elseif s=="-w5mini status" then
        call W5M_Send("M S "+I2S(W5M_ticks)+" "+I2S(W5M_calls)+" "+I2S(W5M_count)+" "+I2S(W5M_wave))
    elseif s=="-w5mini hp" then
        if W5M_done and W5M_enemy!=null and W5M_ally!=null then
            call W5M_Send("M HP "+I2S(W5M_loss)+" "+I2S(W5M_allyLoss))
        else
            call W5M_Send("M NOT DONE")
        endif
    elseif s=="-w5mini pos" then
        if W5M_done and W5M_enemy!=null and W5M_ally!=null then
            call W5M_Send("M X "+I2S(W5M_dx)+" "+I2S(W5M_allyDx))
        else
            call W5M_Send("M NOT DONE")
        endif
    elseif s=="-w5mini clean" then
        if W5M_done then
            if W5M_enemy!=null then
                call RemoveUnit(W5M_enemy)
                set W5M_enemy=null
            endif
            if W5M_ally!=null then
                call RemoveUnit(W5M_ally)
                set W5M_ally=null
            endif
            call W5M_Send("M CLEAN")
        else
            call W5M_Send("M NOT DONE")
        endif
    endif
endfunction

function W5M_Install takes nothing returns nothing
    set W5M_chat=CreateTrigger()
    call TriggerRegisterPlayerChatEvent(W5M_chat,Player(0),"-w5mini ",false)
    call TriggerAddAction(W5M_chat,function W5M_Chat)
endfunction
