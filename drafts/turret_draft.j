// QA draft: machine-gun turret placement and experimental physical attacks, not production ready.
// Ranks 10/20 for extra slots are preliminary and need user confirmation.
function TV_TurretRelease takes unit u, boolean removeNow returns nothing
    local integer uk=GetHandleId(u)
    local timer t=LoadTimerHandle(udg_BY_Timers,uk,78110)
    local integer tk
    local integer slot
    local unit h
    if t!=null then
        set tk=GetHandleId(t)
        set h=LoadUnitHandle(udg_BY_Timers,tk,0)
        set slot=LoadInteger(udg_BY_Timers,tk,1)
        if h!=null and LoadUnitHandle(udg_BY_Timers,GetHandleId(h),78100+slot)==u then
            call RemoveSavedHandle(udg_BY_Timers,GetHandleId(h),78100+slot)
        endif
        call RemoveSavedHandle(udg_BY_Timers,uk,78110)
        call RemoveSavedInteger(udg_BY_Timers,uk,78111)
        call RemoveSavedHandle(udg_BY_Timers,uk,78112)
        call RemoveSavedHandle(udg_BY_Timers,uk,78113)
        call RemoveSavedReal(udg_BY_Timers,uk,78114)
        call RemoveSavedInteger(udg_BY_Timers,uk,78122)
        call RemoveSavedInteger(udg_BY_Timers,uk,78123)
        call FlushChildHashtable(udg_BY_Timers,tk)
        call PauseTimer(t)
        call DestroyTimer(t)
        if removeNow then
            call RemoveUnit(u)
        endif
    endif
    set h=null
    set t=null
endfunction
function TV_TurretRetire takes unit u returns nothing
    call TV_TurretRelease(u,true)
endfunction
// Allow the model's death animation to play, then remove its body.
function TV_TurretCorpseExpire takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit u=LoadUnitHandle(udg_BY_Timers,k,0)
    if u!=null then
        call DisplayTimedTextToPlayer(GetOwningPlayer(u),0,0,40,"QA corpse removed after death animation")
        call RemoveUnit(u)
    endif
    call FlushChildHashtable(udg_BY_Timers,k)
    call DestroyTimer(t)
    set u=null
    set t=null
endfunction
function TV_TurretExpire takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local unit u=LoadUnitHandle(udg_BY_Timers,GetHandleId(t),2)
    if u!=null then
        call TV_TurretRetire(u)
    endif
    set u=null
    set t=null
endfunction
function TV_TurretDeath takes nothing returns nothing
    local unit u=GetTriggerUnit()
    local timer t
    local real delay=1.00
    if LoadInteger(udg_BY_Timers,GetHandleId(u),78122)==2 or LoadInteger(udg_BY_Timers,GetHandleId(u),78122)==3 then
        set delay=3.10
    endif
    if LoadTimerHandle(udg_BY_Timers,GetHandleId(u),78110)!=null then
        call TV_TurretRelease(u,false)
        call DisplayTimedTextToPlayer(GetOwningPlayer(u),0,0,40,"QA turret died: slot released, corpse retained")
        set t=CreateTimer()
        call SaveUnitHandle(udg_BY_Timers,GetHandleId(t),0,u)
        call TimerStart(t,delay,false,function TV_TurretCorpseExpire)
        set t=null
    endif
    set u=null
