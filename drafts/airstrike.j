// WORK IN PROGRESS: test-only airstrike; not yet validated in-game.
// Timer owns every visual so overlapping casts do not share state.
//
// ПОМОЩНИК 5, 2026-12-11: по решению пользователя урон R — ФИЗИЧЕСКИЙ.
// В Warcraft III физический урон = DAMAGE_TYPE_NORMAL (обрезается бронёй,
// действует по магиммунным). Было DAMAGE_TYPE_MAGIC — исправлено.
// ВНИМАНИЕ: TL_Valid исключает магиммунных, поэтому для босса нужна отдельная
// проверка (см. TV_AirValid). Контракт §6: «каждому врагу, включая босса».
function TV_AirMarkerRemove takes integer k returns nothing
    local integer i=0
    local lightning line
    loop
        exitwhen i>=32
        set line=LoadLightningHandle(udg_BY_Timers,k,100+i)
        if line!=null then
            call DestroyLightning(line)
        endif
        set i=i+1
    endloop
    set line=null
endfunction
function TV_AirMarker takes integer k, real x, real y returns nothing
    local integer i=0
    local real a
    local real b
    local real x1
    local real y1
    local real x2
    local real y2
    local location pos=Location(x,y)
    local real z1
    local real z2
    local lightning line
    loop
        exitwhen i>=32
        set a=I2R(i)*0.1963495408
        set b=I2R(i+1)*0.1963495408
        set x1=x+400.00*Cos(a)
        set y1=y+400.00*Sin(a)
        set x2=x+400.00*Cos(b)
        set y2=y+400.00*Sin(b)
        call MoveLocation(pos,x1,y1)
        set z1=GetLocationZ(pos)+20.00
        call MoveLocation(pos,x2,y2)
        set z2=GetLocationZ(pos)+20.00
        set line=AddLightningEx("CLPB",true,x1,y1,z1,x2,y2,z2)
        call SaveLightningHandle(udg_BY_Timers,k,100+i,line)
        set i=i+1
    endloop
    call RemoveLocation(pos)
    set pos=null
    set line=null
endfunction

// РЕШЕНИЕ ПОЛЬЗОВАТЕЛЯ (2026-12-11): R бьёт и ВРАЖЕСКИЕ ЗДАНИЯ в радиусе.
// Урон физический (DAMAGE_TYPE_NORMAL) — не зависит от магиммунности, поэтому
// UnitType MAGIC_IMMUNE не фильтруется. Союзные цели и свои здания отсекаются
// проверкой IsUnitEnemy. Живость обязательна: трупы и разрушенные здания не цель.
function TV_AirValid takes unit c, unit u returns boolean
    if c==null or u==null then
        return false
    endif
    if GetWidgetLife(u)<=0.405 then
        return false
    endif
    if not IsUnitEnemy(u,GetOwningPlayer(c)) then
        return false
    endif
    return true
endfunction

function TV_AirTick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit c=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit plane=LoadUnitHandle(udg_BY_Timers,k,1)
    local unit bomb=LoadUnitHandle(udg_BY_Timers,k,2)
    local real x=LoadReal(udg_BY_Timers,k,3)
    local real y=LoadReal(udg_BY_Timers,k,4)
    local real damage=LoadReal(udg_BY_Timers,k,5)
    local integer n=LoadInteger(udg_BY_Timers,k,6)+1
    local group g
    local unit target
    if n==20 then
        set plane=CreateUnit(GetOwningPlayer(c),'tvAP',x-1080.00,y,0.00)
        call UnitAddAbility(plane,'Aloc')
        call SetUnitInvulnerable(plane,true)
        call SetUnitPathing(plane,false)
        call UnitAddAbility(plane,'Amrf')
        call UnitRemoveAbility(plane,'Amrf')
        call SetUnitFlyHeight(plane,440.00,0.00)
        call SaveUnitHandle(udg_BY_Timers,k,1,plane)
    elseif n>20 and n<=60 and plane!=null then
        call SetUnitX(plane,x-1080.00+54.00*I2R(n-20))
        call SetUnitY(plane,y)
    endif
    if n==40 then
        set bomb=CreateUnit(GetOwningPlayer(c),'tvAB',x,y,0.00)
        call UnitAddAbility(bomb,'Aloc')
        call SetUnitInvulnerable(bomb,true)
        call SetUnitPathing(bomb,false)
        call UnitAddAbility(bomb,'Amrf')
        call UnitRemoveAbility(bomb,'Amrf')
        call SetUnitFlyHeight(bomb,440.00,0.00)
        call SaveUnitHandle(udg_BY_Timers,k,2,bomb)
    elseif n>40 and n<50 and bomb!=null then
        call SetUnitFlyHeight(bomb,440.00-44.00*I2R(n-40),0.00)
    elseif n==50 then
        if bomb!=null then
            call RemoveUnit(bomb)
        endif
        call TV_AirMarkerRemove(k)
        call DestroyEffect(AddSpecialEffect("Objects\\Spawnmodels\\Other\\NeutralBuildingExplosion\\NeutralBuildingExplosion.mdl",x,y))
        set g=CreateGroup()
        call GroupEnumUnitsInRange(g,x,y,400.00,null)
        loop
            set target=FirstOfGroup(g)
            exitwhen target==null
            call GroupRemoveUnit(g,target)
            if TV_AirValid(c,target) then
                // ФИЗИЧЕСКИЙ урон: DAMAGE_TYPE_NORMAL.
                call UnitDamageTarget(c,target,damage,false,false,ATTACK_TYPE_NORMAL,DAMAGE_TYPE_NORMAL,WEAPON_TYPE_WHOKNOWS)
            endif
        endloop
        call DestroyGroup(g)
        set g=null
    endif
    if n>=60 then
        if plane!=null then
            call RemoveUnit(plane)
        endif
        call FlushChildHashtable(udg_BY_Timers,k)
        call DestroyTimer(t)
    else
        call SaveInteger(udg_BY_Timers,k,6,n)
    endif
    set c=null
    set plane=null
    set bomb=null
    set target=null
    set t=null
endfunction
function TV_AirStart takes unit c, real x, real y, integer rank returns nothing
    local timer t=CreateTimer()
    local integer k=GetHandleId(t)
    local real damage=1000.00+130.00*I2R(rank-1)+2.00*I2R(GetHeroAgi(c,true))
    call SaveUnitHandle(udg_BY_Timers,k,0,c)
    call SaveReal(udg_BY_Timers,k,3,x)
    call SaveReal(udg_BY_Timers,k,4,y)
    call SaveReal(udg_BY_Timers,k,5,damage)
    call SaveInteger(udg_BY_Timers,k,6,0)
    call TV_AirMarker(k,x,y)
    call TimerStart(t,0.05,true,function TV_AirTick)
    set t=null
endfunction
// QA-only entrypoint: only Torvin's dedicated ability may start this draft.
function TV_AirCast takes nothing returns nothing
    local unit c=GetTriggerUnit()
    if GetUnitTypeId(c)=='HT07' and GetSpellAbilityId()=='TRR1' then
        call TV_AirStart(c,GetSpellTargetX(),GetSpellTargetY(),GetUnitAbilityLevel(c,'TRR1'))
    endif
    set c=null
endfunction
function TV_AirInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerUnitEvent(t,Player(p),EVENT_PLAYER_UNIT_SPELL_EFFECT,null)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_AirCast)
    set t=null
endfunction
