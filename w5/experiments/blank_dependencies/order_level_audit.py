#!/usr/bin/env python3
"""Compare only explicit Ncl6 order fields for five W variants, levels 1–20.

This is not a game/order-conflict test; no actual field values are emitted.
"""
import hashlib, json, sys
from pathlib import Path
import inspect_abilities
EXPECTED='5b4ed4ae950ff40a96e9cdc86f9e8ea871a4aac3eb7f3bbb748d3a65a76d3cd2'
IDS=tuple(f'TW0{i}' for i in range(1,6))
LEVELS=range(1,21)
def compare(records):
    byid={}
    for r in records:
        ident=r['new']
        if ident not in IDS or ident in byid: raise ValueError('unexpected or duplicate object')
        byid[ident]=r
    out=[]
    for level in LEVELS:
        groups={}; incomplete=[]
        for ident in IDS:
            r=byid.get(ident)
            fields=[] if r is None else [x for x in r['fields'] if x['field']=='Ncl6' and x['level']==level and x['column']==6]
            if len(fields)!=1 or fields[0]['type']!=3 or not isinstance(fields[0]['value'],str) or not fields[0]['value']:
                incomplete.append(ident);continue
            groups.setdefault(fields[0]['value'],[]).append(ident)
        out.append({'level':level,'incomplete':incomplete,'same_explicit_value_groups':sorted([v for v in groups.values() if len(v)>1])})
    return out
def summarize(data):
    if hashlib.sha256(data).hexdigest()!=EXPECTED: raise ValueError('unexpected input SHA-256')
    return compare(inspect_abilities.parse(data,targets=IDS))
if __name__=='__main__':
    if len(sys.argv)!=2:raise SystemExit('usage: order_level_audit.py <private QA war3map.w3a>')
    print(json.dumps(summarize(Path(sys.argv[1]).read_bytes()),indent=2))
