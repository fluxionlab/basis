"""Run from a completed editor replay build, with moon on PATH."""
from pathlib import Path
from statistics import median
from subprocess import check_output, run
from time import monotonic
import re
import tempfile

with tempfile.TemporaryDirectory(dir='_build') as directory:
    log = Path(directory) / 'replay.txt'
    checker = ['python3', 'scripts/check-adaptive.py']
    sources = {'moon': check_output(['moon','test','--target','native','./src/app/adaptive_wbtest.mbt','-v'],text=True),
               'c11': Path('_build/hosts/editor/roundtrip.txt').read_text(),
               'ios': Path('_build/hosts/editor/ios.txt').read_text()}
    for source, original in sources.items():
        print('Checking', source, flush=True)
        command = checker + [source,str(log)]
        faults = [
            (r'^(Adaptive A3 step=0 .*?)rows=16',r'\1rows=15','unexpected A3 frame'),
            (r'^(Adaptive A3 step=1 .*?)calls=1',r'\1calls=2','unexpected A3 frame'),
            (r'^(Adaptive A3 step=2 .*?)scale=1250',r'\1scale=1000','unexpected A3 frame'),
            (r'^(Adaptive A3 step=5 .*?)pool=6,4,2',r'\1pool=7,5,2','unexpected A3 frame'),
            (r'^Adaptive A3 clean=1','Adaptive A3 clean=0','incomplete A3'),
            (r'^(Adaptive A3 step=5 .*?)native=\S+',r'\1native=0,77,0','work')]
        if source=='moon':
            faults += [(r'^(A3 baseline step=2 .*?)cold=4',r'\1cold=3','wrong A3 validation or baseline')]
        if source=='ios':
            faults += [(r'^(A3 fonts base=)20[.]000',r'\g<1>18.000','wrong A3 style'),
                       (r'^(A3 system category=\S+ size=)[0-9.]+',r'\g<1>16.000','wrong system size')]
        for index,(pattern,change,reason) in enumerate(faults):
            modified,n=re.subn(pattern,change,original,count=1,flags=re.MULTILINE)
            assert n==1
            log.write_text(modified)
            result=run(command,text=True,capture_output=True)
            assert result.returncode==1 and reason in result.stderr, result.stderr
            print(f'{index+1} rejected: {result.stderr.strip()[:160]}')
        log.write_text(original)
        seconds=[]
        for _ in range(5):
            start=monotonic()
            result=check_output(command,text=True)
            seconds.append(monotonic()-start)
        print(result.splitlines()[-1], 'median', round(median(seconds),3),'s',flush=True)
