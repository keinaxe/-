//===========================================================================
// Torvin — W1 (ice), W2 (fire), W3 (poison). Agent 3, branch
// agent-3-elemental-grenades. Целевая версия: Warcraft III TFT 1.26.0.6401.
//
// Назначение файла: заменить «продакшн»-часть QA-черновиков
// (grenade_ice_draft.j / grenade_fire_draft.j / grenade_poison_draft.j)
// без изменения контракта из AGENT_GUIDE.md.
//
// ВАЖНО о статусе: ни одна функция здесь не подтверждена игровым тестом.
// Статическая проверка: pjass (см. w123/QA_LOG.md). Игровых данных нет:
// в песочнице отсутствуют Warcraft III, Wine и собранная карта с Торвином.
//
// Зависимости (должны существовать в собранной карте):
//   udg_BY_Timers  — hashtable карты (есть в Castle Defense v0.5)
//   TL_Valid       — фильтр цели карты (есть в Castle Defense v0.5, стр. 6614)
// Обращений к udg_Hero нет: модуль не требует глобального массива героев.
//
// Публичные точки входа (сигнатуры совместимы с общим полётом гранат):
//   TV3_IceImpact(unit h, real x, real y, real raw)
//   TV3_PoisonImpact(unit h, real x, real y, real raw)
//   TV3_FireGrenadeStartRaw(unit h, real x, real y, real raw)
// т.е. существующий диспетчер TV_FireGrenadeFlightTick подключается без правок.
//
// Диапазоны ключей hashtable (заняты только эти, см. w123/OBJECT_DATA.md):
//   яд:  GetHandleId(жертвы), 78300 + pid   — ссылка на таймер (pid = id игрока + 1)
//   яд:  GetHandleId(таймера), 0..10        — состояние одного экземпляра
//   огонь: GetHandleId(таймера), 0..4, 10..14, 20
//   лёд:  состояние не хранится (только dummy-замедление)
//===========================================================================

//---------------------------------------------------------------------------
// Общие helpers
//---------------------------------------------------------------------------

// Точный геометрический фильтр: расстояние между центрами <= radius.
// GroupEnumUnitsInRange учитывает радиус выделения юнита, поэтому
// дополнительная проверка обязательна (граница 275 включительно, 276 — нет).
function TV3_InCircle takes real ux, real uy, real x, real y, real radius returns boolean
    local real dx=ux-x
    local real dy=uy-y
    return dx*dx+dy*dy<=radius*radius
endfunction

// Единая точка проверки цели: контракт карты (враг, живой, не здание,
// не магиммунный) + геометрия. TL_Valid вызывается ровно один раз.
function TV3_Targetable takes unit h, unit u, real x, real y, real radius returns boolean
    if u==null then
        return false
    endif
    if not TV3_InCircle(GetUnitX(u),GetUnitY(u),x,y,radius) then
        return false
    endif
    return TL_Valid(h,u)
endfunction

//---------------------------------------------------------------------------
// W1 — ледяная граната
// Урон: 300 + 30*(ранг-1) + 0.8*ловкость, магический, до сопротивлений.
// Замедление движения 30% на 3 с, КД 12 с, радиус 275.
//---------------------------------------------------------------------------

// Замедление через dummy: не зависит от способностей героя и не пишет
// баффы в его объектные данные. Бафф живёт 3 с, dummy удаляется через 2 с.
function TV3_IceSlow takes unit h, unit u returns nothing
    local unit d
    if h==null or u==null then
        return
    endif
    set d=CreateUnit(GetOwningPlayer(h),'nDU1',GetUnitX(u),GetUnitY(u),0.00)
    if d==null then
        return
    endif
    call UnitAddAbility(d,'Aloc')
    call SetUnitInvulnerable(d,true)
    call SetUnitPathing(d,false)
    call UnitAddAbility(d,'TVIS')
    call IssueTargetOrder(d,"slow",u)
    call UnitApplyTimedLife(d,'BTLF',2.00)
    set d=null
endfunction

