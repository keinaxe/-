#!/usr/bin/env python3
"""Потоковая сборка личной QA-копии карты Торвина с модулем W1–W3.

Не держит карту в памяти: распакованные файлы пишутся во временный каталог,
затем MPQ собирается инкрементально (сначала таблицы, потом данные по одному файлу).

Запуск:
    python3 build_qa_stream.py <base.w3x> <war3map.j> <module.j> <out.w3x>
                               [--base-sha256=<hex>] [--allow-base-mismatch]
                               [--force] [--nocompress]

Защита исходников:
    --base-sha256=<hex>   ожидаемый SHA-256 базы; расхождение = отказ (код 3)
    --allow-base-mismatch разрешить несовпадение SHA (осознанно)
    --force               разрешить перезапись существующего вывода
    --nocompress          не сжимать (диагностика и сравнение)

Без --force вывод не перезаписывается. Отказ также, если вывод совпадает
с любым входом по пути ИЛИ по (dev, inode) — hardlink realpath не ловит.
Запись атомарная: данные пишутся в <out>.part, затем os.replace.

Коды возврата: 0 успех, 2 неверные аргументы, 3 отказ защиты путей/SHA,
4 изменилась идентичность входа, 5 изменилось содержимое базы.
"""
import hashlib
import os
import shutil
import struct
import sys
import tempfile

import zlib

import mpyq

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mpqpack import MpqCrypt, HASH_ENTRY_EMPTY, HASH_ENTRY_DELETED, MPQ_FILE_EXISTS

MPQ_FILE_COMPRESS = 0x00000200
MPQ_FILE_IMPLODE = 0x00000100

HEADER_LEN = 512
SECTOR = 4096


class GuardError(Exception):
    """Нарушение защиты путей или целостности исходников."""


def file_identity(path):
    """(устройство, inode) — ловит hardlink на тот же файл, чего realpath не видит."""
    st = os.stat(path)
    return (st.st_dev, st.st_ino)


def protected_identities(paths):
    """Набор идентичностей файлов, которые нельзя затронуть: base, jass, module."""
    ids = set()
    for p in paths:
        real = os.path.realpath(p)
        ids.add(file_identity(real))
    return ids


def assert_safe_output(out_path, input_paths, allow_existing=False):
    """Отказ, если вывод совпадает с входом (по пути ИЛИ по inode), либо уже существует."""
    out_real = os.path.realpath(out_path)
    for p in input_paths:
        p_real = os.path.realpath(p)
        if out_real == p_real:
            raise GuardError('вывод совпадает с входом по пути: %s' % p)
        if os.path.exists(out_real) and os.path.exists(p_real):
            if file_identity(out_real) == file_identity(p_real):
                raise GuardError('вывод указывает на тот же файл (hardlink), что и вход: %s' % p)
    if os.path.isdir(out_real):
        raise GuardError('вывод — существующий каталог: %s' % out_real)
    if os.path.lexists(out_real) and not allow_existing:
        raise GuardError('вывод уже существует, перезапись запрещена: %s' % out_real)


def sha256_of(path, chunk=1 << 20):
    h = hashlib.sha256()
    with open(path, 'rb') as fh:
        while True:
            block = fh.read(chunk)
            if not block:
                break
            h.update(block)
    return h.hexdigest()


def check_base_sha(base, expected_sha, allow_mismatch=False):
    """Сверка базы с ожидаемым SHA-256. Без --allow-base-mismatch расхождение — ошибка."""
    if not expected_sha:
        return sha256_of(base)
    actual = sha256_of(base)
    if actual != expected_sha.lower() and not allow_mismatch:
        raise GuardError('SHA базы не совпал: ожидался %s, фактический %s' % (expected_sha, actual))
    return actual


def open_atomic_output(out_path, input_paths):
    """Создать уникальный временный файл РЯДОМ с выводом, не задевая ни один вход.

    Уникальное имя через tempfile.mkstemp: никакого предсказуемого out.part,
    который может оказаться чьим-то входом или ссылкой на него. Дополнительно
    сверяем inode созданного файла со всеми входами — на случай, если каталог
    подсунул нам ссылку.
    """
    out_dir = os.path.dirname(os.path.abspath(out_path)) or '.'
    guard_ids = protected_identities(input_paths)
    fd, tmp_path = tempfile.mkstemp(prefix='.' + os.path.basename(out_path) + '.',
                                    suffix='.part', dir=out_dir)
    if file_identity(tmp_path) in guard_ids:
        os.close(fd)
        os.unlink(tmp_path)
        raise GuardError('временный файл совпал с одним из входов (inode): %s' % tmp_path)
    return os.fdopen(fd, 'wb'), tmp_path


