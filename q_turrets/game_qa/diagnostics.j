// Isolated SINGLE-PLAYER QA harness. Not installed in the production draft.
// Globals are supplied by build_probe.py; only Q2-owned targets are mutated.
function Q2_Log takes string msg returns nothing
    call Preload("Q2 "+R2S(udg_BY_Clock)+" "+msg)
endfunction
function Q2_Label takes unit u returns integer
    return LoadInteger(Q2_Data,GetHandleId(u),0)
endfunction
function Q2_Damaged takes nothing returns nothing
    local unit victim=GetTriggerUnit()
    local unit source=GetEventDamageSource()
    local real amount=GetEventDamage()
    set Q2_Events=Q2_Events+1
    if amount>0.00 then
        set Q2_Positive=Q2_Positive+1
    else
        set Q2_Zero=Q2_Zero+1
    endif
    call Q2_Log("DMG seq="+I2S(Q2_Events)+" target="+I2S(Q2_Label(victim))+" source="+I2S(GetHandleId(source))+" sourcetype="+I2S(GetUnitTypeId(source))+" val="+R2S(amount)+" hp="+R2S(GetWidgetLife(victim))+" incall="+TV_QABool(Q2_InCall)+" call="+I2S(Q2_CallIndex))
    if Q2_InCall and source==Q2_Turret and not Q2_Mutated then
        if Q2_Mode==5 then
            set Q2_Mutated=true
            call Q2_Log("MUTATE remove V label="+I2S(Q2_Label(Q2_Victim))+" handle="+I2S(GetHandleId(Q2_Victim)))
            call RemoveUnit(Q2_Victim)
            call Q2_Log("POST_REMOVE_V handle="+I2S(GetHandleId(Q2_Victim))+" type="+I2S(GetUnitTypeId(Q2_Victim))+" life="+R2S(GetWidgetLife(Q2_Victim))+" dead="+TV_QABool(IsUnitType(Q2_Victim,UNIT_TYPE_DEAD)))
        elseif Q2_Mode==6 then
            set Q2_Mutated=true
            call Q2_Log("MUTATE raw RemoveUnit turret="+I2S(Q2_TurretKey))
            call RemoveUnit(Q2_Turret)
            call Q2_Log("MUTATE raw returned")
            call Q2_Log("POST_REMOVE_T handle="+I2S(GetHandleId(Q2_Turret))+" type="+I2S(GetUnitTypeId(Q2_Turret))+" life="+R2S(GetWidgetLife(Q2_Turret))+" dead="+TV_QABool(IsUnitType(Q2_Turret,UNIT_TYPE_DEAD)))
        elseif Q2_Mode==7 then
            set Q2_Mutated=true
            call Q2_Log("MUTATE retire turret="+I2S(Q2_TurretKey))
            call TV_TurretRetire(Q2_Turret)
            call Q2_Log("MUTATE retire returned")
        endif
    endif
    set victim=null
    set source=null
endfunction
function Q2_Attacked takes nothing returns nothing
    if GetAttacker()==Q2_Turret then
        set Q2_Attacks=Q2_Attacks+1
        call Q2_Log("ATTACK n="+I2S(Q2_Attacks)+" target="+I2S(Q2_Label(GetTriggerUnit())))
    endif
endfunction
function Q2_Ordered takes nothing returns nothing
    if GetTriggerUnit()==Q2_Turret then
        call Q2_Log("ORDER id="+I2S(GetIssuedOrderId())+" target="+I2S(Q2_Label(GetOrderTargetUnit())))
    endif
