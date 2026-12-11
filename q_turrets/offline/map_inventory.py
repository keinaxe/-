"""Read-only MPQ/object-table inventory. Requires mpyq, no game execution.
Usage: python3 map_inventory.py path/to/unchanged-map.w3x
Does not inspect inherited base-game object data or prove game loading.
"""
import hashlib
import json
import struct
import sys
from pathlib import Path

WANTED = ['HT07', 'TQ01', 'TQ02', 'TQ03', 'TRQ1', 'tf01', 'tf20', 'tvDT', 'tvDA']


def object_ids(data, extended=False):
    offset = 0

    def take(n):
        nonlocal offset
        value = data[offset:offset+n]
        if len(value) != n:
            raise ValueError('Truncated object table at %d' % offset)
        offset += n
        return value

    def integer():
        return struct.unpack('<i', take(4))[0]

    version = integer()
    if version != 2:
        raise ValueError('Only version 2 object files supported, got %d' % version)
    ids, counts = [], []
    for table in range(2):
        count = integer()
        if count < 0:
            raise ValueError('Negative count')
        counts.append(count)
        for _ in range(count):
            old, new = take(4), take(4)
            ids.append((new if new != b'\0'*4 else old).decode('latin1'))
            mods = integer()
            if mods < 0:
                raise ValueError('Negative modification count')
            for _ in range(mods):
                take(4)  # field id
                kind = integer()
                if extended:
                    take(8)  # level/variation, data pointer
                if kind in (0, 1, 2):
                    take(4)
                elif kind == 3:
                    while take(1) != b'\0':
                        pass
                else:
                    raise ValueError('Unknown modification kind %d' % kind)
                take(4)  # end marker
    if offset != len(data):
        raise ValueError('Trailing object bytes: %d' % (len(data)-offset))
    return dict(version=version, counts=counts, bytes_parsed=offset,
                wanted={x: x in ids for x in WANTED})


def inventory(path):
    import mpyq
    raw = Path(path).read_bytes()
    archive = mpyq.MPQArchive(str(path))
    result = dict(map_sha256=hashlib.sha256(raw).hexdigest(), map_bytes=len(raw))
    for name, extended in [('war3map.w3u', False), ('war3map.w3a', True)]:
        content = archive.read_file(name)
        if content is None:
            raise ValueError('Missing '+name)
        result[name] = object_ids(content, extended)
        result[name]['sha256'] = hashlib.sha256(content).hexdigest()
    script = archive.read_file('war3map.j')
    if script is None:
        raise ValueError('Missing war3map.j')
    result['script_sha256'] = hashlib.sha256(script).hexdigest()
    result['script_symbols'] = {name: script.count(name.encode('ascii')) for name in [
        'TV_TurretFlamePulse', 'TV_TurretRelease', 'TV_QATurretInstall',
        'udg_BY_Timers', 'udg_BY_Clock']}
    return result


if __name__ == '__main__':
    print(json.dumps(inventory(sys.argv[1]), indent=2, ensure_ascii=False))
