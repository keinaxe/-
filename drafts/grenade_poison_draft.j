// QA-only independent Torvin poison. Does not call TL_Poison or modify Talissra's stack keys.
// One poison per target per player; refresh restarts the 5 one-second ticks.
function TV_PoisonClear takes timer t returns nothing
    local integer k=GetHandleId(t)
    local integer victimId=LoadInteger(udg_BY_Timers,k,2)
    local integer pid=LoadInteger(udg_BY_Timers,k,3)
    local texttag label=LoadTextTagHandle(udg_BY_Timers,k,6)
    local effect fx=LoadEffectHandle(udg_BY_Timers,k,7)
    if LoadTimerHandle(udg_BY_Timers,victimId,78300+pid)==t then
        call RemoveSavedHandle(udg_BY_Timers,victimId,78300+pid)
    endif
    if label!=null then
        call DestroyTextTag(label)
    endif
    if fx!=null then
        call DestroyEffect(fx)
    endif
    call FlushChildHashtable(udg_BY_Timers,k)
    call PauseTimer(t)
    call DestroyTimer(t)
    set label=null
    set fx=null
endfunction
// 0.1-second visual follow; damage is applied every tenth tick.
function TV_PoisonTick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit u=LoadUnitHandle(udg_BY_Timers,k,1)
    local integer n=LoadInteger(udg_BY_Timers,k,4)
    local integer step=LoadInteger(udg_BY_Timers,k,8)+1
    local real raw=LoadReal(udg_BY_Timers,k,5)
    local texttag label=LoadTextTagHandle(udg_BY_Timers,k,6)
    if h==null or u==null then
        call TV_PoisonClear(t)
    elseif not TL_Valid(h,u) then
        call TV_PoisonClear(t)
    else
        if label!=null then
            call SetTextTagPosUnit(label,u,140.00)
            call SetTextTagVisibility(label,IsUnitVisible(u,GetLocalPlayer()))
        endif
        if step>=10 then
            set n=n+1
            set step=0
            if GetUnitTypeId(u)=='tvDT' then
                call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA Torvin poison tick "+I2S(n)+" raw "+R2S(raw)+" hp "+R2S(GetWidgetLife(u)))
            endif
            call UnitDamageTarget(h,u,raw,false,false,ATTACK_TYPE_NORMAL,DAMAGE_TYPE_MAGIC,WEAPON_TYPE_WHOKNOWS)
            if n>=5 or GetWidgetLife(u)<=0.405 then
                call TV_PoisonClear(t)
            else
                call SaveInteger(udg_BY_Timers,k,4,n)
                call SaveInteger(udg_BY_Timers,k,8,step)
            endif
        else
            call SaveInteger(udg_BY_Timers,k,8,step)
        endif
    endif
    set label=null
    set h=null
    set u=null
    set t=null
endfunction
function TV_PoisonApply takes unit h, unit u, real raw returns nothing
    local integer uid=GetHandleId(u)
    local integer pid=GetPlayerId(GetOwningPlayer(h))+1
    local timer t=LoadTimerHandle(udg_BY_Timers,uid,78300+pid)
    local integer k
    local texttag label
    local effect fx
    if t==null then
        set t=CreateTimer()
        set k=GetHandleId(t)
        call SaveTimerHandle(udg_BY_Timers,uid,78300+pid,t)
        call SaveUnitHandle(udg_BY_Timers,k,0,h)
        call SaveUnitHandle(udg_BY_Timers,k,1,u)
        call SaveInteger(udg_BY_Timers,k,2,uid)
        call SaveInteger(udg_BY_Timers,k,3,pid)
        set label=CreateTextTag()
        call SetTextTagPermanent(label,true)
        call SetTextTagText(label,"|cff64e83dЯд Торвина|r",0.021)
        call SetTextTagPosUnit(label,u,140.00)
        call SetTextTagVisibility(label,IsUnitVisible(u,GetLocalPlayer()))
        call SaveTextTagHandle(udg_BY_Timers,k,6,label)
        set fx=AddSpecialEffectTarget("Abilities\\Spells\\Other\\PoisonSting\\PoisonStingTarget.mdl",u,"chest")
        call SaveEffectHandle(udg_BY_Timers,k,7,fx)
    else
        set k=GetHandleId(t)
    endif
    call SaveInteger(udg_BY_Timers,k,4,0)
    call SaveInteger(udg_BY_Timers,k,8,0)
    call SaveReal(udg_BY_Timers,k,5,raw)
    call TimerStart(t,0.10,true,function TV_PoisonTick)
    set fx=null
    set label=null
    set t=null
endfunction
function TV_PoisonImpact takes unit h, real x, real y, real raw returns nothing
    local group g=CreateGroup()
    local unit u
    local real dx
    local real dy
    call DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Other\\AcidBomb\\BottleImpact.mdl",x,y))
    call GroupEnumUnitsInRange(g,x,y,275.00,null)
    loop
        set u=FirstOfGroup(g)
        exitwhen u==null
        call GroupRemoveUnit(g,u)
        set dx=GetUnitX(u)-x
        set dy=GetUnitY(u)-y
        if dx*dx+dy*dy<=75625.00 and TL_Valid(h,u) then
            call TV_PoisonApply(h,u,raw)
        endif
    endloop
    call DestroyGroup(g)
    set g=null
    set u=null
