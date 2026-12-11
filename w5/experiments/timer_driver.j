// EXPERIMENT ONLY. Load after lifecycle_probe.j, merge globals for map compilation.
// Fresh session, one call to W5TT_Start; do NOT run W5T_Driver in same session.
// Timed synthetic records only: no real damage, units, positions or W5 gameplay.
// Driver owns observer/clock and installs instrumented worker/watchdog callbacks.
globals
    timer W5TT_clock = null
    timer W5TT_observer = null
    integer W5TT_stage = 0
    integer W5TT_failures = 0
    integer W5TT_workerCalls = 0
    integer W5TT_watchCalls = 0
    integer W5TT_workerAtStop = 0
    integer W5TT_watchAtStop = 0
    integer W5TT_oldGeneration = 0
    real W5TT_firstWorkerAt = -1.00
    real W5TT_firstWatchAt = -1.00
    real W5TT_processingAt = -1.00
    real W5TT_allClosedAt = -1.00
    real W5TT_reclosedAt = -1.00
    real W5TT_stopAt = -1.00
    boolean W5TT_started = false
    boolean W5TT_done = false
    boolean W5TT_timeout = false
endglobals

function W5TT_Assert takes boolean condition returns nothing
    if not condition then
        set W5TT_failures = W5TT_failures + 1
    endif
endfunction

function W5TT_ClockExpired takes nothing returns nothing
    set W5TT_timeout = true
endfunction

function W5TT_Worker takes nothing returns nothing
    set W5TT_workerCalls = W5TT_workerCalls + 1
    if W5TT_firstWorkerAt < 0.00 then
        set W5TT_firstWorkerAt = TimerGetElapsed(W5TT_clock)
    endif
    call W5T_Step()
endfunction

function W5TT_Watch takes nothing returns nothing
    set W5TT_watchCalls = W5TT_watchCalls + 1
    if W5TT_firstWatchAt < 0.00 then
        set W5TT_firstWatchAt = TimerGetElapsed(W5TT_clock)
    endif
    // Normal watchdog call only. No deliberate injection of a stalled VM.
    call W5T_Watchdog()
endfunction

function W5TT_AllClosed takes nothing returns boolean
    return not W5T_active[0] and not W5T_active[1] and not W5T_active[2] and not W5T_active[3]
endfunction

function W5TT_Finish takes nothing returns nothing
    call W5T_StopTimers()
    set W5TT_done = true
    call DisplayTextToPlayer(Player(0), 0.00, 0.00, "W5TT failures=" + I2S(W5TT_failures) + " (timeout flag stored in W5TT_timeout)")
    call DisplayTextToPlayer(Player(0), 0.00, 0.00, "W5TT worker/watch=" + I2S(W5TT_workerCalls) + "/" + I2S(W5TT_watchCalls) + " entries/ends/visits=" + I2S(W5T_entries) + "/" + I2S(W5T_ends) + "/" + I2S(W5T_visits))
    call DisplayTextToPlayer(Player(0), 0.00, 0.00, "W5TT returned/expired/reject/unknown=" + I2S(W5T_returned) + "/" + I2S(W5T_expired) + "/" + I2S(W5T_reject) + "/" + I2S(W5T_unknown))
    call DisplayTextToPlayer(Player(0), 0.00, 0.00, "W5TT times firstWorker/firstWatch/processed/closed/reclosed/stopped=" + R2S(W5TT_firstWorkerAt) + "/" + R2S(W5TT_firstWatchAt) + "/" + R2S(W5TT_processingAt) + "/" + R2S(W5TT_allClosedAt) + "/" + R2S(W5TT_reclosedAt) + "/" + R2S(W5TT_stopAt))
    call PauseTimer(W5TT_observer)
    call DestroyTimer(W5TT_observer)
    set W5TT_observer = null
    call PauseTimer(W5TT_clock)
    call DestroyTimer(W5TT_clock)
    set W5TT_clock = null
endfunction

