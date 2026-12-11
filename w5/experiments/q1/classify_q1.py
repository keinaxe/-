"""Conservative offline Q1 transcript parser. No Warcraft semantics asserted.

Input: manually transcribed or reliably captured *complete* Q1 records, one per
line. It does not read the game, authenticate records or export game data.
"""
from __future__ import annotations
import argparse
import math
import re
import sys
from collections import Counter
from dataclasses import dataclass

INT = re.compile(r'-?(?:0|[1-9][0-9]*)\Z')
REAL = re.compile(r'-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?\Z')

class Invalid(ValueError): pass

def integer(s, lo=-2147483648, hi=2147483647):
    if not INT.fullmatch(s): raise Invalid(f'bad integer {s!r}')
    n = int(s)
    if not lo <= n <= hi: raise Invalid(f'integer outside [{lo},{hi}]: {n}')
    return n

def real(s):
    if not REAL.fullmatch(s): raise Invalid(f'bad real {s!r}')
    n = float(s)
    if not math.isfinite(n): raise Invalid('nonfinite real')
    return n

def flag(s): return integer(s, 0, 1)

def fields(values, spec):
    if len(values) != len(spec): raise Invalid(f'expected {len(spec)} fields, got {len(values)}')
    parsers={'i': lambda x: integer(x, 0), 'b': flag, 'r': real}
    result=[]
    for v,t in zip(values,spec):
        if t.isupper(): result.append(None if v == 'NA' else parsers[t.lower()](v))
        else: result.append(parsers[t](v))
    return tuple(result)

@dataclass
class Result:
    state: str
    notes: list[str]

