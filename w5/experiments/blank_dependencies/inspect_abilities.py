#!/usr/bin/env python3
"""Read-only audit of 5 HT07 hero-ability records, not a dependency closure."""
import hashlib, json, struct, sys
from pathlib import Path
from inspect_units import Reader

EXPECTED = '5b4ed4ae950ff40a96e9cdc86f9e8ea871a4aac3eb7f3bbb748d3a65a76d3cd2'
TARGETS = {'TRQ1', 'TRW1', 'TLE1', 'BYAT', 'TRR1'}

def parse(data, targets=None):
    targets = frozenset(TARGETS if targets is None else targets)
    r = Reader(data)
    if r.integer() != 2: raise ValueError('unsupported version')
    result = []
    for table in ('original', 'custom'):
        count = r.integer()
        if not 0 <= count <= 20000: raise ValueError('bad object count')
        for _ in range(count):
            old, new, n = r.code(), r.code(), r.integer()
            if not 0 <= n <= 10000: raise ValueError('bad field count')
            fields = []
            for _ in range(n):
                field, typ, level, column = r.code(), r.integer(), r.integer(), r.integer()
                if typ == 0: value = r.integer()
                elif typ in (1, 2): value = struct.unpack('<f',r.take(4))[0]
                elif typ == 3: value = r.string()
                else: raise ValueError('unknown type')
                end = r.take(4).hex()
                if new in targets: fields.append(dict(field=field, type=typ, level=level, column=column, value=value, end=end))
            if new in targets: result.append(dict(table=table, old=old, new=new, count=n, fields=fields))
    if r.pos != len(data): raise ValueError('trailing bytes')
    return result

def audit(data):
    if hashlib.sha256(data).hexdigest() != EXPECTED: raise ValueError('unexpected ability data SHA')
    result = parse(data)
    if {r['new'] for r in result} != TARGETS or len(result) != len(TARGETS): raise ValueError('missing/duplicate targets')
    return result

if __name__ == '__main__':
    if len(sys.argv) != 2: raise SystemExit('usage: inspect_abilities.py <war3map.w3a>')
    print(json.dumps(audit(Path(sys.argv[1]).read_bytes()), ensure_ascii=False, indent=2))
