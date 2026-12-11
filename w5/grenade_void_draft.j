// QA draft W5: provisional pull speeds 240 normal / 80 boss units per second.
// 3 s, radius 250, three 1 s magic pulses; registered boss takes no damage.
// Snapshots power at cast. SetUnitX/Y needs further terrain and collision testing.
// QA-only radius inference from the native range check; cache is keyed by type.
function TV_VoidProbeRadius takes unit u returns real
    local integer id=GetUnitTypeId(u)
    local real lo=0.00
    local real hi=256.00
    local real mid
    local integer n=0
    if not LoadBoolean(udg_BY_Timers,id,78710) then
        loop
            exitwhen n>=12
            set mid=(lo+hi)*0.50
            if IsUnitInRangeXY(u,GetUnitX(u)+mid,GetUnitY(u),0.00) then
                set lo=mid
            else
                set hi=mid
            endif
            set n=n+1
        endloop
        call SaveReal(udg_BY_Timers,id,78711,hi)
        call SaveBoolean(udg_BY_Timers,id,78710,true)
    endif
    return LoadReal(udg_BY_Timers,id,78711)
endfunction
function TV_VoidClearRadiusQA takes unit subject, real x, real y returns boolean
    local group nearby=CreateGroup()
    local unit v
    local real r=TV_VoidProbeRadius(subject)
    local boolean clear=true
    local integer seen=0
    local integer stat=StringHash("TV_VoidStressQA")
    call GroupEnumUnitsInRange(nearby,x,y,512.00,null)
    loop
        set v=FirstOfGroup(nearby)
        exitwhen v==null
        call GroupRemoveUnit(nearby,v)
        set seen=seen+1
        if v!=subject and GetWidgetLife(v)>0.405 and IsUnitType(v,UNIT_TYPE_FLYING)==IsUnitType(subject,UNIT_TYPE_FLYING) and IsUnitInRangeXY(v,x,y,r) then
            set clear=false
        endif
    endloop
    call DestroyGroup(nearby)
    call SaveInteger(udg_BY_Timers,stat,0,LoadInteger(udg_BY_Timers,stat,0)+1)
    call SaveInteger(udg_BY_Timers,stat,1,LoadInteger(udg_BY_Timers,stat,1)+seen)
    set nearby=null
    set v=null
    return clear
endfunction
function TV_VoidClearRadiusFastQA takes unit subject, real x, real y returns boolean
    local group nearby=CreateGroup()
    local unit v
    local real r=TV_VoidProbeRadius(subject)
    local boolean clear=true
    local integer seen=0
    local integer stat=StringHash("TV_VoidStressQA")
    call GroupEnumUnitsInRange(nearby,x,y,512.00,null)
    loop
        set v=FirstOfGroup(nearby)
        exitwhen v==null or not clear
        call GroupRemoveUnit(nearby,v)
        set seen=seen+1
        if v!=subject and GetWidgetLife(v)>0.405 and IsUnitType(v,UNIT_TYPE_FLYING)==IsUnitType(subject,UNIT_TYPE_FLYING) and IsUnitInRangeXY(v,x,y,r) then
            set clear=false
        endif
    endloop
    call DestroyGroup(nearby)
    call SaveInteger(udg_BY_Timers,stat,0,LoadInteger(udg_BY_Timers,stat,0)+1)
    call SaveInteger(udg_BY_Timers,stat,1,LoadInteger(udg_BY_Timers,stat,1)+seen)
    set nearby=null
    set v=null
    return clear
endfunction
// QA experiment only: reject candidate positions near any living unit of the same air/ground layer.
// Fixed 64 distance cannot represent all Warcraft collision sizes; NOT production safe.
function TV_VoidClearQA takes unit subject, real x, real y returns boolean
    local group nearby=CreateGroup()
    local unit v
    local real dx
    local real dy
    local boolean clear=true
    call GroupEnumUnitsInRange(nearby,x,y,160.00,null)
    loop
        set v=FirstOfGroup(nearby)
        exitwhen v==null
        call GroupRemoveUnit(nearby,v)
        if v!=subject and GetWidgetLife(v)>0.405 and IsUnitType(v,UNIT_TYPE_FLYING)==IsUnitType(subject,UNIT_TYPE_FLYING) then
            set dx=GetUnitX(v)-x
            set dy=GetUnitY(v)-y
            if dx*dx+dy*dy<4096.00 then
                set clear=false
            endif
        endif
    endloop
    call DestroyGroup(nearby)
    set nearby=null
    set v=null
    return clear
