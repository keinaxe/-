#!/usr/bin/env python3
"""Минимальный упаковщик MPQ (формат 1, без сжатия) для пересборки карт WC3.

Нужен, потому что mpyq не умеет ЧИТАТЬ часть файлов QA-карты (сжатие PKWARE DCL),
поэтому пересборка через mpyq.mpqw бы потеряла 14 текстур. Здесь исходные
содержимые файлов берутся КАК ЕСТЬ (сырые секторы MPQ), меняется только
war3map.j, остальное копируется байт-в-байт.

Формат: заголовок 32 байта, хеш-таблица, блочная таблица, данные.
Используется шифрование хеш- и блочной таблиц стандартным ключом (0x300).
"""
import struct

HASH_ENTRY_EMPTY = 0xFFFFFFFF
HASH_ENTRY_DELETED = 0xFFFFFFFE
MPQ_FILE_EXISTS = 0x80000000
MPQ_FILE_ENCRYPTED = 0x00010000
MPQ_FILE_SECTOR_CRC = 0x04000000


class MpqCrypt:
    """Хеши и шифрование MPQ."""

    _crypt_table = None

    @classmethod
    def _table(cls):
        if cls._crypt_table is not None:
            return cls._crypt_table
        seed = 0x00100001
        table = [0] * 0x500
        for index1 in range(0x100):
            index2 = index1
            for _ in range(5):
                seed = (seed * 125 + 3) % 0x2AAAAB
                temp1 = (seed & 0xFFFF) << 0x10
                seed = (seed * 125 + 3) % 0x2AAAAB
                temp2 = seed & 0xFFFF
                table[index2] = temp1 | temp2
                index2 += 0x100
        cls._crypt_table = table
        return table

    @classmethod
    def hash_string(cls, name, hash_type):
        table = cls._table()
        seed1 = 0x7FED7FED
        seed2 = 0xEEEEEEEE
        for ch in name.upper().replace('/', '\\'):
            c = ord(ch)
            seed1 = table[(hash_type << 8) + c] ^ (seed1 + seed2)
            seed2 = c + seed1 + seed2 + (seed2 << 5) + 3
        return seed1 & 0xFFFFFFFF

    @classmethod
    def decrypt(cls, data, key):
        """Расшифровка (идентична mpyq._decrypt)."""
        table = cls._table()
        seed1 = key & 0xFFFFFFFF
        seed2 = 0xEEEEEEEE
        out = []
        for i in range(0, len(data), 4):
            chunk = data[i:i + 4]
            if len(chunk) < 4:
                chunk = chunk + b'\x00' * (4 - len(chunk))
            value = struct.unpack('<I', chunk)[0]
            seed2 += table[0x400 + (seed1 & 0xFF)]
            seed2 &= 0xFFFFFFFF
            value = (value ^ (seed1 + seed2)) & 0xFFFFFFFF
            seed1 = ((~seed1 << 0x15) + 0x11111111 | (seed1 >> 0x0B)) & 0xFFFFFFFF
            seed2 = value + seed2 + (seed2 << 5) + 3 & 0xFFFFFFFF
            out.append(struct.pack('<I', value))
        return b''.join(out)

    @classmethod
    def encrypt(cls, data, key):
        """Шифрование: seed2 обновляется по ОТКРЫТОМУ тексту."""
        table = cls._table()
        seed1 = key & 0xFFFFFFFF
        seed2 = 0xEEEEEEEE
        out = []
        for i in range(0, len(data), 4):
            chunk = data[i:i + 4]
            if len(chunk) < 4:
                chunk = chunk + b'\x00' * (4 - len(chunk))
            plain = struct.unpack('<I', chunk)[0]
            seed2 += table[0x400 + (seed1 & 0xFF)]
            seed2 &= 0xFFFFFFFF
            cipher = (plain ^ (seed1 + seed2)) & 0xFFFFFFFF
            seed1 = ((~seed1 << 0x15) + 0x11111111 | (seed1 >> 0x0B)) & 0xFFFFFFFF
            seed2 = plain + seed2 + (seed2 << 5) + 3 & 0xFFFFFFFF
            out.append(struct.pack('<I', cipher))
        return b''.join(out)


