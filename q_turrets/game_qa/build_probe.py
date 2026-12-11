#!/usr/bin/env python3
"""LOCAL ONLY: overlay our Q draft + diagnostic hooks on approved Torvin QA.
Never overwrites input, the common map or game executables. Needs smpq/StormLib
and mpyq. Output maps must NOT be committed/published. Test-only object fields
are recorded, not proposed gameplay decisions. Invocation in README/manifest.
"""
import argparse, hashlib, json, os, pathlib, struct, subprocess, sys

SOURCE_SHA = 'f6fb1b594f1642b8318b199f92b9f367470ea279d3f94ca38542ffd7610dc0ad'
CASES = {
 'control': (0, 10, 1, 1, 5),
 'autoC': (10, 0, 1, 1, 5), 'autoA': (11, 0, 0, 0, 5),
 'zeroNegOn': (3, -1, 1, 1, 5), 'zeroNegOff': (4, -1, 1, 1, 5),
 'zeroSidesOn': (3, 0, 1, 0, 5), 'zeroSidesOff': (4, 0, 1, 0, 5),
 'A': (1, 0, 0, 0, 5), 'B': (2, 0, 0, 0, 5),
 'C': (3, 0, 1, 1, 5), 'D': (4, 0, 1, 1, 5),
 'N1': (5, 0, 1, 1, 5), 'N2a': (6, 0, 1, 1, 5),
 'N2b': (7, 0, 1, 1, 5),
 'cap63': (8, 0, 1, 1, 63), 'cap64': (8, 0, 1, 1, 64),
 'cap65': (8, 0, 1, 1, 65),
}


def sha(data):
    return hashlib.sha256(data).hexdigest()


def patch_unit(data, damage, dice, sides):
    out = bytearray(data)
    offset = 4
    found = set()
    for table in range(2):
        count = struct.unpack_from('<i',data,offset)[0]; offset += 4
        for _ in range(count):
            old, new = data[offset:offset+4], data[offset+4:offset+8]; offset += 8
            mods = struct.unpack_from('<i',data,offset)[0]; offset += 4
            for _ in range(mods):
                field = data[offset:offset+4]
                kind = struct.unpack_from('<i',data,offset+4)[0]; offset += 8
                start = offset
                if kind == 3:
                    offset = data.index(b'\0',offset)+1
                else:
                    offset += 4
                if new == b'tf01' and field in (b'ua1b',b'ua1d',b'ua1s'):
                    assert kind == 0
                    value = {b'ua1b':damage,b'ua1d':dice,b'ua1s':sides}[field]
                    struct.pack_into('<i',out,start,value)
                    found.add(field)
                offset += 4
    assert offset == len(data)
    assert found == {b'ua1b',b'ua1d',b'ua1s'}
    return bytes(out)


