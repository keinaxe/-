// TEST COPY ONLY. No W5 cast/field and no deliberate damage. Never ship.
// Requires the exact Torvin-QA map globals; see control build instructions.
globals
    unit W5K_enemy=null
    unit W5K_ally=null
    unit W5K_hero=null
    trigger W5K_chat=null
    trigger W5K_damage=null
    timer W5K_clock=null
    timer W5K_end=null
    boolean W5K_started=false
    boolean W5K_done=false
    integer W5K_near=0
    integer W5K_events=0
    integer W5K_overflow=0
    integer W5K_wave=0
    real W5K_enemyInitial=0.00
    real W5K_allyInitial=0.00
    integer W5K_enemyLoss=0
    integer W5K_allyLoss=0
    integer array W5K_target
    integer array W5K_sourceType
    integer array W5K_sourceOwner
    integer array W5K_sourceHero
    integer array W5K_amount100
    integer array W5K_at100
    integer array W5K_sourceX
    integer array W5K_sourceY
    integer array W5K_targetX
    integer array W5K_targetY
    integer array W5K_sourceKind // 0=null, 1=hero, 2=zcso, 3=other
    integer W5K_preInitial=0
    boolean W5K_cleaned=false
endglobals

function W5K_Send takes string s returns nothing
    call DisplayTimedTextToPlayer(Player(0),0.00,0.00,40.00,s)
endfunction
function W5K_Count takes nothing returns nothing
    set W5K_near=W5K_near+1
endfunction
function W5K_Damaged takes nothing returns nothing
    local unit dst=GetTriggerUnit()
    local unit src=GetEventDamageSource()
    local integer i=W5K_events
    if not W5K_done then
        set W5K_events=i+1
        if i<16 then
            if dst==W5K_enemy then
                set W5K_target[i]=1
            elseif dst==W5K_ally then
                set W5K_target[i]=2
            else
                set W5K_target[i]=0
            endif
            if src==null then
                set W5K_sourceType[i]=0
                set W5K_sourceOwner[i]=-1
            else
                set W5K_sourceType[i]=GetUnitTypeId(src)
                set W5K_sourceOwner[i]=GetPlayerId(GetOwningPlayer(src))
                set W5K_sourceX[i]=R2I(GetUnitX(src))
                set W5K_sourceY[i]=R2I(GetUnitY(src))
                set W5K_sourceKind[i]=3
                if GetUnitTypeId(src)=='zcso' then
                    set W5K_sourceKind[i]=2
                endif
                if src==W5K_hero then
                    set W5K_sourceHero[i]=1
                    set W5K_sourceKind[i]=1
                endif
            endif
            set W5K_targetX[i]=R2I(GetUnitX(dst))
            set W5K_targetY[i]=R2I(GetUnitY(dst))
            set W5K_amount100[i]=R2I(GetEventDamage()*100.00)
            set W5K_at100[i]=R2I(TimerGetElapsed(W5K_clock)*100.00)
        else
            set W5K_overflow=W5K_overflow+1
        endif
    endif
    set src=null
    set dst=null
endfunction
function W5K_End takes nothing returns nothing
    if W5K_cleaned then
        return
    endif
    if W5K_enemy!=null and W5K_ally!=null then
        set W5K_enemyLoss=R2I(W5K_enemyInitial-GetWidgetLife(W5K_enemy))
        set W5K_allyLoss=R2I(W5K_allyInitial-GetWidgetLife(W5K_ally))
    endif
    set W5K_wave=udg_WaveNumber
    set W5K_done=true
    call W5K_Send("K END")
endfunction
function W5K_ClockExpire takes nothing returns nothing
    // A 20 second clock is longer than this 3 second observation.
endfunction
// Destroy only the resources and own refs allocated by this diagnostic.
function W5K_Dispose takes nothing returns nothing
    if W5K_damage!=null then
        call DestroyTrigger(W5K_damage)
        set W5K_damage=null
    endif
    if W5K_clock!=null then
        call DestroyTimer(W5K_clock)
        set W5K_clock=null
    endif
    if W5K_end!=null then
        call DestroyTimer(W5K_end)
        set W5K_end=null
    endif
    if W5K_enemy!=null then
        call RemoveUnit(W5K_enemy)
        set W5K_enemy=null
    endif
    if W5K_ally!=null then
        call RemoveUnit(W5K_ally)
        set W5K_ally=null
    endif
    set W5K_hero=null