endfunction
function TV_VoidTick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local real x=LoadReal(udg_BY_Timers,k,1)
    local real y=LoadReal(udg_BY_Timers,k,2)
    local real raw=LoadReal(udg_BY_Timers,k,3)
    local integer n=LoadInteger(udg_BY_Timers,k,4)+1
    local group g
    local unit u
    local real dx
    local real dy
    local real dist
    local real step
    local real nx
    local real ny
    local effect fx
    local integer stat=StringHash("TV_VoidStressQA")
    if LoadInteger(udg_BY_Timers,k,6)>=3 then
        call SaveInteger(udg_BY_Timers,stat,2,n)
        if ModuloInteger(n,20)==0 then
            call SaveInteger(udg_BY_Timers,stat,78770+n/20,LoadInteger(udg_BY_Timers,stat,78770+n/20)+1)
        endif
    endif
    if h!=null then
        set g=CreateGroup()
        // Enumerate a wider candidate set; exact centre distance is checked below.
        call GroupEnumUnitsInRange(g,x,y,300.00,null)
        loop
            set u=FirstOfGroup(g)
            exitwhen u==null
            call GroupRemoveUnit(g,u)
            set dx=x-GetUnitX(u)
            set dy=y-GetUnitY(u)
            set dist=SquareRoot(dx*dx+dy*dy)
            // Compare squared distance to avoid SquareRoot approximation at the boundary.
            if dx*dx+dy*dy<=62500.00 and GetWidgetLife(u)>0.405 and IsUnitEnemy(u,GetOwningPlayer(h)) and not IsUnitType(u,UNIT_TYPE_STRUCTURE) then
                if ModuloInteger(n,20)==0 and u!=udg_CDBoss and not IsUnitType(u,UNIT_TYPE_MAGIC_IMMUNE) and (LoadInteger(udg_BY_Timers,k,6)!=5 or LoadInteger(udg_BY_Timers,k,GetHandleId(u))!=n/20) then
                    // QA-only guard, per field/target/pulse. This does not fix aborted work.
                    if LoadInteger(udg_BY_Timers,k,6)==5 then
                        call SaveInteger(udg_BY_Timers,k,GetHandleId(u),n/20)
                    endif
                    // QA provenance: identify only events synchronous to this pulse call.
                    if LoadInteger(udg_BY_Timers,k,6)>=3 then
                        call SaveInteger(udg_BY_Timers,stat,6,n/20)
                        if LoadUnitHandle(udg_BY_Timers,GetHandleId(u),78740)==h then
                            call SaveInteger(udg_BY_Timers,GetHandleId(u),78760+n/20,LoadInteger(udg_BY_Timers,GetHandleId(u),78760+n/20)+1)
                        endif
                    endif
                    call UnitDamageTarget(h,u,raw,false,false,ATTACK_TYPE_NORMAL,DAMAGE_TYPE_MAGIC,WEAPON_TYPE_WHOKNOWS)
                    if LoadInteger(udg_BY_Timers,k,6)>=3 then
                        call SaveInteger(udg_BY_Timers,stat,6,0)
                    endif
                endif
                if dist>0.01 and GetWidgetLife(u)>0.405 then
                    if u==udg_CDBoss then
                        set step=4.00
                    else
                        set step=12.00
                    endif
                    if step>dist then
                        set step=dist
                    endif
                    set nx=GetUnitX(u)+dx*step/dist
                    set ny=GetUnitY(u)+dy*step/dist
                    if IsUnitType(u,UNIT_TYPE_FLYING) or not IsTerrainPathable(nx,ny,PATHING_TYPE_WALKABILITY) then
                        if LoadInteger(udg_BY_Timers,k,6)==1 then
                            call SetUnitPosition(u,nx,ny)
                        elseif LoadInteger(udg_BY_Timers,k,6)==0 then
                            call SetUnitX(u,nx)
                            call SetUnitY(u,ny)
                        elseif LoadInteger(udg_BY_Timers,k,6)==2 and TV_VoidClearQA(u,nx,ny) then
                            call SetUnitX(u,nx)
                            call SetUnitY(u,ny)
                        elseif LoadInteger(udg_BY_Timers,k,6)==3 and TV_VoidClearRadiusQA(u,nx,ny) then
                            call SetUnitX(u,nx)
                            call SetUnitY(u,ny)
                        elseif (LoadInteger(udg_BY_Timers,k,6)==4 or LoadInteger(udg_BY_Timers,k,6)==5) and TV_VoidClearRadiusFastQA(u,nx,ny) then
                            call SetUnitX(u,nx)
                            call SetUnitY(u,ny)
                        endif
                    endif
                endif
            endif
        endloop
        call DestroyGroup(g)
    endif
    if LoadInteger(udg_BY_Timers,k,6)>=3 then
        call SaveInteger(udg_BY_Timers,stat,3,n)
        if ModuloInteger(n,20)==0 then
            call SaveInteger(udg_BY_Timers,stat,78780+n/20,LoadInteger(udg_BY_Timers,stat,78780+n/20)+1)
        endif
    endif
    if n>=60 or h==null then
        if LoadInteger(udg_BY_Timers,k,6)>=3 then
            call SaveInteger(udg_BY_Timers,stat,4,LoadInteger(udg_BY_Timers,stat,4)+1)
        endif
        set fx=LoadEffectHandle(udg_BY_Timers,k,5)
        if fx!=null then
            call DestroyEffect(fx)
        endif
        call FlushChildHashtable(udg_BY_Timers,k)
        call DestroyTimer(t)
    else
        call SaveInteger(udg_BY_Timers,k,4,n)
    endif
    set fx=null
    set u=null
    set g=null
    set h=null
    set t=null
endfunction
function TV_VoidStartRawMode takes unit h, real x, real y, real raw, integer moveMode returns nothing
    local timer t=CreateTimer()
    local integer k=GetHandleId(t)
    local effect fx=AddSpecialEffect("war3mapImported\\TVVoid.mdx",x,y)
    call SaveUnitHandle(udg_BY_Timers,k,0,h)
    call SaveReal(udg_BY_Timers,k,1,x)
    call SaveReal(udg_BY_Timers,k,2,y)
    call SaveReal(udg_BY_Timers,k,3,raw)
    call SaveInteger(udg_BY_Timers,k,6,moveMode)
    call SaveEffectHandle(udg_BY_Timers,k,5,fx)
    call TimerStart(t,0.05,true,function TV_VoidTick)
    set fx=null
    set t=null
endfunction
function TV_VoidStartRaw takes unit h, real x, real y, real raw returns nothing
    call TV_VoidStartRawMode(h,x,y,raw,0)
endfunction
// QA independent targets. Units paused only to make displacement deterministic.
function TV_VoidQATick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit a=LoadUnitHandle(udg_BY_Timers,k,1)
    local unit b=LoadUnitHandle(udg_BY_Timers,k,2)
    local unit ally=LoadUnitHandle(udg_BY_Timers,k,3)
    local integer n=LoadInteger(udg_BY_Timers,k,4)+1
    local real x=LoadReal(udg_BY_Timers,k,5)
    if h!=null and a!=null and b!=null and ally!=null then
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA void second "+I2S(n)+" normal dx "+R2S(GetUnitX(a)-x)+" hp "+R2S(GetWidgetLife(a))+" boss dx "+R2S(GetUnitX(b)-x)+" hp "+R2S(GetWidgetLife(b))+" ally dx "+R2S(GetUnitX(ally)-x)+" hp "+R2S(GetWidgetLife(ally)))
    endif
    if n>=4 or h==null or a==null or b==null then
        if udg_CDBoss==b then
            set udg_CDBoss=null
        endif
        call RemoveUnit(a)
        call RemoveUnit(b)
        call RemoveUnit(ally)
        call FlushChildHashtable(udg_BY_Timers,k)
        call DestroyTimer(t)
    else
        call SaveInteger(udg_BY_Timers,k,4,n)
    endif
    set h=null
    set a=null
    set b=null
    set ally=null
    set t=null