endfunction
function TV_TurretPlaceType takes unit h, real x, real y, integer rank, integer variant returns nothing
    local integer hk=GetHandleId(h)
    local integer cap=1
    local integer i=1
    local integer slot=0
    local integer oldestSlot=0
    local integer oldestSeq=2147483647
    local integer seq
    local integer typ
    local unit u
    local timer t
    if rank<1 then
        set rank=1
    elseif rank>20 then
        set rank=20
    endif
    if rank>=20 then
        set cap=3
    elseif rank>=10 then
        set cap=2
    endif
    loop
        exitwhen i>3
        set u=LoadUnitHandle(udg_BY_Timers,hk,78100+i)
        if u!=null and GetWidgetLife(u)<=0.405 then
            call TV_TurretRetire(u)
            set u=null
        endif
        if i<=cap and u==null and slot==0 then
            set slot=i
        elseif u!=null then
            set seq=LoadInteger(udg_BY_Timers,GetHandleId(u),78111)
            if seq<oldestSeq then
                set oldestSeq=seq
                set oldestSlot=i
            endif
        endif
        set i=i+1
    endloop
    if slot==0 then
        set slot=oldestSlot
        set u=LoadUnitHandle(udg_BY_Timers,hk,78100+slot)
        if u!=null then
            call TV_TurretRetire(u)
        endif
    endif
    if rank<10 then
        set typ='ta00'+rank
    elseif rank<20 then
        set typ='ta10'+rank-10
    else
        set typ='ta20'
    endif
    if variant==2 then
        if rank<10 then
            set typ='ts00'+rank
        elseif rank<20 then
            set typ='ts10'+rank-10
        else
            set typ='ts20'
        endif
    elseif variant==3 then
        if rank<10 then
            set typ='tf00'+rank
        elseif rank<20 then
            set typ='tf10'+rank-10
        else
            set typ='tf20'
        endif
    endif
    set u=CreateUnit(GetOwningPlayer(h),typ,x,y,270.00)
    set t=CreateTimer()
    set seq=LoadInteger(udg_BY_Timers,hk,78100)+1
    call SaveInteger(udg_BY_Timers,hk,78100,seq)
    call SaveUnitHandle(udg_BY_Timers,hk,78100+slot,u)
    call SaveTimerHandle(udg_BY_Timers,GetHandleId(u),78110,t)
    call SaveInteger(udg_BY_Timers,GetHandleId(u),78111,seq)
    call SaveUnitHandle(udg_BY_Timers,GetHandleId(u),78112,h)
    call SaveInteger(udg_BY_Timers,GetHandleId(u),78122,variant)
    call SaveInteger(udg_BY_Timers,GetHandleId(u),78123,rank)
    call SaveUnitHandle(udg_BY_Timers,GetHandleId(t),0,h)
    call SaveInteger(udg_BY_Timers,GetHandleId(t),1,slot)
    call SaveUnitHandle(udg_BY_Timers,GetHandleId(t),2,u)
    call TimerStart(t,60.00,false,function TV_TurretExpire)
    call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,30,"QA turret placed rank "+I2S(rank)+" slot "+I2S(slot)+" hp "+R2S(GetUnitState(u,UNIT_STATE_MAX_LIFE)))
    set u=null
    set t=null
endfunction
function TV_TurretPlace takes unit h, real x, real y, integer rank returns nothing
    call TV_TurretPlaceType(h,x,y,rank,1)
endfunction
function TV_TurretCast takes nothing returns nothing
    local unit h=GetTriggerUnit()
    if GetUnitTypeId(h)=='HT07' then
        if GetSpellAbilityId()=='TQ01' then
            call TV_TurretPlaceType(h,GetSpellTargetX(),GetSpellTargetY(),GetUnitAbilityLevel(h,'TRQ1'),1)
        elseif GetSpellAbilityId()=='TQ02' then
            call TV_TurretPlaceType(h,GetSpellTargetX(),GetSpellTargetY(),GetUnitAbilityLevel(h,'TRQ1'),2)
        elseif GetSpellAbilityId()=='TQ03' then
            call TV_TurretPlaceType(h,GetSpellTargetX(),GetSpellTargetY(),GetUnitAbilityLevel(h,'TRQ1'),3)
        endif
    endif
    set h=null
