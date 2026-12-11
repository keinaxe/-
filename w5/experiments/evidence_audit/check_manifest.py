#!/usr/bin/env python3
"""Read-only integrity check of previously reported W5 control evidence.

Hashes establish byte equality only. No OCR, authenticity, event completeness,
game correctness, map execution, or consent to run anything is implied.
"""
import hashlib, json, sys
from pathlib import Path
MANIFEST={
    'event_crop':('repo','w5/experiments/evidence/w5-control-event-qa.png','8ef6d7c1618c1abc4aad7a4c4ec9b660a8a119b606f220edacba4b4d660989ab'),
    'values_crop':('repo','w5/experiments/evidence/w5-control-values-qa.png','e5bccc02ede630a045a4aed4379ec46e64de319c71a65019c71cfab62f39d3c7'),
    'status_crop':('repo','w5/experiments/evidence/w5-control-status-qa.png','425e01f9842df0035760b7a97486975e1003a5caf4a866b079a62495adeeac84'),
    'control_source':('repo','w5/experiments/control/w5_control_qa.j','1f462f6f6fe55cb9030aea461890d415647b3b421d596cfb722858f5a742e483'),
    'assembler':('repo','w5/experiments/control/assemble_control.py','901a9009b733f7f9997b0f789606f05c5c7afb30d0e26190060cf42d8d4a91c4'),
    'control_map':('qa','W5-control-only.w3x','08c81fe94052c1d5d598a7785fe829716e57b21e6359d26f89a30eb47acee681'),
    'field_map':('qa','W5-previous-field-QA.w3x','7bd6c31d7a4db132b745d7c7417b025745abbe8fa7610086096f63a3f6d7676f'),
    'field_crop':('repo','w5/experiments/evidence/w5mini2-result-qa.png','4657fdb53aa0f9acc89f3eb3505aa4da16f4668ee0ad3bf7e50ce06a46ba30af'),
    'field_assembler':('repo','w5/experiments/mini/assemble_script.py','79e366db247005957dbc361f057d4a20b54e744d6d53cdcc015747d17e261b37'),
    'field_source':('repo','w5/experiments/mini/w5_owned_smoke.j','ba4f90460bc638f81842cbfa52ed83bdbf7143bc1ee374a49d632515ce75e1bb'),
}
def check(repo,qa,manifest=MANIFEST):
    bases={'repo':Path(repo),'qa':Path(qa)};result={}
    for name,(base,rel,expected) in manifest.items():
        try:
            with (bases[base]/rel).open('rb') as stream:
                h=hashlib.sha256()
                for chunk in iter(lambda:stream.read(1024*1024),b''):h.update(chunk)
            actual=h.hexdigest();result[name]={'status':'MATCH' if actual==expected else 'MISMATCH','sha256':actual}
        except FileNotFoundError:result[name]={'status':'MISSING'}
        except OSError:result[name]={'status':'UNREADABLE'}
    return result
if __name__=='__main__':
    if len(sys.argv)!=3:raise SystemExit('usage: check_manifest.py <repository-root> <private-qa-dir>')
    output=check(sys.argv[1],sys.argv[2]);print(json.dumps(output,indent=2))
    raise SystemExit(0 if all(x['status']=='MATCH' for x in output.values()) else 1)
