// QA-only fire grenade. Four magic-damage pulses at 1, 2, 3 and 4 seconds.
// Current implementation snapshots rank and agility at cast. Not production ready.
function TV_FireGrenadeTick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local real x=LoadReal(udg_BY_Timers,k,1)
    local real y=LoadReal(udg_BY_Timers,k,2)
    local real raw=LoadReal(udg_BY_Timers,k,3)
    local integer n=LoadInteger(udg_BY_Timers,k,4)+1
    local effect fx
    local integer i
    local group g
    local unit u
    local real dx
    local real dy
    if h!=null then
        set g=CreateGroup()
        call GroupEnumUnitsInRange(g,x,y,275.00,null)
        loop
            set u=FirstOfGroup(g)
            exitwhen u==null
            call GroupRemoveUnit(g,u)
            set dx=GetUnitX(u)-x
            set dy=GetUnitY(u)-y
            // Structures and magic-immune units excluded pending design confirmation.
            if dx*dx+dy*dy<=75625.00 and TL_Valid(h,u) then
                if GetUnitTypeId(u)=='tvDT' then
                    call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,30,"QA fire pulse "+I2S(n)+" raw "+R2S(raw)+" hp before "+R2S(GetWidgetLife(u)))
                endif
                call UnitDamageTarget(h,u,raw,false,false,ATTACK_TYPE_NORMAL,DAMAGE_TYPE_MAGIC,WEAPON_TYPE_WHOKNOWS)
            endif
        endloop
        call DestroyGroup(g)
        set g=null
    endif
    if n>=4 or h==null then
        set i=0
        loop
            exitwhen i>=5
            set fx=LoadEffectHandle(udg_BY_Timers,k,10+i)
            if fx!=null then
                call DestroyEffect(fx)
            endif
            set i=i+1
        endloop
        call FlushChildHashtable(udg_BY_Timers,k)
        call DestroyTimer(t)
    else
        call SaveInteger(udg_BY_Timers,k,4,n)
    endif
    set fx=null
    set u=null
    set h=null
    set t=null
endfunction
function TV_FireGrenadeStartRaw takes unit h, real x, real y, real raw returns nothing
    local timer t=CreateTimer()
    local integer k=GetHandleId(t)
    local effect fx
    local integer i=0
    local real px
    local real py
    call SaveUnitHandle(udg_BY_Timers,k,0,h)
    call SaveReal(udg_BY_Timers,k,1,x)
    call SaveReal(udg_BY_Timers,k,2,y)
    call SaveReal(udg_BY_Timers,k,3,raw)
    loop
        exitwhen i>=5
        set px=x
        set py=y
        if i==1 then
            set px=x+130.00
        elseif i==2 then
            set px=x-130.00
        elseif i==3 then
            set py=y+130.00
        elseif i==4 then
            set py=y-130.00
        endif
        set fx=AddSpecialEffect("Environment\\LargeBuildingFire\\LargeBuildingFire1.mdl",px,py)
        call SaveEffectHandle(udg_BY_Timers,k,10+i,fx)
        set i=i+1
    endloop
    call TimerStart(t,1.00,true,function TV_FireGrenadeTick)
    set fx=null
    set t=null
endfunction
function TV_FireGrenadeStart takes unit h, real x, real y, integer rank returns nothing
    if rank<1 then
        set rank=1
    elseif rank>20 then
        set rank=20
    endif
    call TV_FireGrenadeStartRaw(h,x,y,110.00+11.00*I2R(rank-1)+0.25*I2R(GetHeroAgi(h,true)))
