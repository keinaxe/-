#!/usr/bin/env python3
"""Read-only inventory of literal map-init CreateUnit calls; not a safety test."""
import argparse, hashlib, math, re
from pathlib import Path
EXPECTED='57330f4cd310e5363391c38bf3193f6c18d42525b6853187b41896ca4aa20efe'
FUNCTIONS={'CreateUnitsForPlayer8':'8', 'CreateBuildingsForPlayer11':'11',
           'CreateNeutralPassiveBuildings':'neutral-passive', 'CreateNeutralPassive':'neutral-passive'}
PATTERN=re.compile(r"CreateUnit\(\s*p\s*,\s*'([^']{4})'\s*,\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*,")
def inventory(text):
    units=[]
    for fn,owner in FUNCTIONS.items():
        parts=re.findall(r'^function '+fn+r' takes nothing returns nothing\s*$(.*?)^endfunction',text,re.M|re.S)
        if len(parts)!=1: raise ValueError('expected one function: '+fn)
        body=parts[0]
        expected = {'8':'Player(8)', '11':'Player(11)', 'neutral-passive':'Player(PLAYER_NEUTRAL_PASSIVE)'}[owner]
        if not re.search(r'local\s+player\s+p\s*=\s*'+re.escape(expected) , body): raise ValueError('unexpected owner in '+fn)
        found=PATTERN.findall(body)
        if len(found)!=len(re.findall(r'\bCreateUnit\s*\(',body)): raise ValueError('unsupported CreateUnit in '+fn)
        units.extend((owner,code,float(x),float(y)) for code,x,y in found)
    return units

def distances(units,x,y):
    return sorted((math.hypot(ux-x,uy-y),owner,code,ux,uy) for owner,code,ux,uy in units)
def main():
    p=argparse.ArgumentParser(); p.add_argument('jass'); p.add_argument('x',type=float); p.add_argument('y',type=float); a=p.parse_args()
    raw=Path(a.jass).read_bytes()
    if hashlib.sha256(raw).hexdigest()!=EXPECTED: raise SystemExit('unexpected JASS SHA; no scan')
    units=inventory(raw.decode('utf8').replace('\r\n','\n'))
    print('STATIC init literals only; not a safety clearance')
    print('count',len(units),'site',a.x,a.y)
    for dist,owner,code,x,y in distances(units,a.x,a.y)[:8]: print(f'{dist:.1f} owner={owner} type={code} x={x:.1f} y={y:.1f}')
    print('zcso:')
    for dist,owner,code,x,y in distances([u for u in units if u[1]=='zcso'],a.x,a.y): print(f'{dist:.1f} owner={owner} x={x:.1f} y={y:.1f}')
if __name__=='__main__': main()