function W5TT_Observe takes nothing returns nothing
    local integer f = 0
    local integer newSlot
    local integer generation
    local boolean ok
    local real elapsed = TimerGetElapsed(W5TT_clock)
    if elapsed >= 8.00 or W5TT_timeout then
        set W5TT_timeout = true
        set W5TT_failures = W5TT_failures + 1
        // Timeout means cleanup may be incomplete; never report it as success.
        call W5TT_Finish()
        return
    endif
    if W5TT_stage == 0 and W5T_returned == 32 then
        set W5TT_processingAt = elapsed
        loop
            exitwhen f >= 4
            set generation = W5T_gen[f]
            call W5TT_Assert(W5T_count[f] == 0)
            call W5TT_Assert(not W5T_Begin(f, generation, 1))
            // seenCount is full: both duplicate and new target rejected.
            call W5TT_Assert(not W5T_Offer(f, generation, 1, 100*f+1, 1, 9999))
            call W5TT_Assert(not W5T_Offer(f, generation, 1, 100*f+9, 1, 9999))
            set ok = W5T_Close(f, generation)
            call W5TT_Assert(ok)
            set f = f + 1
        endloop
        set W5TT_stage = 1
    elseif W5TT_stage == 1 and W5TT_AllClosed() then
        set W5TT_allClosedAt = elapsed
        set newSlot = W5T_Open()
        call W5TT_Assert(newSlot == 0)
        if newSlot != 0 then
            set W5TT_timeout = true
            call W5TT_Finish()
            return
        endif
        call W5TT_Assert(W5T_gen[0] == W5TT_oldGeneration + 1)
        call W5TT_Assert(not W5T_Offer(0, W5TT_oldGeneration, 1, 1, 1, 9999))
        call W5TT_Assert(W5T_Begin(0, W5T_gen[0], 1))
        set ok = W5T_Close(0, W5T_gen[0])
        call W5TT_Assert(ok)
        set W5TT_stage = 2
    elseif W5TT_stage == 2 and W5TT_AllClosed() then
        set W5TT_reclosedAt = elapsed
        call W5TT_Assert(W5T_returned == 32 and W5T_expired == 0 and W5T_reject == 17 and W5T_unknown == 0)
        call W5TT_Assert(not W5T_failed and not W5T_busy)
        call W5TT_Assert(W5TT_workerCalls == W5T_entries and W5T_entries == W5T_ends)
        call W5TT_Assert(W5T_visits == W5T_entries*4)
        call W5TT_Assert(W5TT_watchCalls > 0)
        call W5T_StopTimers()
        set W5TT_stopAt = elapsed
        set W5TT_workerAtStop = W5TT_workerCalls
        set W5TT_watchAtStop = W5TT_watchCalls
        call W5TT_Assert(W5T_worker == null and W5T_watch == null)
        set W5TT_stage = 3
    elseif W5TT_stage == 3 then
        call W5TT_Assert(W5TT_workerCalls == W5TT_workerAtStop and W5TT_watchCalls == W5TT_watchAtStop)
        if elapsed - W5TT_stopAt >= 0.30 then
            call W5TT_Finish()
        endif
    endif
endfunction

// Bounded synthetic producer: exactly 4 openings, 4 x 8 accepted offers,
// 4 duplicate offers and 4 over-capacity offers, all before starting timers.
// No claim that a real-world producer is automatically subject to worker quota.
function W5TT_Start takes nothing returns nothing
    local integer f = 0
    local integer i
    local integer slot
    local integer generation
    if W5TT_started then
        return
    endif
    set W5TT_started = true
    if W5T_entries != 0 or W5T_failed or W5T_worker != null or W5T_watch != null then
        set W5TT_failures = W5TT_failures + 1
        return
    endif
    loop
        exitwhen f >= 4
        set slot = W5T_Open()
        call W5TT_Assert(slot == f)
        if slot != f then
            return
        endif
        set generation = W5T_gen[f]
        if f == 0 then
            set W5TT_oldGeneration = generation
        endif
        call W5TT_Assert(W5T_Begin(f, generation, 1))
        call W5TT_Assert(W5T_Offer(f, generation, 1, 100*f+1, 1, 9999))
        call W5TT_Assert(not W5T_Offer(f, generation, 1, 100*f+1, 1, 9999))
        set i = 2
        loop
            exitwhen i > 8
            call W5TT_Assert(W5T_Offer(f, generation, 1, 100*f+i, 1, 9999))
            set i = i + 1
        endloop
        call W5TT_Assert(not W5T_Offer(f, generation, 1, 100*f+9, 1, 9999))
        set f = f + 1
    endloop
    call W5TT_Assert(W5T_Open() == -1)
    set W5TT_clock = CreateTimer()
    set W5TT_observer = CreateTimer()
    set W5T_worker = CreateTimer()
    set W5T_watch = CreateTimer()
    call TimerStart(W5TT_clock, 60.00, false, function W5TT_ClockExpired)
    call TimerStart(W5T_worker, 0.05, true, function W5TT_Worker)
    call TimerStart(W5T_watch, 0.20, true, function W5TT_Watch)
    call TimerStart(W5TT_observer, 0.05, true, function W5TT_Observe)
endfunction
