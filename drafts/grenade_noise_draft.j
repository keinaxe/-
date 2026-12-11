// QA only: no direct damage; single registered map boss gets curse, others stun.
// The custom Storm Bolt and Curse categories may interact with other effects.
function TV_NoiseControl takes unit h, unit u, boolean boss returns nothing
    local unit d=CreateUnit(GetOwningPlayer(h),'nDU1',GetUnitX(u),GetUnitY(u),0.00)
    call UnitAddAbility(d,'Aloc')
    call SetUnitInvulnerable(d,true)
    call SetUnitPathing(d,false)
    if boss then
        call UnitAddAbility(d,'TVNU')
        call IssueTargetOrder(d,"curse",u)
    else
        call UnitAddAbility(d,'TVNX')
        call IssueTargetOrder(d,"thunderbolt",u)
    endif
    call UnitApplyTimedLife(d,'BTLF',2.00)
    set d=null
endfunction
function TV_NoiseImpact takes unit h, real x, real y returns nothing
    local group g=CreateGroup()
    local unit u
    local real dx
    local real dy
    call DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Other\\ThunderClap\\ThunderClapCaster.mdl",x,y))
    call GroupEnumUnitsInRange(g,x,y,275.00,null)
    loop
        set u=FirstOfGroup(g)
        exitwhen u==null
        call GroupRemoveUnit(g,u)
        set dx=GetUnitX(u)-x
        set dy=GetUnitY(u)-y
        if dx*dx+dy*dy<=75625.00 then
            if u==udg_CDBoss and h!=null and GetWidgetLife(u)>0.405 and IsUnitEnemy(u,GetOwningPlayer(h)) then
                // Boss rule is unconditional on magic immunity: blind, never stun.
                call TV_NoiseControl(h,u,true)
            elseif h!=null and GetWidgetLife(u)>0.405 and IsUnitEnemy(u,GetOwningPlayer(h)) and not IsUnitType(u,UNIT_TYPE_STRUCTURE) then
                call TV_NoiseControl(h,u,false)
            endif
        endif
    endloop
    call DestroyGroup(g)
    set u=null
    set g=null
endfunction
// Experimental universal-category Curse; not connected to W4 until verified.
function TV_NoiseUniversalQA takes unit h, unit u returns nothing
    local unit d=CreateUnit(GetOwningPlayer(h),'nDU1',GetUnitX(u),GetUnitY(u),0.00)
    local boolean ok
    call UnitAddAbility(d,'Aloc')
    call UnitAddAbility(d,'TVNU')
    set ok=IssueTargetOrder(d,"curse",u)
    call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA universal curse order "+TV_QABool(ok))
    call UnitApplyTimedLife(d,'BTLF',2.00)
    set d=null
endfunction
// Isolated experiment, not yet connected to W4.
function TV_NoiseUniversalStunQA takes unit h, unit u returns nothing
    local unit d=CreateUnit(GetOwningPlayer(h),'nDU1',GetUnitX(u),GetUnitY(u),0.00)
    local boolean ok
    call UnitAddAbility(d,'Aloc')
    call UnitAddAbility(d,'TVNX')
    set ok=IssueTargetOrder(d,"thunderbolt",u)
    call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA universal stun immune "+TV_QABool(IsUnitType(u,UNIT_TYPE_MAGIC_IMMUNE))+" order "+TV_QABool(ok))
    call UnitApplyTimedLife(d,'BTLF',2.00)
    set d=null
endfunction
// QA trace includes effect source and exact timer phase, including stun expiry.
function TV_NoiseTraceDamage takes nothing returns nothing
    local unit u=GetTriggerUnit()
    local unit source=GetEventDamageSource()
    local timer clock=LoadTimerHandle(udg_BY_Timers,GetHandleId(u),78530)
    if clock!=null then
        call DisplayTimedTextToPlayer(Player(0),0,0,40,"QA trace target "+I2S(LoadInteger(udg_BY_Timers,GetHandleId(u),78531))+" time "+R2S(TimerGetElapsed(clock))+" amount "+R2S(GetEventDamage())+" source "+I2S(GetUnitTypeId(source))+" stun "+I2S(GetUnitAbilityLevel(u,'BPSE'))+" blind "+I2S(GetUnitAbilityLevel(u,'BTVN')))
    endif
    set u=null
    set source=null
    set clock=null
