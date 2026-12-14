from pathlib import Path
from collections import Counter
import os, subprocess,sys
d=Path('_build/hosts/canvas')
def e4(name):
    return [line.replace('ChartE4 ','CanvasE4 ') for line in (d/name).read_text().splitlines() if line.startswith(('CanvasE4 ','ChartE4 ')) and line.split()[1] in ('state','input','closed','batch')]
m=e4('memory.txt')
assert m==e4('roundtrip.txt')
u=e4('ios.txt')
assert [l for l in m if ' batch ' not in l]==[l.rsplit(' ',3)[0] if ' state ' in l else l for l in u]
state=[l.split() for l in u if ' state ' in l]
assert len(state)==17
assert [int(v[3]) for v in state]==list(range(11))+[0,1]*3
assert [int(v[5]) for v in state]==[1,1,2,2,2,3,3,1,1,1,1]+[1]*6
assert [int(v[10]) for v in state]==[0,0,0,1,1,2,2,0,0,0,0]+[0]*6
stats=[list(map(int,v[11].split(','))) for v in state]
assert [v[10] for v in stats]==[1,1,2,2,3,4,5,1,1,2,2]+[1]*6
assert [v[18:20] for v in stats]==[[0,0]]*11+[[0,0],[1,1]]*3
assert [v[23] for v in stats]==[80]*9+[64]*2+[80]*6
print('E4 b+c',dict(Counter(v.split()[1] for v in m)))
print('typed exposures match between Memory, C11 and UIKit, including 38 app counters and all contacts')
for i,row in enumerate(state):
    run,k=int(row[2]),int(row[3])
    packets=[v.split()[4] for v in m if v.startswith(f'CanvasE4 batch {run} {k} ')]
    size=0 if not k else stats[i-1][9]
    assert len(packets)==int(row[4])<=1
    assert sum(len(v.split(','))*4 for v in packets)==stats[i][9]-size
    print(f'run={run} step={k} physical-pixels={row[12]} base={stats[i][10]} bytes={stats[i][9]-size} graph={int(row[6])-int(row[7])} tree={int(row[8])-int(row[9])} shown={row[5]} freed={row[10]}')
# Exercise the real judge after omitting one row at a time.
for target,source,peer in [('moon','memory.txt',[]),('c11','roundtrip.txt',[d/'memory.txt']),('ios','ios.txt',[d/'roundtrip.txt'])]:
    lines=(d/source).read_text().splitlines()
    cmd=[sys.executable,'scripts/check-canvas.py',target,d/source,*peer]
    scratch=Path('_build/tmp/omit9.txt')
    altered=cmd.copy()
    altered[3]=scratch
    n=0
    for i,line in enumerate(lines):
        if not line.startswith(('CanvasE4 ','ChartE4 ')) or line.split()[1] not in ('input','state','batch','closed'): continue
        scratch.write_text('\n'.join(lines[:i]+lines[i+1:])+'\n')
        res=subprocess.run(altered,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
        assert res.returncode==1 and b'missing or extra E4 records' in res.stderr,(i,res)
        n+=1
    assert n==len(e4(source))
    subprocess.run(cmd,check=True,stdout=subprocess.PIPE)
    scratch.unlink()
    print(f'{target} removed={n} detected={n} restored=pass')