endfunction
function W5K_Start takes nothing returns nothing
    local unit h=udg_Hero[1]
    local group g=null
    local rect r=null
    local event enemyEvent=null
    local event allyEvent=null
    local triggeraction damageAction=null
    local real x
    local real y
    if W5K_started then
        call W5K_Send("K ONCE")
    elseif h==null or GetUnitTypeId(h)!='HT07' or GetWidgetLife(h)<=0.405 then
        call W5K_Send("K NO HERO")
    elseif udg_WaveNumber!=0 then
        call W5K_Send("K WAVE")
    else
        set x=GetUnitX(h)-1800.00
        set y=GetUnitY(h)
        set r=GetWorldBounds()
        if r==null then
            call W5K_Send("K NO BOUNDS")
        elseif x-400.00<GetRectMinX(r) or x+400.00>GetRectMaxX(r) or y-400.00<GetRectMinY(r) or y+400.00>GetRectMaxY(r) or IsTerrainPathable(x+180.00,y,PATHING_TYPE_WALKABILITY) or IsTerrainPathable(x-180.00,y,PATHING_TYPE_WALKABILITY) then
            call W5K_Send("K BAD SITE")
        else
            set g=CreateGroup()
            if g==null then
                call W5K_Send("K NO GROUP")
            else
                set W5K_near=0
                call GroupEnumUnitsInRange(g,x,y,400.00,null)
                call ForGroup(g,function W5K_Count)
                call DestroyGroup(g)
                set g=null
                if W5K_near!=0 then
                    call W5K_Send("K OCC "+I2S(W5K_near))
                else
                    // Once allocations begin, do not attempt a second start even on failure.
                    set W5K_started=true
                    set W5K_hero=h
                    set W5K_damage=CreateTrigger()
                    set W5K_clock=CreateTimer()
                    set W5K_end=CreateTimer()
                    if W5K_damage==null or W5K_clock==null or W5K_end==null then
                        call W5K_Dispose()
                        call W5K_Send("K ALLOC FAIL")
                    else
                        set damageAction=TriggerAddAction(W5K_damage,function W5K_Damaged)
                        if damageAction==null then
                            call W5K_Dispose()
                            call W5K_Send("K ACTION FAIL")
                        else
                            call TimerStart(W5K_clock,20.00,false,function W5K_ClockExpire)
                            if TimerGetRemaining(W5K_clock)<=0.00 then
                                call W5K_Dispose()
                                call W5K_Send("K CLOCK FAIL")
                            else
                                set W5K_enemy=CreateUnit(Player(10),'tvDT',x+180.00,y,0.00)
                                if W5K_enemy!=null then
                                    set enemyEvent=TriggerRegisterUnitEvent(W5K_damage,W5K_enemy,EVENT_UNIT_DAMAGED)
                                endif
                                if W5K_enemy==null or enemyEvent==null then
                                    call W5K_Dispose()
                                    call W5K_Send("K ENEMY FAIL")
                                else
                                    set W5K_ally=CreateUnit(Player(0),'tvDT',x-180.00,y,0.00)
                                    if W5K_ally!=null then
                                        set allyEvent=TriggerRegisterUnitEvent(W5K_damage,W5K_ally,EVENT_UNIT_DAMAGED)
                                    endif
                                    if W5K_ally==null or allyEvent==null then
                                        call W5K_Dispose()
                                        call W5K_Send("K ALLY FAIL")
                                    elseif not IsUnitEnemy(W5K_enemy,Player(0)) or not IsUnitAlly(W5K_ally,Player(0)) then
                                        call W5K_Dispose()
                                        call W5K_Send("K OWNER FAIL")
                                    else
                                        call PauseUnit(W5K_enemy,true)
                                        call PauseUnit(W5K_ally,true)
                                        call SetUnitPathing(W5K_enemy,false)
                                        call SetUnitPathing(W5K_ally,false)
                                        call SetUnitX(W5K_enemy,x+180.00)
                                        call SetUnitY(W5K_enemy,y)
                                        call SetUnitX(W5K_ally,x-180.00)
                                        call SetUnitY(W5K_ally,y)
                                        set W5K_enemyInitial=GetWidgetLife(W5K_enemy)
                                        set W5K_allyInitial=GetWidgetLife(W5K_ally)
                                        set W5K_preInitial=W5K_events
                                        if TimerGetElapsed(W5K_clock)>=10.00 or TimerGetRemaining(W5K_clock)<5.00 then
                                            call W5K_Dispose()
                                            call W5K_Send("K CLOCK FAIL")
                                        else
                                            call TimerStart(W5K_end,3.00,false,function W5K_End)
                                            call W5K_Send("K START")
                                        endif
                                    endif
                                endif
                            endif
                        endif
                    endif
                endif
            endif
        endif
        if r!=null then
            call RemoveRect(r)
        endif
    endif
    set damageAction=null
    set enemyEvent=null
    set allyEvent=null
    set r=null
    set h=null