endfunction
// QA uses one artificial boss and one ordinary unit: no previous hero spawned.
function TV_NoiseQATick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit a=LoadUnitHandle(udg_BY_Timers,k,1)
    local unit b=LoadUnitHandle(udg_BY_Timers,k,2)
    local integer n=LoadInteger(udg_BY_Timers,k,3)+1
    if h!=null and a!=null and b!=null then
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA noise step "+I2S(n)+" normal hp "+R2S(GetWidgetLife(a))+" stun "+I2S(GetUnitAbilityLevel(a,'BPSE'))+" boss hp "+R2S(GetWidgetLife(b))+" stun "+I2S(GetUnitAbilityLevel(b,'BPSE'))+" blind "+I2S(GetUnitAbilityLevel(b,'BTVN'))+" dx "+R2S(GetUnitX(a)-LoadReal(udg_BY_Timers,k,4))+"/"+R2S(GetUnitX(b)-LoadReal(udg_BY_Timers,k,5)))
    endif
    if n>=12 or h==null or a==null or b==null then
        if LoadTriggerHandle(udg_BY_Timers,k,8)!=null then
            call RemoveSavedHandle(udg_BY_Timers,GetHandleId(a),78530)
            call RemoveSavedInteger(udg_BY_Timers,GetHandleId(a),78531)
            call RemoveSavedHandle(udg_BY_Timers,GetHandleId(b),78530)
            call RemoveSavedInteger(udg_BY_Timers,GetHandleId(b),78531)
            call RemoveSavedHandle(udg_BY_Timers,GetHandleId(LoadUnitHandle(udg_BY_Timers,k,9)),78530)
            call RemoveSavedInteger(udg_BY_Timers,GetHandleId(LoadUnitHandle(udg_BY_Timers,k,9)),78531)
        endif
        if udg_CDBoss==b then
            set udg_CDBoss=null
        endif
        if a!=null then
            call RemoveUnit(a)
        endif
        if b!=null then
            call RemoveUnit(b)
        endif
        if LoadTriggerHandle(udg_BY_Timers,k,8)!=null then
            call DestroyTrigger(LoadTriggerHandle(udg_BY_Timers,k,8))
            call DestroyTimer(LoadTimerHandle(udg_BY_Timers,k,7))
            set a=LoadUnitHandle(udg_BY_Timers,k,9)
            if a!=null then
                call RemoveUnit(a)
            endif
        endif
        call FlushChildHashtable(udg_BY_Timers,k)
        call DestroyTimer(t)
    else
        call SaveInteger(udg_BY_Timers,k,3,n)
    endif
    set a=null
    set b=null
    set h=null
    set t=null