def build_mpq(entries, hash_table_size=1024, arc_size_override=True):
    """entries: список (имя_в_mpq, bytes). Возвращает bytes архива."""
    # 1. данные + блочная таблица
    blocks = []
    data_parts = []
    offset = 0
    SECTOR = 512 << 3  # 4096, как sector_size_shift=3
    for item in entries:
        name, payload = item[0], item[1]
        meta = item[2] if len(item) > 2 else None
        if meta is not None:
            # файл копируется КАК ЕСТЬ: уже упакованные секторы + прежние флаги
            body = payload
            blocks.append({
                'name': name,
                'rel_offset': offset,
                'size': meta['size'],
                'archived': len(body),
                'flags': meta['flags'],
            })
        else:
            # Несжатые файлы всё равно упаковываются в секторы с таблицей смещений:
            # [n+1 смещений по 4 байта][сектор 0][сектор 1]...
            n = len(payload) // SECTOR + 1
            pos = 4 * (n + 1)
            table = [pos + min(i * SECTOR, len(payload)) for i in range(n + 1)]
            body = struct.pack('<%dI' % (n + 1), *table) + payload
            blocks.append({
                'name': name,
                'rel_offset': offset,   # относительно начала данных
                'size': len(payload),   # исходный размер
                'archived': len(body),  # размер в архиве
                'flags': MPQ_FILE_EXISTS,
            })
        data_parts.append(body)
        offset += len(body)
    data = b''.join(data_parts)

    # 2. блок-таблица (16 байт на запись) и хеш-таблица (16 байт на запись)
    block_bytes = b'' * 16 * len(blocks)  # заполняется ниже, когда известно начало данных
    hash_bytes = bytearray()
    for _ in range(hash_table_size):
        # mpyq и WarCraft читают запись как '2I2HI' = 20 байт
        hash_bytes += struct.pack('<IIHHI', HASH_ENTRY_EMPTY, HASH_ENTRY_EMPTY,
                                  0xFFFF, 0xFFFF, HASH_ENTRY_EMPTY)

    def find_slot(name, table_size):
        idx = MpqCrypt.hash_string(name, 0) % table_size
        start = idx
        while True:
            entry = struct.unpack_from('<I', hash_bytes, idx * 16)
            if entry[0] in (HASH_ENTRY_EMPTY, HASH_ENTRY_DELETED):
                return idx
            idx = (idx + 1) % table_size
            if idx == start:
                raise RuntimeError('hash table full')

    for i, b in enumerate(blocks):
        slot = find_slot(b['name'], hash_table_size)
        a = MpqCrypt.hash_string(b['name'], 1)
        c = MpqCrypt.hash_string(b['name'], 2)
        struct.pack_into('<IIHHI', hash_bytes, slot * 16, a, c, 0xFFFF, 0xFFFF, i)

    # 3. раскладка: header | hash | block | data
    header_size = 32
    hash_off = header_size
    block_off = hash_off + hash_table_size * 16   # запись хеша = 16 байт (2I2HI)
    block_bytes_len = 16 * len(blocks)
    data_off = block_off + block_bytes_len

    # смещения блоков абсолютные, от начала MPQ-архива
    for b in blocks:
        b['offset'] = data_off + b['rel_offset']
    block_bytes = b''.join(
        struct.pack('<IIII', b['offset'], b['archived'], b['size'], b['flags'])
        for b in blocks
    )
    enc_hash = MpqCrypt.encrypt(bytes(hash_bytes), MpqCrypt.hash_string('(hash table)', 3))
    enc_block = MpqCrypt.encrypt(block_bytes, MpqCrypt.hash_string('(block table)', 3))

    header = struct.pack('<4sIIHHIIII',
                         b'MPQ\x1a',
                         header_size,            # размер заголовка
                         data_off + len(data),   # размер архива (не признак у mpyq)
                         0,                      # версия формата
                         3,                      # sector size shift (512 << 3)
                         hash_off,
                         block_off,
                         hash_table_size,
                         len(blocks))
    out = header + enc_hash + enc_block + data
    # mpyq (и наивные читатели) используют archive_size как длину файла
    if arc_size_override:
        out = struct.pack('<4sIIHHIIII', b'MPQ\x1a', header_size, len(out), 0, 3,
                          hash_off, block_off, hash_table_size, len(blocks)) + out[32:]
    return out


def mpq_name(path_in_map):
    """Имя внутри MPQ: обратные слэши."""
    return path_in_map.replace('/', '\\')
