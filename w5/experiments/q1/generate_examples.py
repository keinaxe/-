"""Create synthetic Q1 transcripts only; never represents a game session."""
import argparse
from pathlib import Path
from test_classify_q1 import fixture

def save(path, records):
    path.write_text('# SYNTHETIC: NOT GAME OUTPUT\n'+'\n'.join(records)+'\n',encoding='utf-8')

def main():
    p=argparse.ArgumentParser();p.add_argument('directory');args=p.parse_args()
    dest=Path(args.directory);dest.mkdir(parents=True,exist_ok=True)
    a=fixture();save(dest/'control.txt',a)
    b=fixture();i=b.index('Q1|G|0|1|0|0|0|0|0|0|0|0');b[i]='Q1|G|0|1|0|0|0|0|0|0|1|0';save(dest/'null_a.txt',b)
    b=fixture();i=b.index('Q1|G|1|1|0|0|0|0|0|0|0|0');b[i]='Q1|G|1|1|0|0|0|0|0|0|0|1';save(dest/'null_b.txt',b)
    b=fixture();i=b.index('Q1|G|6|3|0|0|0|0|0|0|0|0|0|0');b[i]='Q1|G|6|3|0|0|0|0|1|0|0|0|0|0';save(dest/'overflow.txt',b)
    b=fixture();i=next(i for i,x in enumerate(b) if x.startswith('Q1|S|'));b[i]='Q1|S|1|0|1|1|1|1|3|3|8|4|0|1|0';save(dest/'timeout.txt',b)
    b=fixture();b.remove('Q1|E|0|3|0|-1|-1|1.00');save(dest/'missing.txt',b)
    save(dest/'bad-index.txt',['Q1|G|8|0|1|1|1|1|1'])
    save(dest/'bad-fields.txt',['Q1|S|1|0'])
    print(f'Generated 8 SYNTHETIC files in {dest}')

if __name__=='__main__':main()
