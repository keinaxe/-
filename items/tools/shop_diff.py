#!/usr/bin/env python3
"""Diff ассортимента лавок: состав и порядок.

    python3 tools/shop_diff.py БАЗА.w3x СБОРКА.w3x

Показывает добавления, удаления и перестановки по каждой лавке.
Только чтение.
"""
import os
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
from mpq import MpqReader


def _table(data):
    pos = 4
    out = {}
    for _ in range(2):
        cnt = struct.unpack_from('<i', data, pos)[0]
        pos += 4
        for _ in range(cnt):
            new = data[pos + 4:pos + 8].decode('latin1')
            n = struct.unpack_from('<i', data, pos + 8)[0]
            pos += 12
            mods = {}
            for _ in range(n):
                f = data[pos:pos + 4].decode('latin1')
                k = struct.unpack_from('<i', data, pos + 4)[0]
                pos += 8
                if k == 3:
                    e = data.index(b'\0', pos)
                    v = data[pos:e].decode('latin1')
                    pos = e + 1
                elif k == 0:
                    v = struct.unpack_from('<i', data, pos)[0]
                    pos += 4
                else:
                    v = struct.unpack_from('<f', data, pos)[0]
                    pos += 4
                pos += 4
                if f not in mods:
                    mods[f] = v
            out[new] = mods
    return out


def shops(path):
    with open(path, 'rb') as f:
        raw = f.read()
    off = 512 if raw[:4] == b'HM3W' else 0
    t = _table(MpqReader(raw[off:]).read('war3map.w3u'))
    return {k: [x for x in v['usei'].split(',') if x]
            for k, v in t.items() if 'usei' in v}


def main(argv):
    if len(argv) < 3:
        print(__doc__)
        return 2
    base = shops(argv[1])
    built = shops(argv[2])
    added = removed = moved = 0
    for shop in sorted(base):
        a, b = base[shop], built.get(shop, [])
        add = [x for x in b if x not in a]
        rem = [x for x in a if x not in b]
        order = a != b and not add and not rem
        if add or rem or order:
            print('%s: %d -> %d' % (shop, len(a), len(b)))
            if add:
                print('   + %s' % add)
            if rem:
                print('   - %s' % rem)
            if order:
                print('   ~ порядок изменён (состав тот же)')
            added += len(add)
            removed += len(rem)
            moved += 1 if order else 0
    print('\nлавок с изменениями: %d | добавлено %d | удалено %d | переставлено %d'
          % (moved + (1 if added or removed else 0), added, removed, moved))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
