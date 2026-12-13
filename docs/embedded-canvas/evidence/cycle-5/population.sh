#!/usr/bin/env bash
# Source declaration, compiled switch table and symbols after normal host CI.
set -euo pipefail
deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
export PATH="$deps/jdk/Contents/Home/bin:$PATH"
export BASIS_JAVA_DEPS="$deps"
python3 - <<'PY'
from pathlib import Path
import re, subprocess,os
def dump(cp,flag,name):
    return subprocess.check_output(['javap',flag,'-p','-cp',cp,name],text=True)
sdk=dump(os.environ['BASIS_JAVA_DEPS']+'/api35.jar','-constants','android.view.MotionEvent')
constants={k:int(v) for k,v in re.findall(r' int ACTION_([A-Z_]+) = (\d+);',sdk)}
app='_build/chart-java/main'
prefix='lab.fluxion.basis.'
chart=dump(app,'-c',prefix+'Chart')
host=dump(app,'-c',prefix+'CounterActivity$Host')
touch=chart.split('public boolean onTouchEvent(')[1].split('int contacts()')[0]
route=chart.split('private boolean route(')[1].split('public boolean onTouchEvent(')[0]
action=host.split('int boardAction(')[1].split('boolean applyCanvas(')[0]
table=touch.split('switch')[1].split('}')[0]
jump=dict(re.findall(r'\s+(\d+|default): (\d+)',table))
observed={int(k) for k,v in jump.items() if v!=jump['default']}
names=['DOWN','UP','MOVE','CANCEL','POINTER_DOWN','POINTER_UP']
expected={constants[k] for k in names}
assert observed==expected=={0,1,2,3,5,6}
print('SDK 35 / non-default action branches:',[(name,constants[name],jump[str(constants[name])]) for name in names])
assert 'image:' not in route+touch
assert 'chartInput:' in route and 'requestDisallowInterceptTouchEvent:' in route
assert 'chartInput:' in action and 'image:' in action
print(action.rstrip(),route.rstrip(),touch.rstrip(),sep='\n')
for sdk in ['iphoneos','iphonesimulator']:
    binary='_build/hosts/DerivedData/Build/Products/Release-'+sdk+'/Basis.app/Basis'
    symbols=subprocess.check_output(['nm','-j',binary],text=True).splitlines()
    callbacks=[s for s in symbols if s.startswith('-[Chart touches')]
    assert sorted(callbacks)==sorted(f'-[Chart touches{k}:withEvent:]' for k in ['Began','Moved','Ended','Cancelled'])
    for name in ['-[Chart discardBacking]','-[Chart detach]','-[CounterController loseBoard]']:
        assert symbols.count(name)==1
    print(sdk,callbacks,'+ discardBacking / detach / loseBoard')
PY