function TV3_IceImpact takes unit h, real x, real y, real raw returns nothing
    local group g=CreateGroup()
    local unit u
    call DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Undead\\FrostNova\\FrostNovaTarget.mdl",x,y))
    call GroupEnumUnitsInRange(g,x,y,275.00,null)
    loop
        set u=FirstOfGroup(g)
        exitwhen u==null
        call GroupRemoveUnit(g,u)
        if TV3_Targetable(h,u,x,y,275.00) then
            call UnitDamageTarget(h,u,raw,false,false,ATTACK_TYPE_NORMAL,DAMAGE_TYPE_MAGIC,WEAPON_TYPE_WHOKNOWS)
            // Замедление накладывается и на цель, погибшую от взрыва,
            // не накладывается: TV3_Targetable повторно не вызывается,
            // UnitDamageTarget не убивает юнита синхронно в 1.26.
            call TV3_IceSlow(h,u)
        endif
    endloop
    call DestroyGroup(g)
    set u=null
    set g=null
endfunction

//---------------------------------------------------------------------------
// W2 — огненная граната
// Зона 4 с, четыре импульса по 1 с: 110 + 11*(ранг-1) + 0.25*ловкость.
// КД 14 с, радиус 275.
//---------------------------------------------------------------------------

// Политика при смерти/удалении владельца: поле ДОГОРАЕТ (как в черновике
// способность завершала урон при h==null, но здесь это решение вынесено
// в явную константу). Требует подтверждения владельца — см. REPORT, вопрос Q2.
function TV3_FireFieldTick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local real x=LoadReal(udg_BY_Timers,k,1)
    local real y=LoadReal(udg_BY_Timers,k,2)
    local real raw=LoadReal(udg_BY_Timers,k,3)
    local integer n=LoadInteger(udg_BY_Timers,k,4)+1
    local integer i
    local group g
    local unit u
    local effect fx
    if h!=null then
        set g=CreateGroup()
        call GroupEnumUnitsInRange(g,x,y,275.00,null)
        loop
            set u=FirstOfGroup(g)
            exitwhen u==null
            call GroupRemoveUnit(g,u)
            if TV3_Targetable(h,u,x,y,275.00) then
                call UnitDamageTarget(h,u,raw,false,false,ATTACK_TYPE_NORMAL,DAMAGE_TYPE_MAGIC,WEAPON_TYPE_WHOKNOWS)
            endif
        endloop
        call DestroyGroup(g)
        set g=null
        set u=null
    endif
    if n>=4 then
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
    set h=null
    set t=null
endfunction

function TV3_FireGrenadeStartRaw takes unit h, real x, real y, real raw returns nothing
    local timer t
    local integer k
    local effect fx
    local integer i=0
    local real px
    local real py
    if h==null then
        return
    endif
    set t=CreateTimer()
    set k=GetHandleId(t)
    call SaveUnitHandle(udg_BY_Timers,k,0,h)
    call SaveReal(udg_BY_Timers,k,1,x)
    call SaveReal(udg_BY_Timers,k,2,y)
    call SaveReal(udg_BY_Timers,k,3,raw)
    call SaveInteger(udg_BY_Timers,k,4,0)
    // Видимая зона: пять костров, как в черновике (Classic SD).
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
    call TimerStart(t,1.00,true,function TV3_FireFieldTick)
    set fx=null
    set t=null
endfunction

//---------------------------------------------------------------------------
// W3 — яд
// Пять секундных импульсов по 80 + 8*(ранг-1) + 0.15*ловкость.
// КД 12 с, радиус 275.
//
// Семантика повтора (исправление к черновику): это DoT с фиксированной
// длительностью, а не набор из пяти зарядов. Повтор в пределах окна
// ПРОДЛЕВАЕТ срок до «сейчас + 5 с» и обновляет величину импульса,
// но не добавляет второй таймер и не суммирует урон. Черновик в этом
// случае обнулял счётчик и выдавал ещё 5 полных импульсов (до 9).
//
// Независимость от яда Талисры: используются собственные ключи
// 78300+pid и собственный таймер; ключи TL_* в карте — 71001..71400+pid
// (проверено статически по war3map.j).
//---------------------------------------------------------------------------

function TV3_PoisonClear takes timer t returns nothing
    local integer k=GetHandleId(t)
    local integer victimId=LoadInteger(udg_BY_Timers,k,2)
    local integer pid=LoadInteger(udg_BY_Timers,k,3)
    local texttag label=LoadTextTagHandle(udg_BY_Timers,k,6)
    local effect fx=LoadEffectHandle(udg_BY_Timers,k,7)
    if victimId!=0 and LoadTimerHandle(udg_BY_Timers,victimId,78300+pid)==t then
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