endfunction
function TV_VoidQA takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local unit a
    local unit b
    local unit ally
    local timer t
    local integer k
    local real x
    local real y
    local real raw
    if h!=null and GetUnitTypeId(h)=='HT07' and udg_CDBoss==null then
        set x=GetUnitX(h)-1800.00
        set y=GetUnitY(h)
        set a=CreateUnit(Player(10),'tvDT',x+240.00,y,0.00)
        if GetEventPlayerChatString()=="-voidreal" then
            set b=CreateUnit(Player(10),'nB01',x-240.00,y,0.00)
        else
            set b=CreateUnit(Player(10),'tvDT',x-240.00,y,0.00)
            if GetEventPlayerChatString()=="-voidimmune" then
                call UnitAddAbility(b,'Amim')
            endif
        endif
        set ally=CreateUnit(p,'tvDT',x+200.00,y,0.00)
        call SetUnitPathing(a,false)
        call SetUnitPathing(b,false)
        call SetUnitPathing(ally,false)
        call SetUnitX(a,x+240.00)
        call SetUnitY(a,y)
        call SetUnitX(b,x-240.00)
        call SetUnitY(b,y)
        call SetUnitX(ally,x+200.00)
        call SetUnitY(ally,y)
        call PauseUnit(a,true)
        call PauseUnit(b,true)
        call PauseUnit(ally,true)
        set udg_CDBoss=b
        set raw=120.00+0.30*I2R(GetHeroAgi(h,true))
        if GetEventPlayerChatString()=="-void20" then
            set raw=raw+228.00
        endif
        call TV_VoidStartRaw(h,x,y,raw)
        if GetEventPlayerChatString()=="-voidoverlap" then
            call TV_VoidStartRaw(h,x,y,raw)
        endif
        set t=CreateTimer()
        set k=GetHandleId(t)
        call SaveUnitHandle(udg_BY_Timers,k,0,h)
        call SaveUnitHandle(udg_BY_Timers,k,1,a)
        call SaveUnitHandle(udg_BY_Timers,k,2,b)
        call SaveUnitHandle(udg_BY_Timers,k,3,ally)
        call SaveReal(udg_BY_Timers,k,5,x)
        call DisplayTimedTextToPlayer(p,0,0,40,"QA void raw "+R2S(raw)+" boss type "+I2S(GetUnitTypeId(b))+" immune "+TV_QABool(IsUnitType(b,UNIT_TYPE_MAGIC_IMMUNE))+" hp "+R2S(GetWidgetLife(b)))
        call TimerStart(t,1.00,true,function TV_VoidQATick)
    endif
    set h=null
    set a=null
    set b=null
    set ally=null
    set t=null
    set p=null
endfunction
function TV_VoidQAInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-voidtest",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-void20",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-voidreal",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-voidimmune",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-voidoverlap",true)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_VoidQA)
    set t=null
endfunction
// Boundary test: initially immobile test targets at 249, 250 and 251.
function TV_VoidBoundsTick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local integer n=LoadInteger(udg_BY_Timers,k,6)+1
    local integer i=1
    local real x=LoadReal(udg_BY_Timers,k,5)
    local unit u
    loop
        exitwhen i>4
        set u=LoadUnitHandle(udg_BY_Timers,k,i)
        if u!=null and h!=null then
            call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA void boundary phase "+I2S(n)+" target "+I2S(i)+" dx "+R2S(GetUnitX(u)-x)+" hp "+R2S(GetWidgetLife(u)))
        endif
        if n>=2 and u!=null then
            call RemoveUnit(u)
        endif
        set i=i+1
    endloop
    if n>=2 or h==null then
        call FlushChildHashtable(udg_BY_Timers,k)
        call DestroyTimer(t)
    else
        call SaveInteger(udg_BY_Timers,k,6,n)
        call TimerStart(t,3.20,false,function TV_VoidBoundsTick)
    endif
    set u=null
    set h=null
    set t=null
endfunction
function TV_VoidBoundsQA takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local unit u
    local timer t
    local integer k
    local integer i=1
    local real x
    local real y
    local real offset
    if h!=null and GetUnitTypeId(h)=='HT07' and udg_CDBoss==null then
        set x=GetUnitX(h)-1800.00
        set y=GetUnitY(h)
        set t=CreateTimer()
        set k=GetHandleId(t)
        call SaveUnitHandle(udg_BY_Timers,k,0,h)
        call SaveReal(udg_BY_Timers,k,5,x)
        loop
            exitwhen i>4
            if i==1 then
                set offset=249.00
            elseif i==2 then
                set offset=250.00
            elseif i==3 then
                set offset=251.00
            else
                set offset=200.00
            endif
            if i==4 then
                set u=CreateUnit(p,'tvDT',x,y,0.00)
            else
                set u=CreateUnit(Player(10),'tvDT',x,y,0.00)
            endif
            call SetUnitPathing(u,false)
            call SetUnitX(u,x+offset)
            call SetUnitY(u,y)
            call PauseUnit(u,true)
            call SaveUnitHandle(udg_BY_Timers,k,i,u)
            set i=i+1
        endloop
        set u=LoadUnitHandle(udg_BY_Timers,k,2)
        call DisplayTimedTextToPlayer(p,0,0,40,"QA boundary sqrt(62500) "+R2S(SquareRoot(62500.00))+" squared error x1000 "+R2S(((GetUnitX(u)-x)*(GetUnitX(u)-x)+(GetUnitY(u)-y)*(GetUnitY(u)-y)-62500.00)*1000.00))
        call TV_VoidStartRaw(h,x,y,120.00+0.30*I2R(GetHeroAgi(h,true)))
        call TimerStart(t,0.10,false,function TV_VoidBoundsTick)
    endif
    set u=null
    set h=null
    set t=null
    set p=null
endfunction
function TV_VoidBoundsQAInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-voidbounds",true)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_VoidBoundsQA)
    set t=null
endfunction
// QA: active units ordered away from the vortex compared to identical controls.
function TV_VoidMoveTick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit a=LoadUnitHandle(udg_BY_Timers,k,1)
    local unit ac=LoadUnitHandle(udg_BY_Timers,k,2)
    local unit b=LoadUnitHandle(udg_BY_Timers,k,3)
    local unit bc=LoadUnitHandle(udg_BY_Timers,k,4)
    local integer n=LoadInteger(udg_BY_Timers,k,5)+1
    local real x=LoadReal(udg_BY_Timers,k,6)
    if h!=null and a!=null and ac!=null and b!=null and bc!=null then
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA void moving "+I2S(n)+" norm displacement "+R2S(GetUnitX(a)-x-100.00)+" control "+R2S(GetUnitX(ac)-x-100.00)+" boss displacement "+R2S(GetUnitX(b)-x+100.00)+" control "+R2S(GetUnitX(bc)-x+100.00)+" boss hp "+R2S(GetWidgetLife(b))+" move orders "+TV_QABool(GetUnitCurrentOrder(a)==OrderId("move"))+"/"+TV_QABool(GetUnitCurrentOrder(b)==OrderId("move")))
    endif
    if n>=8 or h==null or a==null or ac==null or b==null or bc==null then
        if udg_CDBoss==b then
            set udg_CDBoss=null
        endif
        call RemoveUnit(a)
        call RemoveUnit(ac)
        call RemoveUnit(b)
        call RemoveUnit(bc)
        call FlushChildHashtable(udg_BY_Timers,k)
        call DestroyTimer(t)
    else
        call SaveInteger(udg_BY_Timers,k,5,n)
    endif
    set h=null
    set a=null
    set ac=null
    set b=null
    set bc=null
    set t=null
