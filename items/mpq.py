"""MPQ v1 (Warcraft III) — чтение и запись. Совместимо с mpyq/StormLib.

Компрессия: zlib (0x02), либо без сжатия. Шифрование таблиц — стандартное
(seed1 вращается на каждом блоке), совпадает с mpyq/StormLib.
"""
import struct, zlib

MPQ_FILE_EXISTS = 0x80000000
MPQ_FILE_COMPRESS = 0x00000200
MPQ_FILE_ENCRYPTED = 0x00010000
MPQ_FILE_FIX_KEY = 0x00020000
MPQ_FILE_SINGLE_UNIT = 0x01000000
SECTOR_SIZE = 512 << 3  # 4096

# ---------------------------------------------------------------- крипта ---

_CRYPT_TABLE = None


def _init_crypt():
    global _CRYPT_TABLE
    if _CRYPT_TABLE is not None:
        return
    table = [0] * 0x500
    seed = 0x00100001
    for i in range(0x100):
        idx = i
        for _ in range(5):
            seed = (seed * 125 + 3) % 0x2AAAAB
            t1 = (seed & 0xFFFF) << 0x10
            seed = (seed * 125 + 3) % 0x2AAAAB
            t2 = seed & 0xFFFF
            table[idx] = (t1 | t2) & 0xFFFFFFFF
            idx += 0x100
    _CRYPT_TABLE = table


def hash_string(name, hash_type):
    """hash_type: 0=TABLE_OFFSET, 1=HASH_A, 2=HASH_B, 3=TABLE."""
    _init_crypt()
    if isinstance(name, str):
        name = name.encode('latin1')
    seed1, seed2 = 0x7FED7FED, 0xEEEEEEEE
    for ch in name:
        ch = ord(chr(ch).upper()) if isinstance(ch, int) else ord(ch.upper())
        seed1 = (_CRYPT_TABLE[(hash_type << 8) + ch] ^ (seed1 + seed2)) & 0xFFFFFFFF
        seed2 = (ch + seed1 + seed2 + (seed2 << 5) + 3) & 0xFFFFFFFF
    return seed1


def decrypt(data, key):
    _init_crypt()
    seed1 = key & 0xFFFFFFFF
    seed2 = 0xEEEEEEEE
    out = bytearray()
    n = len(data) - (len(data) % 4)
    for i in range(0, n, 4):
        seed2 = (seed2 + _CRYPT_TABLE[0x400 + (seed1 & 0xFF)]) & 0xFFFFFFFF
        value = struct.unpack_from('<I', data, i)[0]
        value = (value ^ ((seed1 + seed2) & 0xFFFFFFFF)) & 0xFFFFFFFF
        new_seed1 = ((((~seed1) << 0x15) & 0xFFFFFFFF) + 0x11111111 | (seed1 >> 0x0B)) & 0xFFFFFFFF
        seed1 = new_seed1
        seed2 = (value + seed2 + (seed2 << 5) + 3) & 0xFFFFFFFF
        out += struct.pack('<I', value)
    out += data[n:]
    return bytes(out)


def encrypt(data, key):
    _init_crypt()
    seed1 = key & 0xFFFFFFFF
    seed2 = 0xEEEEEEEE
    out = bytearray()
    n = len(data) - (len(data) % 4)
    for i in range(0, n, 4):
        seed2 = (seed2 + _CRYPT_TABLE[0x400 + (seed1 & 0xFF)]) & 0xFFFFFFFF
        value = struct.unpack_from('<I', data, i)[0]
        res = (value ^ ((seed1 + seed2) & 0xFFFFFFFF)) & 0xFFFFFFFF
        new_seed1 = ((((~seed1) << 0x15) & 0xFFFFFFFF) + 0x11111111 | (seed1 >> 0x0B)) & 0xFFFFFFFF
        seed1 = new_seed1
        seed2 = (value + seed2 + (seed2 << 5) + 3) & 0xFFFFFFFF
        out += struct.pack('<I', res)
    out += data[n:]
    return bytes(out)


# ---------------------------------------------------------------- чтение ---