endfunction
// QA flame experiment: 1 raw native damage on the main target, followed by
// separate physical damage to complete it and to other enemies in a 60 degree cone.
// This is NOT equivalent to a single hit for shields, procs or killing blows.
function TV_TurretFlameHit takes unit turret, unit primary, unit h returns nothing
    local integer k=GetHandleId(turret)
    local real raw=55.00+5.00*I2R(LoadInteger(udg_BY_Timers,k,78123)-1)+0.10*I2R(GetHeroAgi(h,true))
    local real tx=GetUnitX(turret)
    local real ty=GetUnitY(turret)
    local real dx=GetUnitX(primary)-tx
    local real dy=GetUnitY(primary)-ty
    local real len2=dx*dx+dy*dy
    local real x
    local real y
    local real dist2
    local real dot
    local unit u
    local group g=CreateGroup()
    call SaveBoolean(udg_BY_Timers,k,78115,true)
    // Native primary base is 1 before armor; subtract it from the scripted part.
    call UnitDamageTarget(turret,primary,raw-1.00,false,false,ATTACK_TYPE_MELEE,DAMAGE_TYPE_NORMAL,WEAPON_TYPE_WHOKNOWS)
    call GroupEnumUnitsInRange(g,tx,ty,450.00,null)
    loop
        set u=FirstOfGroup(g)
        exitwhen u==null
        call GroupRemoveUnit(g,u)
        if u!=primary and GetWidgetLife(u)>0.405 and IsUnitEnemy(u,GetOwningPlayer(turret)) and not IsUnitType(u,UNIT_TYPE_DEAD) then
            set x=GetUnitX(u)-tx
            set y=GetUnitY(u)-ty
            set dist2=x*x+y*y
            set dot=x*dx+y*dy
            if dist2<=202500.00 and (dist2<0.01 or (len2>0.01 and dot>0.00 and dot*dot>=0.75*dist2*len2)) then
                call UnitDamageTarget(turret,u,raw,false,false,ATTACK_TYPE_MELEE,DAMAGE_TYPE_NORMAL,WEAPON_TYPE_WHOKNOWS)
            endif
        endif
    endloop
    call DestroyGroup(g)
    call RemoveSavedBoolean(udg_BY_Timers,k,78115)
    call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA flame hit raw "+R2S(raw)+" time "+R2S(udg_BY_Clock))
    set u=null
    set g=null
endfunction
// QA attack draft: normal physical base attack plus separate agility damage event.
// Two damage events may interact differently with damage shields; not production ready.
function TV_TurretDamaged takes nothing returns nothing
    local unit victim=GetTriggerUnit()
    local unit turret=GetEventDamageSource()
    local integer k=GetHandleId(turret)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,78112)
    local real bonus
    if turret!=null and h!=null and not LoadBoolean(udg_BY_Timers,k,78115) and LoadUnitHandle(udg_BY_Timers,k,78113)==victim and LoadReal(udg_BY_Timers,k,78114)>=udg_BY_Clock and GetEventDamage()>0.00 then
        call RemoveSavedHandle(udg_BY_Timers,k,78113)
        call RemoveSavedReal(udg_BY_Timers,k,78114)
        if LoadInteger(udg_BY_Timers,k,78122)==3 then
            call TV_TurretFlameHit(turret,victim,h)
            set h=null
            set turret=null
            set victim=null
            return
        endif
        set bonus=0.20*I2R(GetHeroAgi(h,true))
        if LoadInteger(udg_BY_Timers,k,78122)==2 then
            set bonus=0.60*I2R(GetHeroAgi(h,true))
        endif
        if GetUnitTypeId(victim)=='tvDT' or GetUnitTypeId(victim)=='tvDA' then
            call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA target "+I2S(LoadInteger(udg_BY_Timers,GetHandleId(victim),78117))+" t "+R2S(udg_BY_Clock)+" turret base event "+R2S(GetEventDamage())+" bonus raw "+R2S(bonus)+" hp "+R2S(GetWidgetLife(victim)))
        endif
        call SaveBoolean(udg_BY_Timers,k,78115,true)
        call UnitDamageTarget(turret,victim,bonus,false,false,ATTACK_TYPE_MELEE,DAMAGE_TYPE_NORMAL,WEAPON_TYPE_WHOKNOWS)
        if GetUnitTypeId(victim)=='tvDT' or GetUnitTypeId(victim)=='tvDA' then
            call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA hp immediately after bonus "+R2S(GetWidgetLife(victim)))
        endif
        call RemoveSavedBoolean(udg_BY_Timers,k,78115)
    endif
    set h=null
    set turret=null
    set victim=null