endfunction
// QA flight: one independent grenade unit/timer per cast, landing after 0.60 s.
function TV_FireGrenadeFlightTick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit bomb=LoadUnitHandle(udg_BY_Timers,k,1)
    local integer n=LoadInteger(udg_BY_Timers,k,2)+1
    local real a=I2R(n)/12.00
    local real sx=LoadReal(udg_BY_Timers,k,3)
    local real sy=LoadReal(udg_BY_Timers,k,4)
    local real x=LoadReal(udg_BY_Timers,k,5)
    local real y=LoadReal(udg_BY_Timers,k,6)
    if h==null or bomb==null or n>=12 then
        if bomb!=null then
            call RemoveUnit(bomb)
        endif
        if h!=null and n>=12 then
            if LoadInteger(udg_BY_Timers,k,8)==1 then
                call TV_IceImpact(h,x,y,LoadReal(udg_BY_Timers,k,7))
            elseif LoadInteger(udg_BY_Timers,k,8)==4 then
                call TV_NoiseImpact(h,x,y)
            elseif LoadInteger(udg_BY_Timers,k,8)==5 then
                call TV_VoidStartRaw(h,x,y,LoadReal(udg_BY_Timers,k,7))
            elseif LoadInteger(udg_BY_Timers,k,8)==3 then
                call TV_PoisonImpact(h,x,y,LoadReal(udg_BY_Timers,k,7))
            else
                call TV_FireGrenadeStartRaw(h,x,y,LoadReal(udg_BY_Timers,k,7))
            endif
        endif
        call FlushChildHashtable(udg_BY_Timers,k)
        call DestroyTimer(t)
    else
        call SetUnitX(bomb,sx+(x-sx)*a)
        call SetUnitY(bomb,sy+(y-sy)*a)
        call SetUnitFlyHeight(bomb,50.00+250.00*Sin(3.14159265*a),0.00)
        call SaveInteger(udg_BY_Timers,k,2,n)
    endif
    set bomb=null
    set h=null
    set t=null
endfunction
function TV_GrenadeLaunch takes unit h, real x, real y, integer rank, integer variant returns nothing
    local timer t=CreateTimer()
    local integer k=GetHandleId(t)
    local unit bomb=CreateUnit(GetOwningPlayer(h),'tvAB',GetUnitX(h),GetUnitY(h),0.00)
    if rank<1 then
        set rank=1
    elseif rank>20 then
        set rank=20
    endif
    call UnitAddAbility(bomb,'Aloc')
    call SetUnitInvulnerable(bomb,true)
    call SetUnitPathing(bomb,false)
    call UnitAddAbility(bomb,'Amrf')
    call UnitRemoveAbility(bomb,'Amrf')
    call SetUnitFlyHeight(bomb,50.00,0.00)
    call SaveUnitHandle(udg_BY_Timers,k,0,h)
    call SaveUnitHandle(udg_BY_Timers,k,1,bomb)
    call SaveReal(udg_BY_Timers,k,3,GetUnitX(h))
    call SaveReal(udg_BY_Timers,k,4,GetUnitY(h))
    call SaveReal(udg_BY_Timers,k,5,x)
    call SaveReal(udg_BY_Timers,k,6,y)
    if variant==1 then
        call SaveReal(udg_BY_Timers,k,7,300.00+30.00*I2R(rank-1)+0.80*I2R(GetHeroAgi(h,true)))
    elseif variant==5 then
        call SaveReal(udg_BY_Timers,k,7,120.00+12.00*I2R(rank-1)+0.30*I2R(GetHeroAgi(h,true)))
    elseif variant==3 then
        call SaveReal(udg_BY_Timers,k,7,80.00+8.00*I2R(rank-1)+0.15*I2R(GetHeroAgi(h,true)))
    else
        call SaveReal(udg_BY_Timers,k,7,110.00+11.00*I2R(rank-1)+0.25*I2R(GetHeroAgi(h,true)))
    endif
    call SaveInteger(udg_BY_Timers,k,8,variant)
    call TimerStart(t,0.05,true,function TV_FireGrenadeFlightTick)
    set bomb=null
    set t=null
