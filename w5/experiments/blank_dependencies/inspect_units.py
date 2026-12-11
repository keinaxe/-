#!/usr/bin/env python3
"""Read-only Warcraft III v2 unit-object audit. No output map or object edits."""
import hashlib, json, struct, sys
from pathlib import Path

EXPECTED = 'f5037e5985a5ece425261c3fbbb40958489188dff17b315c59984945848faff9'
class Reader:
    def __init__(self, data): self.data, self.pos = data, 0
    def take(self, n):
        if n < 0 or self.pos + n > len(self.data): raise ValueError('truncated')
        result = self.data[self.pos:self.pos+n]; self.pos += n; return result
    def integer(self): return struct.unpack('<i', self.take(4))[0]
    def code(self): return self.take(4).decode('ascii')
    def string(self):
        end = self.data.find(b'\0', self.pos)
        if end < 0: raise ValueError('unterminated string')
        result = self.data[self.pos:end].decode('utf-8'); self.pos = end+1
        return result

def parse(data):
    r = Reader(data)
    if r.integer() != 2: raise ValueError('unsupported version')
    objects = []
    for table in ('original', 'custom'):
        count = r.integer()
        if not 0 <= count <= 20000: raise ValueError('bad object count')
        for _ in range(count):
            start = r.pos
            old, new, n = r.code(), r.code(), r.integer()
            if not 0 <= n <= 10000: raise ValueError('bad field count')
            fields = []
            for _ in range(n):
                field, typ = r.code(), r.integer()
                if typ == 0: value = r.integer()
                elif typ in (1, 2): value = struct.unpack('<f', r.take(4))[0]
                elif typ == 3: value = r.string()
                else: raise ValueError('unknown value type')
                end = r.take(4).hex()
                fields.append(dict(field=field, type=typ, value=value, end=end))
            objects.append(dict(table=table, old=old, new=new, start=start, size=r.pos-start, fields=fields))
    if r.pos != len(data): raise ValueError('trailing bytes')
    return objects

def audit(data):
    if hashlib.sha256(data).hexdigest() != EXPECTED: raise ValueError('unexpected unit data SHA')
    objects = parse(data)
    result = []
    for name in ('HT07', 'tvDT'):
        matches = [o for o in objects if o['new'] == name]
        if len(matches) != 1: raise ValueError('missing or duplicate '+name)
        result.extend(matches)
    return result

if __name__ == '__main__':
    if len(sys.argv) != 2: raise SystemExit('usage: inspect_units.py <war3map.w3u>')
    print(json.dumps(audit(Path(sys.argv[1]).read_bytes()), ensure_ascii=False, indent=2))
