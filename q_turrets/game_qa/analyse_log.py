#!/usr/bin/env python3
"""Summarise captured PreloadGen text WITHOUT executing it. Keep raw logs.
Context 'incall=true' is measured in the instrumented synchronous wrapper;
it is not a general proof of native-vs-script causation for arbitrary maps.
"""
import argparse, collections, hashlib, json, pathlib, re


def analyse(path):
    raw=pathlib.Path(path).read_bytes()
    rows=[]
    for line in raw.decode('utf-8',errors='replace').splitlines():
        match=re.search(r'"Q2 ([0-9.\-]+) ([A-Z_]+)(.*?)"',line)
        if match:
            rows.append(dict(time=float(match[1]),kind=match[2],text=match[3].strip(),
                             fields=dict(re.findall(r'([A-Za-z_][A-Za-z_0-9]*)=([^\s]+)',match[3]))))
    kinds=collections.Counter(x['kind'] for x in rows)
    dmg=[x for x in rows if x['kind']=='DMG']
    calls=[x for x in rows if x['kind']=='CALL_BEGIN']
    scripted=[x for x in dmg if x['fields'].get('incall')=='true']
    outside=[x for x in dmg if x['fields'].get('incall')=='false']
    per_call=collections.Counter(x['fields']['call'] for x in scripted)
    turret=[x['fields'].get('handle') for x in rows if x['kind']=='TURRET']
    foreign=[x for x in dmg if turret and x['fields'].get('source')!=turret[0]]
    fields=lambda kind:[x['fields'] for x in rows if x['kind']==kind]
    return dict(file=pathlib.Path(path).name,sha256=hashlib.sha256(raw).hexdigest(),
                normal_end=kinds['END']==1 and any(x['text']=='normal' for x in rows if x['kind']=='END'),
                event_kinds=dict(kinds),orders=fields('ISSUE'),attacks=kinds['ATTACK'],
                damage_events=len(dmg),positive=sum(float(x['fields']['val'])>0 for x in dmg),
                zero=sum(float(x['fields']['val'])==0 for x in dmg),
                negative=sum(float(x['fields']['val'])<0 for x in dmg),
                call_attempts=len(calls),call_returns=kinds['CALL_END'],
                in_call_events=len(scripted),outside_call_events=len(outside),
                in_call_values=dict(collections.Counter(x['fields']['val'] for x in scripted)),
                outside_call_values=dict(collections.Counter(x['fields']['val'] for x in outside)),
                in_call_events_per_attempt=[per_call.get(x['fields']['n'],0) for x in calls],
                foreign_source_events=len(foreign),
                ages=[float(x['fields']['age']) for x in rows if x['kind']=='PULSE_AGE'],
                pulse_end=fields('PULSE_END'),before_clean=fields('BEFORE_CLEAN'),
                after_clean=fields('AFTER_CLEAN'),targets_end=fields('TARGET_END'),
                mutations=[x['text'] for x in rows if x['kind']=='MUTATE'],
                snapshot_foreign_labels=sum(x['fields'].get('label')=='0' for x in rows if x['kind']=='SLOT'))


if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('logs',nargs='+');p.add_argument('--out')
    a=p.parse_args();result=[analyse(x) for x in a.logs]
    text=json.dumps(result,indent=2)
    if a.out:pathlib.Path(a.out).write_text(text)
    else:print(text)
