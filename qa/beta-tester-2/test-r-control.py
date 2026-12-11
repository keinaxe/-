from PIL import ImageGrab
import os,time,subprocess,threading,json
p='/home/user/qa-maps/beta2/r-control';os.makedirs(p,exist_ok=True)
env={**os.environ,'DISPLAY':':95'};t=time.monotonic();events=[]
def action():
 for at in [1.,3.]:
  time.sleep(max(0,t+at-time.monotonic()));events.append({'r_keydown':time.monotonic()-t})
  subprocess.run(['xdotool','keydown','r','sleep','.15','keyup','r'],env=env,check=True)
subprocess.run(['xdotool','key','Escape','mousemove','600','300'],env=env,check=True)
t=time.monotonic()
th=threading.Thread(target=action);th.start()
with open(p+'/frames.jsonl','w') as f:
 for i in range(32):
  ts=time.monotonic()-t;im=ImageGrab.grab(xdisplay=':95');im.save(p+f'/{i:03}.jpg',quality=90)
  f.write(json.dumps({'frame':i,'elapsed':ts})+'\n')
  time.sleep(max(0,t+(i+1)*.25-time.monotonic()))
th.join();json.dump(events,open(p+'/events.json','w'));print(events)

subprocess.run(['xdotool','key','F10'],env=env,check=True)
