// ============================================================================
// Торвин: E «Снайперская позиция» + пассивка «Выстрел в голову»
// Помощник 5 · ветка agent-5-stance-passive-airstrike
// Статус: АРХИТЕКТУРНЫЙ ЧЕРНОВИК. В карту не встраивался. В игре НЕ проверен.
// Синтаксис: pjass + common.j/Blizzard.j 1.26 (TFT-v1.26a-ru), ошибок нет.
// JASS 1.26: без Blz natives, без forward-объявлений (порядок = зависимости).
// ============================================================================
//
// ЗАВИСИМОСТИ, подтверждённые в QA-копии (Torvin-QA-not-release.w3x):
//   udg_BY_Timers — общий hashtable карты
//   udg_BY_Clock  — монотонные игровые часы (real, сек)
//   udg_CDBoss    — активный босс (unit)
//   TL_Valid(c,u) — жив + враг + не структура + не магиммунный
//
// НЕРЕШЁННОЕ (см. отчёт в issue #5):
//   1) Блокировка движения в E. PauseUnit запрещён контрактом. Здесь фиксируется
//      якорь позиции; «возврат SetUnitX/Y каждый кадр» — гипотеза, не решение.
//   2) +200 дальности: SetUnitAcquireRange не меняет реальную дальность героя
//      в 1.26; нужна объектная способность-модификатор 'TRER' (заглушка TODO).
//   3) Замедление пассивки требует объектного дебаффа 15%/7% на 0.75 с.
//   4) Взаимодействие бонуса E и пассивки при одной атаке не определено:
//      сейчас E-бонус применяется всегда, пассивка — по броску, оба с защитой
//      от рекурсии через TV_K_PASS_BUSY.
// ============================================================================

// ---------------------------------------------------------------------------
// Ключи hashtable (привязаны к handle героя/юнита)
// ---------------------------------------------------------------------------
constant function TV_K_PASS_BUSY takes nothing returns integer
    return 81001
endfunction
constant function TV_K_PASS_TARGET takes nothing returns integer
    return 81002
endfunction
constant function TV_K_PASS_EXPIRY takes nothing returns integer
    return 81003
endfunction
constant function TV_K_PASS_COOLDOWN takes nothing returns integer
    return 81004
endfunction
constant function TV_K_PASS_TRIG takes nothing returns integer
    return 81005
endfunction
constant function TV_K_STANCE_ON takes nothing returns integer
    return 82001
endfunction
constant function TV_K_STANCE_END takes nothing returns integer
    return 82002
endfunction
constant function TV_K_STANCE_X takes nothing returns integer
    return 82003
endfunction
constant function TV_K_STANCE_Y takes nothing returns integer
    return 82004
endfunction
constant function TV_K_STANCE_RANK takes nothing returns integer
    return 82005
endfunction

// ---------------------------------------------------------------------------
// Формулы контракта (AGENT_GUIDE §6)
// ---------------------------------------------------------------------------
function TV_PassDamage takes unit c, integer rank returns real
    return 80.00 + 8.00*I2R(rank-1) + 0.30*I2R(GetHeroAgi(c,true))
endfunction

function TV_EDamage takes unit c, integer rank returns real
    return 20.00 + 4.00*I2R(rank-1) + 0.10*I2R(GetHeroAgi(c,true))
endfunction

// ---------------------------------------------------------------------------
// E: «Снайперская позиция»
// ---------------------------------------------------------------------------
function TV_StanceIsOn takes unit c returns boolean
    return LoadBoolean(udg_BY_Timers, GetHandleId(c), TV_K_STANCE_ON())
endfunction

function TV_StanceEnd takes unit c returns nothing
    local integer k = GetHandleId(c)
    call RemoveSavedBoolean(udg_BY_Timers, k, TV_K_STANCE_ON())
    call RemoveSavedReal(udg_BY_Timers, k, TV_K_STANCE_END())
    call RemoveSavedReal(udg_BY_Timers, k, TV_K_STANCE_X())
    call RemoveSavedReal(udg_BY_Timers, k, TV_K_STANCE_Y())
    call RemoveSavedInteger(udg_BY_Timers, k, TV_K_STANCE_RANK())
    // TODO: снять объектный модификатор дальности 'TRER' и зелёную рамку.
    call DisplayTimedTextToPlayer(GetOwningPlayer(c), 0, 0, 2.00, "|cff88ff88Позиция свернута|r")