endfunction
function TV_NoiseQA takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local unit a
    local unit b
    local timer t
    local real x
    local real y
    local integer k
    local trigger damageTrig
    local timer clock
    local unit c
    if h!=null and GetUnitTypeId(h)=='HT07' and udg_CDBoss==null then
        set x=GetUnitX(h)-1800.00
        set y=GetUnitY(h)
        set a=CreateUnit(Player(10),'tvMV',x-80.00,y-60.00,0.00)
        if GetEventPlayerChatString()=="-noisestunimmune" then
            call UnitAddAbility(a,'Amim')
        endif
        if GetEventPlayerChatString()=="-noisereal" then
            set b=CreateUnit(Player(10),'nB01',x+80.00,y+60.00,0.00)
        else
            set b=CreateUnit(Player(10),'tvMV',x+80.00,y+60.00,0.00)
            if GetEventPlayerChatString()=="-noiseimmune" then
                call UnitAddAbility(b,'Amim')
            endif
        endif
        call SetUnitPathing(a,false)
        call SetUnitPathing(b,false)
        call PauseUnit(h,true)
        set udg_CDBoss=b
        set t=CreateTimer()
        set k=GetHandleId(t)
        call SaveReal(udg_BY_Timers,k,4,GetUnitX(a))
        call SaveReal(udg_BY_Timers,k,5,GetUnitX(b))
        call IssuePointOrder(a,"move",GetUnitX(a)+1300.00,GetUnitY(a))
        call IssuePointOrder(b,"move",GetUnitX(b)+1300.00,GetUnitY(b))
        call DisplayTimedTextToPlayer(p,0,0,40,"QA noise boss type "+I2S(GetUnitTypeId(b))+" immune "+TV_QABool(IsUnitType(b,UNIT_TYPE_MAGIC_IMMUNE))+" initial hp "+R2S(GetWidgetLife(b)))
        if GetEventPlayerChatString()=="-noisedamage" then
            set c=CreateUnit(Player(10),'tvMV',x-500.00,y,0.00)
            set clock=CreateTimer()
            call TimerStart(clock,1000.00,false,null)
            set damageTrig=CreateTrigger()
            call TriggerAddAction(damageTrig,function TV_NoiseTraceDamage)
            call TriggerRegisterUnitEvent(damageTrig,a,EVENT_UNIT_DAMAGED)
            call TriggerRegisterUnitEvent(damageTrig,b,EVENT_UNIT_DAMAGED)
            call TriggerRegisterUnitEvent(damageTrig,c,EVENT_UNIT_DAMAGED)
            call SaveTimerHandle(udg_BY_Timers,GetHandleId(a),78530,clock)
            call SaveTimerHandle(udg_BY_Timers,GetHandleId(b),78530,clock)
            call SaveTimerHandle(udg_BY_Timers,GetHandleId(c),78530,clock)
            call SaveInteger(udg_BY_Timers,GetHandleId(a),78531,1)
            call SaveInteger(udg_BY_Timers,GetHandleId(b),78531,2)
            call SaveInteger(udg_BY_Timers,GetHandleId(c),78531,3)
            call SaveTimerHandle(udg_BY_Timers,k,7,clock)
            call SaveTriggerHandle(udg_BY_Timers,k,8,damageTrig)
            call SaveUnitHandle(udg_BY_Timers,k,9,c)
        endif
        call TV_NoiseImpact(h,x,y)
        if GetEventPlayerChatString()=="-noisestunimmune" then
            call TV_NoiseUniversalStunQA(h,a)
        endif
        call SaveUnitHandle(udg_BY_Timers,k,0,h)
        call SaveUnitHandle(udg_BY_Timers,k,1,a)
        call SaveUnitHandle(udg_BY_Timers,k,2,b)
        call TimerStart(t,0.25,true,function TV_NoiseQATick)
    endif
    set t=null
    set clock=null
    set damageTrig=null
    set c=null
    set a=null
    set b=null
    set h=null
    set p=null
endfunction
function TV_NoiseQAInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-noisetest",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-noisedamage",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-noisereal",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-noisestunimmune",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-noiseimmune",true)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_NoiseQA)
    set t=null
endfunction
// QA: count initiated attacks vs damage events under refreshed blind and control.
function TV_NoiseMissQAAttack takes nothing returns nothing
    local unit s=GetAttacker()
    local integer k=GetHandleId(s)
    if GetUnitTypeId(s)=='tvAS' and LoadBoolean(udg_BY_Timers,k,78410) then
        call SaveInteger(udg_BY_Timers,k,78411,LoadInteger(udg_BY_Timers,k,78411)+1)
    endif
    set s=null
endfunction
function TV_NoiseMissQADamage takes nothing returns nothing
    local unit s=GetEventDamageSource()
    local integer k=GetHandleId(s)
    if GetUnitTypeId(s)=='tvAS' and LoadBoolean(udg_BY_Timers,k,78410) and GetEventDamage()>0.00 then
        call SaveInteger(udg_BY_Timers,k,78412,LoadInteger(udg_BY_Timers,k,78412)+1)
    endif
    set s=null
