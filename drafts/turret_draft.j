// QA draft: machine-gun turret placement and experimental physical attacks, not production ready.
// AGENT-2 rev3: ALL preliminary tunables are isolated here. NONE of these
// values is approved by the owner; they must be confirmed against the final
// object data and by an in-game measurement. See q_turrets/SEMANTICS.md.
function TV_FlamePrimaryMaxRange takes nothing returns real
    // Must equal the tfXX unit's real attack/acquisition range. The main
    // agent's local QA builder reports 450 for tfXX; rev2 used 700. Aligned
    // to 450 here, but 450 itself is still PRELIMINARY until object data of
    // the final assembled map is published.
    return 450.00
endfunction
function TV_FlameConeRange takes nothing returns real
    // Preliminary design cone radius, independent of the weapon range.
    return 450.00
endfunction
function TV_FlameFreshness takes nothing returns real
    // Preliminary. Equal to the 1.00 s timer tick: PHASE DEPENDENCE remains
    // unresolved and needs an in-game measurement of attack age per pulse.
    return 1.00
endfunction
function TV_FlameTargetBudget takes nothing returns integer
    // Preliminary. slot 0 is reserved for the primary; at most 63 secondaries.
    return 64
endfunction
// Ranks 10/20 for extra slots are preliminary and need user confirmation.
// AGENT-2 PATCH (issue #2): the flame turret now delivers exactly one scripted
// damage event per valid enemy per 1.00 s pulse, including the primary target.
// The pulse no longer runs from EVENT_UNIT_DAMAGED, so a native attack cannot
// add a second damage event to the primary. REQUIRED OBJECT DATA (not in this
// patch): tf00..tf20 must have zero base attack damage / a non-damaging weapon,
// otherwise the engine still emits an extra native damage event. See
// q_turrets/OBJECT_DEPS.md. Damage values and limits are unchanged.
// REV2 (review of PR #6): explicit primary-target validity contract,
// target snapshot before damage (no UnitDamageTarget in FirstOfGroup),
// budget 64, aligned owner-death contract, fixed QA bench off-by-one and
// trigger cleanup. New limits 700 / 1.00 s / 64 are PRELIMINARY and need
// owner approval. See q_turrets/SEMANTICS.md and TESTPLAN_NATIVE_ATTACK.md.
// REV3 (2nd independent review): primary range aligned to the reported
// object data (450, still preliminary); full FirstOfGroup loop bounded by
// the budget (GroupEnumUnitsInRange itself is NOT bounded); damage phase
// revalidates turret and each target before every UnitDamageTarget call;
// QA line prints saved/calls/skipped/age instead of the misleading
// "events". Continued pulsing after owner death is NOT approved.
function TV_TurretRelease takes unit u, boolean removeNow returns nothing
    local integer uk=GetHandleId(u)
    local timer t=LoadTimerHandle(udg_BY_Timers,uk,78110)
    local timer pulse=LoadTimerHandle(udg_BY_Timers,uk,78124)
    local integer tk
    local integer i
    local integer slot
    local unit h
    if pulse!=null then
        call FlushChildHashtable(udg_BY_Timers,GetHandleId(pulse))
        call PauseTimer(pulse)
        call DestroyTimer(pulse)
        call RemoveSavedHandle(udg_BY_Timers,uk,78124)
    endif
    call RemoveSavedInteger(udg_BY_Timers,uk,78125)
    set i=0
    loop
        exitwhen i>=TV_FlameTargetBudget()
        call RemoveSavedHandle(udg_BY_Timers,uk,78140+i)
        set i=i+1
    endloop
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
    set pulse=null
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
// AGENT-2 rev3: one pulse per flame turret instance.
// PRELIMINARY target/aim contract (NOT approved; SEMANTICS.md):
//  * primary comes ONLY from EVENT_PLAYER_UNIT_ATTACKED (TV_TurretAttack);
//    whether a zero-damage weapon still produces that event is UNVERIFIED;
//  * primary must be alive, not removed, hostile, within
//    TV_FlamePrimaryMaxRange() and attacked within TV_FlameFreshness();
//  * the 1.00 s tick and 1.00 s freshness create a PHASE DEPENDENCE: some
//    pulses may legitimately skip. The QA line prints the measured age.
//  * secondaries: cone TV_FlameConeRange() / 60 degrees, living enemies.
//
// SNAPSHOT PHASE: valid targets are stored in 78140+i BEFORE any damage.
// The loop is bounded by TV_FlameTargetBudget(): it STOPS enumerating once
// the budget is full. GroupEnumUnitsInRange has already collected EVERY unit
// in range before this loop, so the native enumeration itself is NOT bounded
// by 64; this patch makes NO claim of bounded callback time. Remaining
// candidates are dropped and their number is unknown without a full pass.
// Order is engine-defined (FirstOfGroup), not nearest-first: needs a decision.
//
// DAMAGE PHASE: iterate saved slots. Before EACH UnitDamageTarget the turret
// and the target are revalidated, because an earlier damage callback may have
// removed, killed, changed side or moved a saved unit, or removed the turret.
// Handle reuse after RemoveUnit is a JASS risk that only an in-game test can
// settle. A saved slot is removed BEFORE the damage call so a callback cannot
// see a stale slot. "saved" is a SLOT COUNT, not a measured event count.
function TV_TurretFlamePulse takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer tk=GetHandleId(t)
    local unit turret=LoadUnitHandle(udg_BY_Timers,tk,0)
    local integer k
    local unit h
    local integer rank
    local integer pc
    local integer saved
    local integer calls
    local integer skipped
    local integer budget
    local integer i
    local real raw
    local real tx
    local real ty
    local real dx
    local real dy
    local real len2
    local real x
    local real y
    local real dist2
    local real dot
    local real facing
    local real pdist2
    local real age
    local real coneRange
    local real coneRange2
    local real primaryRange2
    local unit primary
    local unit u
    local group g
    local integer budgetReached=0
    local integer aborted=0
    if turret==null or GetUnitTypeId(turret)==0 or GetWidgetLife(turret)<=0.405 then
        set turret=null
        set t=null
        return
    endif
    set k=GetHandleId(turret)
    set h=LoadUnitHandle(udg_BY_Timers,k,78112)
    // PRELIMINARY, NOT APPROVED: pulses continue while the owner hero is dead;
    // they stop only if the owner handle is removed/null. Needs owner decision.
    if h==null or GetUnitTypeId(h)==0 then
        set h=null
        set turret=null
        set t=null
        return
    endif
    set pc=LoadInteger(udg_BY_Timers,k,78125)+1
    call SaveInteger(udg_BY_Timers,k,78125,pc)
    set rank=LoadInteger(udg_BY_Timers,k,78123)
    set raw=55.00+5.00*I2R(rank-1)+0.10*I2R(GetHeroAgi(h,true))
    set tx=GetUnitX(turret)
    set ty=GetUnitY(turret)
    set coneRange=TV_FlameConeRange()
    set coneRange2=coneRange*coneRange
    set primaryRange2=TV_FlamePrimaryMaxRange()*TV_FlamePrimaryMaxRange()
    set budget=TV_FlameTargetBudget()
    // 78114 stores clock+2.00 at attack time; exp-2.00 is the attack time.
    set age=udg_BY_Clock-(LoadReal(udg_BY_Timers,k,78114)-2.00)
    set primary=LoadUnitHandle(udg_BY_Timers,k,78113)
    if primary!=null then
        if GetUnitTypeId(primary)==0 or GetWidgetLife(primary)<=0.405 or IsUnitType(primary,UNIT_TYPE_DEAD) or not IsUnitEnemy(primary,GetOwningPlayer(turret)) or LoadReal(udg_BY_Timers,k,78114)<udg_BY_Clock or age>TV_FlameFreshness() then
            set primary=null
        endif
    endif
    if primary!=null then
        set dx=GetUnitX(primary)-tx
        set dy=GetUnitY(primary)-ty
        set pdist2=dx*dx+dy*dy
        if pdist2>primaryRange2 then
            set primary=null
        endif
    endif
    if primary==null then
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA flame pulse "+I2S(pc)+" skipped: no valid recent attack target age "+R2S(age))
        set h=null
        set turret=null
        set t=null
        return
    endif
    set dx=GetUnitX(primary)-tx
    set dy=GetUnitY(primary)-ty
    set len2=dx*dx+dy*dy
    if len2<0.01 then
        set facing=GetUnitFacing(turret)*0.01745329
        set dx=Cos(facing)
        set dy=Sin(facing)
        set len2=1.00
    endif
    // ---- SNAPSHOT PHASE: no damage while iterating the group.
    set g=CreateGroup()
    call SaveUnitHandle(udg_BY_Timers,k,78140,primary)
    set saved=1
    call GroupEnumUnitsInRange(g,tx,ty,coneRange,null)
    loop
        exitwhen saved>=budget
        set u=FirstOfGroup(g)
        exitwhen u==null
        call GroupRemoveUnit(g,u)
        if u!=primary and GetWidgetLife(u)>0.405 and IsUnitEnemy(u,GetOwningPlayer(turret)) and not IsUnitType(u,UNIT_TYPE_DEAD) then
            set x=GetUnitX(u)-tx
            set y=GetUnitY(u)-ty
            set dist2=x*x+y*y
            set dot=x*dx+y*dy
            if dist2<=coneRange2 and (dist2<0.01 or (dot>0.00 and dot*dot>=0.75*dist2*len2)) then
                call SaveUnitHandle(udg_BY_Timers,k,78140+saved,u)
                set saved=saved+1
            endif
        endif
    endloop
    if saved>=budget then
        set budgetReached=1
    endif
    call DestroyGroup(g)
    // ---- DAMAGE PHASE: slots only; no live group is touched here.
    call SaveBoolean(udg_BY_Timers,k,78115,true)
    set calls=0
    set skipped=0
    set i=0
    loop
        exitwhen i>=saved or aborted==1
        set u=LoadUnitHandle(udg_BY_Timers,k,78140+i)
        call RemoveSavedHandle(udg_BY_Timers,k,78140+i)
        // A callback from the previous damage may have removed the turret.
        if turret==null or GetUnitTypeId(turret)==0 or GetWidgetLife(turret)<=0.405 or GetOwningPlayer(turret)==null then
            set aborted=1
        elseif u!=null then
            // Revalidate AFTER any earlier callback had a chance to mutate it.
            if GetUnitTypeId(u)!=0 and GetWidgetLife(u)>0.405 and not IsUnitType(u,UNIT_TYPE_DEAD) and IsUnitEnemy(u,GetOwningPlayer(turret)) then
                set x=GetUnitX(u)-tx
                set y=GetUnitY(u)-ty
                set dist2=x*x+y*y
                set dot=x*dx+y*dy
                if i==0 then
                    if dist2<=primaryRange2 then
                        call UnitDamageTarget(turret,u,raw,false,false,ATTACK_TYPE_MELEE,DAMAGE_TYPE_NORMAL,WEAPON_TYPE_WHOKNOWS)
                        set calls=calls+1
                    else
                        set skipped=skipped+1
                    endif
                else
                    if dist2<=coneRange2 and (dist2<0.01 or (dot>0.00 and dot*dot>=0.75*dist2*len2)) then
                        call UnitDamageTarget(turret,u,raw,false,false,ATTACK_TYPE_MELEE,DAMAGE_TYPE_NORMAL,WEAPON_TYPE_WHOKNOWS)
                        set calls=calls+1
                    else
                        set skipped=skipped+1
                    endif
                endif
            else
                set skipped=skipped+1
            endif
        else
            set skipped=skipped+1
        endif
        set i=i+1
    endloop
    if aborted==1 then
        // Raw RemoveUnit(turret) may bypass TV_TurretRelease. Clear ALL slots,
        // including the unprocessed saved tail; starting at saved misses it.
        // This does not retire timers or prove safety under handle reuse.
        set i=0
        loop
            exitwhen i>=budget
            call RemoveSavedHandle(udg_BY_Timers,k,78140+i)
            set i=i+1
        endloop
    endif
    call RemoveSavedBoolean(udg_BY_Timers,k,78115)
    // "saved" = snapshot slots, "calls" = attempted UnitDamageTarget calls.
    // NEITHER is a measured EVENT_UNIT_DAMAGED count: that is counted per QA
    // dummy in child key 78130 by TV_QAFlameDamageEvent.
    call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA flame pulse "+I2S(pc)+" raw "+R2S(raw)+" saved "+I2S(saved)+" calls "+I2S(calls)+" skipped "+I2S(skipped)+" budget "+I2S(budgetReached)+" aborted "+I2S(aborted)+" age "+R2S(age)+" t "+R2S(udg_BY_Clock))
    set u=null
    set primary=null
    set g=null
    set h=null
    set turret=null
    set t=null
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
    local timer pulse
    local integer uk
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
    set uk=GetHandleId(u)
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
    if variant==3 then
        set pulse=CreateTimer()
        call SaveTimerHandle(udg_BY_Timers,uk,78124,pulse)
        call SaveUnitHandle(udg_BY_Timers,GetHandleId(pulse),0,u)
        call TimerStart(pulse,1.00,true,function TV_TurretFlamePulse)
    endif
    call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,30,"QA turret placed rank "+I2S(rank)+" slot "+I2S(slot)+" hp "+R2S(GetUnitState(u,UNIT_STATE_MAX_LIFE)))
    set u=null
    set t=null
    set pulse=null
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
// QA attack draft: normal physical base attack plus separate agility damage event.
// Two damage events may interact differently with damage shields; not production ready.
function TV_TurretDamaged takes nothing returns nothing
    local unit victim=GetTriggerUnit()
    local unit turret=GetEventDamageSource()
    local integer k=GetHandleId(turret)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,78112)
    local real bonus
    if turret!=null and h!=null then
        // AGENT-2: flame damage comes ONLY from TV_TurretFlamePulse. A native
        // or zero-value attack event must never produce a second flame hit.
        if LoadInteger(udg_BY_Timers,k,78122)==3 then
            set h=null
            set turret=null
            set victim=null
            return
        endif
        if not LoadBoolean(udg_BY_Timers,k,78115) and LoadUnitHandle(udg_BY_Timers,k,78113)==victim and LoadReal(udg_BY_Timers,k,78114)>=udg_BY_Clock and GetEventDamage()>0.00 then
        call RemoveSavedHandle(udg_BY_Timers,k,78113)
        call RemoveSavedReal(udg_BY_Timers,k,78114)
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
        if LoadInteger(udg_BY_Timers,k,78122)!=3 then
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
// AGENT-2 QA rev2: per-dummy damage journal with explicit trigger lifetime.
// Warcraft III 1.26 common.j defines only EVENT_UNIT_DAMAGED (per-unit);
// EVENT_PLAYER_UNIT_DAMAGED does not exist in 1.26.
function TV_QAFlameDamageEvent takes nothing returns nothing
    local unit v=GetTriggerUnit()
    local unit s=GetEventDamageSource()
    local integer vk
    if v!=null and (GetUnitTypeId(v)=='tvDT' or GetUnitTypeId(v)=='tvDA') then
        set vk=GetHandleId(v)
        call SaveInteger(udg_BY_Timers,vk,78130,LoadInteger(udg_BY_Timers,vk,78130)+1)
        call DisplayTimedTextToPlayer(GetLocalPlayer(),0,0,45,"QA dmg id "+I2S(LoadInteger(udg_BY_Timers,vk,78117))+" val "+R2S(GetEventDamage())+" src "+I2S(GetUnitTypeId(s))+" t "+R2S(udg_BY_Clock))
    endif
    set v=null
    set s=null