endfunction
function TV_FireGrenadeCast takes nothing returns nothing
    local unit h=GetTriggerUnit()
    if GetUnitTypeId(h)=='HT07' and GetSpellAbilityId()=='TW01' then
        call TV_GrenadeLaunch(h,GetSpellTargetX(),GetSpellTargetY(),GetUnitAbilityLevel(h,'TRW1'),1)
    elseif GetUnitTypeId(h)=='HT07' and GetSpellAbilityId()=='TW02' then
        call TV_GrenadeLaunch(h,GetSpellTargetX(),GetSpellTargetY(),GetUnitAbilityLevel(h,'TRW1'),2)
    elseif GetUnitTypeId(h)=='HT07' and GetSpellAbilityId()=='TW03' then
        call TV_GrenadeLaunch(h,GetSpellTargetX(),GetSpellTargetY(),GetUnitAbilityLevel(h,'TRW1'),3)
    elseif GetUnitTypeId(h)=='HT07' and GetSpellAbilityId()=='TW04' then
        call TV_GrenadeLaunch(h,GetSpellTargetX(),GetSpellTargetY(),GetUnitAbilityLevel(h,'TRW1'),4)
    elseif GetUnitTypeId(h)=='HT07' and GetSpellAbilityId()=='TW05' then
        call TV_GrenadeLaunch(h,GetSpellTargetX(),GetSpellTargetY(),GetUnitAbilityLevel(h,'TRW1'),5)
    endif
    set h=null
endfunction
function TV_FireGrenadeInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerUnitEvent(t,Player(p),EVENT_PLAYER_UNIT_SPELL_EFFECT,null)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_FireGrenadeCast)
    set t=null
endfunction
// QA diagnostic: target distances 0, 274, 276, and allied unit inside.
function TV_FireQAEnd takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit u
    local integer i=1
    loop
        exitwhen i>4
        set u=LoadUnitHandle(udg_BY_Timers,k,i)
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA fire target "+I2S(i)+" hp "+R2S(GetWidgetLife(u)))
        call RemoveUnit(u)
        set i=i+1
    endloop
    call FlushChildHashtable(udg_BY_Timers,k)
    call DestroyTimer(t)
    set u=null
    set h=null
    set t=null
endfunction
function TV_FireQA takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local timer t
    local unit u
    local real x
    local real y
    local integer k
    local integer i=1
    local integer rank=1
    if h!=null and GetUnitTypeId(h)=='HT07' then
        if GetEventPlayerChatString()=="-fire20" then
            set rank=20
        endif
        set x=GetUnitX(h)+400.00
        set y=GetUnitY(h)
        set t=CreateTimer()
        set k=GetHandleId(t)
        call SaveUnitHandle(udg_BY_Timers,k,0,h)
        loop
            exitwhen i>4
            if i==4 then
                set u=CreateUnit(p,'tvDT',x,y,270.00)
            else
                set u=CreateUnit(Player(10),'tvDT',x,y,270.00)
            endif
            call SetUnitPathing(u,false)
            if i==2 then
                call SetUnitX(u,x+274.00)
            elseif i==3 then
                call SetUnitX(u,x+276.00)
            else
                call SetUnitX(u,x)
            endif
            call SetUnitY(u,y)
            call PauseUnit(u,true)
            call SaveUnitHandle(udg_BY_Timers,k,i,u)
            set i=i+1
        endloop
        call PauseUnit(h,true)
        call TV_FireGrenadeStart(h,x,y,rank)
        call TimerStart(t,4.50,false,function TV_FireQAEnd)
        call DisplayTimedTextToPlayer(p,0,0,40,"QA fire test rank "+I2S(rank)+" agility "+I2S(GetHeroAgi(h,true)))
    endif
    set u=null
    set t=null
    set h=null
    set p=null