endfunction
// A victim's damage trigger is temporary, including if the victim is removed alive.
// The idle grace exceeds the draft attack correlation window (2 seconds).
function TV_TurretWatchCleanup takes integer vk returns nothing
    local trigger tr=LoadTriggerHandle(udg_BY_Timers,vk,78116)
    local timer t=LoadTimerHandle(udg_BY_Timers,vk,78118)
    if tr!=null then
        call DestroyTrigger(tr)
        call RemoveSavedHandle(udg_BY_Timers,vk,78116)
    endif
    if t!=null then
        call RemoveSavedHandle(udg_BY_Timers,vk,78118)
        call FlushChildHashtable(udg_BY_Timers,GetHandleId(t))
        call PauseTimer(t)
        call DestroyTimer(t)
    endif
    call RemoveSavedReal(udg_BY_Timers,vk,78119)
    set tr=null
    set t=null
endfunction
function TV_TurretWatchTick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer tk=GetHandleId(t)
    local integer vk=LoadInteger(udg_BY_Timers,tk,1)
    local unit victim=LoadUnitHandle(udg_BY_Timers,tk,0)
    if victim==null then
        call TV_TurretWatchCleanup(vk)
    elseif GetUnitTypeId(victim)==0 or GetWidgetLife(victim)<=0.405 or LoadReal(udg_BY_Timers,vk,78119)<=udg_BY_Clock then
        call TV_TurretWatchCleanup(vk)
    endif
    set victim=null
    set t=null
endfunction
function TV_TurretAttack takes nothing returns nothing
    local unit victim=GetTriggerUnit()
    local unit turret=GetAttacker()
    local integer k=GetHandleId(turret)
    local integer vk=GetHandleId(victim)
    local trigger tr
    local timer watch
    if LoadUnitHandle(udg_BY_Timers,k,78112)!=null and IsUnitEnemy(victim,GetOwningPlayer(turret)) then
        call SaveUnitHandle(udg_BY_Timers,k,78113,victim)
        call SaveReal(udg_BY_Timers,k,78114,udg_BY_Clock+2.00)
        call SaveReal(udg_BY_Timers,vk,78119,udg_BY_Clock+4.00)
        if LoadTriggerHandle(udg_BY_Timers,vk,78116)==null then
            set tr=CreateTrigger()
            call TriggerRegisterUnitEvent(tr,victim,EVENT_UNIT_DAMAGED)
            call TriggerAddAction(tr,function TV_TurretDamaged)
            call SaveTriggerHandle(udg_BY_Timers,vk,78116,tr)
            set watch=CreateTimer()
            call SaveTimerHandle(udg_BY_Timers,vk,78118,watch)
            call SaveUnitHandle(udg_BY_Timers,GetHandleId(watch),0,victim)
            call SaveInteger(udg_BY_Timers,GetHandleId(watch),1,vk)
            call TimerStart(watch,1.00,true,function TV_TurretWatchTick)
        endif
    endif
    set tr=null
    set watch=null
    set victim=null
    set turret=null
endfunction
function TV_TurretTargetDeath takes nothing returns nothing
    local unit victim=GetTriggerUnit()
    call TV_TurretWatchCleanup(GetHandleId(victim))
    set victim=null