endfunction

function TV_StanceTick takes nothing returns nothing
    local timer t = GetExpiredTimer()
    local integer tk = GetHandleId(t)
    local unit c = LoadUnitHandle(udg_BY_Timers, tk, 0)
    if c == null then
        call DestroyTimer(t)
        call FlushChildHashtable(udg_BY_Timers, tk)
    elseif not TV_StanceIsOn(c) then
        call DestroyTimer(t)
        call FlushChildHashtable(udg_BY_Timers, tk)
    elseif udg_BY_Clock > LoadReal(udg_BY_Timers, GetHandleId(c), TV_K_STANCE_END()) then
        call TV_StanceEnd(c)
        call DestroyTimer(t)
        call FlushChildHashtable(udg_BY_Timers, tk)
    endif
    set c = null
    set t = null
endfunction

function TV_StanceStart takes unit c returns nothing
    local integer k = GetHandleId(c)
    local timer t = CreateTimer()
    call SaveBoolean(udg_BY_Timers, k, TV_K_STANCE_ON(), true)
    call SaveReal(udg_BY_Timers, k, TV_K_STANCE_END(), udg_BY_Clock + 8.00)
    call SaveReal(udg_BY_Timers, k, TV_K_STANCE_X(), GetUnitX(c))
    call SaveReal(udg_BY_Timers, k, TV_K_STANCE_Y(), GetUnitY(c))
    call SaveInteger(udg_BY_Timers, k, TV_K_STANCE_RANK(), GetUnitAbilityLevel(c, 'TRE1'))
    // TODO: UnitAddAbility(c, 'TRER') — объектный +200 дальности; зелёная рамка.
    call DisplayTimedTextToPlayer(GetOwningPlayer(c), 0, 0, 2.00, "|cff88ff88Снайперская позиция: 8 с|r")
    call SaveUnitHandle(udg_BY_Timers, GetHandleId(t), 0, c)
    call TimerStart(t, 0.10, true, function TV_StanceTick)
    set t = null
endfunction

// Повторное нажатие: отмена без сброса КД (КД стартует при включении — вне модуля).
function TV_StanceToggle takes unit c returns nothing
    if TV_StanceIsOn(c) then
        call TV_StanceEnd(c)
    else
        call TV_StanceStart(c)
    endif
endfunction

// Бонус E к обычной атаке, пока стойка активна.
function TV_StanceAttackBonus takes unit c, unit u returns nothing
    local integer k = GetHandleId(c)
    local integer rank
    local real dmg
    if not TV_StanceIsOn(c) then
        return
    endif
    set rank = LoadInteger(udg_BY_Timers, k, TV_K_STANCE_RANK())
    if rank < 1 then
        return
    endif
    if not TL_Valid(c, u) then
        return
    endif
    set dmg = TV_EDamage(c, rank)
    call SaveBoolean(udg_BY_Timers, k, TV_K_PASS_BUSY(), true)
    call UnitDamageTarget(c, u, dmg, false, false, ATTACK_TYPE_NORMAL, DAMAGE_TYPE_MAGIC, WEAPON_TYPE_WHOKNOWS)
    call RemoveSavedBoolean(udg_BY_Timers, k, TV_K_PASS_BUSY())
endfunction

// ---------------------------------------------------------------------------
// Пассивка: «Выстрел в голову»
// ---------------------------------------------------------------------------
function TV_PassHit takes unit c, unit u returns nothing
    local integer rank = GetUnitAbilityLevel(c, 'TRG1')
    local real dmg
    if rank < 1 or not TL_Valid(c, u) then
        return
    endif
    set dmg = TV_PassDamage(c, rank)
    call SaveBoolean(udg_BY_Timers, GetHandleId(c), TV_K_PASS_BUSY(), true)
    call UnitDamageTarget(c, u, dmg, false, false, ATTACK_TYPE_NORMAL, DAMAGE_TYPE_MAGIC, WEAPON_TYPE_WHOKNOWS)
    call RemoveSavedBoolean(udg_BY_Timers, GetHandleId(c), TV_K_PASS_BUSY())
    // TODO: замедление 15% / босс 7% на 0.75 с (объектный дебафф, обновление
    // без суммирования). Требует объектных данных.
    call DisplayTimedTextToPlayer(GetOwningPlayer(c), 0, 0, 1.00, "|cffffd700Выстрел в голову|r")