endfunction
function Q2_Finish takes nothing returns nothing
    local timer finished=GetExpiredTimer()
    local integer i=0
    local integer leftovers=0
    loop
        exitwhen i>=64
        if HaveSavedHandle(udg_BY_Timers,Q2_TurretKey,78140+i) then
            set leftovers=leftovers+1
            call Q2_Log("LEFTOVER slot="+I2S(i)+" label="+I2S(Q2_Label(LoadUnitHandle(udg_BY_Timers,Q2_TurretKey,78140+i))))
        endif
        set i=i+1
    endloop
    call Q2_Log("BEFORE_CLEAN events="+I2S(Q2_Events)+" positive="+I2S(Q2_Positive)+" zero="+I2S(Q2_Zero)+" attacks="+I2S(Q2_Attacks)+" calls="+I2S(Q2_CallIndex)+" leftover="+I2S(leftovers)+" pulseRef="+TV_QABool(HaveSavedHandle(udg_BY_Timers,Q2_TurretKey,78124))+" lifeRef="+TV_QABool(HaveSavedHandle(udg_BY_Timers,Q2_TurretKey,78110))+" heroSlot="+TV_QABool(LoadUnitHandle(udg_BY_Timers,GetHandleId(Q2_Hero),78101)==Q2_Turret)+" heroSlotSaved="+TV_QABool(HaveSavedHandle(udg_BY_Timers,GetHandleId(Q2_Hero),78101)))
    set i=1
    loop
        exitwhen i>Q2_Count
        if Q2_Units[i]!=null and GetUnitTypeId(Q2_Units[i])!=0 then
            call Q2_Log("TARGET_END label="+I2S(i)+" hp="+R2S(GetWidgetLife(Q2_Units[i]))+" x="+R2S(GetUnitX(Q2_Units[i]))+" y="+R2S(GetUnitY(Q2_Units[i])))
        endif
        set i=i+1
    endloop
    // This cleanup is explicit and separate from the abort-under-test.
    call TV_TurretRelease(Q2_Turret,false)
    if Q2_Turret!=null and GetUnitTypeId(Q2_Turret)!=0 then
        call RemoveUnit(Q2_Turret)
    endif
    set leftovers=0
    set i=0
    loop
        exitwhen i>=64
        if HaveSavedHandle(udg_BY_Timers,Q2_TurretKey,78140+i) then
            set leftovers=leftovers+1
        endif
        set i=i+1
    endloop
    set i=1
    loop
        exitwhen i>Q2_Count
        call DestroyTrigger(Q2_DamageTriggers[i])
        set Q2_DamageTriggers[i]=null
        if Q2_Units[i]!=null and GetUnitTypeId(Q2_Units[i])!=0 then
            call RemoveUnit(Q2_Units[i])
        endif
        set Q2_Units[i]=null
        set i=i+1
    endloop
    call DestroyTrigger(Q2_AttackTrigger)
    call DestroyTrigger(Q2_OrderTrigger)
    set Q2_AttackTrigger=null
    set Q2_OrderTrigger=null
    call FlushParentHashtable(Q2_Data)
    // Classic JASS has no DestroyHashtable; one QA-only table lives to map exit.
    call Q2_Log("AFTER_CLEAN leftover="+I2S(leftovers)+" pulseRef="+TV_QABool(HaveSavedHandle(udg_BY_Timers,Q2_TurretKey,78124))+" lifeRef="+TV_QABool(HaveSavedHandle(udg_BY_Timers,Q2_TurretKey,78110)))
    call Q2_Log("END normal")
    call PreloadGenEnd(Q2_File)
    call DisplayTimedTextToPlayer(Player(0),0,0,120,"Q2 DONE "+Q2_Case+" events="+I2S(Q2_Events)+" calls="+I2S(Q2_CallIndex))
    call DestroyTimer(finished)
    set Q2_Turret=null
    set Q2_Victim=null
    set Q2_Hero=null
    set finished=null