endfunction
function TV_TurretInstall takes nothing returns nothing
    local trigger cast=CreateTrigger()
    local trigger death=CreateTrigger()
    local trigger attack=CreateTrigger()
    local trigger targetDeath=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerUnitEvent(cast,Player(p),EVENT_PLAYER_UNIT_SPELL_EFFECT,null)
        call TriggerRegisterPlayerUnitEvent(death,Player(p),EVENT_PLAYER_UNIT_DEATH,null)
        set p=p+1
    endloop
    set p=0
    loop
        exitwhen p>=16
        call TriggerRegisterPlayerUnitEvent(attack,Player(p),EVENT_PLAYER_UNIT_ATTACKED,null)
        call TriggerRegisterPlayerUnitEvent(targetDeath,Player(p),EVENT_PLAYER_UNIT_DEATH,null)
        set p=p+1
    endloop
    call TriggerAddAction(attack,function TV_TurretAttack)
    call TriggerAddAction(targetDeath,function TV_TurretTargetDeath)
    call TriggerAddAction(cast,function TV_TurretCast)
    call TriggerAddAction(death,function TV_TurretDeath)
    set cast=null
    set death=null
    set attack=null
    set targetDeath=null
endfunction
// QA ONLY. Commands bypass the actual spell to exercise limits and lifetime.
function TV_QATurretSlots takes unit h returns nothing
    local integer i=1
    local integer hk=GetHandleId(h)
    local unit u
    loop
        exitwhen i>3
        set u=LoadUnitHandle(udg_BY_Timers,hk,78100+i)
        if u!=null then
            call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,50,"QA turret slot "+I2S(i)+" id "+I2S(GetHandleId(u))+" seq "+I2S(LoadInteger(udg_BY_Timers,GetHandleId(u),78111))+" hp "+R2S(GetUnitState(u,UNIT_STATE_MAX_LIFE)))
        else
            call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,50,"QA turret slot "+I2S(i)+" empty")
        endif
        set i=i+1
    endloop
    set u=null
endfunction
function TV_QABool takes boolean value returns string
    if value then
        return "true"
    endif
    return "false"
endfunction
// QA probe uses game timers, not real-time sleeps. Invulnerability isolates expiry.
function TV_QALifetimeProbe takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit expected=LoadUnitHandle(udg_BY_Timers,k,1)
    local integer phase=LoadInteger(udg_BY_Timers,k,2)
    local unit current=LoadUnitHandle(udg_BY_Timers,GetHandleId(h),78101)
    if phase==0 then
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,50,"QA lifetime at 59s slot matches original "+TV_QABool(expected!=null and current==expected))
        call SaveInteger(udg_BY_Timers,k,2,1)
        call TimerStart(t,2.00,false,function TV_QALifetimeProbe)
    else
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,50,"QA lifetime at 61s slot empty "+TV_QABool(current==null))
        call FlushChildHashtable(udg_BY_Timers,k)
        call DestroyTimer(t)
    endif
    set current=null
    set expected=null
    set h=null
    set t=null
endfunction
// QA geometry probe: preserve target handles and print HP after stopping the turret.
function TV_QAFlameConeProbe takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit turret=LoadUnitHandle(udg_BY_Timers,k,1)
    local unit u
    local integer i=1
    call PauseUnit(turret,true)
    loop
        exitwhen i>5
        set u=LoadUnitHandle(udg_BY_Timers,k,1+i)
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,50,"QA cone target "+I2S(i)+" hp "+R2S(GetWidgetLife(u))+" x "+R2S(GetUnitX(u)-GetUnitX(turret))+" y "+R2S(GetUnitY(u)-GetUnitY(turret)))
        set i=i+1
    endloop
    call FlushChildHashtable(udg_BY_Timers,k)
    call DestroyTimer(t)
    set u=null
    set turret=null
    set h=null
    set t=null
