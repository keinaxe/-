from __future__ import annotations

import hashlib
import os
import re
import sys
from pathlib import Path

sys.path.insert(0, "/home/user")
from mpq_helper10_reader import MpqReader, MpqWriter

SOURCE = Path("/home/user/qa-maps/assistant-4/Torvin-A4-QA-original-preserved.w3x")
DEST = Path("/home/user/qa-maps/assistant-4/Torvin-A4-MaxLevel-QA.w3x")
EXPECTED_SOURCE_SHA256 = "f6fb1b594f1642b8318b199f92b9f367470ea279d3f94ca38542ffd7610dc0ad"
PREFIX_SIZE = 512
MAX_LEVEL = 100  # war3mapMisc.txt in this exact source sets MaxHeroLevel=100


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def main() -> None:
    raw = SOURCE.read_bytes()
    if sha256(raw) != EXPECTED_SOURCE_SHA256:
        raise SystemExit("Refusing to proceed: source SHA-256 changed")
    if raw[:4] != b"HM3W" or raw[PREFIX_SIZE:PREFIX_SIZE + 4] != b"MPQ\x1a":
        raise SystemExit("Unexpected map header / MPQ offset")

    prefix = raw[:PREFIX_SIZE]
    old_title = b"Castle Defense v 0.2\x00"
    title_text = b"A4 MaxLevel QA"
    new_title = title_text + b" " * (len(old_title) - 1 - len(title_text)) + b"\x00"
    if prefix.count(old_title) != 1 or len(old_title) != len(new_title):
        raise SystemExit("Unexpected HM3W title field")
    prefix = prefix.replace(old_title, new_title, 1)

    source_mpq = MpqReader(raw[PREFIX_SIZE:])
    names = source_mpq.names()
    if not names or len(names) != len(set(names)):
        raise SystemExit("Missing or duplicate listfile entries")
    script = source_mpq.read("war3map.j")
    misc = source_mpq.read("war3mapMisc.txt")
    wts = source_mpq.read("war3map.wts")
    if script is None or misc is None or wts is None:
        raise SystemExit("Required map source file missing")
    if b"MaxHeroLevel=100" not in misc:
        raise SystemExit("Map MaxHeroLevel no longer equals 100")

    # A QA-only command for the local disposable copy. It sets only the
    # selected test player's Torvin (HT07) to the map's configured cap.
    helper = (
        b"function A4_QAMaxLevelCommand takes nothing returns nothing\r\n"
        b"    local player p = GetTriggerPlayer()\r\n"
        b"    local unit h = udg_Hero[GetPlayerId(p) + 1]\r\n"
        b"    if h != null and GetUnitTypeId(h) == 'HT07' then\r\n"
        b"        call SetHeroLevel(h, 100, false)\r\n"
        b"        call DisplayTimedTextToPlayer(p, 0.00, 0.00, 40.00, \"A4 QA level set: \" + I2S(GetHeroLevel(h)) + \" / points \" + I2S(GetHeroSkillPoints(h)))\r\n"
        b"    else\r\n"
        b"        call DisplayTimedTextToPlayer(p, 0.00, 0.00, 10.00, \"A4 QA command requires Torvin\")\r\n"
        b"    endif\r\n"
        b"    set h = null\r\n"
        b"    set p = null\r\n"
        b"endfunction\r\n\r\n"
    )
    install_marker = b"function TV_Install takes nothing returns nothing\r\n"
    if script.count(install_marker) != 1 or script.count(b"call A4_QAMaxLevelInstall()"):
        raise SystemExit("Unexpected TV_Install structure")
    script = script.replace(install_marker, helper + install_marker, 1)

    begin = b"function TV_Install takes nothing returns nothing\r\n"
    end = b"endfunction\r\n"
    start = script.find(begin)
    finish = script.find(end, start)
    if start < 0 or finish < 0:
        raise SystemExit("Could not find TV_Install body")
    finish += len(end)
    body = script[start:finish]
    if body.count(b"local trigger c=CreateTrigger()") != 1 or body.count(b"exitwhen p>=8") != 1:
        raise SystemExit("Unexpected TV_Install locals/loop")
    body = body.replace(
        b"    local trigger c=CreateTrigger()\r\n",
        b"    local trigger c=CreateTrigger()\r\n    local trigger qaMax=CreateTrigger()\r\n",
        1,
    )
    body = body.replace(
        b"        call TriggerRegisterPlayerChatEvent(c,Player(p),\"-tlv\",true)\r\n",
        b"        call TriggerRegisterPlayerChatEvent(c,Player(p),\"-tlv\",true)\r\n"
        b"        call TriggerRegisterPlayerChatEvent(qaMax,Player(p),\"-a4max\",true)\r\n",
        1,
    )
    body = body.replace(
        b"    call TriggerAddAction(c,function TV_DebugLevel)\r\n",
        b"    call TriggerAddAction(c,function TV_DebugLevel)\r\n"
        b"    call TriggerAddAction(qaMax,function A4_QAMaxLevelCommand)\r\n",
        1,
    )
    body = body.replace(
        b"    set c=null\r\n",
        b"    set c=null\r\n    set qaMax=null\r\n",
        1,
    )
    script = script[:start] + body + script[finish:]

    wts, n_title = re.subn(
        rb"(STRING 4\r\n\{\r\n)Castle Defense v 0\.2(\r\n\}\r\n)",
        rb"\1A4 MaxLevel QA\2",
        wts,
        count=1,
    )
    if n_title != 1:
        raise SystemExit("Could not uniquely rename WTS map title")

    writer = MpqWriter()
    writer.add("(listfile)", ("\r\n".join(names) + "\r\n").encode("latin1"))
    for name in names:
        lower = name.lower()
        if lower == "war3map.j":
            data = script
        elif lower == "war3map.wts":
            data = wts
        else:
            data = source_mpq.read(name)
        if data is None:
            raise SystemExit(f"Cannot extract {name}; refusing incomplete rebuild")
        writer.add(name, data)
    archive = writer.build()
    rebuilt = prefix + archive

    # Verify every archive payload after writing; never save over the source.
    check = MpqReader(rebuilt[PREFIX_SIZE:])
    if set(check.names()) != set(names):
        raise SystemExit("Rebuilt listfile differs")
    for name in names:
        expected = script if name.lower() == "war3map.j" else wts if name.lower() == "war3map.wts" else source_mpq.read(name)
        if check.read(name) != expected:
            raise SystemExit(f"Payload mismatch after rebuild: {name}")
    verified = check.read("war3map.j")
    if verified.count(b'"-a4max"') != 1 or verified.count(b"function A4_QAMaxLevelCommand takes") != 1:
        raise SystemExit(f"QA command was not inserted exactly once: trigger={verified.count(b'\"-a4max\"')} declaration={verified.count(b'function A4_QAMaxLevelCommand takes')}")

    DEST.parent.mkdir(parents=True, exist_ok=True)
    tmp = DEST.with_suffix(".tmp")
    tmp.write_bytes(rebuilt)
    os.replace(tmp, DEST)
    print(f"source_sha256={sha256(raw)}")
    print(f"output={DEST}")
    print(f"output_sha256={sha256(rebuilt)}")
    print(f"source_files={len(names)} verified_files={len(names)} bytes={len(rebuilt)}")
    print(f"QA-only change: -a4max sets only udg_Hero[player] HT07 to {MAX_LEVEL}; map MaxHeroLevel confirmed in source misc data")


if __name__ == "__main__":
    main()