endfunction
// QA movement and overlap scenario. First enters at 1.5 s and leaves at 3.5 s.
function TV_FireQAMoveTick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit u=LoadUnitHandle(udg_BY_Timers,k,1)
    local integer stage=LoadInteger(udg_BY_Timers,k,2)
    local real x=LoadReal(udg_BY_Timers,k,3)
    local real y=LoadReal(udg_BY_Timers,k,4)
    if stage==0 then
        call SetUnitX(u,x)
        call SetUnitY(u,y)
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA fire moving target enters, hp "+R2S(GetWidgetLife(u)))
        call SaveInteger(udg_BY_Timers,k,2,1)
        call TimerStart(t,2.00,false,function TV_FireQAMoveTick)
    elseif stage==1 then
        call SetUnitX(u,x+400.00)
        call SetUnitY(u,y)
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA fire moving target leaves, hp "+R2S(GetWidgetLife(u)))
        call SaveInteger(udg_BY_Timers,k,2,2)
        call TimerStart(t,1.00,false,function TV_FireQAMoveTick)
    else
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA fire moving target final hp "+R2S(GetWidgetLife(u)))
        call RemoveUnit(u)
        call FlushChildHashtable(udg_BY_Timers,k)
        call DestroyTimer(t)
    endif
    set u=null
    set h=null
    set t=null
endfunction
function TV_FireQAOverlapTick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit u=LoadUnitHandle(udg_BY_Timers,k,1)
    local integer stage=LoadInteger(udg_BY_Timers,k,2)
    local real x=LoadReal(udg_BY_Timers,k,3)
    local real y=LoadReal(udg_BY_Timers,k,4)
    if stage==0 then
        call TV_FireGrenadeStart(h,x,y,1)
        call SaveInteger(udg_BY_Timers,k,2,1)
        call TimerStart(t,4.50,false,function TV_FireQAOverlapTick)
    else
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA fire overlapping final hp "+R2S(GetWidgetLife(u)))
        call RemoveUnit(u)
        call FlushChildHashtable(udg_BY_Timers,k)
        call DestroyTimer(t)
    endif
    set u=null
    set h=null
    set t=null
endfunction
function TV_FireQADeathTick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit u=LoadUnitHandle(udg_BY_Timers,k,1)
    if LoadInteger(udg_BY_Timers,k,2)==0 then
        call KillUnit(h)
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA fire hero killed during flight")
        call SaveInteger(udg_BY_Timers,k,2,1)
        call TimerStart(t,4.70,false,function TV_FireQADeathTick)
    else
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA fire death final hp "+R2S(GetWidgetLife(u)))
        call RemoveUnit(u)
        call FlushChildHashtable(udg_BY_Timers,k)
        call DestroyTimer(t)
    endif
    set h=null
    set u=null
    set t=null
endfunction
function TV_FireQAScenario takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local unit u
    local timer t
    local integer k
    local real x
    local real y
    if h!=null and GetUnitTypeId(h)=='HT07' then
        set x=GetUnitX(h)+400.00
        set y=GetUnitY(h)
        if GetEventPlayerChatString()=="-firemove" then
            set u=CreateUnit(Player(10),'tvDT',x+400.00,y,270.00)
        else
            set u=CreateUnit(Player(10),'tvDT',x,y,270.00)
        endif
        call SetUnitPathing(u,false)
        if GetEventPlayerChatString()=="-firemove" then
            call SetUnitX(u,x+400.00)
        else
            call SetUnitX(u,x)
        endif
        call SetUnitY(u,y)
        call PauseUnit(u,true)
        call PauseUnit(h,true)
        set t=CreateTimer()
        set k=GetHandleId(t)
        call SaveUnitHandle(udg_BY_Timers,k,0,h)
        call SaveUnitHandle(udg_BY_Timers,k,1,u)
        call SaveReal(udg_BY_Timers,k,3,x)
        call SaveReal(udg_BY_Timers,k,4,y)
        if GetEventPlayerChatString()=="-firedeath" then
            call TV_GrenadeLaunch(h,x,y,1,2)
            call TimerStart(t,0.30,false,function TV_FireQADeathTick)
        else
            call TV_FireGrenadeStart(h,x,y,1)
            if GetEventPlayerChatString()=="-firemove" then
                call TimerStart(t,1.50,false,function TV_FireQAMoveTick)
            else
                call TimerStart(t,0.50,false,function TV_FireQAOverlapTick)
            endif
        endif
    endif
    set t=null
    set u=null
    set h=null
    set p=null