class MpqReader:
    def __init__(self, data):
        self.data = data
        self._parse_header()
        self.hash_entries = self._read_hash_table()
        self.block_entries = self._read_block_table()
        self._by_name = {}
        for e in self.hash_entries:
            if e[4] != 0xFFFFFFFF:
                self._by_name.setdefault(e[4], [])

    def _parse_header(self):
        if self.data[:4] != b'MPQ\x1a':
            raise ValueError('не MPQ')
        (hsize, asize, ver, shift, hoff, boff,
         hcnt, bcnt) = struct.unpack_from('<IIHHIIII', self.data, 4)
        self.header = dict(header_size=hsize, archive_size=asize,
                           format_version=ver, sector_shift=shift,
                           hash_off=hoff, block_off=boff,
                           hash_count=hcnt, block_count=bcnt)
        self.hash_table_size = hcnt
        self.block_table_size = bcnt

    def _read_hash_table(self):
        h = self.header
        raw = self.data[h['hash_off']:h['hash_off'] + h['hash_count'] * 16]
        key = hash_string('(hash table)', 3)
        raw = decrypt(raw, key)
        return [struct.unpack_from('<IIHHI', raw, i * 16) for i in range(h['hash_count'])]

    def _read_block_table(self):
        h = self.header
        raw = self.data[h['block_off']:h['block_off'] + h['block_count'] * 16]
        key = hash_string('(block table)', 3)
        raw = decrypt(raw, key)
        return [struct.unpack_from('<IIII', raw, i * 16) for i in range(h['block_count'])]

    def _find(self, name):
        a = hash_string(name, 1)
        b = hash_string(name, 2)
        off = hash_string(name, 0) & (self.hash_table_size - 1)
        for i in range(self.hash_table_size):
            e = self.hash_entries[(off + i) & (self.hash_table_size - 1)]
            if e[4] == 0xFFFFFFFF:
                return None
            if e[0] == a and e[1] == b:
                return e
        return None

    def has(self, name):
        return self._find(name) is not None

    def read(self, name):
        e = self._find(name)
        if e is None:
            return None
        bi = e[4]
        off, csize, fsize, flags = self.block_entries[bi]
        if not flags & MPQ_FILE_EXISTS:
            return None
        data = self.data[off:off + csize]
        enc_key = None
        if flags & MPQ_FILE_ENCRYPTED:
            enc_key = hash_string(name.split('\\')[-1], 3)
            if flags & MPQ_FILE_FIX_KEY:
                enc_key = ((enc_key + off) ^ fsize) & 0xFFFFFFFF
            data = decrypt(data, enc_key)
        if not flags & MPQ_FILE_COMPRESS:
            return data[:fsize]
        if flags & MPQ_FILE_SINGLE_UNIT:
            # один непрерывный поток
            need = len(data) < fsize
            if data[:1] in (b'\x02', b'\x00') and need:
                return _decompress(data, fsize)[:fsize]
            return data[:fsize]
        # Не SINGLE_UNIT => таблица смещений секторов присутствует ВСЕГДА,
        # даже когда сектор всего один (иначе первые 8 байт блока съедаются).
        nsec = (fsize + SECTOR_SIZE - 1) // SECTOR_SIZE
        table = list(struct.unpack_from('<%dI' % (nsec + 1), data, 0))
        out = bytearray()
        for i in range(nsec):
            a, b = table[i], table[i + 1]
            chunk = data[a:b]
            if enc_key is not None:
                k = ((enc_key + a) ^ fsize) & 0xFFFFFFFF
                chunk = decrypt(chunk, k)
            want = SECTOR_SIZE if i < nsec - 1 else (fsize - SECTOR_SIZE * (nsec - 1))
            if len(chunk) == want:          # сектор не сжат
                out += chunk
            else:
                out += _decompress(chunk, want)
        return bytes(out[:fsize])

    def names(self):
        lf = self.read('(listfile)')
        if not lf:
            return []
        return [x for x in lf.decode('latin1').replace('\r\n', '\n').split('\n') if x]


def _decompress(data, fsize):
    """Один сектор: префикс-маска сжатия (PKWARE/Wave/LZMA/zlib/bzip2)."""
    if len(data) < 1:
        return data
    mask = data[0]
    body = data[1:]
    if mask == 0x00:          # без сжатия, байт-флаг
        return body
    if mask & 0x02:           # zlib (в т.ч. в сочетании с другими битами)
        try:
            return zlib.decompress(body)
        except zlib.error:
            pass
    raise RuntimeError('unsupported compression %02x' % mask)


def _read_sectors(r, data, fsize, flags, name, block_off):
    nsec = (fsize + SECTOR_SIZE - 1) // SECTOR_SIZE
    shift = 0 if nsec == 1 else 2
    offs = list(struct.unpack_from('<%dI' % (nsec + 1), data, 0)) if nsec > 1 else [0, len(data)]
    out = bytearray()
    for i in range(nsec):
        chunk = data[offs[i]:offs[i + 1]]
        if len(chunk) < (SECTOR_SIZE if i < nsec - 1 else fsize % SECTOR_SIZE or SECTOR_SIZE):
            key = hash_string(name.split('\\')[-1], 3)
            key = ((key + block_off + offs[i]) ^ fsize) & 0xFFFFFFFF
            chunk = decrypt(chunk, key)
        out += _decompress(chunk, SECTOR_SIZE) if chunk[:1] in (b'\x02', b'\x00') else chunk
    return bytes(out)


