#!/usr/bin/env python3
"""Reproducible QA observer JASS; input must be the inspected blank template."""
import hashlib
from pathlib import Path
import sys
source, output = map(Path, sys.argv[1:])
raw = source.read_bytes()
if hashlib.sha256(raw).hexdigest() != '3f6a0bd8780672de8a68ddf2e2a99e959f7e61bea282b085f16240289a2409ec':
    raise SystemExit('unexpected source JASS')
if output.exists() or output.resolve() == source.resolve():
    raise SystemExit('output exists or aliases source')
s = raw.decode('utf-8').replace('\r\n', '\n')
observer = (Path(__file__).parent / 'observer.j').read_text()
prefix, tail = observer.split('\nglobals\n', 1)
globals_, functions = tail.split('\nendglobals\n', 1)
def replace_once(text, before, after):
    if text.count(before) != 1:
        raise SystemExit('non-unique or missing marker: ' + before)
    return text.replace(before, after, 1)
s = replace_once(s, '\nendglobals\n', '\n'+globals_+'\nendglobals\n')
s = replace_once(s, 'function main takes nothing returns nothing', prefix+'\n'+functions+'\nfunction main takes nothing returns nothing')
s = replace_once(s, '    call RunInitializationTriggers(  )', '    // QA ONLY: disable standard melee initialization\n    call W5B_Install()')
with output.open('x', encoding='utf8', newline='\n') as f:
    f.write(s)
print(hashlib.sha256(output.read_bytes()).hexdigest())