endfunction
function TV_NoiseMissQATick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit a=LoadUnitHandle(udg_BY_Timers,k,1)
    local unit b=LoadUnitHandle(udg_BY_Timers,k,2)
    local unit c=LoadUnitHandle(udg_BY_Timers,k,3)
    local unit d=LoadUnitHandle(udg_BY_Timers,k,4)
    local trigger attackWatch=LoadTriggerHandle(udg_BY_Timers,k,5)
    local trigger damageWatch=LoadTriggerHandle(udg_BY_Timers,k,6)
    local integer n=LoadInteger(udg_BY_Timers,k,7)+1
    if n<12 and h!=null and a!=null then
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA blind refresh "+I2S(n)+" buff "+I2S(GetUnitAbilityLevel(a,'BTVN')))
        call TV_NoiseControl(h,a,true)
        call SaveInteger(udg_BY_Timers,k,7,n)
    else
        if h!=null and a!=null and b!=null then
            call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA miss blind attempts "+I2S(LoadInteger(udg_BY_Timers,GetHandleId(a),78411))+" hits "+I2S(LoadInteger(udg_BY_Timers,GetHandleId(a),78412))+" control attempts "+I2S(LoadInteger(udg_BY_Timers,GetHandleId(b),78411))+" hits "+I2S(LoadInteger(udg_BY_Timers,GetHandleId(b),78412)))
        endif
        if a!=null then
            call FlushChildHashtable(udg_BY_Timers,GetHandleId(a))
            call RemoveUnit(a)
        endif
        if b!=null then
            call FlushChildHashtable(udg_BY_Timers,GetHandleId(b))
            call RemoveUnit(b)
        endif
        if c!=null then
            call RemoveUnit(c)
        endif
        if d!=null then
            call RemoveUnit(d)
        endif
        call DestroyTrigger(attackWatch)
        call DestroyTrigger(damageWatch)
        call FlushChildHashtable(udg_BY_Timers,k)
        call DestroyTimer(t)
    endif
    set attackWatch=null
    set damageWatch=null
    set h=null
    set a=null
    set b=null
    set c=null
    set d=null
    set t=null
endfunction
function TV_NoiseMissQA takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local unit a
    local unit b
    local unit c
    local unit d
    local trigger attackWatch
    local trigger damageWatch
    local timer t
    local integer k
    local real x
    local real y
    if h!=null and GetUnitTypeId(h)=='HT07' then
        set x=GetUnitX(h)-1800.00
        set y=GetUnitY(h)
        set a=CreateUnit(Player(10),'tvAS',x,y,0.00)
        set b=CreateUnit(Player(10),'tvAS',x,y+250.00,0.00)
        if GetEventPlayerChatString()=="-noisemissimmune" then
            call UnitAddAbility(a,'Amim')
        endif
        call DisplayTimedTextToPlayer(p,0,0,40,"QA miss attacker magic immune "+TV_QABool(IsUnitType(a,UNIT_TYPE_MAGIC_IMMUNE)))
        set c=CreateUnit(p,'tvDT',x+200.00,y,180.00)
        set d=CreateUnit(p,'tvDT',x+200.00,y+250.00,180.00)
        call SetUnitPathing(a,false)
        call SetUnitPathing(b,false)
        call SetUnitPathing(c,false)
        call SetUnitPathing(d,false)
        call PauseUnit(c,true)
        call PauseUnit(d,true)
        call PauseUnit(h,true)
        call SaveBoolean(udg_BY_Timers,GetHandleId(a),78410,true)
        call SaveBoolean(udg_BY_Timers,GetHandleId(b),78410,true)
        set attackWatch=CreateTrigger()
        call TriggerRegisterUnitEvent(attackWatch,c,EVENT_UNIT_ATTACKED)
        call TriggerRegisterUnitEvent(attackWatch,d,EVENT_UNIT_ATTACKED)
        call TriggerAddAction(attackWatch,function TV_NoiseMissQAAttack)
        set damageWatch=CreateTrigger()
        call TriggerRegisterUnitEvent(damageWatch,c,EVENT_UNIT_DAMAGED)
        call TriggerRegisterUnitEvent(damageWatch,d,EVENT_UNIT_DAMAGED)
        call TriggerAddAction(damageWatch,function TV_NoiseMissQADamage)
        call TV_NoiseControl(h,a,true)
        call IssueTargetOrder(a,"attack",c)
        call IssueTargetOrder(b,"attack",d)
        set t=CreateTimer()
        set k=GetHandleId(t)
        call SaveUnitHandle(udg_BY_Timers,k,0,h)
        call SaveUnitHandle(udg_BY_Timers,k,1,a)
        call SaveUnitHandle(udg_BY_Timers,k,2,b)
        call SaveUnitHandle(udg_BY_Timers,k,3,c)
        call SaveUnitHandle(udg_BY_Timers,k,4,d)
        call SaveTriggerHandle(udg_BY_Timers,k,5,attackWatch)
        call SaveTriggerHandle(udg_BY_Timers,k,6,damageWatch)
        call TimerStart(t,2.00,true,function TV_NoiseMissQATick)
    endif
    set attackWatch=null
    set damageWatch=null
    set t=null
    set a=null
    set b=null
    set c=null
    set d=null
    set h=null
    set p=null
endfunction
function TV_NoiseMissQAInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-noisemiss",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-noisemissimmune",true)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_NoiseMissQA)
    set t=null
endfunction