# ---------------------------------------------------------------- запись ---

class MpqWriter:
    def __init__(self):
        self.files = []  # (name, data, store)

    def add(self, name, data, store=False):
        self.files.append((name, data, store, None, None))

    def add_raw(self, name, raw, fsize, flags):
        """Копировать блок как есть: raw = уже упакованные байты, flags — исходные."""
        self.files.append((name, raw, True, fsize, flags))

    def build(self):
        out = bytearray(b'MPQ\x1a' + b'\x00' * 28)
        hash_count = 1024
        while hash_count < max(16, len(self.files) * 4):
            hash_count *= 2
        blocks = []
        for name, data, store, rfsize, rflags in self.files:
            off = len(out)
            if rflags is not None:
                out += data
                blocks.append((off, len(data), rfsize, rflags))
                continue
            if store:
                out += data
                flags = MPQ_FILE_EXISTS
                csize = len(data)
            else:
                # Всегда многосекторная раскладка С таблицей смещений — как в
                # оригинальных картах WC3. Флаг SINGLE_UNIT ставить нельзя:
                # с ним игра ожидает отсутствие таблицы, и загрузка падает
                # ("Not enough memory", SFile.cpp:898).
                payload = _compress_sectors(data)
                if payload is not None and len(payload) < len(data):
                    out += payload
                    flags = MPQ_FILE_EXISTS | MPQ_FILE_COMPRESS
                    csize = len(payload)
                else:
                    out += data
                    flags = MPQ_FILE_EXISTS
                    csize = len(data)
            blocks.append((off, csize, len(data), flags))
        # выравнивание до 512
        while len(out) % 512:
            out += b'\x00'
        hash_off = len(out)
        out += b'\x00' * (hash_count * 16)
        block_off = len(out)
        out += b'\x00' * (len(blocks) * 16)

        # hash table
        ht = [(0xFFFFFFFF, 0xFFFFFFFF, 0xFFFF, 0xFFFF, 0xFFFFFFFF)] * hash_count
        ht = list(ht)
        for i, (name, data, store, rfsize, rflags) in enumerate(self.files):
            a = hash_string(name, 1)
            b = hash_string(name, 2)
            fk = char_locale = 0
            idx = hash_string(name, 0) & (hash_count - 1)
            for _ in range(hash_count):
                if ht[idx][4] == 0xFFFFFFFF:
                    ht[idx] = (a, b, fk, char_locale, i)
                    break
                idx = (idx + 1) & (hash_count - 1)
        raw = b''.join(struct.pack('<IIHHI', *e) for e in ht)
        raw = encrypt(raw, hash_string('(hash table)', 3))
        out[hash_off:hash_off + len(raw)] = raw

        raw = b''.join(struct.pack('<IIII', *b) for b in blocks)
        raw = encrypt(raw, hash_string('(block table)', 3))
        out[block_off:block_off + len(raw)] = raw

        struct.pack_into('<IIHHIIII', out, 4, 32, len(out), 0, 3,
                         hash_off, block_off, hash_count, len(blocks))
        return bytes(out)



def _compress_sectors(data):
    """Раскладка сжатого файла по секторам 4096 с таблицей смещений.

    Возвращает None, если сжатие невыгодно. Внутри сектора:
    mask 0x02 = zlib; mask 0x00 = сектор хранится как есть (без сжатия).
    """
    if not data:
        return None
    nsec = (len(data) + SECTOR_SIZE - 1) // SECTOR_SIZE
    parts = []
    gained = 0
    for i in range(nsec):
        chunk = data[i * SECTOR_SIZE:(i + 1) * SECTOR_SIZE]
        packed = zlib.compress(chunk, 9)
        if len(packed) + 1 < len(chunk):
            parts.append(b'\x02' + packed)
            gained += len(chunk) - len(packed) - 1
        else:
            parts.append(b'\x00' + chunk)
    if gained <= (nsec + 1) * 4:          # таблица смещений съедает выигрыш
        return None
    table_size = (nsec + 1) * 4
    offs, pos = [], table_size
    for part in parts:
        offs.append(pos)
        pos += len(part)
    offs.append(pos)
    table = struct.pack('<%dI' % (nsec + 1), *offs)
    return table + b''.join(parts)


def _selftest():
    w = MpqWriter()
    w.add('war3map.j', b'hello' * 1000)
    w.add('war3map.wts', b'x' * 5000)
    w.add('(listfile)', 'war3map.j\r\nwar3map.wts\r\n'.encode())
    d = w.build()
    r = MpqReader(d)
    assert r.read('war3map.j') == b'hello' * 1000
    assert r.read('war3map.wts') == b'x' * 5000
    assert 'war3map.j' in r.names()
    print('selftest ok')


if __name__ == '__main__':
    _selftest()
