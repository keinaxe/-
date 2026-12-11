#!/usr/bin/env python3
"""Read-only count summary for three expected QA records. Never output field values."""
import hashlib, json, sys
from pathlib import Path
import inspect_abilities as abilities
EXPECTED = '5b4ed4ae950ff40a96e9cdc86f9e8ea871a4aac3eb7f3bbb748d3a65a76d3cd2'
TARGETS = {'TRW1','TW05','TV15'}
def summarize(data):
    if hashlib.sha256(data).hexdigest() != EXPECTED:
        raise ValueError('unexpected input SHA-256')
    records=abilities.parse(data, targets=TARGETS)
    if len(records)!=3 or {r['new'] for r in records}!=TARGETS:
        raise ValueError('missing or duplicate target')
    result=[]
    for r in sorted(records,key=lambda x:x['new']):
        # Aggregate only; malformed or ambiguous declarations cannot claim a level count.
        declarations=[f for f in r['fields'] if f['field']=='alev' and f['level']==0 and f['column']==0]
        declared=None
        if len(declarations)==1 and declarations[0]['type']==0 and type(declarations[0]['value']) is int and declarations[0]['value']>0:
            declared=declarations[0]['value']
        result.append({'id':r['new'],'base':r['old'],'table':r['table'],'fields':r['count'],
                       'field_levels':sorted({f['level'] for f in r['fields']}),'declared_levels':declared})
    return result
if __name__=='__main__':
    if len(sys.argv)!=2: raise SystemExit('usage: cast_ability_summary.py <private QA war3map.w3a>')
    print(json.dumps(summarize(Path(sys.argv[1]).read_bytes()),indent=2))
