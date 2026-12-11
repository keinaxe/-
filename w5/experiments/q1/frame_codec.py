#!/usr/bin/env python3
"""Offline-only QF1 framing prototype. Does not read WC3 output or modify JASS."""
import re
import zlib

MAX_RECORD = 512
CHUNK = 12
MAX_PARTS = (MAX_RECORD + CHUNK - 1)//CHUNK
PATTERN = re.compile(r'QF1 ([0-9]{3}) ([0-9]{2}) ([0-9]{2}) ([0-9A-F]{8}) ([0-9A-F]{2,24})\Z')

class FrameError(ValueError):
    pass

def encode(record_id: int, text: str) -> list[str]:
    if not isinstance(record_id, int) or not 0 <= record_id <= 999:
        raise FrameError('record id outside 0..999')
    try:
        data = text.encode('ascii')
    except UnicodeEncodeError as exc:
        raise FrameError('ASCII only') from exc
    if not data or len(data) > MAX_RECORD or any(c < 32 or c > 126 for c in data):
        raise FrameError('invalid payload length or character')
    checksum = zlib.crc32(data) & 0xffffffff
    pieces = [data[i:i+CHUNK] for i in range(0, len(data), CHUNK)]
    return [f'QF1 {record_id:03d} {i:02d} {len(pieces):02d} {checksum:08X} {part.hex().upper()}' for i, part in enumerate(pieces)]

def decode(frames: list[str]) -> tuple[int, str]:
    if not frames or len(frames)>MAX_PARTS:
        raise FrameError('missing frames or too many')
    pieces = {}
    identity = None
    for line in frames:
        m=PATTERN.fullmatch(line)
        if not m:
            raise FrameError('bad format')
        rec, index, count, checksum = int(m[1]), int(m[2]), int(m[3]), m[4]
        h=m[5]
        if len(h)%2 or count<1 or count>MAX_PARTS or index>=count:
            raise FrameError('bad index, count, or hex')
        key=(rec,count,checksum)
        if identity is None: identity=key
        if identity!=key: raise FrameError('mixed records')
        data=bytes.fromhex(h)
        if len(data)!=CHUNK and index != count-1:
            raise FrameError('short non-final fragment')
        if index in pieces: raise FrameError('duplicate index')
        pieces[index]=data
    rec,count,checksum=identity
    if len(pieces)!=count: raise FrameError('missing fragment')
    data=b''.join(pieces[i] for i in range(count))
    if len(data)>MAX_RECORD or any(c<32 or c>126 for c in data):
        raise FrameError('invalid payload')
    if f'{zlib.crc32(data)&0xffffffff:08X}'!=checksum:
        raise FrameError('checksum mismatch')
    return rec,data.decode('ascii')