def classify(lines):
    status = config = run = owned = meta = None
    groups, refs, events, workers = {}, {}, {}, {}
    errors=[]; cancel=False
    page_spec = {0:'iiiib', 1:'bbbbbbbb', 2:'IIIBIIII', 3:'IIIIBiiiii',
                 4:'RRRRRRRRR', 5:'RRRRRRRR', 6:'BBRBRR', 7:'RRRRRRRRR'}
    try:
        for number, raw in enumerate(lines,1):
            if number>600: raise Invalid('transcript exceeds 600 lines')
            line=raw.strip()
            if len(line)>512: raise Invalid(f'line {number}: longer than 512 characters')
            if not line or line.startswith('#'): continue
            parts=line.split('|')
            if len(parts)<2 or parts[0]!='Q1': raise Invalid(f'line {number}: not Q1')
            typ, v=parts[1],parts[2:]
            if typ=='S':
                if status is not None: raise Invalid('duplicate status')
                status=fields(v,'bbbbiiiiiiiii')
            elif typ=='C':
                if config is not None or len(v)!=9: raise Invalid('duplicate/invalid config')
                config=(flag(v[0]),integer(v[1],0),*(real(x) for x in v[2:8]),flag(v[8]))
            elif typ=='RUN':
                if run is not None: raise Invalid('duplicate run')
                run=fields(v,'biiii')
                if run[1]>1 or run[2]>1 or run[3]>2 or run[4]>1: raise Invalid('invalid run parameters')
            elif typ=='M':
                if meta is not None: raise Invalid('duplicate meta')
                meta=fields(v,'BIII')
            elif typ=='O':
                if owned is not None: raise Invalid('duplicate owned record')
                owned=fields(v,'bbbbbbb')
            elif typ=='G':
                if len(v)<2: raise Invalid('missing group/page')
                f,p=integer(v[0],0,7),integer(v[1],0,7)
                if (f,p) in groups: raise Invalid('duplicate group/page')
                groups[f,p]=fields(v[2:],page_spec[p])
            elif typ=='R':
                if len(v)!=3: raise Invalid('invalid ref')
                f,i=integer(v[0],6,7),integer(v[1],0,15)
                if (f,i) in refs: raise Invalid('duplicate ref')
                refs[f,i]=flag(v[2])
            elif typ=='E':
                if len(v)!=6: raise Invalid('invalid event')
                n=integer(v[0],0,9999)
                if n in events: raise Invalid('duplicate event')
                events[n]=(integer(v[1],1,4),integer(v[2],0,7),integer(v[3],-1,4),integer(v[4],-1,3),real(v[5]))
            elif typ=='W':
                if len(v)!=5: raise Invalid('invalid worker')
                n=integer(v[0],1,9999)
                if n in workers: raise Invalid('duplicate worker')
                workers[n]=(integer(v[1],0,16),integer(v[2],-1,7),real(v[3]),real(v[4]))
            elif typ=='ERR':
                if len(v)!=1 or v[0] not in ('NOT_DONE','INCOMPLETE','RANGE','OVERWRITTEN','SYNTAX','CONFIG','ALREADY_STARTED','NOT_RUNNING'):
                    raise Invalid('invalid error record')
                errors.append(v[0])
            elif typ=='CANCEL':
                if v!=['1']: raise Invalid('invalid cancel')
                cancel=True
            else: raise Invalid(f'unknown record {typ!r}')
    except Invalid as e:
        return Result('INVALID',[str(e)])

    if any(e in ('RANGE','SYNTAX','CONFIG','ALREADY_STARTED','NOT_RUNNING') for e in errors):
        return Result('INVALID', ['command error: '+','.join(errors)])
    missing=[]
    if config is None: missing.append('config missing')
    if run is None: missing.append('run missing')
    if status is None: missing.append('status missing')
    if owned is None: missing.append('owned missing')
    if meta is None: missing.append('meta missing')
    if len(groups)!=64: missing.append(f'group pages {len(groups)}/64')
    if len(refs)!=32: missing.append(f'snapshot refs {len(refs)}/32')
    if errors or cancel: missing.append('reported error/cancel')
    if status is not None:
        done,err,canceled,timeout,entries,ends,created,removed,released,evcount,evover,logcount,logover=status
        if not done or err or canceled or timeout: missing.append('run incomplete/error/cancel/timeout')
        if entries!=ends: missing.append('worker entries != ends')
        if evover or logover: missing.append('ring overwritten')
        if logcount!=min(entries,256): missing.append('worker log count inconsistent')
        if evcount>128 or entries>256: missing.append('complete transcript exceeds ring capacity')
        if evcount<=128 and set(events)!=set(range(evcount)): missing.append(f'event records {len(events)}/{evcount}')
        if entries<=256 and set(workers)!=set(range(1,entries+1)): missing.append(f'worker records {len(workers)}/{entries}')
        if created!=removed or released!=8: missing.append('resource counts incomplete')
    if missing: return Result('INCOMPLETE',missing)
    if config[0]!=1 or config[-1]!=1 or config[1]==0 or run[0]!=1:
        return Result('INCOMPLETE',['configuration/start not confirmed'])
    _,_,cx,cy,xmin,xmax,ymin,ymax,_=config
    if xmin>=xmax or ymin>=ymax or cx-300<xmin or cx+650>xmax or cy-300<ymin or cy+300>ymax:
        return Result('INVALID',['configuration outside declared safe rectangle'])
    if owned != (1,)*7 or any(v!=1 for v in refs.values()):
        return Result('INCOMPLETE',['retained handles or refs'])
    if status[6] != (4 if run[3]!=0 and run[4] else 3):
        return Result('INCOMPLETE',['unexpected number of created units'])

    for n,(kind,group,label,saved,at) in events.items():
        allowed={1:(6,7),2:(2,3),3:(0,1,4,5),4:(6,7)}
        if group not in allowed[kind] or (kind!=4 and saved!=-1) or (kind==4 and saved<0):
            return Result('INVALID',[f'event {n}: kind/group/saved-label mismatch'])
    for n in range(max(0,len(events)-1)):
        if events[n][4]>events[n+1][4]:
            return Result('INVALID',[f'event {n}: chronological order reversed'])
    anomalies=[]
    # Global time/position fields are repeated in every group page 7.
    global_times=groups[0,7]
    if any(groups[f,7]!=global_times for f in range(1,8)):
        return Result('INCOMPLETE',['global position/time records disagree'])
    if any(v is None for v in global_times[:6]) or global_times[8] is None:
        return Result('INCOMPLETE',['missing movement/finish timestamps'])
    removed_at, new_at=global_times[6],global_times[7]
    if run[3]==0 and any(v is not None for v in meta):
        return Result('INCOMPLETE',['unexpected deletion metadata'])
    if run[3]!=0 and (meta[0] is None or meta[2] is None or (meta[0]==1 and meta[1] is None)):
        return Result('INCOMPLETE',['deletion metadata unavailable'])
    if (run[3]!=0 and run[4]==1) != (meta[3] is not None):
        return Result('INCOMPLETE',['new handle metadata disagrees with scenario'])
    if (run[3]==0 and removed_at is not None) or (run[3]!=0 and removed_at is None):
        return Result('INCOMPLETE',['remove time disagrees with scenario'])
    if (run[3]!=0 and run[4]==1) != (new_at is not None):
        return Result('INCOMPLETE',['recreate time disagrees with scenario'])
    observed=Counter((kind,f) for kind,f,_,_,_ in events.values())
    observed_label=Counter((kind,f,label) for kind,f,label,_,_ in events.values())
    for f in range(8):
        a=groups[f,0]; m=groups[f,1]; walk=groups[f,2]; snap=groups[f,3]; tm=groups[f,4]
        if a!=(1,1,1,1,1): return Result('INCOMPLETE',[f'group {f}: enum/destroy/ref incomplete'])
        if any(tm[i] is None for i in (0,1,2,3,4,7,8)):
            return Result('INCOMPLETE',[f'group {f}: missing measured times'])
        if tm[0]>tm[1] or tm[1]>tm[2] or tm[2]>tm[3] or tm[3]>tm[4] or tm[4]>tm[7] or tm[7]>tm[8]:
            return Result('INVALID',[f'group {f}: reversed native/sample interval'])
        if run[3]==1 and not (tm[3] <= removed_at <= tm[4]):
            return Result('INCOMPLETE',[f'group {f}: removal does not fall between membership samples'])
        if run[3]==2 and removed_at>tm[0]:
            return Result('INCOMPLETE',[f'group {f}: removal not before enumeration'])
        calls,null,non,cap,fe,fx,fc,fn=walk
        if f in (0,1,4,5):
            if any(v is None for v in (calls,null,non,cap)) or any(v is not None for v in (fe,fx,fc,fn)):
                return Result('INCOMPLETE',[f'group {f}: missing/nonapplicable FirstOfGroup fields'])
            if cap or calls!=null+non or null!=1 or observed[3,f]!=calls or observed_label[3,f,-1]!=null:
                return Result('INCOMPLETE',[f'group {f}: FirstOfGroup incomplete'])
            if m[6] or m[7]: anomalies.append(f'group {f}: FirstOfGroup null with A={m[6]} B={m[7]} still reported members')
        else:
            kind=2 if f in (2,3) else 1
            if any(v is None for v in (fe,fx,fc,fn)) or any(v is not None for v in (calls,null,non,cap)) or tm[5] is None or tm[6] is None:
                return Result('INCOMPLETE',[f'group {f}: missing/nonapplicable ForGroup fields'])
            if tm[5]>tm[6]: return Result('INVALID',[f'group {f}: reversed ForGroup interval'])
            if f in (6,7) and run[3]==1 and tm[6]>removed_at:
                return Result('INCOMPLETE',[f'group {f}: snapshot not before removal'])
            if f in (2,3) and run[3]==1 and tm[5]<removed_at:
                return Result('INCOMPLETE',[f'group {f}: ForGroup not after removal'])
            if fe!=1 or fx!=1 or fn>fc or observed[kind,f]!=fc or observed_label[kind,f,-1]!=fn:
                return Result('INCOMPLETE',[f'group {f}: ForGroup incomplete'])
        if f in (6,7):
            count,cursor,nul,nonnull,overflow,*_=snap
            if any(v is None for v in (count,cursor,nul,nonnull,overflow)):
                return Result('INCOMPLETE',[f'group {f}: missing snapshot fields'])
            if overflow or count!=cursor or nul+nonnull!=count or observed[4,f]!=cursor or observed_label[4,f,-1]!=nul:
                return Result('INCOMPLETE',[f'group {f}: snapshot incomplete'])
        elif any(v is not None for v in snap[:5]):
            return Result('INCOMPLETE',[f'group {f}: snapshot fields unexpectedly applicable'])
        observed_kind=3 if f in (0,1,4,5) else (2 if f in (2,3) else 4)
        for offset,label in enumerate((1,2,3,4),5):
            if snap[offset]!=observed_label[observed_kind,f,label]:
                return Result('INCOMPLETE',[f'group {f}: seen counter/event mismatch for label {label}'])
        coords=groups[f,5]; details=groups[f,6]
        if f in (4,5) and run[3]==1:
            if any(v is None for v in details[:3]) or not (tm[3]<=details[2]<=removed_at):
                return Result('INCOMPLETE',[f'group {f}: pre-remove hook not observed in order'])
        if any(v is None for v in coords[:4]):
            return Result('INCOMPLETE',[f'group {f}: enum coordinates unavailable'])
        if snap[5]>0 and (coords[4] is None or coords[5] is None or details[4] is None):
            return Result('INCOMPLETE',[f'group {f}: A observed but position unavailable'])
        if snap[6]>0 and (coords[6] is None or coords[7] is None or details[5] is None):
            return Result('INCOMPLETE',[f'group {f}: B observed but position unavailable'])
    for n,(phase,group,start,end) in workers.items():
        if end<start: return Result('INVALID',[f'worker {n}: reversed interval'])
    if anomalies: return Result('OBSERVED_NULL_WITH_MEMBER',anomalies)
    return Result('LOG_COMPLETE_NO_NULL_MEMBER_FLAG',['QA transcript consistent under selected checks; no engine or W5 correctness claim'])

def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('transcript',help='UTF-8 text of manually captured Q1 lines')
    args=ap.parse_args()
    try:
        with open(args.transcript,encoding='utf-8') as f:r=classify(f)
    except (OSError,UnicodeError) as e:
        print('INVALID:',e);return 2
    print(r.state)
    for note in r.notes:print('-',note)
    return {'INVALID':2,'INCOMPLETE':1}.get(r.state,0)

if __name__=='__main__':sys.exit(main())