endfunction
function TV_FireQAScenarioInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-firedeath",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-firemove",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-fireoverlap",true)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_FireQAScenario)
    set t=null
endfunction
function TV_FireQAInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-firetest",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-fire20",true)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_FireQA)
    set t=null
endfunction
// QA: exercise the shared flight path with poison rank 20 on a controlled target.
function TV_PoisonFlightQAFinish takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit u=LoadUnitHandle(udg_BY_Timers,k,1)
    call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA poison rank20 flight final hp "+R2S(GetWidgetLife(u))+" watch "+TV_QABool(LoadTimerHandle(udg_BY_Timers,GetHandleId(u),78300+GetPlayerId(GetOwningPlayer(h))+1)!=null))
    call RemoveUnit(u)
    call FlushChildHashtable(udg_BY_Timers,k)
    call DestroyTimer(t)
    set h=null
    set u=null
    set t=null
endfunction
function TV_PoisonFlightQA takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local unit u
    local timer t
    if h!=null and GetUnitTypeId(h)=='HT07' then
        set u=CreateUnit(Player(10),'tvDT',GetUnitX(h)+400.00,GetUnitY(h),270.00)
        call SetUnitPathing(u,false)
        call PauseUnit(u,true)
        call PauseUnit(h,true)
        set t=CreateTimer()
        call SaveUnitHandle(udg_BY_Timers,GetHandleId(t),0,h)
        call SaveUnitHandle(udg_BY_Timers,GetHandleId(t),1,u)
        call TV_GrenadeLaunch(h,GetUnitX(u),GetUnitY(u),20,3)
        call TimerStart(t,6.20,false,function TV_PoisonFlightQAFinish)
    endif
    set h=null
    set u=null
    set t=null
    set p=null
endfunction
function TV_PoisonFlightQAInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-poisonflight20",true)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_PoisonFlightQA)
    set t=null
endfunction
// QA: move an independently poisoned test target smoothly without touching other heroes.
function TV_PoisonMoveQATick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit u=LoadUnitHandle(udg_BY_Timers,k,1)
    local integer n=LoadInteger(udg_BY_Timers,k,2)+1
    if u!=null and n<=60 then
        call SetUnitX(u,LoadReal(udg_BY_Timers,k,3)+I2R(n)*5.00)
        call SaveInteger(udg_BY_Timers,k,2,n)
    else
        if h!=null and u!=null then
            call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,30,"QA moving poison final hp "+R2S(GetWidgetLife(u))+" watch "+TV_QABool(LoadTimerHandle(udg_BY_Timers,GetHandleId(u),78300+GetPlayerId(GetOwningPlayer(h))+1)!=null))
            call RemoveUnit(u)
        endif
        call FlushChildHashtable(udg_BY_Timers,k)
        call DestroyTimer(t)
    endif
    set u=null
    set h=null
    set t=null
endfunction
function TV_PoisonMoveQA takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local unit u
    local timer t
    local integer k
    if h!=null and GetUnitTypeId(h)=='HT07' then
        set u=CreateUnit(Player(10),'tvDT',GetUnitX(h)+100.00,GetUnitY(h)+100.00,270.00)
        call SetUnitPathing(u,false)
        call PauseUnit(u,true)
        call PauseUnit(h,true)
        call TV_PoisonApply(h,u,83.75)
        set t=CreateTimer()
        set k=GetHandleId(t)
        call SaveUnitHandle(udg_BY_Timers,k,0,h)
        call SaveUnitHandle(udg_BY_Timers,k,1,u)
        call SaveReal(udg_BY_Timers,k,3,GetUnitX(u))
        call TimerStart(t,0.10,true,function TV_PoisonMoveQATick)
        call DisplayTimedTextToPlayer(p,0,0,30,"QA moving poison starts")
    endif
    set t=null
    set h=null
    set u=null
    set p=null