// QA reads status of a test target spawned by -icespawn.
function TV_NoiseStatusQA takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local unit u
    if h!=null and GetUnitTypeId(h)=='HT07' then
        set u=LoadUnitHandle(udg_BY_Timers,GetHandleId(h),78360)
        if u!=null then
            call DisplayTimedTextToPlayer(p,0,0,40,"QA noise target hp "+R2S(GetWidgetLife(u))+" stun "+I2S(GetUnitAbilityLevel(u,'BPSE'))+" blind "+I2S(GetUnitAbilityLevel(u,'BTVN')))
        endif
    endif
    set u=null
    set h=null
    set p=null
endfunction
function TV_NoiseStatusQAInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-noisestatus",true)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_NoiseStatusQA)
    set t=null
endfunction

// QA observes all damage events, including zero-valued events on test units.
function TV_NoiseBoundsDamageQA takes nothing returns nothing
    local unit u=GetTriggerUnit()
    local integer k=GetHandleId(u)
    call SaveInteger(udg_BY_Timers,k,78520,LoadInteger(udg_BY_Timers,k,78520)+1)
    call DisplayTimedTextToPlayer(Player(0),0,0,40,"QA noise damage event amount "+R2S(GetEventDamage()))
    set u=null
endfunction
// QA: isolated radius and filtering; fixed positions with pathing disabled.
function TV_NoiseBoundsTick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit u
    local integer i=1
    loop
        exitwhen i>6
        set u=LoadUnitHandle(udg_BY_Timers,k,i)
        if u!=null and h!=null then
            call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA noise bounds "+I2S(i)+" x "+R2S(GetUnitX(u)-LoadReal(udg_BY_Timers,k,7))+" hp "+R2S(GetWidgetLife(u))+" stun "+I2S(GetUnitAbilityLevel(u,'BPSE'))+" blind "+I2S(GetUnitAbilityLevel(u,'BTVN'))+" immune "+TV_QABool(IsUnitType(u,UNIT_TYPE_MAGIC_IMMUNE))+" damage-events "+I2S(LoadInteger(udg_BY_Timers,GetHandleId(u),78520)))
            call RemoveSavedInteger(udg_BY_Timers,GetHandleId(u),78520)
            if u==udg_CDBoss then
                set udg_CDBoss=null
            endif
            call RemoveUnit(u)
        endif
        set i=i+1
    endloop
    call DestroyTrigger(LoadTriggerHandle(udg_BY_Timers,k,8))
    call FlushChildHashtable(udg_BY_Timers,k)
    call DestroyTimer(t)
    set u=null
    set h=null
    set t=null
endfunction
function TV_NoiseBoundsQA takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local unit u
    local timer t
    local integer k
    local integer i=1
    local trigger damageTrig
    local real x
    local real y
    local real offset
    if h!=null and GetUnitTypeId(h)=='HT07' and udg_CDBoss==null then
        set x=GetUnitX(h)-1800.00
        set y=GetUnitY(h)
        set t=CreateTimer()
        set k=GetHandleId(t)
        call SaveUnitHandle(udg_BY_Timers,k,0,h)
        call SaveReal(udg_BY_Timers,k,7,x)
        set damageTrig=CreateTrigger()
        call TriggerAddAction(damageTrig,function TV_NoiseBoundsDamageQA)
        call SaveTriggerHandle(udg_BY_Timers,k,8,damageTrig)
        loop
            exitwhen i>6
            set offset=0.00
            if i==2 then
                set offset=274.00
            elseif i==3 then
                set offset=275.00
            elseif i==4 then
                set offset=276.00
            endif
            if i==5 then
                set u=CreateUnit(p,'tvDT',x,y,0.00)
            else
                set u=CreateUnit(Player(10),'tvDT',x,y,0.00)
            endif
            call SetUnitPathing(u,false)
            call SetUnitX(u,x+offset)
            call SetUnitY(u,y)
            if i==6 then
                call UnitAddAbility(u,'Amim')
            endif
            call SaveUnitHandle(udg_BY_Timers,k,i,u)
            call TriggerRegisterUnitEvent(damageTrig,u,EVENT_UNIT_DAMAGED)
            set i=i+1
        endloop
        call TV_NoiseImpact(h,x,y)
        call TimerStart(t,0.25,false,function TV_NoiseBoundsTick)
    endif
    set u=null
    set t=null
    set h=null
    set p=null