endfunction
function Q2_Boot takes nothing returns nothing
    local timer boot=GetExpiredTimer()
    local timer stop
    local trigger tr
    local integer i
    local unit u
    local real dx
    local real dy
    local boolean accepted
    set Q2_Ticks=Q2_Ticks+1
    set Q2_Hero=udg_Hero[1]
    if Q2_Hero==null or GetUnitTypeId(Q2_Hero)!='HT07' then
        if Q2_Ticks>=180 then
            call PreloadGenClear()
            call PreloadGenStart()
            call Q2_Log("FAIL no Torvin after boot timeout")
            call PreloadGenEnd(Q2_File)
            call DestroyTimer(boot)
        endif
        set boot=null
        return
    endif
    call PauseTimer(boot)
    call DestroyTimer(boot)
    call PreloadGenClear()
    call PreloadGenStart()
    call Q2_Log("BEGIN "+Q2_Case+" mode="+I2S(Q2_Mode)+" targets="+I2S(Q2_Count))
    set Q2_Data=InitHashtable()
    call PauseUnit(Q2_Hero,true)
    call SetUnitInvulnerable(Q2_Hero,true)
    call SetUnitPathing(Q2_Hero,false)
    call SetUnitX(Q2_Hero,800.00)
    call SetUnitY(Q2_Hero,2400.00)
    call Q2_Log("HERO type="+I2S(GetUnitTypeId(Q2_Hero))+" owner="+I2S(GetPlayerId(GetOwningPlayer(Q2_Hero)))+" agi="+I2S(GetHeroAgi(Q2_Hero,true)))
    set Q2_AttackTrigger=CreateTrigger()
    set Q2_OrderTrigger=CreateTrigger()
    call TriggerRegisterPlayerUnitEvent(Q2_AttackTrigger,Player(10),EVENT_PLAYER_UNIT_ATTACKED,null)
    call TriggerRegisterPlayerUnitEvent(Q2_OrderTrigger,Player(0),EVENT_PLAYER_UNIT_ISSUED_TARGET_ORDER,null)
    call TriggerAddAction(Q2_AttackTrigger,function Q2_Attacked)
    call TriggerAddAction(Q2_OrderTrigger,function Q2_Ordered)
    call TV_TurretPlaceType(Q2_Hero,1000.00,2400.00,1,3)
    set Q2_Turret=LoadUnitHandle(udg_BY_Timers,GetHandleId(Q2_Hero),78101)
    set Q2_TurretKey=GetHandleId(Q2_Turret)
    call SetUnitInvulnerable(Q2_Turret,true)
    call SetUnitPathing(Q2_Turret,false)
    call SetUnitX(Q2_Turret,1000.00)
    call SetUnitY(Q2_Turret,2400.00)
    call SetUnitFacing(Q2_Turret,0.00)
    if Q2_Mode==0 or Q2_Mode==2 or Q2_Mode==4 then
        call PauseTimer(LoadTimerHandle(udg_BY_Timers,Q2_TurretKey,78124))
    endif
    set i=1
    loop
        exitwhen i>Q2_Count
        set dx=300.00+I2R(ModuloInteger(i-1,10))*2.00
        set dy=I2R((i-1)/10)*8.00
        set u=CreateUnit(Player(10),'tvDT',1000.00+dx,2400.00+dy,180.00)
        call SetUnitPathing(u,false)
        call SetUnitX(u,1000.00+dx)
        call SetUnitY(u,2400.00+dy)
        call PauseUnit(u,true)
        set Q2_Units[i]=u
        call SaveInteger(Q2_Data,GetHandleId(u),0,i)
        set tr=CreateTrigger()
        call TriggerRegisterUnitEvent(tr,u,EVENT_UNIT_DAMAGED)
        call TriggerAddAction(tr,function Q2_Damaged)
        set Q2_DamageTriggers[i]=tr
        call Q2_Log("TARGET label="+I2S(i)+" handle="+I2S(GetHandleId(u))+" type="+I2S(GetUnitTypeId(u))+" enemy="+TV_QABool(IsUnitEnemy(u,GetOwningPlayer(Q2_Turret)))+" x="+R2S(GetUnitX(u))+" y="+R2S(GetUnitY(u))+" hp="+R2S(GetWidgetLife(u)))
        set i=i+1
    endloop
    call Q2_Log("TURRET handle="+I2S(Q2_TurretKey)+" type="+I2S(GetUnitTypeId(Q2_Turret))+" x="+R2S(GetUnitX(Q2_Turret))+" y="+R2S(GetUnitY(Q2_Turret)))
    if Q2_Mode==10 or Q2_Mode==11 then
        call Q2_Log("ISSUE not_sent automatic_acquisition")
    else
        set accepted=IssueTargetOrder(Q2_Turret,"attack",Q2_Units[1])
        call Q2_Log("ISSUE accepted="+TV_QABool(accepted))
    endif
    call PanCameraToTimedForPlayer(Player(0),1000.00,2400.00,0.00)
    call SelectUnitForPlayerSingle(Q2_Turret,Player(0))
    set stop=CreateTimer()
    call TimerStart(stop,8.00,false,function Q2_Finish)
    call DisplayTimedTextToPlayer(Player(0),0,0,120,"Q2 RUNNING "+Q2_Case)
    set boot=null
    set stop=null
    set u=null
    set tr=null
endfunction
function Q2_Install takes nothing returns nothing
    local timer boot=CreateTimer()
    call TimerStart(boot,0.50,true,function Q2_Boot)
    set boot=null
endfunction