endfunction
function W5K_Chat takes nothing returns nothing
    local string s=GetEventPlayerChatString()
    local string n
    local integer i
    if s=="-w5ctl go" then
        call W5K_Start()
    elseif s=="-w5ctl status" then
        if W5K_done then
            call W5K_Send("K S "+I2S(W5K_events)+" "+I2S(W5K_overflow)+" "+I2S(W5K_wave))
        else
            call W5K_Send("K NOT DONE")
        endif
    elseif s=="-w5ctl early" then
        if W5K_done then
            call W5K_Send("K EARLY "+I2S(W5K_preInitial))
        else
            call W5K_Send("K NOT DONE")
        endif
    elseif s=="-w5ctl hp" then
        if W5K_done then
            call W5K_Send("K HP "+I2S(W5K_enemyLoss)+" "+I2S(W5K_allyLoss))
        else
            call W5K_Send("K NOT DONE")
        endif
    elseif SubString(s,0,9)=="-w5ctl e " then
        set n=SubString(s,9,StringLength(s))
        if StringLength(n)<1 or StringLength(n)>2 or (StringLength(n)==2 and SubString(n,0,1)!="1") or S2I(n)<0 or S2I(n)>15 or I2S(S2I(n))!=n then
            call W5K_Send("K RANGE")
        else
            set i=S2I(n)
            if not W5K_done or i>=W5K_events then
                call W5K_Send("K NO EVENT")
            else
                call W5K_Send("K E "+I2S(i)+" "+I2S(W5K_target[i])+" "+I2S(W5K_sourceOwner[i])+" "+I2S(W5K_sourceHero[i]))
            endif
        endif
    elseif SubString(s,0,9)=="-w5ctl v " then
        set n=SubString(s,9,StringLength(s))
        if StringLength(n)<1 or StringLength(n)>2 or (StringLength(n)==2 and SubString(n,0,1)!="1") or S2I(n)<0 or S2I(n)>15 or I2S(S2I(n))!=n then
            call W5K_Send("K RANGE")
        else
            set i=S2I(n)
            if not W5K_done or i>=W5K_events then
                call W5K_Send("K NO EVENT")
            else
                call W5K_Send("K V "+I2S(i)+" "+I2S(W5K_sourceType[i])+" "+I2S(W5K_amount100[i])+" "+I2S(W5K_at100[i]))
            endif
        endif
    elseif SubString(s,0,9)=="-w5ctl p " then
        set n=SubString(s,9,StringLength(s))
        if StringLength(n)<1 or StringLength(n)>2 or (StringLength(n)==2 and SubString(n,0,1)!="1") or S2I(n)<0 or S2I(n)>15 or I2S(S2I(n))!=n then
            call W5K_Send("K RANGE")
        else
            set i=S2I(n)
            if not W5K_done or i>=W5K_events then
                call W5K_Send("K NO EVENT")
            else
                call W5K_Send("K P "+I2S(i)+" "+I2S(W5K_sourceKind[i])+" "+I2S(W5K_sourceX[i])+" "+I2S(W5K_sourceY[i]))
                call W5K_Send("K T "+I2S(i)+" "+I2S(W5K_targetX[i])+" "+I2S(W5K_targetY[i]))
            endif
        endif
    elseif s=="-w5ctl abort" then
        if W5K_cleaned then
            call W5K_Send("K ALREADY CLEAN")
        elseif not W5K_started then
            call W5K_Send("K NOT STARTED")
        elseif W5K_done then
            call W5K_Send("K USE CLEAN")
        else
            set W5K_cleaned=true
            call W5K_Dispose()
            call W5K_Send("K ABORT")
        endif
    elseif s=="-w5ctl clean" then
        if W5K_cleaned then
            call W5K_Send("K ALREADY CLEAN")
        elseif W5K_done then
            set W5K_cleaned=true
            call W5K_Dispose()
            call W5K_Send("K CLEAN")
        else
            call W5K_Send("K NOT DONE")
        endif
    endif
endfunction
function W5K_Install takes nothing returns nothing
    set W5K_chat=CreateTrigger()
    call TriggerRegisterPlayerChatEvent(W5K_chat,Player(0),"-w5ctl ",false)
    call TriggerAddAction(W5K_chat,function W5K_Chat)
endfunction