endfunction
function TV_QATurretCommand takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local string cmd=GetEventPlayerChatString()
    local integer i=1
    local integer rank=0
    local integer count=0
    local unit u
    local timer probe
    if h!=null and GetUnitTypeId(h)=='HT07' then
        if cmd=="-flamecone" or cmd=="-flameedge" or cmd=="-flame20" then
            set rank=1
            if cmd=="-flame20" then
                set rank=20
            endif
            call TV_TurretPlaceType(h,GetUnitX(h)+200.00,GetUnitY(h),rank,3)
            set u=LoadUnitHandle(udg_BY_Timers,GetHandleId(h),78101)
            call SetUnitInvulnerable(u,true)
            set probe=CreateTimer()
            call SaveUnitHandle(udg_BY_Timers,GetHandleId(probe),0,h)
            call SaveUnitHandle(udg_BY_Timers,GetHandleId(probe),1,u)
            set u=CreateUnit(Player(10),'tvDT',GetUnitX(h)+500.00,GetUnitY(h),270.00)
            call SetUnitPathing(u,false)
            call SetUnitX(u,GetUnitX(h)+500.00)
            call SetUnitY(u,GetUnitY(h))
            call PauseUnit(u,true)
            call SaveUnitHandle(udg_BY_Timers,GetHandleId(probe),2,u)
            if cmd=="-flameedge" then
                set u=CreateUnit(Player(10),'tvDT',GetUnitX(h)+500.00,GetUnitY(h)+172.00,270.00)
                call SetUnitPathing(u,false)
            call SetUnitX(u,GetUnitX(h)+500.00)
                call SetUnitY(u,GetUnitY(h)+172.00)
            else
                set u=CreateUnit(Player(10),'tvDT',GetUnitX(h)+450.00,GetUnitY(h)+100.00,270.00)
                call SetUnitPathing(u,false)
            call SetUnitX(u,GetUnitX(h)+450.00)
                call SetUnitY(u,GetUnitY(h)+100.00)
            endif
            call PauseUnit(u,true)
            call SaveUnitHandle(udg_BY_Timers,GetHandleId(probe),3,u)
            if cmd=="-flameedge" then
                set u=CreateUnit(Player(10),'tvDT',GetUnitX(h)+500.00,GetUnitY(h)+174.00,270.00)
                call SetUnitPathing(u,false)
            call SetUnitX(u,GetUnitX(h)+500.00)
                call SetUnitY(u,GetUnitY(h)+174.00)
            else
                set u=CreateUnit(Player(10),'tvDT',GetUnitX(h)+200.00,GetUnitY(h)+300.00,270.00)
                call SetUnitPathing(u,false)
            call SetUnitX(u,GetUnitX(h)+200.00)
                call SetUnitY(u,GetUnitY(h)+300.00)
            endif
            call PauseUnit(u,true)
            call SaveUnitHandle(udg_BY_Timers,GetHandleId(probe),4,u)
            if cmd=="-flameedge" then
                set u=CreateUnit(Player(10),'tvDT',GetUnitX(h)+660.00,GetUnitY(h),270.00)
                call SetUnitPathing(u,false)
            call SetUnitX(u,GetUnitX(h)+660.00)
                call SetUnitY(u,GetUnitY(h))
            else
                set u=CreateUnit(Player(10),'tvDT',GetUnitX(h)+100.00,GetUnitY(h),270.00)
                call SetUnitPathing(u,false)
            call SetUnitX(u,GetUnitX(h)+100.00)
                call SetUnitY(u,GetUnitY(h))
            endif
            call PauseUnit(u,true)
            call SaveUnitHandle(udg_BY_Timers,GetHandleId(probe),5,u)
            if cmd=="-flameedge" then
                set u=CreateUnit(Player(10),'tvDT',GetUnitX(h)+640.00,GetUnitY(h),270.00)
                call SetUnitPathing(u,false)
            call SetUnitX(u,GetUnitX(h)+640.00)
                call SetUnitY(u,GetUnitY(h))
            else
                set u=CreateUnit(p,'tvDT',GetUnitX(h)+450.00,GetUnitY(h)-100.00,270.00)
                call SetUnitPathing(u,false)
            call SetUnitX(u,GetUnitX(h)+450.00)
                call SetUnitY(u,GetUnitY(h)-100.00)
            endif
            call PauseUnit(u,true)
            call SaveUnitHandle(udg_BY_Timers,GetHandleId(probe),6,u)
            call PauseUnit(h,true)
            call IssueTargetOrder(LoadUnitHandle(udg_BY_Timers,GetHandleId(probe),1),"attack",LoadUnitHandle(udg_BY_Timers,GetHandleId(probe),2))
            call TimerStart(probe,2.50,false,function TV_QAFlameConeProbe)
            call DisplayTimedTextToPlayer(p,0,0,50,"QA cone probe started: primary, inside, side, behind, ally")
        elseif cmd=="-flamefight" then
            call TV_TurretPlaceType(h,GetUnitX(h)+200.00,GetUnitY(h),1,3)
            set u=CreateUnit(Player(10),'tvDT',GetUnitX(h)+500.00,GetUnitY(h),270.00)
            call PauseUnit(u,true)
            call SaveUnitHandle(udg_BY_Timers,GetHandleId(h),78120,u)
            call SaveInteger(udg_BY_Timers,GetHandleId(h),78121,GetHandleId(u))
            call PauseUnit(h,true)
            call DisplayTimedTextToPlayer(p,0,0,50,"QA flame target hp "+R2S(GetWidgetLife(u))+" agility "+I2S(GetHeroAgi(h,true)))
        elseif cmd=="-agi75" then
            call SetHeroAgi(h,75,true)
            call DisplayTimedTextToPlayer(p,0,0,50,"QA agility set "+I2S(GetHeroAgi(h,true)))
        elseif cmd=="-lifetest" then
            call TV_TurretPlace(h,GetUnitX(h)+200.00,GetUnitY(h),1)
            set u=LoadUnitHandle(udg_BY_Timers,GetHandleId(h),78101)
            call SetUnitInvulnerable(u,true)
            set probe=CreateTimer()
            call SaveUnitHandle(udg_BY_Timers,GetHandleId(probe),0,h)
            call SaveUnitHandle(udg_BY_Timers,GetHandleId(probe),1,u)
            call TimerStart(probe,59.00,false,function TV_QALifetimeProbe)
            call DisplayTimedTextToPlayer(p,0,0,50,"QA lifetime probe started: turret invulnerable")
        elseif cmd=="-watchresume" then
            set u=LoadUnitHandle(udg_BY_Timers,GetHandleId(h),78120)
            if u!=null and GetUnitTypeId(u)!=0 and GetWidgetLife(u)>0.405 then
                call TV_TurretPlace(h,GetUnitX(h)+200.00,GetUnitY(h),1)
                set u=LoadUnitHandle(udg_BY_Timers,GetHandleId(h),78101)
                call IssueTargetOrder(u,"attack",LoadUnitHandle(udg_BY_Timers,GetHandleId(h),78120))
                call DisplayTimedTextToPlayer(p,0,0,50,"QA watch resume target")
            endif
        elseif cmd=="-watchremove" then
            set u=LoadUnitHandle(udg_BY_Timers,GetHandleId(h),78120)
            if u!=null then
                call DisplayTimedTextToPlayer(p,0,0,50,"QA watch before remove "+TV_QABool(LoadTriggerHandle(udg_BY_Timers,GetHandleId(u),78116)!=null))
                call RemoveUnit(u)
            endif
        elseif cmd=="-watchstatus" then
            set i=LoadInteger(udg_BY_Timers,GetHandleId(h),78121)
            call DisplayTimedTextToPlayer(p,0,0,50,"QA watch status trigger "+TV_QABool(LoadTriggerHandle(udg_BY_Timers,i,78116)!=null)+" timer "+TV_QABool(LoadTimerHandle(udg_BY_Timers,i,78118)!=null))
        elseif cmd=="-turretarmor" then
            call TV_TurretPlace(h,GetUnitX(h)+200.00,GetUnitY(h),1)
            set u=CreateUnit(Player(10),'tvDA',GetUnitX(h)+500.00,GetUnitY(h),270.00)
            call PauseUnit(u,true)
            call PauseUnit(h,true)
            call DisplayTimedTextToPlayer(p,0,0,50,"QA armored target hp "+R2S(GetWidgetLife(u))+" armor 6 agility "+I2S(GetHeroAgi(h,true)))
        elseif cmd=="-turretmanual" then
            call TV_TurretPlace(h,GetUnitX(h)+150.00,GetUnitY(h),1)
            set u=CreateUnit(Player(10),'tvDT',GetUnitX(h)+420.00,GetUnitY(h)+120.00,270.00)
            call PauseUnit(u,true)
            call SaveInteger(udg_BY_Timers,GetHandleId(u),78117,1)
            set u=CreateUnit(Player(10),'tvDT',GetUnitX(h)+420.00,GetUnitY(h)-120.00,270.00)
            call PauseUnit(u,true)
            call SaveInteger(udg_BY_Timers,GetHandleId(u),78117,2)
            call PauseUnit(h,true)
            call DisplayTimedTextToPlayer(p,0,0,50,"QA two targets spawned")
        elseif cmd=="-turretkill" then
            set u=LoadUnitHandle(udg_BY_Timers,GetHandleId(h),78101)
            if u!=null then
                call KillUnit(u)
            endif
        elseif cmd=="-turretfight" or cmd=="-fight10" or cmd=="-fight20" or cmd=="-sniperfight" or cmd=="-sniper10" or cmd=="-sniper20" then
            set rank=1
            if cmd=="-fight10" or cmd=="-sniper10" then
                set rank=10
            elseif cmd=="-fight20" or cmd=="-sniper20" then
                set rank=20
            endif
            if cmd=="-sniperfight" or cmd=="-sniper10" or cmd=="-sniper20" then
                call TV_TurretPlaceType(h,GetUnitX(h)+200.00,GetUnitY(h),rank,2)
            else
                call TV_TurretPlace(h,GetUnitX(h)+200.00,GetUnitY(h),rank)
            endif
            set u=CreateUnit(Player(10),'tvDT',GetUnitX(h)+500.00,GetUnitY(h),270.00)
            call PauseUnit(u,true)
            call SaveUnitHandle(udg_BY_Timers,GetHandleId(h),78120,u)
            call SaveInteger(udg_BY_Timers,GetHandleId(h),78121,GetHandleId(u))
            call PauseUnit(h,true)
            call DisplayTimedTextToPlayer(p,0,0,50,"QA fight dummy hp "+R2S(GetWidgetLife(u))+" agility "+I2S(GetHeroAgi(h,true)))
        elseif cmd=="-turretclean" then
            loop
                exitwhen i>3
                set u=LoadUnitHandle(udg_BY_Timers,GetHandleId(h),78100+i)
                if u!=null then
                    call TV_TurretRetire(u)
                endif
                set i=i+1
            endloop
            call DisplayTimedTextToPlayer(p,0,0,50,"QA turrets cleaned")
        elseif cmd=="-turret10" or cmd=="-turret20" then
            if cmd=="-turret10" then
                set rank=10
                set count=3
            else
                set rank=20
                set count=4
            endif
            loop
                exitwhen i>count
                call TV_TurretPlace(h,GetUnitX(h)+100.00*I2R(i),GetUnitY(h)+200.00,rank)
                set i=i+1
            endloop
        endif
        call TV_QATurretSlots(h)
    endif
    set probe=null
    set u=null
    set h=null
    set p=null
endfunction
function TV_QATurretInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-flameedge",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-flame20",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-flamecone",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-flamefight",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-sniperfight",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-sniper10",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-sniper20",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-agi75",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-lifetest",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-fight10",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-fight20",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-watchresume",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-watchremove",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-watchstatus",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-turretarmor",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-turretmanual",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-turretkill",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-turretfight",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-turret10",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-turret20",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-turretclean",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-turretstatus",true)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_QATurretCommand)
    set t=null
endfunction