endfunction

// Урон по жертве: только ожидаемая цель в окне 2 с, не в рекурсии.
function TV_PassDamaged takes nothing returns nothing
    local unit u = GetTriggerUnit()
    local unit c = GetEventDamageSource()
    local integer k
    local integer roll
    if c == null or u == null then
        return
    endif
    if GetUnitTypeId(c) != 'HT07' or IsUnitIllusion(c) then
        return
    endif
    set k = GetHandleId(c)
    if LoadBoolean(udg_BY_Timers, k, TV_K_PASS_BUSY()) then
        return
    endif
    if LoadUnitHandle(udg_BY_Timers, k, TV_K_PASS_TARGET()) != u then
        return
    endif
    if LoadReal(udg_BY_Timers, k, TV_K_PASS_EXPIRY()) < udg_BY_Clock then
        return
    endif
    if LoadReal(udg_BY_Timers, k, TV_K_PASS_COOLDOWN()) > udg_BY_Clock then
        return
    endif
    // Окно потребляем до броска: повторный урон не даёт второго шанса.
    call RemoveSavedHandle(udg_BY_Timers, k, TV_K_PASS_TARGET())
    call RemoveSavedReal(udg_BY_Timers, k, TV_K_PASS_EXPIRY())
    // E-бонус не зависит от броска пассивки.
    call TV_StanceAttackBonus(c, u)
    set roll = GetRandomInt(1, 100)
    if roll <= 20 then
        call TV_PassHit(c, u)
        call SaveReal(udg_BY_Timers, k, TV_K_PASS_COOLDOWN(), udg_BY_Clock + 0.75)
    endif
endfunction

// Персональный damage-триггер жертвы. EVENT_PLAYER_UNIT_DAMAGED в 1.26 нет —
// карта (BY/TL/ZG) всегда вешает EVENT_UNIT_DAMAGED на конкретного юнита.
function TV_PassDamageTriggerCreate takes unit u returns trigger
    local trigger t = CreateTrigger()
    call TriggerRegisterUnitEvent(t, u, EVENT_UNIT_DAMAGED)
    call TriggerAddAction(t, function TV_PassDamaged)
    return t
endfunction

// Атака героя: запоминаем вероятную цель, окно 2 с, вешаем триггер на жертву.
function TV_PassAttack takes nothing returns nothing
    local unit c = GetAttacker()
    local unit u = GetTriggerUnit()
    local integer k
    if c == null or u == null then
        return
    endif
    if GetUnitTypeId(c) != 'HT07' or IsUnitIllusion(c) then
        return
    endif
    if GetUnitAbilityLevel(c, 'TRG1') < 1 then
        return
    endif
    set k = GetHandleId(c)
    call SaveUnitHandle(udg_BY_Timers, k, TV_K_PASS_TARGET(), u)
    call SaveReal(udg_BY_Timers, k, TV_K_PASS_EXPIRY(), udg_BY_Clock + 2.00)
    if LoadTriggerHandle(udg_BY_Timers, GetHandleId(u), TV_K_PASS_TRIG()) == null then
        call SaveTriggerHandle(udg_BY_Timers, GetHandleId(u), TV_K_PASS_TRIG(), TV_PassDamageTriggerCreate(u))
    endif
endfunction

// ---------------------------------------------------------------------------
// Установка (вызвать из init карты)
// ---------------------------------------------------------------------------
function TV_E_PassiveInstall takes nothing returns nothing
    local trigger attackTrig = CreateTrigger()
    local integer p = 0
    loop
        exitwhen p >= 8
        call TriggerRegisterPlayerUnitEvent(attackTrig, Player(p), EVENT_PLAYER_UNIT_ATTACKED, null)
        set p = p + 1
    endloop
    call TriggerAddAction(attackTrig, function TV_PassAttack)
    set attackTrig = null
endfunction