endfunction
function TV_VoidMoveQA takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local unit a
    local unit ac
    local unit b
    local unit bc
    local timer t
    local integer k
    local real x
    local real y
    if h!=null and GetUnitTypeId(h)=='HT07' and udg_CDBoss==null then
        set x=GetUnitX(h)-1800.00
        set y=GetUnitY(h)
        set a=CreateUnit(Player(10),'tvMV',x+100.00,y,0.00)
        set ac=CreateUnit(Player(10),'tvMV',x+100.00,y+1000.00,0.00)
        set b=CreateUnit(Player(10),'nB01',x-100.00,y,180.00)
        set bc=CreateUnit(Player(10),'nB01',x-100.00,y+1000.00,180.00)
        call SetUnitX(a,x+100.00)
        call SetUnitY(a,y)
        call SetUnitX(ac,x+100.00)
        call SetUnitY(ac,y+1000.00)
        call SetUnitX(b,x-100.00)
        call SetUnitY(b,y)
        call SetUnitX(bc,x-100.00)
        call SetUnitY(bc,y+1000.00)
        call IssuePointOrder(a,"move",x+1300.00,y)
        call IssuePointOrder(ac,"move",x+1300.00,y+1000.00)
        call IssuePointOrder(b,"move",x-1300.00,y)
        call IssuePointOrder(bc,"move",x-1300.00,y+1000.00)
        set udg_CDBoss=b
        call DisplayTimedTextToPlayer(p,0,0,40,"QA void moving native "+TV_QABool(GetEventPlayerChatString()=="-voidmovenative")+" pathing enabled")
        if GetEventPlayerChatString()=="-voidmovenative" then
            call TV_VoidStartRawMode(h,x,y,127.50,1)
        elseif GetEventPlayerChatString()=="-voidmovesafe" then
            call TV_VoidStartRawMode(h,x,y,127.50,2)
        elseif GetEventPlayerChatString()=="-voidmoveradius" then
            call TV_VoidStartRawMode(h,x,y,127.50,3)
        else
            call TV_VoidStartRawMode(h,x,y,127.50,0)
        endif
        set t=CreateTimer()
        set k=GetHandleId(t)
        call SaveUnitHandle(udg_BY_Timers,k,0,h)
        call SaveUnitHandle(udg_BY_Timers,k,1,a)
        call SaveUnitHandle(udg_BY_Timers,k,2,ac)
        call SaveUnitHandle(udg_BY_Timers,k,3,b)
        call SaveUnitHandle(udg_BY_Timers,k,4,bc)
        call SaveReal(udg_BY_Timers,k,6,x)
        call TimerStart(t,0.25,true,function TV_VoidMoveTick)
    endif
    set h=null
    set a=null
    set ac=null
    set b=null
    set bc=null
    set t=null
    set p=null
endfunction
function TV_VoidMoveQAInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-voidmove",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-voidmovenative",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-voidmovesafe",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-voidmoveradius",true)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_VoidMoveQA)
    set t=null
endfunction
// Search nearby terrain for an actual walkability transition, then pull toward it.
function TV_VoidTerrainTick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit u=LoadUnitHandle(udg_BY_Timers,k,1)
    local real x=LoadReal(udg_BY_Timers,k,2)
    local real y=LoadReal(udg_BY_Timers,k,3)
    local integer n=LoadInteger(udg_BY_Timers,k,4)+1
    if h!=null and u!=null then
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA void terrain second "+I2S(n)+" dx "+R2S(GetUnitX(u)-x)+" dy "+R2S(GetUnitY(u)-y)+" blocked "+TV_QABool(IsTerrainPathable(GetUnitX(u),GetUnitY(u),PATHING_TYPE_WALKABILITY))+" hp "+R2S(GetWidgetLife(u)))
    endif
    if n>=4 or h==null or u==null then
        if u!=null then
            call RemoveUnit(u)
        endif
        call FlushChildHashtable(udg_BY_Timers,k)
        call DestroyTimer(t)
    else
        call SaveInteger(udg_BY_Timers,k,4,n)
    endif
    set h=null
    set u=null
    set t=null
endfunction
function TV_VoidTerrainQA takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local rect world=GetWorldBounds()
    local unit u
    local timer t
    local integer k
    local integer i=0
    local integer j
    local real x
    local real y
    local boolean found=false
    if h!=null and GetUnitTypeId(h)=='HT07' then
        loop
            exitwhen i>=70 or found
            set j=0
            loop
                exitwhen j>=70 or found
                set x=GetUnitX(h)-2240.00+64.00*I2R(i)
                set y=GetUnitY(h)-2240.00+64.00*I2R(j)
                if x>GetRectMinX(world)+256.00 and x<GetRectMaxX(world)-256.00 and y>GetRectMinY(world)+256.00 and y<GetRectMaxY(world)-256.00 then
                    if IsTerrainPathable(x,y,PATHING_TYPE_WALKABILITY) and not IsTerrainPathable(x+96.00,y,PATHING_TYPE_WALKABILITY) then
                        set found=true
                    endif
                endif
                set j=j+1
            endloop
            set i=i+1
        endloop
        call DisplayTimedTextToPlayer(p,0,0,40,"QA void terrain found transition "+TV_QABool(found))
        if found then
            set u=CreateUnit(Player(10),'tvDT',x+96.00,y,0.00)
            call SetUnitPathing(u,false)
            call SetUnitX(u,x+96.00)
            call SetUnitY(u,y)
            call PauseUnit(u,true)
            call DisplayTimedTextToPlayer(p,0,0,40,"QA void terrain blocked center "+TV_QABool(IsTerrainPathable(x,y,PATHING_TYPE_WALKABILITY))+" initial blocked "+TV_QABool(IsTerrainPathable(GetUnitX(u),GetUnitY(u),PATHING_TYPE_WALKABILITY))+" dx "+R2S(GetUnitX(u)-x))
            call TV_VoidStartRaw(h,x,y,127.50)
            set t=CreateTimer()
            set k=GetHandleId(t)
            call SaveUnitHandle(udg_BY_Timers,k,0,h)
            call SaveUnitHandle(udg_BY_Timers,k,1,u)
            call SaveReal(udg_BY_Timers,k,2,x)
            call SaveReal(udg_BY_Timers,k,3,y)
            call TimerStart(t,1.00,true,function TV_VoidTerrainTick)
        endif
    endif
    call RemoveRect(world)
    set world=null
    set h=null
    set u=null
    set t=null
    set p=null
endfunction
function TV_VoidTerrainQAInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-voidterrain",true)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_VoidTerrainQA)
    set t=null
endfunction

// Local visual QA only: centre placed in view, raw damage is zero.
function TV_VoidVisualQA takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    if h!=null and GetUnitTypeId(h)=='HT07' then
        call TV_VoidStartRaw(h,GetUnitX(h)+300.00,GetUnitY(h),0.00)
        call DisplayTimedTextToPlayer(p,0,0,10,"QA void visual candidate WILL THE ALMIGHTY")
    endif
    set h=null
    set p=null
endfunction
function TV_VoidVisualQAInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-voidvisual",true)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_VoidVisualQA)
    set t=null
endfunction