def prepare_files(base, jass, module, workdir):
    raw_head = open(base, 'rb').read(HEADER_LEN)
    assert raw_head[:4] == b'HM3W', 'нужен заголовок HM3W'
    body = os.path.join(workdir, 'body.mpq')
    with open(base, 'rb') as src, open(body, 'wb') as dst:
        src.seek(HEADER_LEN)
        shutil.copyfileobj(src, dst, 1 << 20)

    archive = mpyq.MPQArchive(body, listfile=False)
    names = [n for n in archive.read_file('(listfile)').decode('cp1251').splitlines() if n.strip()]

    files = []          # (name, путь_к_сырым_данным_или_None, size, flags, packed)
    raw_dir = os.path.join(workdir, 'raw')
    os.makedirs(raw_dir, exist_ok=True)

    merged_path = os.path.join(workdir, 'war3map_merged.j')
    with open(merged_path, 'wb') as out:
        with open(jass, 'rb') as fh:
            shutil.copyfileobj(fh, out, 1 << 20)
        out.write('\r\n// ===== W1-W3 (Помощник 3) =====\r\n'.encode('cp1251'))
        with open(module, 'rb') as fh:
            shutil.copyfileobj(fh, out, 1 << 20)

    raw_copied = 0
    for name in names:
        if name == 'war3map.j':
            files.append({'name': name, 'path': merged_path, 'packed': False, 'flags': MPQ_FILE_EXISTS})
            continue
        entry = archive.get_hash_table_entry(name)
        block = archive.block_table[entry.block_table_index]
        if block.flags & 0x200:  # MPQ_FILE_COMPRESS — распаковать и переупаковать без сжатия
            try:
                data = archive.read_file(name)
            except RuntimeError:
                # PKWARE DCL: копируем упакованный блок как есть
                dest = os.path.join(raw_dir, '%04d.bin' % len(files))
                with open(body, 'rb') as fh:
                    fh.seek(block.offset)
                    with open(dest, 'wb') as out:
                        left = block.archived_size
                        while left > 0:
                            chunk = fh.read(min(1 << 20, left))
                            if not chunk:
                                break
                            out.write(chunk)
                            left -= len(chunk)
                files.append({'name': name, 'path': dest, 'packed': True,
                              'flags': block.flags, 'usize': block.size})
                raw_copied += 1
                continue
            dest = os.path.join(raw_dir, '%04d.bin' % len(files))
            with open(dest, 'wb') as out:
                out.write(data)
            del data
            files.append({'name': name, 'path': dest, 'packed': False, 'flags': MPQ_FILE_EXISTS})
        else:
            dest = os.path.join(raw_dir, '%04d.bin' % len(files))
            with open(body, 'rb') as fh:
                fh.seek(block.offset)
                # несжатый файл: снимаем таблицу секторов
                n = block.size // SECTOR + 1
                fh.seek(block.offset + 4 * (n + 1))
                with open(dest, 'wb') as out:
                    left = block.size
                    while left > 0:
                        chunk = fh.read(min(1 << 20, left))
                        if not chunk:
                            break
                        out.write(chunk)
                        left -= len(chunk)
            files.append({'name': name, 'path': dest, 'packed': False, 'flags': MPQ_FILE_EXISTS})

    listfile = os.path.join(raw_dir, 'listfile.bin')
    with open(listfile, 'wb') as out:
        out.write(('\r\n'.join(f['name'] for f in files) + '\r\n').encode('cp1251'))
    exists = any(f['name'] == '(listfile)' for f in files)
    if exists:
        for f in files:
            if f['name'] == '(listfile)':
                f['path'] = listfile
    else:
        files.append({'name': '(listfile)', 'path': listfile, 'packed': False, 'flags': MPQ_FILE_EXISTS})

    return raw_head, files, raw_copied


def pack_file(path, usize):
    """Сжать файл по секторам 4096 через zlib. Возвращает (тело, флаги).

    Раскладка сжатого файла: [n+1 смещений][сектор 0][сектор 1]...
    Сектор, который не сжался, кладётся как есть (это разрешено форматом:
    читатель смотрит на размер сектора).
    """
    out = bytearray()
    table = []
    with open(path, 'rb') as src:
        n = usize // SECTOR + 1
        head_len = 4 * (n + 1)
        pos = head_len
        while True:
            chunk = src.read(SECTOR)
            if not chunk:
                break
            comp = b'\x02' + zlib.compress(chunk, 9)
            if len(comp) >= len(chunk):
                comp = chunk  # сектор без выигрыша кладётся как есть (без префикса)
            table.append(pos)
            out += comp
            pos += len(comp)
    table.append(pos)
    return struct.pack('<%dI' % len(table), *table) + bytes(out), MPQ_FILE_EXISTS | MPQ_FILE_COMPRESS


