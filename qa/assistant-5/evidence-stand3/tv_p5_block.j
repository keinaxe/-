// ============================================================================
// TV_P5 — личные QA-команды Помощника 5 (задача #5: E, пассивка, R Торвина)
// ТОЛЬКО для отдельной одноразовой тестовой копии. Не для релиза/общей карты.
// Команды БЕЗ дефиса: в этой среде xdotool не передаёт '-' в чат игры.
// Разрешения владельца: QA-команды в личных копиях (issue #5, комм. 7619615521),
// отключение таймера выбора (комм. 7631786290), открытие панели (комм. 7631856003).
// ============================================================================
function TV_P5MarkWave takes unit u returns nothing
    if u == null then
        return
    endif
    if udg_P5WaveCount < 8000 then
        set udg_P5WaveMobs[udg_P5WaveCount] = u
        set udg_P5WaveCount = udg_P5WaveCount + 1
    endif
endfunction

function TV_P5DummyDamaged takes nothing returns nothing
    local unit v = GetTriggerUnit()
    call DisplayTimedTextToPlayer(GetOwningPlayer(v), 0, 0, 60, "P5DMG on " + GetUnitName(v) + " src " + GetUnitName(GetEventDamageSource()) + " raw " + R2S(GetEventDamage()) + " hp " + R2S(GetWidgetLife(v)))
    set v = null
endfunction

function TV_P5DummyListen takes unit u returns nothing
    local trigger t = CreateTrigger()
    call TriggerRegisterUnitEvent(t, u, EVENT_UNIT_DAMAGED)
    call TriggerAddAction(t, function TV_P5DummyDamaged)
    set t = null
endfunction

