// QA only. Alternate Cripple-based movement slow uses BTV2; compatibility remains under test.
function TV_IceSlow takes unit h, unit u returns nothing
    local unit d=CreateUnit(GetOwningPlayer(h),'nDU1',GetUnitX(u),GetUnitY(u),0.00)
    call UnitAddAbility(d,'Aloc')
    call SetUnitInvulnerable(d,true)
    call SetUnitPathing(d,false)
    call UnitAddAbility(d,'TVIC')
    call IssueTargetOrder(d,"cripple",u)
    call UnitApplyTimedLife(d,'BTLF',2.00)
    set d=null
endfunction
function TV_IceSlowLegacyQA takes unit h, unit u returns nothing
    local unit d=CreateUnit(GetOwningPlayer(h),'nDU1',GetUnitX(u),GetUnitY(u),0.00)
    call UnitAddAbility(d,'Aloc')
    call SetUnitInvulnerable(d,true)
    call SetUnitPathing(d,false)
    call UnitAddAbility(d,'TVIS')
    call IssueTargetOrder(d,"slow",u)
    call UnitApplyTimedLife(d,'BTLF',2.00)
    set d=null
endfunction
function TV_IceImpact takes unit h, real x, real y, real raw returns nothing
    local group g=CreateGroup()
    local unit u
    local real dx
    local real dy
    call DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Undead\\FrostNova\\FrostNovaTarget.mdl",x,y))
    call GroupEnumUnitsInRange(g,x,y,275.00,null)
    loop
        set u=FirstOfGroup(g)
        exitwhen u==null
        call GroupRemoveUnit(g,u)
        set dx=GetUnitX(u)-x
        set dy=GetUnitY(u)-y
        if dx*dx+dy*dy<=75625.00 and TL_Valid(h,u) then
            if GetUnitTypeId(u)=='tvDT' then
                call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA ice impact raw "+R2S(raw)+" before "+R2S(GetWidgetLife(u)))
            endif
            call UnitDamageTarget(h,u,raw,false,false,ATTACK_TYPE_NORMAL,DAMAGE_TYPE_MAGIC,WEAPON_TYPE_WHOKNOWS)
            if GetUnitTypeId(u)=='tvDT' then
                call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA ice impact after "+R2S(GetWidgetLife(u)))
            endif
            if TL_Valid(h,u) then
                call TV_IceSlow(h,u)
            endif
        endif
    endloop
    call DestroyGroup(g)
    set u=null
    set g=null
endfunction
// Single isolated QA target: verify HP and buff at 1 and 4 seconds after impact.
function TV_IceQATick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit u=LoadUnitHandle(udg_BY_Timers,k,1)
    local integer n=LoadInteger(udg_BY_Timers,k,2)+1
    call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA ice second "+I2S(n)+" hp "+R2S(GetWidgetLife(u))+" buff "+I2S(GetUnitAbilityLevel(u,'BTV2')))
    if n>=5 then
        call RemoveUnit(u)
        call FlushChildHashtable(udg_BY_Timers,k)
        call DestroyTimer(t)
    else
        call SaveInteger(udg_BY_Timers,k,2,n)
    endif
    set h=null
    set u=null
    set t=null