endfunction
function TV_NoiseBoundsQAInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-noisebounds",true)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_NoiseBoundsQA)
    set t=null
endfunction

// Snapshot mana on the next game tick, after the spell-effect event.
function TV_NoiseManaAfterQA takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local unit h=LoadUnitHandle(udg_BY_Timers,GetHandleId(t),0)
    if h!=null then
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA W4 mana next tick "+R2S(GetUnitState(h,UNIT_STATE_MANA)))
    endif
    call FlushChildHashtable(udg_BY_Timers,GetHandleId(t))
    call DestroyTimer(t)
    set h=null
    set t=null
endfunction
// QA-only: issue actual acidbomb orders and count actual spell effects while cooldown runs.
function TV_NoiseCooldownEffect takes nothing returns nothing
    local unit h=GetTriggerUnit()
    local timer clock=LoadTimerHandle(udg_BY_Timers,GetHandleId(h),78500)
    local timer nextTick
    if GetSpellAbilityId()=='TW04' and clock!=null then
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA W4 EFFECT at "+R2S(TimerGetElapsed(clock))+" mana "+R2S(GetUnitState(h,UNIT_STATE_MANA)))
        set nextTick=CreateTimer()
        call SaveUnitHandle(udg_BY_Timers,GetHandleId(nextTick),0,h)
        call TimerStart(nextTick,0.00,false,function TV_NoiseManaAfterQA)
    endif
    set nextTick=null
    set clock=null
    set h=null
endfunction
function TV_NoiseCooldownTick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local integer n=LoadInteger(udg_BY_Timers,k,1)+1
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local timer clock
    local boolean ok
    if h!=null and (n==1 or n==63 or n==67) then
        set clock=LoadTimerHandle(udg_BY_Timers,GetHandleId(h),78500)
        set ok=IssuePointOrder(h,"acidbomb",GetUnitX(h)+300.00,GetUnitY(h))
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA W4 order step "+I2S(n)+" elapsed "+R2S(TimerGetElapsed(clock))+" accepted "+TV_QABool(ok)+" mana "+R2S(GetUnitState(h,UNIT_STATE_MANA)))
    endif
    if n>=72 or h==null then
        if h!=null then
            set clock=LoadTimerHandle(udg_BY_Timers,GetHandleId(h),78500)
            call RemoveSavedHandle(udg_BY_Timers,GetHandleId(h),78500)
            call DestroyTimer(clock)
        endif
        call FlushChildHashtable(udg_BY_Timers,k)
        call DestroyTimer(t)
    else
        call SaveInteger(udg_BY_Timers,k,1,n)
    endif
    set h=null
    set clock=null
    set t=null
endfunction
function TV_NoiseCooldownQA takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local timer t
    local timer clock
    if h!=null and GetUnitTypeId(h)=='HT07' and GetUnitAbilityLevel(h,'TW04')>0 and LoadTimerHandle(udg_BY_Timers,GetHandleId(h),78500)==null then
        call IssueImmediateOrder(h,"stop")
        call SetUnitState(h,UNIT_STATE_MANA,GetUnitState(h,UNIT_STATE_MAX_MANA))
        set clock=CreateTimer()
        call SaveTimerHandle(udg_BY_Timers,GetHandleId(h),78500,clock)
        call TimerStart(clock,1000.00,false,null)
        set t=CreateTimer()
        call SaveUnitHandle(udg_BY_Timers,GetHandleId(t),0,h)
        call DisplayTimedTextToPlayer(p,0,0,40,"QA W4 initial mana "+R2S(GetUnitState(h,UNIT_STATE_MANA))+" rank "+I2S(GetUnitAbilityLevel(h,'TW04')))
        call TimerStart(t,0.25,true,function TV_NoiseCooldownTick)
    else
        call DisplayTimedTextToPlayer(p,0,0,40,"QA select W4 first; no concurrent test")
    endif
    set t=null
    set clock=null
    set h=null
    set p=null
endfunction
function TV_NoiseCooldownQAInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local trigger fxTrig=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-noisecool",true)
        call TriggerRegisterPlayerUnitEvent(fxTrig,Player(p),EVENT_PLAYER_UNIT_SPELL_EFFECT,null)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_NoiseCooldownQA)
    call TriggerAddAction(fxTrig,function TV_NoiseCooldownEffect)
    set t=null
    set fxTrig=null
endfunction