// Период визуального шага 0.1 с; урон — каждый десятый шаг (1.00 с).
// Импульсы: 1, 2, 3, 4, 5 с от первого применения.
function TV3_PoisonTick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit u=LoadUnitHandle(udg_BY_Timers,k,1)
    local real raw=LoadReal(udg_BY_Timers,k,5)
    local integer step=LoadInteger(udg_BY_Timers,k,10)+1
    local integer deadline=LoadInteger(udg_BY_Timers,k,11)
    local texttag label=LoadTextTagHandle(udg_BY_Timers,k,6)
    if h==null or u==null then
        call TV3_PoisonClear(t)
    elseif not TL_Valid(h,u) then
        call TV3_PoisonClear(t)
    else
        if label!=null then
            call SetTextTagPosUnit(label,u,140.00)
            call SetTextTagVisibility(label,IsUnitVisible(u,GetLocalPlayer()))
        endif
        // Каждый десятый шаг = 1.00 с; импульс выдаётся, пока не истёк срок.
        if step-(step/10)*10==0 and step<=deadline then
            call UnitDamageTarget(h,u,raw,false,false,ATTACK_TYPE_NORMAL,DAMAGE_TYPE_MAGIC,WEAPON_TYPE_WHOKNOWS)
            if GetWidgetLife(u)<=0.405 or GetWidgetLife(h)<=0.405 then
                call TV3_PoisonClear(t)
                set label=null
                set h=null
                set u=null
                set t=null
                return
            endif
        endif
        if step>=deadline then
            call TV3_PoisonClear(t)
        else
            call SaveInteger(udg_BY_Timers,k,10,step)
        endif
    endif
    set label=null
    set h=null
    set u=null
    set t=null
endfunction

// Продление срока: повторный взрыв сдвигает дедлайн на +5 с от текущего шага.
function TV3_PoisonApply takes unit h, unit u, real raw returns nothing
    local integer uid=GetHandleId(u)
    local integer pid=GetPlayerId(GetOwningPlayer(h))+1
    local timer t=LoadTimerHandle(udg_BY_Timers,uid,78300+pid)
    local integer k
    local integer step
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
        call SaveInteger(udg_BY_Timers,k,10,0)
        set step=0
    else
        set k=GetHandleId(t)
        set step=LoadInteger(udg_BY_Timers,k,10)
    endif
    // Повтор обновляет величину импульса и продлевает срок, но не суммирует урон.
    call SaveReal(udg_BY_Timers,k,5,raw)
    call SaveInteger(udg_BY_Timers,k,11,step+50)
    call TimerStart(t,0.10,true,function TV3_PoisonTick)
    set fx=null
    set label=null
    set t=null
endfunction

function TV3_PoisonImpact takes unit h, real x, real y, real raw returns nothing
    local group g=CreateGroup()
    local unit u
    call DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Other\\AcidBomb\\BottleImpact.mdl",x,y))
    call GroupEnumUnitsInRange(g,x,y,275.00,null)
    loop
        set u=FirstOfGroup(g)
        exitwhen u==null
        call GroupRemoveUnit(g,u)
        if TV3_Targetable(h,u,x,y,275.00) then
            call TV3_PoisonApply(h,u,raw)
        endif
    endloop
    call DestroyGroup(g)
    set g=null
    set u=null
endfunction

//---------------------------------------------------------------------------
// Формулы (единое место, чтобы не расходились с описанием и тултипами)
//---------------------------------------------------------------------------

function TV3_IceRaw takes unit h, integer rank returns real
    if rank<1 then
        set rank=1
    elseif rank>20 then
        set rank=20
    endif
    return 300.00+30.00*I2R(rank-1)+0.80*I2R(GetHeroAgi(h,true))
endfunction

function TV3_FireRaw takes unit h, integer rank returns real
    if rank<1 then
        set rank=1
    elseif rank>20 then
        set rank=20
    endif
    return 110.00+11.00*I2R(rank-1)+0.25*I2R(GetHeroAgi(h,true))
endfunction

function TV3_PoisonRaw takes unit h, integer rank returns real
    if rank<1 then
        set rank=1
    elseif rank>20 then
        set rank=20
    endif
    return 80.00+8.00*I2R(rank-1)+0.15*I2R(GetHeroAgi(h,true))
endfunction