// QA W5 cooldown/mana uses the same instrumentation pattern as W4.
function TV_VoidManaAfterQA takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local unit h=LoadUnitHandle(udg_BY_Timers,GetHandleId(t),0)
    if h!=null then
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA W5 mana next tick "+R2S(GetUnitState(h,UNIT_STATE_MANA)))
    endif
    call FlushChildHashtable(udg_BY_Timers,GetHandleId(t))
    call DestroyTimer(t)
    set h=null
    set t=null
endfunction
// QA-only: issue actual acidbomb orders and count actual spell effects while cooldown runs.
function TV_VoidCooldownEffect takes nothing returns nothing
    local unit h=GetTriggerUnit()
    local timer clock=LoadTimerHandle(udg_BY_Timers,GetHandleId(h),78600)
    local timer nextTick
    if GetSpellAbilityId()=='TW05' and clock!=null then
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA W5 EFFECT at "+R2S(TimerGetElapsed(clock))+" mana "+R2S(GetUnitState(h,UNIT_STATE_MANA)))
        set nextTick=CreateTimer()
        call SaveUnitHandle(udg_BY_Timers,GetHandleId(nextTick),0,h)
        call TimerStart(nextTick,0.00,false,function TV_VoidManaAfterQA)
    endif
    set nextTick=null
    set clock=null
    set h=null
endfunction
function TV_VoidCooldownTick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local integer n=LoadInteger(udg_BY_Timers,k,1)+1
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local timer clock
    local boolean ok
    if h!=null and (n==1 or n==71 or n==77) then
        set clock=LoadTimerHandle(udg_BY_Timers,GetHandleId(h),78600)
        set ok=IssuePointOrder(h,"acidbomb",GetUnitX(h)+300.00,GetUnitY(h))
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA W5 order step "+I2S(n)+" elapsed "+R2S(TimerGetElapsed(clock))+" accepted "+TV_QABool(ok)+" mana "+R2S(GetUnitState(h,UNIT_STATE_MANA)))
    endif
    if n>=82 or h==null then
        if h!=null then
            set clock=LoadTimerHandle(udg_BY_Timers,GetHandleId(h),78600)
            call RemoveSavedHandle(udg_BY_Timers,GetHandleId(h),78600)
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
function TV_VoidCooldownQA takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local timer t
    local timer clock
    if h!=null and GetUnitTypeId(h)=='HT07' and GetUnitAbilityLevel(h,'TW05')>0 and LoadTimerHandle(udg_BY_Timers,GetHandleId(h),78600)==null then
        call IssueImmediateOrder(h,"stop")
        call SetUnitState(h,UNIT_STATE_MANA,GetUnitState(h,UNIT_STATE_MAX_MANA))
        set clock=CreateTimer()
        call SaveTimerHandle(udg_BY_Timers,GetHandleId(h),78600,clock)
        call TimerStart(clock,1000.00,false,null)
        set t=CreateTimer()
        call SaveUnitHandle(udg_BY_Timers,GetHandleId(t),0,h)
        call DisplayTimedTextToPlayer(p,0,0,40,"QA W5 initial mana "+R2S(GetUnitState(h,UNIT_STATE_MANA))+" rank "+I2S(GetUnitAbilityLevel(h,'TW05')))
        call TimerStart(t,0.25,true,function TV_VoidCooldownTick)
    else
        call DisplayTimedTextToPlayer(p,0,0,40,"QA select W5 first; no concurrent test")
    endif
    set t=null
    set clock=null
    set h=null
    set p=null
endfunction
function TV_VoidCooldownQAInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local trigger fxTrig=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-voidcool",true)
        call TriggerRegisterPlayerUnitEvent(fxTrig,Player(p),EVENT_PLAYER_UNIT_SPELL_EFFECT,null)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_VoidCooldownQA)
    call TriggerAddAction(fxTrig,function TV_VoidCooldownEffect)
    set t=null
    set fxTrig=null
endfunction

// QA: group of pathing-enabled ordinary enemies pulled towards one centre.
function TV_VoidGroupTick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit a
    local unit b
    local integer i=1
    local integer j
    local integer n=LoadInteger(udg_BY_Timers,k,10)+1
    local real dx
    local real dy
    local real d2
    local real minD2=99999999.00
    local real minHp=99999999.00
    local real maxHp=0.00
    local integer collisions=0
    loop
        exitwhen i>8
        set a=LoadUnitHandle(udg_BY_Timers,k,i)
        if a!=null then
            if GetWidgetLife(a)<minHp then
                set minHp=GetWidgetLife(a)
            endif
            if GetWidgetLife(a)>maxHp then
                set maxHp=GetWidgetLife(a)
            endif
            set j=i+1
            loop
                exitwhen j>8
                set b=LoadUnitHandle(udg_BY_Timers,k,j)
                if b!=null then
                    set dx=GetUnitX(a)-GetUnitX(b)
                    set dy=GetUnitY(a)-GetUnitY(b)
                    set d2=dx*dx+dy*dy
                    if d2<minD2 then
                        set minD2=d2
                    endif
                    if IsUnitInRangeXY(b,GetUnitX(a),GetUnitY(a),TV_VoidProbeRadius(a)-0.25) then
                        set collisions=collisions+1
                    endif
                endif
                set j=j+1
            endloop
        endif
        set i=i+1
    endloop
    if h!=null then
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA void group second "+I2S(n)+" min pair dist "+R2S(SquareRoot(minD2))+" hp min/max "+R2S(minHp)+"/"+R2S(maxHp)+" overlap pairs "+I2S(collisions))
    endif
    if n>=4 or h==null then
        set i=1
        loop
            exitwhen i>8
            set a=LoadUnitHandle(udg_BY_Timers,k,i)
            if a!=null then
                call RemoveUnit(a)
            endif
            set i=i+1
        endloop
        call FlushChildHashtable(udg_BY_Timers,k)
        call DestroyTimer(t)
    else
        call SaveInteger(udg_BY_Timers,k,10,n)
    endif
    set a=null
    set b=null
    set h=null
    set t=null