endfunction
function TV_IceQA takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local unit u
    local timer t
    local real raw
    if h!=null and GetUnitTypeId(h)=='HT07' then
        if GetEventPlayerChatString()=="-icespawn" then
            set u=CreateUnit(Player(10),'tvDT',GetUnitX(h)+400.00,GetUnitY(h),270.00)
            call SetUnitPathing(u,false)
            call PauseUnit(u,true)
            call SaveUnitHandle(udg_BY_Timers,GetHandleId(h),78360,u)
            call DisplayTimedTextToPlayer(p,0,0,40,"QA ice target spawned hp "+R2S(GetWidgetLife(u)))
            set u=null
            set h=null
            set p=null
            return
        elseif GetEventPlayerChatString()=="-icestatus" then
            set u=LoadUnitHandle(udg_BY_Timers,GetHandleId(h),78360)
            if u!=null then
                call DisplayTimedTextToPlayer(p,0,0,40,"QA ice target hp "+R2S(GetWidgetLife(u))+" buff "+I2S(GetUnitAbilityLevel(u,'BTV2')))
            endif
            set u=null
            set h=null
            set p=null
            return
        endif
        set u=CreateUnit(Player(10),'tvDT',GetUnitX(h)+400.00,GetUnitY(h),270.00)
        call SetUnitPathing(u,false)
        call PauseUnit(h,true)
        if GetEventPlayerChatString()=="-ice20" then
            set raw=870.00+0.80*I2R(GetHeroAgi(h,true))
        else
            set raw=300.00+0.80*I2R(GetHeroAgi(h,true))
        endif
        call TV_IceImpact(h,GetUnitX(u),GetUnitY(u),raw)
        set t=CreateTimer()
        call SaveUnitHandle(udg_BY_Timers,GetHandleId(t),0,h)
        call SaveUnitHandle(udg_BY_Timers,GetHandleId(t),1,u)
        call TimerStart(t,1.00,true,function TV_IceQATick)
    endif
    set t=null
    set u=null
    set h=null
    set p=null
endfunction
function TV_IceQAInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-icespawn",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-icestatus",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-icetest",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-ice20",true)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_IceQA)
    set t=null
endfunction
// QA: compare two same-type targets walking parallel paths with and without Slow.
function TV_IceMoveQATick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit a=LoadUnitHandle(udg_BY_Timers,k,1)
    local unit b=LoadUnitHandle(udg_BY_Timers,k,2)
    local real x=LoadReal(udg_BY_Timers,k,3)
    local integer n=LoadInteger(udg_BY_Timers,k,4)+1
    if a!=null and b!=null and h!=null and n>=25 and n<=35 then
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA ice move "+I2S(n)+" slow "+R2S(GetUnitX(a)-x)+" control "+R2S(GetUnitX(b)-x)+" buff "+I2S(GetUnitAbilityLevel(a,'BTV2'))+" speed "+R2S(GetUnitMoveSpeed(a))+"/"+R2S(GetUnitMoveSpeed(b))+" y "+R2S(GetUnitY(a))+"/"+R2S(GetUnitY(b)))
    endif
    if n>=40 or a==null or b==null or h==null then
        if a!=null then
            call RemoveUnit(a)
        endif
        if b!=null then
            call RemoveUnit(b)
        endif
        call FlushChildHashtable(udg_BY_Timers,k)
        call DestroyTimer(t)
    else
        call SaveInteger(udg_BY_Timers,k,4,n)
    endif
    set a=null
    set b=null
    set h=null
    set t=null
endfunction
function TV_IceMoveQA takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local unit a
    local unit b
    local timer t
    local real x
    local real y
    local integer k
    if h!=null and GetUnitTypeId(h)=='HT07' then
        set x=GetUnitX(h)-300.00
        set y=GetUnitY(h)+100.00
        set a=CreateUnit(Player(10),'tvMV',x,y,0.00)
        set b=CreateUnit(Player(10),'tvMV',x,y+140.00,0.00)
        call SetUnitPathing(a,false)
        call SetUnitPathing(b,false)
        call PauseUnit(h,true)
        call TV_IceSlow(h,a)
        call IssuePointOrder(a,"move",x+1800.00,y)
        call IssuePointOrder(b,"move",x+1800.00,y+140.00)
        set t=CreateTimer()
        set k=GetHandleId(t)
        call SaveUnitHandle(udg_BY_Timers,k,0,h)
        call SaveUnitHandle(udg_BY_Timers,k,1,a)
        call SaveUnitHandle(udg_BY_Timers,k,2,b)
        call SaveReal(udg_BY_Timers,k,3,x)
        call TimerStart(t,0.10,true,function TV_IceMoveQATick)
    endif
    set t=null
    set a=null
    set b=null
    set h=null
    set p=null
endfunction
function TV_IceMoveQAInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-icemove",true)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_IceMoveQA)
    set t=null
