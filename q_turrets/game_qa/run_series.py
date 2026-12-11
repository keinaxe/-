#!/usr/bin/env python3
"""Local sandbox SINGLE-PLAYER series. Never uploads generated maps/game files.
Requires existing dedicated Wine prefix/runtime, Xvfb and reviewed QA source.
This runner assumes the source's forced Torvin-only picker. Do NOT use it on
arbitrary maps. Select/inotify provide bounded waits; keypresses are only
Space/Escape to dismiss loading and confirm that forced picker.
"""
import argparse,ctypes,json,os,pathlib,re,select,shutil,subprocess,sys,time


def wait_file(path,timeout):
    libc=ctypes.CDLL(None,use_errno=True)
    fd=libc.inotify_init1(os.O_NONBLOCK)
    if fd<0:raise OSError(ctypes.get_errno())
    try:
        if libc.inotify_add_watch(fd,str(path.parent).encode(),0x8|0x80)<0:
            raise OSError(ctypes.get_errno())
        deadline=time.monotonic()+timeout
        while time.monotonic()<deadline:
            if path.exists():
                text=path.read_text(errors='replace')
                if 'END normal' in text or 'FAIL no Torvin' in text:return text
            ready,_,_=select.select([fd],[],[],max(0,deadline-time.monotonic()))
            if ready:
                try:os.read(fd,65536)
                except BlockingIOError:pass
        raise TimeoutError('No completed log: '+str(path))
    finally:os.close(fd)


def main():
    p=argparse.ArgumentParser()
    p.add_argument('--source',required=True);p.add_argument('--extract',required=True)
    p.add_argument('--out',required=True);p.add_argument('--results',required=True)
    p.add_argument('--cases',default='A,B,C,D,N1,N2a,N2b,cap63,cap64,cap65')
    p.add_argument('--draft');p.add_argument('--tag',default='r1')
    a=p.parse_args()
    root=pathlib.Path('/home/user/.cache/agent2-warcraft')
    game=root/'game';results=pathlib.Path(a.results).resolve();results.mkdir(parents=True,exist_ok=True)
    repo=pathlib.Path(__file__).resolve().parents[2]
    smpq='/home/user/.cache/agent2-mpq/root/usr/bin/smpq'
    env=os.environ.copy()
    env.update(DISPLAY=':226',WINEPREFIX=str(root/'prefix'),WINEDEBUG='-all',
               LD_LIBRARY_PATH='/home/user/.cache/agent2-mpq/root/usr/lib:/home/user/.cache/agent2-mpq/root/usr/lib/x86_64-linux-gnu',
               PYTHONPATH='/home/user/work/tools/pylibs')
    indexfile=results/(a.tag+'-series.json')
    records=json.loads(indexfile.read_text()) if indexfile.exists() else []
    for name in a.cases.split(','):
        caseout=pathlib.Path(a.out).resolve()/(a.tag+'-'+name)
        cmd=[sys.executable,str(repo/'q_turrets/game_qa/build_probe.py'),
             '--source',a.source,'--extract',a.extract,'--out',str(caseout),
             '--smpq',smpq,'--case',name]
        if a.draft:cmd+=['--draft',a.draft]
        print('BUILD',a.tag,name,flush=True)
        subprocess.run(cmd,check=True,env=env,stdout=(results/(a.tag+'-'+name+'-build.txt')).open('w'))
        pj=['/home/user/work/pjass-src/pjass','/home/user/work/jass126/common.j',
            '/home/user/work/jass126/Blizzard.j',str(caseout/'war3map.j')]
        with (results/(a.tag+'-'+name+'-pjass.txt')).open('w') as f:
            subprocess.run(pj,check=True,stdout=f,stderr=subprocess.STDOUT)
        manifest=json.loads((caseout/'manifest.json').read_text())
        (results/(a.tag+'-'+name+'-manifest.json')).write_text(json.dumps(manifest,indent=2))
        subprocess.run([str(root/'runtime/wine-11.23-amd64-wow64/bin/wineserver'),'-k'],env=env)  # rc=1 is normal when no server remains
        subprocess.run([str(root/'runtime/wine-11.23-amd64-wow64/bin/wineserver'),'-w'],env=env,timeout=15)
        target=game/'Maps/QA'/'q-agent2-series.w3x';shutil.copyfile(caseout/(name+'.w3x'),target)
        log=game/'Logs/Agent2'/(name+'.pld');log.parent.mkdir(parents=True,exist_ok=True)
        if log.exists():log.unlink()
        print('LAUNCH',a.tag,name,'map',manifest['qa_map_sha256'],flush=True)
        logfile=(results/(a.tag+'-'+name+'-wine.txt')).open('w')
        proc=subprocess.Popen(['/home/user/work/warcraft_runtime/run-warcraft.sh','-loadfile','Maps\\QA\\q-agent2-series.w3x'],env=env,stdout=logfile,stderr=subprocess.STDOUT)
        keys=None
        record=dict(tag=a.tag,case=name,manifest=manifest,pid=proc.pid)
        try:
            # Wine creates/destroys temporary X windows during startup. xdotool
            # can exit with BadWindow while enumerating them; retry the GUI
            # lookup at most 5 times, not the gameplay experiment.
            focused=False
            for attempt in range(5):
                search=subprocess.run(['xdotool','search','--sync','--onlyvisible','--name','^Warcraft III$'],env=env,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True,timeout=40)
                found=search.stdout.strip().splitlines()
                if not found:
                    continue
                focus=subprocess.run(['xdotool','windowfocus','--sync',found[0]],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
                if focus.returncode==0:
                    focused=True
                    break
            if not focused:
                raise RuntimeError('No stable Warcraft input window')
            keys=subprocess.Popen(['xdotool','key','--clearmodifiers','--repeat','40','--delay','500','space','Escape'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
            text=wait_file(log,150)
            (results/(a.tag+'-'+name+'.pld')).write_text(text)
            lines=[x for x in text.splitlines() if 'Q2 ' in x]
            record['normal_end']='END normal' in text
            record['summary']=[x.strip() for x in lines if any(k in x for k in ['BEFORE_CLEAN','AFTER_CLEAN','MUTATE','END normal'])]
            print('RESULT',a.tag,name,*record['summary'],sep='\n',flush=True)
        except Exception as e:
            record['error']=repr(e)
            print('FAILED',a.tag,name,repr(e),flush=True)
            subprocess.run(['import','-window','root',str(results/(a.tag+'-'+name+'-failure.png'))],env=env)
        finally:
            if keys is not None and keys.poll() is None:keys.terminate()
            subprocess.run([str(root/'runtime/wine-11.23-amd64-wow64/bin/wineserver'),'-k'],env=env)
            subprocess.run([str(root/'runtime/wine-11.23-amd64-wow64/bin/wineserver'),'-w'],env=env,timeout=15)
            try:proc.wait(timeout=10)
            except subprocess.TimeoutExpired:proc.terminate()
            logfile.close()
        records.append(record)
        (results/(a.tag+'-series.json')).write_text(json.dumps(records,indent=2))
        if record.get('error'):
            print('STOPPED after invalid/incomplete session; no blind continuation.',flush=True)
            break
    print('SERIES_FINISHED',a.tag,len(records),flush=True)


if __name__=='__main__':main()
