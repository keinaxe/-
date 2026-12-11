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
    prior=abilities.TARGETS
    try:
        abilities.TARGETS=TARGETS
        records=abilities.parse(data)
    finally:
        abilities.TARGETS=prior
    if len(records)!=3 or {r['new'] for r in records}!=TARGETS:
        raise ValueError('missing or duplicate target')
    return [{'id':r['new'],'base':r['old'],'table':r['table'],'fields':r['count'],
             'field_levels':sorted({f['level'] for f in r['fields']})} for r in sorted(records,key=lambda x:x['new'])]
if __name__=='__main__':
    if len(sys.argv)!=2: raise SystemExit('usage: cast_ability_summary.py <private QA war3map.w3a>')
    print(json.dumps(summarize(Path(sys.argv[1]).read_bytes()),indent=2))
