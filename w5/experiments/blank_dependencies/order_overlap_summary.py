#!/usr/bin/env python3
"""SHA-gated comparison of explicit level-1 ability order strings; prints no strings."""
import hashlib, json, sys
from pathlib import Path
import inspect_abilities
EXPECTED='5b4ed4ae950ff40a96e9cdc86f9e8ea871a4aac3eb7f3bbb748d3a65a76d3cd2'
TARGETS=frozenset({'TRW1'}|{f'TW0{i}' for i in range(1,6)}|{f'TV1{i}' for i in range(1,6)})
def compare(records):
    by_id={}
    for record in records:
        ident=record.get('new')
        if ident not in TARGETS or ident in by_id:
            raise ValueError('unexpected or duplicate object')
        by_id[ident]=record
    complete={}
    incomplete=[]
    for ident in sorted(TARGETS):
        r=by_id.get(ident)
        fields=[] if r is None else [f for f in r['fields'] if f['field']=='Ncl6' and f['level']==1 and f['column']==6]
        if len(fields)!=1 or fields[0]['type']!=3 or not isinstance(fields[0]['value'],str) or not fields[0]['value']:
            incomplete.append(ident)
        else:
            complete[ident]=fields[0]['value']
    groups={}
    for ident,value in complete.items():groups.setdefault(value,[]).append(ident)
    return {'compared':sorted(complete),'incomplete':incomplete,
            'same_explicit_value_groups':sorted([ids for ids in groups.values() if len(ids)>1])}
def summarize(data):
    if hashlib.sha256(data).hexdigest()!=EXPECTED:raise ValueError('unexpected input SHA-256')
    return compare(inspect_abilities.parse(data,targets=TARGETS))
if __name__=='__main__':
    if len(sys.argv)!=2:raise SystemExit('usage: order_overlap_summary.py <private QA war3map.w3a>')
    print(json.dumps(summarize(Path(sys.argv[1]).read_bytes()),indent=2))