endfunction
function TV_VoidGroupQA takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local unit u
    local timer t
    local integer k
    local integer i=1
    local real x
    local real y
    local real a
    if h!=null and GetUnitTypeId(h)=='HT07' then
        set x=GetUnitX(h)-1800.00
        set y=GetUnitY(h)
        set t=CreateTimer()
        set k=GetHandleId(t)
        call SaveUnitHandle(udg_BY_Timers,k,0,h)
        loop
            exitwhen i>8
            set a=I2R(i-1)*0.78539816
            if GetEventPlayerChatString()=="-voidgroupradius" and ModuloInteger(i,2)==0 then
                set u=CreateUnit(Player(10),'tvGB',x+200.00*Cos(a),y+200.00*Sin(a),0.00)
            else
                set u=CreateUnit(Player(10),'tvGC',x+200.00*Cos(a),y+200.00*Sin(a),0.00)
            endif
            call DisplayTimedTextToPlayer(p,0,0,40,"QA group initial "+I2S(i)+" type "+I2S(GetUnitTypeId(u))+" dx "+R2S(GetUnitX(u)-x)+" dy "+R2S(GetUnitY(u)-y)+" radius "+R2S(TV_VoidProbeRadius(u)))
            call PauseUnit(u,true)
            call SaveUnitHandle(udg_BY_Timers,k,i,u)
            set i=i+1
        endloop
        call DisplayTimedTextToPlayer(p,0,0,40,"QA void group collision radius 32 native positioning "+TV_QABool(GetEventPlayerChatString()=="-voidgroupnative"))
        if GetEventPlayerChatString()=="-voidgroupnative" then
            call TV_VoidStartRawMode(h,x,y,127.50,1)
        elseif GetEventPlayerChatString()=="-voidgroupsafe" then
            call TV_VoidStartRawMode(h,x,y,127.50,2)
        elseif GetEventPlayerChatString()=="-voidgroupradius" then
            call TV_VoidStartRawMode(h,x,y,127.50,3)
        else
            call TV_VoidStartRawMode(h,x,y,127.50,0)
        endif
        call TimerStart(t,1.00,true,function TV_VoidGroupTick)
    endif
    set u=null
    set h=null
    set t=null
    set p=null
endfunction
function TV_VoidGroupQAInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-voidgroup",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-voidgroupnative",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-voidgroupsafe",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-voidgroupradius",true)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_VoidGroupQA)
    set t=null
endfunction

// QA native range semantics for objects with explicit collision 32 and 64.
function TV_VoidRadiusQA takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local unit a
    local unit b
    local real x
    local real y
    local integer d=0
    if h!=null and GetUnitTypeId(h)=='HT07' then
        set x=GetUnitX(h)-1800.00
        set y=GetUnitY(h)
        set a=CreateUnit(Player(10),'tvGC',x,y,0.00)
        set b=CreateUnit(Player(10),'tvGB',x+600.00,y,0.00)
        call PauseUnit(a,true)
        call PauseUnit(b,true)
        call DisplayTimedTextToPlayer(p,0,0,40,"QA native probe radius "+R2S(TV_VoidProbeRadius(a))+"/"+R2S(TV_VoidProbeRadius(b)))
        loop
            exitwhen d>96
            call DisplayTimedTextToPlayer(p,0,0,40,"QA range distance "+I2S(d)+" c32 range0 "+TV_QABool(IsUnitInRangeXY(a,GetUnitX(a)+I2R(d),GetUnitY(a),0.00))+" c64 range0 "+TV_QABool(IsUnitInRangeXY(b,GetUnitX(b)+I2R(d),GetUnitY(b),0.00))+" c64 range32 "+TV_QABool(IsUnitInRangeXY(b,GetUnitX(b)+I2R(d),GetUnitY(b),32.00)))
            set d=d+16
        endloop
        call RemoveUnit(a)
        call RemoveUnit(b)
    endif
    set h=null
    set a=null
    set b=null
    set p=null
endfunction
function TV_VoidRadiusQAInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-voidradius",true)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_VoidRadiusQA)
    set t=null
endfunction

// Damage event audit distinguishes Torvin's pulses from all other damage.
function TV_VoidStressDamageQA takes nothing returns nothing
    local unit u=GetTriggerUnit()
    local unit source=GetEventDamageSource()
    local integer uid=GetHandleId(u)
    local unit h=LoadUnitHandle(udg_BY_Timers,uid,78740)
    local integer stat=StringHash("TV_VoidStressQA")
    local integer pulse=LoadInteger(udg_BY_Timers,stat,6)
    if source==h and GetEventDamage()>0.00 and pulse>0 then
        call SaveInteger(udg_BY_Timers,uid,78750+pulse,LoadInteger(udg_BY_Timers,uid,78750+pulse)+1)
    elseif source==h and GetEventDamage()>0.00 then
        call SaveInteger(udg_BY_Timers,uid,78754,LoadInteger(udg_BY_Timers,uid,78754)+1)
    endif
    if source==h and GetEventDamage()>0.00 then
        call SaveInteger(udg_BY_Timers,uid,78741,LoadInteger(udg_BY_Timers,uid,78741)+1)
        call SaveReal(udg_BY_Timers,uid,78742,LoadReal(udg_BY_Timers,uid,78742)+GetEventDamage())
        if LoadInteger(udg_BY_Timers,uid,78741)>3 and LoadInteger(udg_BY_Timers,StringHash("TV_VoidStressQA"),5)==1 then
            call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA excess hero damage count "+I2S(LoadInteger(udg_BY_Timers,uid,78741))+" current step "+I2S(LoadInteger(udg_BY_Timers,StringHash("TV_VoidStressQA"),2))+" amount "+R2S(GetEventDamage())+" uid "+I2S(uid))
        endif
    elseif GetEventDamage()>0.00 then
        call SaveInteger(udg_BY_Timers,uid,78743,LoadInteger(udg_BY_Timers,uid,78743)+1)
    endif
    set h=null
    set source=null
    set u=null