endfunction
// Alternative category for QA only, not installed as the grenade effect.
function TV_IceCrippleQAApply takes unit h, unit u returns nothing
    local unit d=CreateUnit(GetOwningPlayer(h),'nDU1',GetUnitX(u),GetUnitY(u),0.00)
    call UnitAddAbility(d,'Aloc')
    call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA cripple add "+TV_QABool(UnitAddAbility(d,'TVIC'))+" level "+I2S(GetUnitAbilityLevel(d,'TVIC')))
    call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA cripple order "+TV_QABool(IssueTargetOrder(d,"cripple",u)))
    call UnitApplyTimedLife(d,'BTLF',2.00)
    set d=null
endfunction
// QA only: independent dummy slow on same target, no previous hero involved.
function TV_IceOverlapQATick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit u=LoadUnitHandle(udg_BY_Timers,k,1)
    local unit d
    local integer n=LoadInteger(udg_BY_Timers,k,2)+1
    local integer iceBuff='BTVI'
    if LoadBoolean(udg_BY_Timers,k,3) then
        set iceBuff='BTV2'
    endif
    if h!=null and u!=null then
        if n==2 then
            set d=CreateUnit(GetOwningPlayer(h),'nDU1',GetUnitX(u),GetUnitY(u),0.00)
            call UnitAddAbility(d,'Aloc')
            call UnitAddAbility(d,'TLSL')
            call IssueTargetOrder(d,"slow",u)
            call UnitApplyTimedLife(d,'BTLF',1.50)
        endif
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA ice overlap "+I2S(n)+" ice "+I2S(GetUnitAbilityLevel(u,iceBuff))+" other "+I2S(GetUnitAbilityLevel(u,'B3s9'))+" speed "+R2S(GetUnitMoveSpeed(u)))
    endif
    if n>=16 or h==null or u==null then
        if u!=null then
            call RemoveUnit(u)
        endif
        call FlushChildHashtable(udg_BY_Timers,k)
        call DestroyTimer(t)
    else
        call SaveInteger(udg_BY_Timers,k,2,n)
    endif
    set d=null
    set h=null
    set u=null
    set t=null
endfunction
function TV_IceOverlapQA takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local unit u
    local timer t
    if h!=null and GetUnitTypeId(h)=='HT07' then
        set u=CreateUnit(Player(10),'tvMV',GetUnitX(h)+400.00,GetUnitY(h),270.00)
        call SetUnitPathing(u,false)
        call PauseUnit(h,true)
        set t=CreateTimer()
        if GetEventPlayerChatString()=="-icecripple" then
            call TV_IceCrippleQAApply(h,u)
            call SaveBoolean(udg_BY_Timers,GetHandleId(t),3,true)
        else
            call TV_IceSlowLegacyQA(h,u)
        endif
        call SaveUnitHandle(udg_BY_Timers,GetHandleId(t),0,h)
        call SaveUnitHandle(udg_BY_Timers,GetHandleId(t),1,u)
        call TimerStart(t,0.25,true,function TV_IceOverlapQATick)
    endif
    set t=null
    set u=null
    set h=null
    set p=null
endfunction
function TV_IceOverlapQAInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-iceoverlap",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-icecripple",true)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_IceOverlapQA)
    set t=null
endfunction