def instrument(draft):
    # Text substitution is limited to the pulse; original draft remains intact.
    begin = draft.index('function TV_TurretFlamePulse takes')
    end = draft.index('function TV_TurretPlaceType takes',begin)
    pulse = draft[begin:end]
    marker = '    set age=udg_BY_Clock-(LoadReal(udg_BY_Timers,k,78114)-2.00)\n'
    assert pulse.count(marker)==1
    pulse = pulse.replace(marker, marker+'    call Q2_Log("PULSE_AGE pc="+I2S(pc)+" age="+R2S(age))\n')
    marker = '    if primary==null then\n'
    pulse = pulse.replace(marker,marker+'        call Q2_Log("PULSE_SKIP no valid primary")\n',1)
    marker = '    call SaveBoolean(udg_BY_Timers,k,78115,true)\n'
    injection = '''    set Q2_Victim=LoadUnitHandle(udg_BY_Timers,k,78142)
    set i=0
    loop
        exitwhen i>=saved
        call Q2_Log("SLOT pc="+I2S(pc)+" i="+I2S(i)+" label="+I2S(Q2_Label(LoadUnitHandle(udg_BY_Timers,k,78140+i))))
        set i=i+1
    endloop
'''
    assert pulse.count(marker)==1
    pulse = pulse.replace(marker,injection+marker)
    marker='call UnitDamageTarget(turret,u,raw,false,false,ATTACK_TYPE_MELEE,DAMAGE_TYPE_NORMAL,WEAPON_TYPE_WHOKNOWS)'
    assert pulse.count(marker)==2
    replacement='''set Q2_CallIndex=Q2_CallIndex+1
                        set Q2_InCall=true
                        call Q2_Log("CALL_BEGIN n="+I2S(Q2_CallIndex)+" pc="+I2S(pc)+" slot="+I2S(i)+" target="+I2S(Q2_Label(u))+" raw="+R2S(raw))
                        call UnitDamageTarget(turret,u,raw,false,false,ATTACK_TYPE_MELEE,DAMAGE_TYPE_NORMAL,WEAPON_TYPE_WHOKNOWS)
                        call Q2_Log("CALL_END n="+I2S(Q2_CallIndex))
                        set Q2_InCall=false'''
    pulse=pulse.replace(marker,replacement)
    marker='    call RemoveSavedBoolean(udg_BY_Timers,k,78115)\n'
    pulse=pulse.replace(marker,marker+'    call Q2_Log("PULSE_END pc="+I2S(pc)+" saved="+I2S(saved)+" calls="+I2S(calls)+" skipped="+I2S(skipped)+" aborted="+I2S(aborted)+" budget="+I2S(budgetReached))\n')
    return draft[:begin]+pulse+draft[end:]


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--source',required=True)
    parser.add_argument('--extract',required=True,help='Read-only source QA extracted files')
    parser.add_argument('--out',required=True)
    parser.add_argument('--smpq',required=True)
    parser.add_argument('--draft',help='Optional exact draft revision for before/after comparison')
    parser.add_argument('--case',required=True,choices=CASES)
    args=parser.parse_args()
    source=pathlib.Path(args.source).resolve(); raw=source.read_bytes()
    assert sha(raw)==SOURCE_SHA
    root=pathlib.Path(__file__).resolve().parents[1]
    draft_path=pathlib.Path(args.draft) if args.draft else root.parent/'drafts/turret_draft.j'
    draft=draft_path.read_text()
    diagnostic=(root/'game_qa/diagnostics.j').read_text()
    prefix_end=diagnostic.index('function Q2_Damaged takes')
    prefix, suffix=diagnostic[:prefix_end],diagnostic[prefix_end:]
    original=(pathlib.Path(args.extract)/'war3map.j').read_text()
    begin=original.index('// QA draft: machine-gun turret placement')
    end=original.index('// QA-only independent Torvin poison.',begin)
    code=original[:begin]+prefix+instrument(draft)+'\n'+suffix+'\n'+original[end:]
    mode,damage,dice,sides,count=CASES[args.case]
    declarations=f'''
    string Q2_Case="{args.case}"
    string Q2_File="Logs\\\\Agent2\\\\{args.case}.pld"
    integer Q2_Mode={mode}
    integer Q2_Count={count}
    integer Q2_Ticks=0
    integer Q2_TurretKey=0
    integer Q2_Events=0
    integer Q2_Positive=0
    integer Q2_Zero=0
    integer Q2_Attacks=0
    integer Q2_CallIndex=0
    boolean Q2_InCall=false
    boolean Q2_Mutated=false
    hashtable Q2_Data=null
    unit Q2_Hero=null
    unit Q2_Turret=null
    unit Q2_Victim=null
    unit array Q2_Units
    trigger array Q2_DamageTriggers
    trigger Q2_AttackTrigger=null
    trigger Q2_OrderTrigger=null
'''
    code=code.replace('endglobals',declarations+'endglobals',1)
    marker='    call TV_QATurretInstall()'
    assert code.count(marker)==1
    code=code.replace(marker,marker+'\n    call Q2_Install()')
    out=pathlib.Path(args.out).resolve();out.mkdir(parents=True,exist_ok=True)
    js=out/'war3map.j';js.write_text(code)
    obj=patch_unit((pathlib.Path(args.extract)/'war3map.w3u').read_bytes(),damage,dice,sides)
    (out/'war3map.w3u').write_bytes(obj)
    result=out/(args.case+'.w3x')
    assert result != source
    result.write_bytes(raw)
    subprocess.run([args.smpq,'-a','-f',str(result),'war3map.j','war3map.w3u'],cwd=out,check=True)
    # Verify the bytes actually embedded in the resulting MPQ after HM3W.
    import mpyq
    payload=out/'verify.mpq';payload.write_bytes(result.read_bytes()[512:])
    archive=mpyq.MPQArchive(str(payload))
    assert archive.read_file('war3map.j')==js.read_bytes()
    assert archive.read_file('war3map.w3u')==obj
    payload.unlink()
    manifest=dict(case=args.case,mode=mode,count=count,weapon=[damage,dice,sides],
                  source_sha256=sha(raw),draft_sha256=sha(draft.encode()),
                  full_jass_sha256=sha(js.read_bytes()),units_sha256=sha(obj),
                  qa_map_sha256=sha(result.read_bytes()),qa_map_bytes=result.stat().st_size)
    (out/'manifest.json').write_text(json.dumps(manifest,indent=2))
    print(json.dumps(manifest,indent=2))


if __name__=='__main__':
    main()
