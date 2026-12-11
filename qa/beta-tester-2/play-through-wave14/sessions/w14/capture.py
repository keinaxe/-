from PIL import ImageGrab
import os,time,subprocess,threading,json
p='/home/user/qa-maps/beta2/play-wave14';os.makedirs(p,exist_ok=True);env={**os.environ,'DISPLAY':':95'};ev=[]
def cmd(a):subprocess.run(['xdotool']+a,env=env,check=True)
cmd(['key','Escape']);t=time.monotonic()
def act():
 actions=[(5,['keydown','q','sleep','.2','keyup','q']),(16,['keydown','e','sleep','.2','keyup','e']),(18,['mousemove','560','250','sleep','.4','click','3']),(30,['keydown','r','sleep','.2','keyup','r']),(43,['keydown','w','sleep','.2','keyup','w']),(44,['mousemove','600','150','sleep','.4','click','1']),(54,['keydown','q','sleep','.2','keyup','q'])]
 for at,args in actions:
  time.sleep(max(0,t+at-time.monotonic()));ev.append({'t':time.monotonic()-t,'input':args});cmd(args)
th=threading.Thread(target=act);th.start()
with open(p+'/frames.jsonl','w') as f:
 for i in range(31):
  ts=time.monotonic()-t;ImageGrab.grab(xdisplay=':95').save(p+f'/{i:03}.jpg',quality=90);f.write(json.dumps({'frame':i,'t':ts})+'\n');time.sleep(max(0,t+(i+1)*2-time.monotonic()))
th.join();json.dump(ev,open(p+'/events.json','w'));cmd(['key','F10'])