endfunction
function TV_QACleanupDummyDamage takes unit u returns nothing
    local trigger tr
    if u==null then
        return
    endif
    set tr=LoadTriggerHandle(udg_BY_Timers,GetHandleId(u),78131)
    if tr!=null then
        call DestroyTrigger(tr)
        call RemoveSavedHandle(udg_BY_Timers,GetHandleId(u),78131)
    endif
    set tr=null
endfunction
function TV_QARegisterDummyDamage takes unit u returns nothing
    local trigger tr
    if u==null then
        return
    endif
    call TV_QACleanupDummyDamage(u)
    set tr=CreateTrigger()
    call TriggerRegisterUnitEvent(tr,u,EVENT_UNIT_DAMAGED)
    call TriggerAddAction(tr,function TV_QAFlameDamageEvent)
    call SaveTriggerHandle(udg_BY_Timers,GetHandleId(u),78131,tr)
    set tr=null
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
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,50,"QA cone target "+I2S(i)+" hp "+R2S(GetWidgetLife(u))+" measured_dmg_events "+I2S(LoadInteger(udg_BY_Timers,GetHandleId(u),78130))+" x "+R2S(GetUnitX(u)-GetUnitX(turret))+" y "+R2S(GetUnitY(u)-GetUnitY(turret)))
        call TV_QACleanupDummyDamage(u)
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
            set i=1
            loop
                exitwhen i>5
                set u=LoadUnitHandle(udg_BY_Timers,GetHandleId(probe),1+i)
                call SaveInteger(udg_BY_Timers,GetHandleId(u),78130,0)
                call TV_QARegisterDummyDamage(u)
                set i=i+1
            endloop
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
        elseif cmd=="-flamestate" then
            set u=LoadUnitHandle(udg_BY_Timers,GetHandleId(h),78101)
            if u!=null then
                call DisplayTimedTextToPlayer(p,0,0,50,"QA flame state owner "+I2S(GetHandleId(LoadUnitHandle(udg_BY_Timers,GetHandleId(u),78112)))+" primary "+I2S(GetHandleId(LoadUnitHandle(udg_BY_Timers,GetHandleId(u),78113)))+" exp "+R2S(LoadReal(udg_BY_Timers,GetHandleId(u),78114))+" age "+R2S(udg_BY_Clock-(LoadReal(udg_BY_Timers,GetHandleId(u),78114)-2.00))+" pulses "+I2S(LoadInteger(udg_BY_Timers,GetHandleId(u),78125))+" clock "+R2S(udg_BY_Clock)+" order "+I2S(GetUnitCurrentOrder(u)))
            endif
        elseif cmd=="-flamenopulse" then
            set u=LoadUnitHandle(udg_BY_Timers,GetHandleId(h),78101)
            if u!=null then
                call PauseTimer(LoadTimerHandle(udg_BY_Timers,GetHandleId(u),78124))
                call DisplayTimedTextToPlayer(p,0,0,50,"QA flame pulse timer paused: native-attack control")
            endif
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
// AGENT-2 QA rev2: diagnostics for the native-attack control bench.
// All used natives exist in 1.26 common.j (verified against War3Patch.mpq).
function TV_QAFlameOrderEvent takes nothing returns nothing
    local unit u=GetOrderedUnit()
    if u!=null and LoadInteger(udg_BY_Timers,GetHandleId(u),78122)==3 then
        call DisplayTimedTextToPlayer(GetLocalPlayer(),0,0,45,"QA order "+I2S(GetIssuedOrderId())+" turret "+I2S(GetHandleId(u))+" target "+I2S(GetHandleId(GetOrderTargetUnit()))+" t "+R2S(udg_BY_Clock))
    endif
    set u=null