endfunction
// Direct QA applies twice after 2.5 sec; intended result 2 ticks + refreshed 5 ticks.
function TV_PoisonQARefresh takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit u=LoadUnitHandle(udg_BY_Timers,k,1)
    local integer phase=LoadInteger(udg_BY_Timers,k,2)
    if phase==0 then
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA poison before refresh hp "+R2S(GetWidgetLife(u)))
        call TV_PoisonImpact(h,GetUnitX(u),GetUnitY(u),LoadReal(udg_BY_Timers,k,3))
        call SaveInteger(udg_BY_Timers,k,2,1)
        call TimerStart(t,5.50,false,function TV_PoisonQARefresh)
    else
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA poison final hp "+R2S(GetWidgetLife(u))+" watch "+TV_QABool(LoadTimerHandle(udg_BY_Timers,GetHandleId(u),78300+GetPlayerId(GetOwningPlayer(h))+1)!=null))
        call RemoveUnit(u)
        call FlushChildHashtable(udg_BY_Timers,k)
        call DestroyTimer(t)
    endif
    set u=null
    set h=null
    set t=null
endfunction
function TV_PoisonQARemoveTick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit u=LoadUnitHandle(udg_BY_Timers,k,1)
    local integer uid=LoadInteger(udg_BY_Timers,k,2)
    local integer pid=GetPlayerId(GetOwningPlayer(h))+1
    if LoadInteger(udg_BY_Timers,k,3)==0 then
        if LoadBoolean(udg_BY_Timers,k,4) then
            call KillUnit(u)
            call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA poison target killed")
        else
            call RemoveUnit(u)
            call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA poison live target removed")
        endif
        call SaveInteger(udg_BY_Timers,k,3,1)
        call TimerStart(t,0.50,false,function TV_PoisonQARemoveTick)
    else
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA poison watch after removal/death "+TV_QABool(LoadTimerHandle(udg_BY_Timers,uid,78300+pid)!=null))
        call FlushChildHashtable(udg_BY_Timers,k)
        call DestroyTimer(t)
    endif
    set u=null
    set h=null
    set t=null
endfunction
function TV_PoisonQA takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local unit u
    local timer t
    local integer k
    local real raw=83.75
    if h!=null and GetUnitTypeId(h)=='HT07' then
        if GetEventPlayerChatString()=="-poison20" then
            set raw=235.75
        endif
        if GetEventPlayerChatString()=="-poisonstatus" then
            set u=LoadUnitHandle(udg_BY_Timers,GetHandleId(h),78350)
            if u!=null then
                call DisplayTimedTextToPlayer(p,0,0,40,"QA poison target hp "+R2S(GetWidgetLife(u))+" watch "+TV_QABool(LoadTimerHandle(udg_BY_Timers,GetHandleId(u),78300+GetPlayerId(p)+1)!=null))
            endif
            set h=null
            set u=null
            set p=null
            return
        endif
        set u=CreateUnit(Player(10),'tvDT',GetUnitX(h)+400.00,GetUnitY(h),270.00)
        call SetUnitPathing(u,false)
        call PauseUnit(u,true)
        if GetEventPlayerChatString()=="-poisonspawn" then
            call SaveUnitHandle(udg_BY_Timers,GetHandleId(h),78350,u)
            call DisplayTimedTextToPlayer(p,0,0,40,"QA poison target spawned hp "+R2S(GetWidgetLife(u)))
            set h=null
            set u=null
            set p=null
            return
        endif
        call PauseUnit(h,true)
        set t=CreateTimer()
        set k=GetHandleId(t)
        call SaveUnitHandle(udg_BY_Timers,k,0,h)
        call SaveUnitHandle(udg_BY_Timers,k,1,u)
        if GetEventPlayerChatString()=="-poisonremove" or GetEventPlayerChatString()=="-poisonkill" then
            call SaveInteger(udg_BY_Timers,k,2,GetHandleId(u))
            call SaveBoolean(udg_BY_Timers,k,4,GetEventPlayerChatString()=="-poisonkill")
            call TV_PoisonApply(h,u,raw)
            call TimerStart(t,0.30,false,function TV_PoisonQARemoveTick)
            set t=null
            set u=null
            set h=null
            set p=null
            return
        endif
        call SaveReal(udg_BY_Timers,k,3,raw)
        call TV_PoisonImpact(h,GetUnitX(u),GetUnitY(u),raw)
        call TimerStart(t,2.50,false,function TV_PoisonQARefresh)
    endif
    set t=null
    set u=null
    set h=null
    set p=null
endfunction
function TV_PoisonQAInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-poisonspawn",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-poisonstatus",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-poisonremove",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-poisonkill",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-poison20",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-poisontest",true)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_PoisonQA)
    set t=null
endfunction