function TV_P5Command takes nothing returns nothing
    local player p = GetTriggerPlayer()
    local unit h = udg_Hero[GetPlayerId(p) + 1]
    local string s = GetEventPlayerChatString()
    local integer i = 0
    local integer removed = 0
    local group g
    local unit u
    local integer enemies = 0
    local integer dummies = 0
    local integer others = 0
    if h == null or GetUnitTypeId(h) != 'HT07' then
        return
    endif
    if s == "p5notimer" then
        call PauseTimer(udg_SelectTimer)
        if udg_MK_TimerDialog != null then
            call TimerDialogDisplay(udg_MK_TimerDialog, false)
        endif
        call DisplayTimedTextToPlayer(p, 0, 0, 30, "P5: hero select timer paused")
        set h = null
        set p = null
        return
    endif
    if s == "p5r" then
        if GetUnitAbilityLevel(h, 'TRR1') < 1 then
            call UnitAddAbility(h, 'TRR1')
        endif
        call SetUnitAbilityLevel(h, 'TRR1', 1)
        call DisplayTimedTextToPlayer(p, 0, 0, 30, "P5: TRR1 rank " + I2S(GetUnitAbilityLevel(h, 'TRR1')) + " (use -airmax for rank 10)")
        set h = null
        set p = null
        return
    endif
    if s == "p5mana" then
        call SetUnitState(h, UNIT_STATE_MANA, GetUnitState(h, UNIT_STATE_MAX_MANA))
        call DisplayTimedTextToPlayer(p, 0, 0, 30, "P5: mana restored " + R2S(GetUnitState(h, UNIT_STATE_MANA)))
        set h = null
        set p = null
        return
    endif
    if s == "p5cd" then
        call UnitResetCooldown(h)
        call DisplayTimedTextToPlayer(p, 0, 0, 30, "P5: cooldowns reset")
        set h = null
        set p = null
        return
    endif
    if s == "p5nowave" then
        call DisableTrigger(gg_trg_WaveStart_01)
        call DisableTrigger(gg_trg_SpawnPulse_02)
        call DisableTrigger(gg_trg_BreakEnd_04)
        call PauseTimer(udg_SpawnTimer)
        call PauseTimer(udg_BreakTimer)
        call DisplayTimedTextToPlayer(p, 0, 0, 30, "P5: waves disabled (triggers off, " + I2S(udg_P5WaveCount) + " mobs registered)")
        set h = null
        set p = null
        return
    endif
    if s == "p5clearw" then
        loop
            exitwhen i >= udg_P5WaveCount
            if udg_P5WaveMobs[i] != null then
                call RemoveUnit(udg_P5WaveMobs[i])
                set removed = removed + 1
                set udg_P5WaveMobs[i] = null
            endif
            set i = i + 1
        endloop
        set udg_P5WaveCount = 0
        call DisplayTimedTextToPlayer(p, 0, 0, 30, "P5: wave mobs removed " + I2S(removed))
        set h = null
        set p = null
        return
    endif
    if s == "p5gold" then
        call SetPlayerState(p, PLAYER_STATE_RESOURCE_GOLD, GetPlayerState(p, PLAYER_STATE_RESOURCE_GOLD) + 1000000)
        call DisplayTimedTextToPlayer(p, 0, 0, 30, "P5: gold +1000000, now " + I2S(GetPlayerState(p, PLAYER_STATE_RESOURCE_GOLD)))
        set h = null
        set p = null
        return
    endif
    if s == "p5maxlvl" then
        call SetHeroLevel(h, 100, true)
        call DisplayTimedTextToPlayer(p, 0, 0, 30, "P5: asked level 100, real " + I2S(GetHeroLevel(h)) + " skillpoints " + I2S(GetHeroSkillPoints(h)))
        set h = null
        set p = null
        return
    endif
    if s == "p5dummy" then
        set u = CreateUnit(Player(10), 'tvDT', GetUnitX(h) + 400.00, GetUnitY(h), 270.00)
        call SetUnitPathing(u, false)
        call PauseUnit(u, true)
        call TV_P5DummyListen(u)
        call DisplayTimedTextToPlayer(p, 0, 0, 30, "P5: dummy hp " + R2S(GetWidgetLife(u)))
        set u = null
        set h = null
        set p = null
        return
    endif
    if s == "p5env" then
        set g = CreateGroup()
        call GroupEnumUnitsInRange(g, GetUnitX(h), GetUnitY(h), 100000.00, null)
        loop
            set u = FirstOfGroup(g)
            exitwhen u == null
            call GroupRemoveUnit(g, u)
            if GetUnitTypeId(u) == 'tvDT' then
                set dummies = dummies + 1
            elseif GetOwningPlayer(u) == Player(10) then
                set enemies = enemies + 1
            else
                set others = others + 1
            endif
        endloop
        call DestroyGroup(g)
        set g = null
        set u = null
        call DisplayTimedTextToPlayer(p, 0, 0, 30, "P5ENV: enemies(p10) " + I2S(enemies) + " dummies(tvDT) " + I2S(dummies) + " others " + I2S(others))
        set h = null
        set p = null
        return
    endif
    if s == "p5airtest" then
        set g = CreateGroup()
        call GroupEnumUnitsInRange(g, GetUnitX(h), GetUnitY(h), 3000.00, null)
        loop
            set u = FirstOfGroup(g)
            exitwhen u == null
            call GroupRemoveUnit(g, u)
            if GetUnitTypeId(u) == 'tvDT' then
                call DisplayTimedTextToPlayer(p, 0, 0, 60, "P5AIRTEST: dummy hp " + R2S(GetWidgetLife(u)) + " enemy=" + TV_QABool(IsUnitEnemy(u, GetOwningPlayer(h))) + " alive=" + TV_QABool(GetWidgetLife(u) > 0.405) + " valid=" + TV_QABool(TV_AirValid(h, u)) + " dist " + R2S(SquareRoot((GetUnitX(u) - GetUnitX(h)) * (GetUnitX(u) - GetUnitX(h)) + (GetUnitY(u) - GetUnitY(h)) * (GetUnitY(u) - GetUnitY(h)))))
                call TV_AirStart(h, GetUnitX(u), GetUnitY(u), 1)
                call DisplayTimedTextToPlayer(p, 0, 0, 60, "P5AIRTEST: direct TV_AirStart at dummy coords")
            endif
        endloop
        call DestroyGroup(g)
        set g = null
        set u = null
        set h = null
        set p = null
        return
    endif
    set h = null
    set p = null
endfunction

function TV_P5Install takes nothing returns nothing
    local trigger t = CreateTrigger()
    local integer i = 0
    loop
        exitwhen i >= 8
        call TriggerRegisterPlayerChatEvent(t, Player(i), "p5notimer", true)
        call TriggerRegisterPlayerChatEvent(t, Player(i), "p5r", true)
        call TriggerRegisterPlayerChatEvent(t, Player(i), "p5mana", true)
        call TriggerRegisterPlayerChatEvent(t, Player(i), "p5cd", true)
        call TriggerRegisterPlayerChatEvent(t, Player(i), "p5nowave", true)
        call TriggerRegisterPlayerChatEvent(t, Player(i), "p5clearw", true)
        call TriggerRegisterPlayerChatEvent(t, Player(i), "p5gold", true)
        call TriggerRegisterPlayerChatEvent(t, Player(i), "p5maxlvl", true)
        call TriggerRegisterPlayerChatEvent(t, Player(i), "p5dummy", true)
        call TriggerRegisterPlayerChatEvent(t, Player(i), "p5env", true)
        call TriggerRegisterPlayerChatEvent(t, Player(i), "p5airtest", true)
        set i = i + 1
    endloop
    call TriggerAddAction(t, function TV_P5Command)
    set t = null
endfunction
