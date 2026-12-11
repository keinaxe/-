from PIL import ImageGrab
import os,time,subprocess,threading,json
p='/home/user/qa-maps/beta2/e-move';os.makedirs(p,exist_ok=True);env={**os.environ,'DISPLAY':':95'};events=[]
def cmd(args):subprocess.run(['xdotool']+args,env=env,check=True)
cmd(['key','Escape']);t=time.monotonic()
def act():
 for at,args in [(10,['keydown','e','sleep','.2','keyup','e']),(12,['mousemove','680','300','sleep','.4','click','3']),(14,['mousemove','770','330','sleep','.4','click','3'])]:
  time.sleep(max(0,t+at-time.monotonic()));events.append({'time':time.monotonic()-t,'input':args});cmd(args)
th=threading.Thread(target=act);th.start()
with open(p+'/frames.jsonl','w') as f:
 for i in range(84):
  ts=time.monotonic()-t;ImageGrab.grab(xdisplay=':95').save(p+f'/{i:03}.jpg',quality=88);f.write(json.dumps({'frame':i,'elapsed':ts})+'\n');time.sleep(max(0,t+(i+1)*.25-time.monotonic()))
th.join();json.dump(events,open(p+'/events.json','w'));cmd(['key','F10']);print(events)