// QA: exact center-distance inclusion and ally exclusion using forced positions.
function TV_IceBoundsQA takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local unit a
    local unit b
    local unit c
    local unit ally
    local real x
    local real y
    if h!=null and GetUnitTypeId(h)=='HT07' then
        set x=GetUnitX(h)+400.00
        set y=GetUnitY(h)
        set a=CreateUnit(Player(10),'tvDT',x,y,0.00)
        set b=CreateUnit(Player(10),'tvDT',x+274.00,y,0.00)
        set c=CreateUnit(Player(10),'tvDT',x+276.00,y,0.00)
        set ally=CreateUnit(p,'tvDT',x,y,0.00)
        call SetUnitPathing(a,false)
        call SetUnitPathing(b,false)
        call SetUnitPathing(c,false)
        call SetUnitPathing(ally,false)
        call SetUnitX(a,x)
        call SetUnitY(a,y)
        call SetUnitX(b,x+274.00)
        call SetUnitY(b,y)
        call SetUnitX(c,x+276.00)
        call SetUnitY(c,y)
        call SetUnitX(ally,x)
        call SetUnitY(ally,y)
        call PauseUnit(a,true)
        call PauseUnit(b,true)
        call PauseUnit(c,true)
        call PauseUnit(ally,true)
        call PauseUnit(h,true)
        call TV_IceImpact(h,x,y,320.00)
        call DisplayTimedTextToPlayer(p,0,0,40,"QA ice bounds dist "+R2S(GetUnitX(b)-x)+"/"+R2S(GetUnitX(c)-x))
        call DisplayTimedTextToPlayer(p,0,0,40,"QA ice bounds hp center "+R2S(GetWidgetLife(a))+" inside "+R2S(GetWidgetLife(b))+" outside "+R2S(GetWidgetLife(c))+" ally "+R2S(GetWidgetLife(ally)))
        call RemoveUnit(a)
        call RemoveUnit(b)
        call RemoveUnit(c)
        call RemoveUnit(ally)
    endif
    set h=null
    set a=null
    set b=null
    set c=null
    set ally=null
    set p=null
endfunction
function TV_IceBoundsQAInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-icebounds",true)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_IceBoundsQA)
    set t=null
endfunction
// QA target categories. UnitAddType result and flags are logged rather than assumed.
function TV_IceTypesQATick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit u
    local integer i=1
    loop
        exitwhen i>4
        set u=LoadUnitHandle(udg_BY_Timers,k,i)
        if h!=null and u!=null then
            call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA ice type "+I2S(i)+" mech "+TV_QABool(IsUnitType(u,UNIT_TYPE_MECHANICAL))+" fly "+TV_QABool(IsUnitType(u,UNIT_TYPE_FLYING))+" immune "+TV_QABool(IsUnitType(u,UNIT_TYPE_MAGIC_IMMUNE))+" hp "+R2S(GetWidgetLife(u))+" buff "+I2S(GetUnitAbilityLevel(u,'BTV2')))
            call RemoveUnit(u)
        endif
        set i=i+1
    endloop
    call FlushChildHashtable(udg_BY_Timers,k)
    call DestroyTimer(t)
    set u=null
    set h=null
    set t=null
endfunction
function TV_IceTypesQA takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local unit u
    local timer t
    local integer i=1
    local integer k
    local real x
    local real y
    if h!=null and GetUnitTypeId(h)=='HT07' then
        set x=GetUnitX(h)+400.00
        set y=GetUnitY(h)
        set t=CreateTimer()
        set k=GetHandleId(t)
        call SaveUnitHandle(udg_BY_Timers,k,0,h)
        call PauseUnit(h,true)
        loop
            exitwhen i>4
            if i==3 then
                set u=CreateUnit(Player(10),'tvAR',x,y,0.00)
            else
                set u=CreateUnit(Player(10),'tvMV',x,y,0.00)
            endif
            call SetUnitPathing(u,false)
            call SetUnitX(u,x)
            call SetUnitY(u,y)
            call PauseUnit(u,true)
            if i==2 then
                call DisplayTimedTextToPlayer(p,0,0,40,"QA add mechanical "+TV_QABool(UnitAddType(u,UNIT_TYPE_MECHANICAL)))
            elseif i==4 then
                call UnitAddAbility(u,'Amim')
            endif
            call SaveUnitHandle(udg_BY_Timers,k,i,u)
            set i=i+1
        endloop
        call TV_IceImpact(h,x,y,320.00)
        call TimerStart(t,0.50,false,function TV_IceTypesQATick)
    endif
    set t=null
    set u=null
    set h=null
    set p=null
endfunction
function TV_IceTypesQAInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-icetypes",true)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_IceTypesQA)
    set t=null
