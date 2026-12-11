"""Independent synthetic evidence classifier. Inputs are assertions, not game evidence."""
import json, math, sys
from pathlib import Path

ROLES = ('hero', 'enemy', 'ally')

def number(x):
    if not isinstance(x, (int, float)) or isinstance(x, bool): return False
    try: return math.isfinite(x)
    except OverflowError: return False

def load_json(text):
    def unique(pairs):
        result={}
        for k,v in pairs:
            if k in result: raise ValueError('duplicate JSON key')
            result[k]=v
        return result
    def nonfinite(value): raise ValueError('non-finite JSON literal')
    return json.loads(text, object_pairs_hook=unique, parse_constant=nonfinite)

def ref(x):
    return (isinstance(x, dict) and isinstance(x.get('id'),str) and bool(x['id'])
            and isinstance(x.get('generation'),int) and not isinstance(x['generation'],bool)
            and x['generation']>=0)

def classify(data):
    """Return label and reason; never trust a producer's claimed PASS field."""
    if not isinstance(data,dict): return 'INCOMPLETE','FORMAT'
    if data.get('preflight') is not True or data.get('log_complete') is not True:
        return 'INCOMPLETE','PREFLIGHT_OR_LOG'
    refs = data.get('refs')
    if not isinstance(refs,dict) or set(refs)!=set(ROLES) or not all(ref(refs[r]) for r in ROLES):
        return 'INCOMPLETE','REF_FORMAT'
    if len({refs[r]['id'] for r in ROLES})!=3: return 'INCOMPLETE','REF_ALIAS'
    for key in ('early_events','gap_events','overflow','total_events','unknown_events'):
        v=data.get(key)
        if not isinstance(v,int) or isinstance(v,bool) or v<0: return 'INCOMPLETE','COUNTER'
    if data['overflow']>0: return 'INCOMPLETE','OVERFLOW'
    if data['unknown_events']>data['total_events']: return 'INCOMPLETE','COUNTER_CONTRADICTION'
    if data['early_events'] or data['gap_events']: return 'FAIL','EARLY_OR_GAP_EVENT'
    if data['total_events']>0: return 'FAIL','TOTAL_EVENT'
    windows=data.get('windows')
    if not isinstance(windows,list) or len(windows)!=2: return 'INCOMPLETE','WINDOW_COUNT'
    prior_end=None; prior_after=None
    for w in windows:
        if not isinstance(w,dict): return 'INCOMPLETE','WINDOW_FORMAT'
        start,end=w.get('start'),w.get('end')
        if not number(start) or not number(end) or end<start or not 3.0<=end-start<=3.25:
            return 'INCOMPLETE','WINDOW_TIME'
        if prior_end is not None and start<prior_end: return 'INCOMPLETE','WINDOW_OVERLAP'
        if prior_end is not None and start-prior_end>0.25: return 'INCOMPLETE','GAP_TOO_LONG'
        events=w.get('events')
        if not isinstance(events,dict) or set(events)!=set(ROLES): return 'INCOMPLETE','EVENT_COUNTS'
        if any(not isinstance(events[r],int) or isinstance(events[r],bool) or events[r]<0 for r in ROLES):
            return 'INCOMPLETE','EVENT_COUNTS'
        if any(events[r]>0 for r in ROLES): return 'FAIL','DAMAGE_EVENT'
        before=w.get('before');after=w.get('after')
        if not isinstance(before,dict) or not isinstance(after,dict) or set(before)!=set(ROLES) or set(after)!=set(ROLES):
            return 'INCOMPLETE','SAMPLES'
        for role in ROLES:
            for samples in (before,after):
                v=samples[role]
                if not isinstance(v,dict) or v.get('valid') is not True or not ref(v) or v['id']!=refs[role]['id'] or v['generation']!=refs[role]['generation']:
                    return 'INCOMPLETE','REF_OR_SAMPLE'
                if not number(v.get('hp')) or v['hp']<=0.405: return 'INCOMPLETE','INVALID_HP'
            if prior_after is not None and prior_after[role]['hp']!=before[role]['hp']:
                return 'FAIL','GAP_HP_CHANGED'
            if before[role]['hp']!=after[role]['hp']: return 'FAIL','HP_CHANGED'
        prior_end=end;prior_after=after
    return 'PASS','NEGATIVE_OBSERVATION'

if __name__=='__main__':
    if len(sys.argv)!=2:raise SystemExit('usage: evidence_check.py <synthetic.json>')
    try:
        result=classify(load_json(Path(sys.argv[1]).read_text(encoding='utf-8')))
    except (OSError,UnicodeError,ValueError) as e:
        print(json.dumps({'status':'INCOMPLETE','reason':'INPUT_ERROR'}));raise SystemExit(2) from e
    print(json.dumps({'status':result[0],'reason':result[1]}))