endfunction
// QA stress: 81 small enemies, 1 or 2 direct 3-second fields, measured group scans.
function TV_VoidStressEndQA takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local integer stat=StringHash("TV_VoidStressQA")
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local unit u
    local integer i=1
    local integer alive=0
    local integer minEvents=999
    local integer maxEvents=0
    local integer otherEvents=0
    local integer insideCount=0
    local integer insideMin=999
    local integer insideMax=0
    local integer insideWrong=0
    local integer pulseDuplicates=0
    local integer duplicateCalls=0
    local integer extraSync=0
    local integer directCalls
    local integer offPulse=0
    local integer j
    local integer shifted=0
    local real maxShift=0.00
    local real shift
    local integer count
    local real minHp=999999.00
    local real maxHp=0.00
    loop
        exitwhen i>81
        set u=LoadUnitHandle(udg_BY_Timers,k,i)
        if u!=null then
            set alive=alive+1
            if GetWidgetLife(u)<minHp then
                set minHp=GetWidgetLife(u)
            endif
            if GetWidgetLife(u)>maxHp then
                set maxHp=GetWidgetLife(u)
            endif
            set count=LoadInteger(udg_BY_Timers,GetHandleId(u),78741)
            if count<minEvents then
                set minEvents=count
            endif
            if count>maxEvents then
                set maxEvents=count
            endif
            set otherEvents=otherEvents+LoadInteger(udg_BY_Timers,GetHandleId(u),78743)
            if LoadBoolean(udg_BY_Timers,GetHandleId(u),78744) then
                set insideCount=insideCount+1
                if count<insideMin then
                    set insideMin=count
                endif
                if count>insideMax then
                    set insideMax=count
                endif
                if count!=3*LoadInteger(udg_BY_Timers,stat,5) then
                    set insideWrong=insideWrong+1
                endif
            endif
            set j=1
            loop
                exitwhen j>3
                set count=LoadInteger(udg_BY_Timers,GetHandleId(u),78750+j)
                if count>LoadInteger(udg_BY_Timers,stat,5) then
                    set pulseDuplicates=pulseDuplicates+1
                endif
                set directCalls=LoadInteger(udg_BY_Timers,GetHandleId(u),78760+j)
                if directCalls>LoadInteger(udg_BY_Timers,stat,5) then
                    set duplicateCalls=duplicateCalls+1
                endif
                if count>directCalls then
                    set extraSync=extraSync+count-directCalls
                endif
                call RemoveSavedInteger(udg_BY_Timers,GetHandleId(u),78760+j)
                call RemoveSavedInteger(udg_BY_Timers,GetHandleId(u),78750+j)
                set j=j+1
            endloop
            set offPulse=offPulse+LoadInteger(udg_BY_Timers,GetHandleId(u),78754)
            call RemoveSavedInteger(udg_BY_Timers,GetHandleId(u),78754)
            set shift=LoadReal(udg_BY_Timers,GetHandleId(u),78755)
            if shift>0.10 then
                set shifted=shifted+1
            endif
            if shift>maxShift then
                set maxShift=shift
            endif
            call RemoveSavedReal(udg_BY_Timers,GetHandleId(u),78755)
            call RemoveSavedReal(udg_BY_Timers,GetHandleId(u),78756)
            call RemoveSavedReal(udg_BY_Timers,GetHandleId(u),78757)
            call RemoveSavedBoolean(udg_BY_Timers,GetHandleId(u),78744)
            call RemoveSavedHandle(udg_BY_Timers,GetHandleId(u),78740)
            call RemoveSavedInteger(udg_BY_Timers,GetHandleId(u),78741)
            call RemoveSavedReal(udg_BY_Timers,GetHandleId(u),78742)
            call RemoveSavedInteger(udg_BY_Timers,GetHandleId(u),78743)
            call RemoveUnit(u)
        endif
        set i=i+1
    endloop
    if h!=null then
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA pulse tick ends 20/40/60 "+I2S(LoadInteger(udg_BY_Timers,stat,78781))+"/"+I2S(LoadInteger(udg_BY_Timers,stat,78782))+"/"+I2S(LoadInteger(udg_BY_Timers,stat,78783)))
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA pulse tick starts 20/40/60 "+I2S(LoadInteger(udg_BY_Timers,stat,78771))+"/"+I2S(LoadInteger(udg_BY_Timers,stat,78772))+"/"+I2S(LoadInteger(udg_BY_Timers,stat,78773)))
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA call audit duplicate call slots "+I2S(duplicateCalls)+" extra synchronous events "+I2S(extraSync))
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA audit duplicate pulse slots "+I2S(pulseDuplicates)+" hero off-pulse events "+I2S(offPulse)+" placement shifted "+I2S(shifted)+" max "+R2S(maxShift))
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA stress events hero min/max "+I2S(minEvents)+"/"+I2S(maxEvents)+" other "+I2S(otherEvents)+" field completions "+I2S(LoadInteger(udg_BY_Timers,stat,4)))
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA stress initially inside "+I2S(insideCount)+" event min/max "+I2S(insideMin)+"/"+I2S(insideMax)+" wrong expected count "+I2S(insideWrong))
        call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA stress end units "+I2S(alive)+" hp min/max "+R2S(minHp)+"/"+R2S(maxHp)+" scans "+I2S(LoadInteger(udg_BY_Timers,stat,0))+" seen "+I2S(LoadInteger(udg_BY_Timers,stat,1))+" last-start/end "+I2S(LoadInteger(udg_BY_Timers,stat,2))+"/"+I2S(LoadInteger(udg_BY_Timers,stat,3)))
    endif
    call DestroyTrigger(LoadTriggerHandle(udg_BY_Timers,k,82))
    call FlushChildHashtable(udg_BY_Timers,stat)
    call FlushChildHashtable(udg_BY_Timers,k)
    call DestroyTimer(t)
    set h=null
    set u=null
    set t=null