endfunction
function TV_PoisonMoveQAInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-poisonmove",true)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_PoisonMoveQA)
    set t=null
endfunction

// QA: full flight formula at rank 20, without normal progression.
function TV_IceFlightQACleanup takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local unit u=LoadUnitHandle(udg_BY_Timers,GetHandleId(t),0)
    if u!=null then
        call RemoveUnit(u)
    endif
    call FlushChildHashtable(udg_BY_Timers,GetHandleId(t))
    call DestroyTimer(t)
    set u=null
    set t=null
endfunction
function TV_IceFlightQA takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local unit u
    local timer t
    if h!=null and GetUnitTypeId(h)=='HT07' then
        set u=CreateUnit(Player(10),'tvDT',GetUnitX(h)+400.00,GetUnitY(h),270.00)
        call SetUnitPathing(u,false)
        call PauseUnit(u,true)
        call PauseUnit(h,true)
        call TV_GrenadeLaunch(h,GetUnitX(u),GetUnitY(u),20,1)
        set t=CreateTimer()
        call SaveUnitHandle(udg_BY_Timers,GetHandleId(t),0,u)
        call TimerStart(t,4.00,false,function TV_IceFlightQACleanup)
    endif
    set t=null
    set h=null
    set u=null
    set p=null
endfunction
function TV_IceFlightQAInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-iceflight20",true)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_IceFlightQA)
    set t=null
endfunction

// QA W5: hero dies during flight, then target is checked after the area ends.
function TV_VoidDeathKillQA takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local unit h=LoadUnitHandle(udg_BY_Timers,GetHandleId(t),0)
    if h!=null then
        call KillUnit(h)
    endif
    call FlushChildHashtable(udg_BY_Timers,GetHandleId(t))
    call DestroyTimer(t)
    set h=null
    set t=null
endfunction
function TV_VoidDeathEndQA takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit u=LoadUnitHandle(udg_BY_Timers,k,1)
    if h!=null and u!=null then
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA void death target hp "+R2S(GetWidgetLife(u))+" hero hp "+R2S(GetWidgetLife(h))+" target dx "+R2S(GetUnitX(u)-LoadReal(udg_BY_Timers,k,2)))
        call RemoveUnit(u)
    endif
    call FlushChildHashtable(udg_BY_Timers,k)
    call DestroyTimer(t)
    set h=null
    set u=null
    set t=null
endfunction
function TV_VoidDeathQA takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local unit u
    local timer t
    local real x
    local real y
    if h!=null and GetUnitTypeId(h)=='HT07' and GetWidgetLife(h)>0.405 then
        set x=GetUnitX(h)-1800.00
        set y=GetUnitY(h)
        set u=CreateUnit(Player(10),'tvDT',x+200.00,y,0.00)
        call SetUnitPathing(u,false)
        call SetUnitX(u,x+200.00)
        call SetUnitY(u,y)
        call PauseUnit(u,true)
        call DisplayTimedTextToPlayer(p,0,0,40,"QA void death initial target "+R2S(GetWidgetLife(u))+" hero "+R2S(GetWidgetLife(h)))
        call TV_GrenadeLaunch(h,x,y,1,5)
        set t=CreateTimer()
        call SaveUnitHandle(udg_BY_Timers,GetHandleId(t),0,h)
        call TimerStart(t,0.30,false,function TV_VoidDeathKillQA)
        set t=CreateTimer()
        call SaveUnitHandle(udg_BY_Timers,GetHandleId(t),0,h)
        call SaveUnitHandle(udg_BY_Timers,GetHandleId(t),1,u)
        call SaveReal(udg_BY_Timers,GetHandleId(t),2,x)
        call TimerStart(t,4.20,false,function TV_VoidDeathEndQA)
    endif
    set u=null
    set h=null
    set t=null
    set p=null
endfunction
function TV_VoidDeathQAInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-voiddeath",true)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_VoidDeathQA)
    set t=null
endfunction
