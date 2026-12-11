from PIL import ImageGrab
import os,time,subprocess,threading,json
p='/home/user/qa-maps/beta2/play-wave11';os.makedirs(p,exist_ok=True);env={**os.environ,'DISPLAY':':95'};ev=[]
def cmd(a):subprocess.run(['xdotool']+a,env=env,check=True)
# Close pause menu and resume the live match.
cmd(['key','Escape']);t=time.monotonic()
def act():
 for at,k in [(4,'e'),(14,'q'),(30,'r'),(47,'e')]:
  time.sleep(max(0,t+at-time.monotonic()));ev.append({'t':time.monotonic()-t,'key':k});cmd(['keydown',k,'sleep','.2','keyup',k])
th=threading.Thread(target=act);th.start()
with open(p+'/frames.jsonl','w') as f:
 for i in range(31):
  ts=time.monotonic()-t;ImageGrab.grab(xdisplay=':95').save(p+f'/{i:03}.jpg',quality=90);f.write(json.dumps({'frame':i,'t':ts})+'\n');time.sleep(max(0,t+(i+1)*2-time.monotonic()))
th.join();json.dump(ev,open(p+'/events.json','w'));cmd(['key','F10'])