endfunction
function TV_VoidStressQA takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local unit u
    local timer t
    local trigger damageTrig
    local integer k
    local integer i=0
    local integer inside=0
    local integer blocked=0
    local integer stat=StringHash("TV_VoidStressQA")
    local real x
    local real y
    local real dx
    local real dy
    local real finalShift
    local real finalMaxShift=0.00
    local integer finalShifted=0
    local integer finalInside=0
    if h!=null and GetUnitTypeId(h)=='HT07' then
        if not LoadBoolean(udg_BY_Timers,GetHandleId(h),78730) then
            call DisplayTimedTextToPlayer(p,0,0,40,"QA stress: run -voidfind first")
            set h=null
            set p=null
            return
        endif
        set x=LoadReal(udg_BY_Timers,GetHandleId(h),78731)
        set y=LoadReal(udg_BY_Timers,GetHandleId(h),78732)
        set t=CreateTimer()
        set k=GetHandleId(t)
        call SaveUnitHandle(udg_BY_Timers,k,0,h)
        set damageTrig=CreateTrigger()
        call TriggerAddAction(damageTrig,function TV_VoidStressDamageQA)
        call SaveTriggerHandle(udg_BY_Timers,k,82,damageTrig)
        call FlushChildHashtable(udg_BY_Timers,stat)
        loop
            exitwhen i>=81
            set dx=I2R(ModuloInteger(i,9)-4)*40.00
            set dy=I2R(i/9-4)*40.00
            set u=CreateUnit(Player(10),'tvGS',x+dx,y+dy,0.00)
            call SetUnitPathing(u,false)
            call SetUnitX(u,x+dx)
            call SetUnitY(u,y+dy)
            call SetUnitPathing(u,true)
            call SaveReal(udg_BY_Timers,GetHandleId(u),78755,SquareRoot((GetUnitX(u)-x-dx)*(GetUnitX(u)-x-dx)+(GetUnitY(u)-y-dy)*(GetUnitY(u)-y-dy)))
            if GetEventPlayerChatString()!="-voidstressactive" and GetEventPlayerChatString()!="-voidguardactive" then
                call PauseUnit(u,true)
            endif
            if (GetUnitX(u)-x)*(GetUnitX(u)-x)+(GetUnitY(u)-y)*(GetUnitY(u)-y)<=62500.00 then
                set inside=inside+1
                call SaveBoolean(udg_BY_Timers,GetHandleId(u),78744,true)
            endif
            if IsTerrainPathable(GetUnitX(u),GetUnitY(u),PATHING_TYPE_WALKABILITY) then
                set blocked=blocked+1
            endif
            call SaveUnitHandle(udg_BY_Timers,k,i+1,u)
            call SaveReal(udg_BY_Timers,GetHandleId(u),78756,x+dx)
            call SaveReal(udg_BY_Timers,GetHandleId(u),78757,y+dy)
            call SaveUnitHandle(udg_BY_Timers,GetHandleId(u),78740,h)
            call TriggerRegisterUnitEvent(damageTrig,u,EVENT_UNIT_DAMAGED)
            set i=i+1
        endloop
        // Re-snapshot all units after the whole group is placed, before field timers start.
        set i=1
        loop
            exitwhen i>81
            set u=LoadUnitHandle(udg_BY_Timers,k,i)
            set dx=GetUnitX(u)-x
            set dy=GetUnitY(u)-y
            if dx*dx+dy*dy<=62500.00 then
                set finalInside=finalInside+1
                call SaveBoolean(udg_BY_Timers,GetHandleId(u),78744,true)
            else
                call RemoveSavedBoolean(udg_BY_Timers,GetHandleId(u),78744)
            endif
            set dx=GetUnitX(u)-LoadReal(udg_BY_Timers,GetHandleId(u),78756)
            set dy=GetUnitY(u)-LoadReal(udg_BY_Timers,GetHandleId(u),78757)
            set finalShift=SquareRoot(dx*dx+dy*dy)
            if finalShift>0.10 then
                set finalShifted=finalShifted+1
            endif
            if finalShift>finalMaxShift then
                set finalMaxShift=finalShift
            endif
            set i=i+1
        endloop
        call DisplayTimedTextToPlayer(p,0,0,40,"QA final prefield inside "+I2S(finalInside)+" shifted "+I2S(finalShifted)+" max "+R2S(finalMaxShift))
        call DisplayTimedTextToPlayer(p,0,0,40,"QA stress started units 81 inside "+I2S(inside)+" blocked "+I2S(blocked)+" double "+TV_QABool(GetEventPlayerChatString()=="-voidstress2" or GetEventPlayerChatString()=="-voidstressfast2"))
        if GetEventPlayerChatString()=="-voidstress2" or GetEventPlayerChatString()=="-voidstressfast2" then
            call SaveInteger(udg_BY_Timers,stat,5,2)
        else
            call SaveInteger(udg_BY_Timers,stat,5,1)
        endif
        if GetEventPlayerChatString()=="-voidguardactive" or GetEventPlayerChatString()=="-voidguardpaused" then
            call TV_VoidStartRawMode(h,x,y,127.50,5)
        elseif GetEventPlayerChatString()=="-voidstressfast" or GetEventPlayerChatString()=="-voidstressfast2" or GetEventPlayerChatString()=="-voidstressactive" then
            call TV_VoidStartRawMode(h,x,y,127.50,4)
            if GetEventPlayerChatString()=="-voidstressfast2" then
                call TV_VoidStartRawMode(h,x,y,127.50,4)
            endif
        else
            call TV_VoidStartRawMode(h,x,y,127.50,3)
            if GetEventPlayerChatString()=="-voidstress2" then
                call TV_VoidStartRawMode(h,x,y,127.50,3)
            endif
        endif
        call TimerStart(t,3.50,false,function TV_VoidStressEndQA)
    endif
    set damageTrig=null
    set h=null
    set u=null
    set t=null
    set p=null
endfunction
function TV_VoidStressQAInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-voidstress",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-voidstress2",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-voidstressfast",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-voidstressfast2",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-voidstressactive",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-voidguardactive",true)
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-voidguardpaused",true)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_VoidStressQA)
    set t=null
endfunction

// QA finds a 9x9 walkable grid asynchronously, avoiding any forced blocked starts.
function TV_VoidFindTick takes nothing returns nothing
    local timer t=GetExpiredTimer()
    local integer k=GetHandleId(t)
    local unit h=LoadUnitHandle(udg_BY_Timers,k,0)
    local integer candidate=LoadInteger(udg_BY_Timers,k,1)
    local integer slot
    local integer tries=0
    local real x
    local real y
    local real dx
    local real dy
    local boolean ok
    local boolean found=false
    local rect world=GetWorldBounds()
    loop
        exitwhen tries>=3 or candidate>=1024 or found or h==null
        set x=GetUnitX(h)-4096.00+I2R(ModuloInteger(candidate,32))*256.00
        set y=GetUnitY(h)-4096.00+I2R(candidate/32)*256.00
        set ok=x>GetRectMinX(world)+256.00 and x<GetRectMaxX(world)-256.00 and y>GetRectMinY(world)+256.00 and y<GetRectMaxY(world)-256.00
        set slot=0
        loop
            exitwhen slot>=81 or not ok
            set dx=I2R(ModuloInteger(slot,9)-4)*40.00
            set dy=I2R(slot/9-4)*40.00
            if IsTerrainPathable(x+dx,y+dy,PATHING_TYPE_WALKABILITY) then
                set ok=false
            endif
            set slot=slot+1
        endloop
        if ok then
            set found=true
            call SaveBoolean(udg_BY_Timers,GetHandleId(h),78730,true)
            call SaveReal(udg_BY_Timers,GetHandleId(h),78731,x)
            call SaveReal(udg_BY_Timers,GetHandleId(h),78732,y)
            call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA open grid found offset "+R2S(x-GetUnitX(h))+"/"+R2S(y-GetUnitY(h))+" candidates "+I2S(candidate+1))
        endif
        set candidate=candidate+1
        set tries=tries+1
    endloop
    if found or candidate>=1024 or h==null then
        if not found and h!=null then
            call DisplayTimedTextToPlayer(GetOwningPlayer(h),0,0,40,"QA no open grid found")
        endif
        call FlushChildHashtable(udg_BY_Timers,k)
        call DestroyTimer(t)
    else
        call SaveInteger(udg_BY_Timers,k,1,candidate)
    endif
    call RemoveRect(world)
    set world=null
    set h=null
    set t=null
endfunction
function TV_VoidFindQA takes nothing returns nothing
    local player p=GetTriggerPlayer()
    local unit h=udg_Hero[GetPlayerId(p)+1]
    local timer t
    if h!=null and GetUnitTypeId(h)=='HT07' then
        call RemoveSavedBoolean(udg_BY_Timers,GetHandleId(h),78730)
        set t=CreateTimer()
        call SaveUnitHandle(udg_BY_Timers,GetHandleId(t),0,h)
        call TimerStart(t,0.02,true,function TV_VoidFindTick)
    endif
    set h=null
    set p=null
    set t=null
endfunction
function TV_VoidFindQAInstall takes nothing returns nothing
    local trigger t=CreateTrigger()
    local integer p=0
    loop
        exitwhen p>=8
        call TriggerRegisterPlayerChatEvent(t,Player(p),"-voidfind",true)
        set p=p+1
    endloop
    call TriggerAddAction(t,function TV_VoidFindQA)
    set t=null
endfunction