def write_mpq(raw_head, files, out_path, hash_table_size=1024, compress=True,
              input_paths_guard=()):
    # 1. вычисляем размеры данных; сжатые файлы пакуются в отдельные временные файлы
    for f in files:
        if f['packed']:
            f['archived'] = os.path.getsize(f['path'])
            continue
        f['usize'] = os.path.getsize(f['path'])
        if compress:
            packed_path = f['path'] + '.z'
            body, flags = pack_file(f['path'], f['usize'])
            with open(packed_path, 'wb') as out:
                out.write(body)
            f['packed_path'] = packed_path
            f['archived'] = len(body)
            f['flags'] = flags
        else:
            n = f['usize'] // SECTOR + 1
            f['archived'] = 4 * (n + 1) + f['usize']

    hash_off = 32
    block_off = hash_off + hash_table_size * 16
    data_off = block_off + 16 * len(files)

    offset = data_off
    for f in files:
        f['offset'] = offset
        offset += f['archived']
    archive_size = offset

    # 2. хеш-таблица
    hash_bytes = bytearray()
    for _ in range(hash_table_size):
        hash_bytes += struct.pack('<IIHHI', HASH_ENTRY_EMPTY, HASH_ENTRY_EMPTY, 0xFFFF, 0xFFFF, HASH_ENTRY_EMPTY)
    for i, f in enumerate(files):
        name = f['name']
        idx = MpqCrypt.hash_string(name, 0) % hash_table_size
        while struct.unpack_from('<I', hash_bytes, idx * 16)[0] not in (HASH_ENTRY_EMPTY, HASH_ENTRY_DELETED):
            idx = (idx + 1) % hash_table_size
        struct.pack_into('<IIHHI', hash_bytes, idx * 16,
                         MpqCrypt.hash_string(name, 1), MpqCrypt.hash_string(name, 2), 0xFFFF, 0xFFFF, i)

    # 3. блок-таблица
    block_bytes = b''.join(
        struct.pack('<IIII', f['offset'], f['archived'], f['usize'], f['flags']) for f in files)

    enc_hash = MpqCrypt.encrypt(bytes(hash_bytes), MpqCrypt.hash_string('(hash table)', 3))
    enc_block = MpqCrypt.encrypt(block_bytes, MpqCrypt.hash_string('(block table)', 3))
    header = struct.pack('<4sIIHHIIII', b'MPQ\x1a', 32, archive_size, 0, 3,
                         hash_off, block_off, hash_table_size, len(files))

    out, tmp_path = open_atomic_output(out_path, input_paths_guard)
    try:
        out.write(raw_head)
        base = out.tell()
        out.write(header)
        out.write(enc_hash)
        out.write(enc_block)
        for f in files:
            pos = out.tell() - base
            assert pos == f['offset'], (pos, f['offset'], f['name'])
            if f['packed']:
                with open(f['path'], 'rb') as src:
                    shutil.copyfileobj(src, out, 1 << 20)
            elif f.get('packed_path'):
                with open(f['packed_path'], 'rb') as src:
                    shutil.copyfileobj(src, out, 1 << 20)
            else:
                n = f['usize'] // SECTOR + 1
                table = [4 * (n + 1) + min(i * SECTOR, f['usize']) for i in range(n + 1)]
                out.write(struct.pack('<%dI' % (n + 1), *table))
                with open(f['path'], 'rb') as src:
                    shutil.copyfileobj(src, out, 1 << 20)
        out.close()
        os.replace(tmp_path, out_path)
    except BaseException:
        out.close()
        if os.path.lexists(tmp_path):
            os.unlink(tmp_path)
        raise


def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    if len(args) != 4:
        print(__doc__)
        return 2
    base, jass, module, out = args
    compress = '--nocompress' not in sys.argv
    force = '--force' in sys.argv
    allow_mismatch = '--allow-base-mismatch' in sys.argv

    expected = os.environ.get('QA_BASE_SHA256', '').strip()
    for flag in sys.argv[1:]:
        if flag.startswith('--base-sha256='):
            expected = flag.split('=', 1)[1].strip()

    # ЗАЩИТА: вывод не должен совпадать ни с одним входом и не должен существовать
    try:
        assert_safe_output(out, [base, jass, module], allow_existing=force)
        base_sha = check_base_sha(base, expected, allow_mismatch=allow_mismatch)
    except GuardError as exc:
        print('ОТКАЗ: %s' % exc, file=sys.stderr)
        return 3
    print('база sha256:', base_sha)

    before = protected_identities([base, jass, module])

    workdir = tempfile.mkdtemp(prefix="qa-build-", dir="/home/user")
    try:
        raw_head, files, raw_copied = prepare_files(base, jass, module, workdir)
        print('файлов:', len(files), '| скопировано упакованными:', raw_copied)
        write_mpq(raw_head, files, out, compress=compress,
                  input_paths_guard=[base, jass, module])
        print('готово:', out, os.path.getsize(out), 'байт')
    finally:
        shutil.rmtree(workdir, ignore_errors=True)

    # Контроль после сборки: исходники не изменились
    after = protected_identities([base, jass, module])
    if before != after:
        print('ОТКАЗ: идентичность входных файлов изменилась во время сборки', file=sys.stderr)
        return 4
    if sha256_of(base) != base_sha:
        print('ОТКАЗ: содержимое базы изменилось во время сборки', file=sys.stderr)
        return 5
    return 0


if __name__ == '__main__':
    sys.exit(main())