endfunction
function TV_QAFlameAttackEvent takes nothing returns nothing
    local unit a=GetAttacker()
    local unit v=GetTriggerUnit()
    if a!=null and LoadInteger(udg_BY_Timers,GetHandleId(a),78122)==3 then
        call DisplayTimedTextToPlayer(GetLocalPlayer(),0,0,45,"QA attacked turret "+I2S(GetHandleId(a))+" target "+I2S(GetHandleId(v))+" enemy "+TV_QABool(IsUnitEnemy(v,GetOwningPlayer(a)))+" owner "+I2S(GetHandleId(LoadUnitHandle(udg_BY_Timers,GetHandleId(a),78112)))+" t "+R2S(udg_BY_Clock))
    endif
    set a=null
    set v=null
endfunction
function TV_QATurretInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local trigger atk=CreateTrigger()
    local trigger ord=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-flameedge",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-flame20",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-flamecone",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-flamestate",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-flamenopulse",true)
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
    set p=0
    loop
        exitwhen p>=16
        call TriggerRegisterPlayerUnitEvent(atk,Player(p),EVENT_PLAYER_UNIT_ATTACKED,null)
        call TriggerRegisterPlayerUnitEvent(ord,Player(p),EVENT_PLAYER_UNIT_ISSUED_TARGET_ORDER,null)
        set p=p+1
    endloop
    call TriggerAddAction(atk,function TV_QAFlameAttackEvent)
    call TriggerAddAction(ord,function TV_QAFlameOrderEvent)
    set t=null
    set atk=null
    set ord=null
endfunction