endfunction
// QA: compare event damage and timestamps for identical stationary attackers.
function TV_IceAttackQADamage takes nothing returns nothing
    local unit s=GetEventDamageSource()
    local unit u=GetTriggerUnit()
    local integer kind=LoadInteger(udg_BY_Timers,GetHandleId(s),78401)
    if GetUnitTypeId(s)=='tvAT' and kind>0 and GetEventDamage()>0.00 then
        call DisplayTimedTextToPlayer(Player(0),0,0,40,"QA ice atk "+I2S(kind)+" time "+R2S(udg_BY_Clock)+" dmg "+R2S(GetEventDamage())+" ice "+I2S(GetUnitAbilityLevel(s,'BTV2')))
    endif
    set s=null
    set u=null
endfunction
function TV_IceAttackQATick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit a=LoadUnitHandle(udg_BY_Timers,k,1)
    local unit b=LoadUnitHandle(udg_BY_Timers,k,2)
    local unit c=LoadUnitHandle(udg_BY_Timers,k,3)
    local unit d=LoadUnitHandle(udg_BY_Timers,k,4)
    local trigger watch=LoadTriggerHandle(udg_BY_Timers,k,5)
    local integer n=LoadInteger(udg_BY_Timers,k,6)+1
    if n==2 and h!=null and a!=null then
        call TV_IceSlow(h,a)
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA ice atk apply at "+R2S(udg_BY_Clock))
    endif
    if n>=7 or a==null or b==null or c==null or d==null then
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
        call DestroyTrigger(watch)
        call FlushChildHashtable(udg_BY_Timers,k)
        call DestroyTimer(t)
    else
        call SaveInteger(udg_BY_Timers,k,6,n)
    endif
    set watch=null
    set h=null
    set a=null
    set b=null
    set c=null
    set d=null
    set t=null
endfunction
function TV_IceAttackQA takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local unit a
    local unit b
    local unit c
    local unit d
    local timer t
    local trigger watch
    local real x
    local real y
    local integer k
    if h!=null and GetUnitTypeId(h)=='HT07' then
        set x=GetUnitX(h)-1800.00
        set y=GetUnitY(h)
        set a=CreateUnit(Player(10),'tvAT',x,y,0.00)
        set b=CreateUnit(Player(10),'tvAT',x,y+250.00,0.00)
        set c=CreateUnit(p,'tvDT',x+200.00,y,180.00)
        set d=CreateUnit(p,'tvDT',x+200.00,y+250.00,180.00)
        call SetUnitPathing(a,false)
        call SetUnitPathing(b,false)
        call SetUnitPathing(c,false)
        call SetUnitPathing(d,false)
        call PauseUnit(c,true)
        call PauseUnit(d,true)
        call PauseUnit(h,true)
        call SaveInteger(udg_BY_Timers,GetHandleId(a),78401,1)
        call SaveInteger(udg_BY_Timers,GetHandleId(b),78401,2)
        set watch=CreateTrigger()
        call TriggerRegisterUnitEvent(watch,c,EVENT_UNIT_DAMAGED)
        call TriggerRegisterUnitEvent(watch,d,EVENT_UNIT_DAMAGED)
        call TriggerAddAction(watch,function TV_IceAttackQADamage)
        call IssueTargetOrder(a,"attack",c)
        call IssueTargetOrder(b,"attack",d)
        set t=CreateTimer()
        set k=GetHandleId(t)
        call SaveUnitHandle(udg_BY_Timers,k,0,h)
        call SaveUnitHandle(udg_BY_Timers,k,1,a)
        call SaveUnitHandle(udg_BY_Timers,k,2,b)
        call SaveUnitHandle(udg_BY_Timers,k,3,c)
        call SaveUnitHandle(udg_BY_Timers,k,4,d)
        call SaveTriggerHandle(udg_BY_Timers,k,5,watch)
        call TimerStart(t,1.00,true,function TV_IceAttackQATick)
    endif
    set watch=null
    set t=null
    set a=null
    set b=null
    set c=null
    set d=null
    set h=null
    set p=null
endfunction
function TV_IceAttackQAInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-iceattack",true)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_IceAttackQA)
    set t=null
endfunction
