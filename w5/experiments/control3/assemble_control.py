#!/usr/bin/env python3
"""Create control3-only QA JASS text; do not write or change any map."""
from pathlib import Path
import argparse,hashlib
p=argparse.ArgumentParser();p.add_argument('base');p.add_argument('output');a=p.parse_args()
b=Path(a.base);out=Path(a.output)
if out.exists() or out.resolve()==b.resolve():raise SystemExit('output exists or aliases input')
raw=b.read_bytes()
if hashlib.sha256(raw).hexdigest()!='57330f4cd310e5363391c38bf3193f6c18d42525b6853187b41896ca4aa20efe':raise SystemExit('unexpected base')
s=raw.decode('utf8').replace('\r\n','\n');q=(Path(__file__).parent/'w5_control_qa.j').read_text();prefix,tail=q.split('\nglobals\n',1);g,f=tail.split('\nendglobals\n',1)
def once(s,a,b):
 if s.count(a)!=1:raise SystemExit('marker not unique '+a[:50])
 return s.replace(a,b,1)
if 'W5K_' in s or '-w5ctl ' in s:raise SystemExit('already present')
s=once(s,'\nendglobals\n','\n'+g+'\nendglobals\n')
s=once(s,'function main takes nothing returns nothing',prefix+'\n'+f+'\nfunction main takes nothing returns nothing')
s=once(s,'call InitGlobals(  )','call InitGlobals(  )\n    call W5K_Install()')
x='            call TimerStart(udg_CDFirstTimer, 20.00, false, function CD_FirstWaveStart)'
s=once(s,x,x+'\n            call PauseTimer(udg_CDFirstTimer) // TEST ONLY: no future first wave')
with out.open('x',encoding='utf8',newline='\n') as file:file.write(s)
print('SHA256',hashlib.sha256(out.read_bytes()).hexdigest())
