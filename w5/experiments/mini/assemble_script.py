#!/usr/bin/env python3
"""Build QA JASS text only; never modify or create an MPQ/map."""
from pathlib import Path
import argparse
import hashlib

EXPECTED='57330f4cd310e5363391c38bf3193f6c18d42525b6853187b41896ca4aa20efe'
p=argparse.ArgumentParser();p.add_argument('base');p.add_argument('output');args=p.parse_args()
base=Path(args.base);dest=Path(args.output)
if dest.exists() or base.resolve()==dest.resolve(): raise SystemExit('output exists or aliases input')
b=base.read_bytes()
if hashlib.sha256(b).hexdigest()!=EXPECTED: raise SystemExit('wrong base JASS hash')
s=b.decode('utf8').replace('\r\n','\n')
mini=(Path(__file__).parent/'w5_owned_smoke.j').read_text()
pre,rest=mini.split('\nglobals\n',1);gs,funcs=rest.split('\nendglobals\n',1)
def replace_once(text, old, new):
    if text.count(old)!=1: raise SystemExit('unique marker mismatch: '+old[:60])
    return text.replace(old,new,1)
if 'W5M_' in s: raise SystemExit('already integrated')
s=replace_once(s,'\nendglobals\n','\n'+gs+'\nendglobals\n')
a=s.index('function TV_VoidTick takes nothing returns nothing');b=s.index('function TV_VoidStartRawMode',a);part=s[a:b]
x='    if h!=null then\n        set g=CreateGroup()'
part=replace_once(part,x,'    if LoadBoolean(udg_BY_Timers,k,78991) then\n        set W5M_ticks=n\n        if udg_WaveNumber!=0 then\n            set W5M_wave=udg_WaveNumber\n        endif\n    endif\n'+x)
x='if dx*dx+dy*dy<=62500.00 and GetWidgetLife(u)>0.405 and IsUnitEnemy(u,GetOwningPlayer(h)) and not IsUnitType(u,UNIT_TYPE_STRUCTURE) then'
part=replace_once(part,x,'if (not LoadBoolean(udg_BY_Timers,k,78991) or u==W5M_enemy or u==W5M_ally) and dx*dx+dy*dy<=62500.00 and GetWidgetLife(u)>0.405 and IsUnitEnemy(u,GetOwningPlayer(h)) and not IsUnitType(u,UNIT_TYPE_STRUCTURE) then')
x='                    call UnitDamageTarget(h,u,raw,false,false,ATTACK_TYPE_NORMAL,DAMAGE_TYPE_MAGIC,WEAPON_TYPE_WHOKNOWS)'
part=replace_once(part,x,'                    if LoadBoolean(udg_BY_Timers,k,78991) then\n                        set W5M_calls=W5M_calls+1\n                    endif\n'+x)
x='        call FlushChildHashtable(udg_BY_Timers,k)'
part=replace_once(part,x,'''        if LoadBoolean(udg_BY_Timers,k,78991) then
            set W5M_count=W5M_count+1
            if W5M_enemy!=null and W5M_ally!=null then
                set W5M_loss=R2I(W5M_hp0-GetWidgetLife(W5M_enemy))
                set W5M_allyLoss=R2I(W5M_allyHp0-GetWidgetLife(W5M_ally))
                set W5M_dx=R2I(GetUnitX(W5M_enemy)-W5M_centerX)
                set W5M_allyDx=R2I(GetUnitX(W5M_ally)-W5M_centerX)
            endif
            set W5M_done=true
        endif
'''+x)
s=s[:a]+part+s[b:]
s=replace_once(s,'function main takes nothing returns nothing',pre+'\n'+funcs+'\nfunction main takes nothing returns nothing')
s=replace_once(s,'call InitGlobals(  )','call InitGlobals(  )\n    call W5M_Install()')
x='            call TimerStart(udg_CDFirstTimer, 20.00, false, function CD_FirstWaveStart)'
s=replace_once(s,x,x+'\n            call PauseTimer(udg_CDFirstTimer) // TEST ONLY: do not start the first wave')
with dest.open('x',encoding='utf8',newline='\n') as f:f.write(s)
print('QA JASS SHA256',hashlib.sha256(dest.read_bytes()).hexdigest())
