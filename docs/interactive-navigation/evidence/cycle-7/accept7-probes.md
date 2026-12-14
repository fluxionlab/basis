# 第 7 圈独立验收探针

在仓内干净克隆 `aa7dc05` 上使用本轮普通 article 归档和 [N3 复跑命令](run.md)生成的记录。按下列顺序在仓库根执行。为便于复跑，代码块内给出原探针，后接实际输出。产品文件保持原样，所有变异只写入 `_build` 下的临时副本。

## 提交与发布之间的交错

将第一段保存为 `_build/accept7-probe.sh`，运行 `bash _build/accept7-probe.sh`。以实际 C11 入口同时控制原生编辑、提交和反馈，复用测试归档的测量和释放回调。先合批编辑 key 3、重排及滚动。详情与抽屉各确认一次关闭，分别选择直接接受、拒收一次和拒收两次，另分为有无原生新编辑两种情况。

每次尝试关闭都在 apply 中校验跳号、重号、代数、目标、非法进度及越界边缘。接着送入连续四次旧事务事件。可选编辑保留选区，把首字改为「好」。抽屉关闭后的反馈回调立即通过已发布的详情开始新事务并推进一半，确认旧事务不能影响它。逐次核对输入和基准序号、拒收重试、确认卸载、原控件与作用域、焦点、文本、选区、首可见行、反馈次数及销毁退役。第一次尝试直接包含改名后的测试 main，触发非 void 函数无返回值的编译错误，未执行探针。只取测量和释放部分后按原 C11 编译选项执行下列 12 例。

```bash
#!/usr/bin/env bash
# Test callback ordering on the actual article archive, including calls made
# before apply returns and after publication from the haptic callback.
set -euo pipefail
out=$(mktemp -d "$PWD/_build/accept7.XXXXXX")
export TMPDIR="$out"
sed -e '/^#include "navigation_journey.h"/d' -e '/^static int32_t first;/d' -e '/^static int apply(/,$d' platforms/shared/article_roundtrip.c > "$out/support.h"
cat > "$out/probe.c" <<'END'
#include "support.h"

static int refused, attempts, calls, pulses, injected, variant, with_drawer;
static int send_at(BasisHost *h, int page, EditorEvent op, int tx, double progress, uint32_t seq) {
    return editor_back_at(h, h->instance, h->generation, page, op, tx, progress, seq);
}
static void terminals(BasisHost *h, int page, int tx) {
    uint32_t seq = h->sequence;
    assert(!send_at(h,page,EDITOR_BACKCANCEL,tx,0,seq));
    assert(!send_at(h,page,EDITOR_BACKCANCEL,tx,0,seq+2));
    assert(!send_at(h,page,EDITOR_BACKPROGRESS,tx,INFINITY,seq+1));
    assert(!send_at(h,page,EDITOR_BACKPROGRESS,tx,NAN,seq+1));
    assert(!send_at(h,page,EDITOR_BACKPROGRESS,tx,1.0000000000000002,seq+1));
    assert(!send_at(h,page,EDITOR_BACKPROGRESS,tx,-0.0000000000000001,seq+1));
    assert(!send_at(h,page,EDITOR_BACKPROGRESS,0,1,seq+1));
    assert(!send_at(h,page,EDITOR_BACKCOMMIT,tx,1,seq+1));
    assert(!editor_back_at(h,h->instance+1,h->generation,page,EDITOR_BACKCOMMIT,tx,0,seq+1));
    assert(!editor_back_at(h,h->instance,h->generation+1,page,EDITOR_BACKCOMMIT,tx,0,seq+1));
    assert(h->sequence == seq);
    assert(send_at(h,page,EDITOR_BACKSTART,tx,0,seq+1));
    assert(!send_at(h,page,EDITOR_BACKCOMMIT,tx,0,seq+1));
    assert(send_at(h,page,EDITOR_BACKPROGRESS,tx,1,seq+2));
    assert(send_at(h,page,EDITOR_BACKCANCEL,tx,0,seq+3));
    assert(send_at(h,page,EDITOR_BACKCOMMIT,tx,0,seq+4));
    assert(h->sequence == seq+4);
}
static int applying(void *context, const EditorBatch *batch) {
    BasisHost *h = context;
    assert(++calls == 1);
    if (injected) {
        assert(batch->navigation.changed && batch->navigation.page == with_drawer &&
               !batch->navigation.drawer && !basis_tick(h));
        assert(h->navigation.transaction == 10 && h->navigation.progress == 0.75);
        assert(!send_at(h,with_drawer ? 1 : 2, EDITOR_BACKSTART,11,0,h->sequence+1));
        terminals(h,1+with_drawer,10);
        if (variant && attempts == 0) {
            EditorValue edit = {3,1,3,-1,-1,1,4,{0x597d,0xd83d,0xde42,0x6587}};
            assert(editor_send(h,h->generation,h->editors.rows[3].tag,EDITOR_SNAPSHOT,&edit,0));
        }
        if (attempts++ < refused) return 0;
        injected = 0;
    }
    return 1;
}
static void after_publish(void *context) {
    BasisHost *h = context;
    assert(!basis_tick(h));
    if (++pulses == 1 && with_drawer) {
        assert(h->navigation.page == 1 && !h->navigation.drawer && !h->navigation.transaction);
        assert(!send_at(h,2,EDITOR_BACKCOMMIT,10,0,h->sequence+1));
        assert(send_at(h,1,EDITOR_BACKSTART,11,0,h->sequence+1));
        assert(send_at(h,1,EDITOR_BACKPROGRESS,11,0.5,h->sequence+1));
    } else {
        assert(!h->navigation.page);
        assert(!send_at(h,1,EDITOR_BACKSTART,12,0,h->sequence+1));
    }
}
static void frame(BasisHost *h, int ok, int submits) {
    calls = 0;
    assert(basis_tick(h)==ok);
    assert(calls == submits && h->sequence == (uint32_t)basis_stat(h->instance,BASIS_INPUTS));
    assert(h->base == (uint32_t)basis_stat(h->instance,BASIS_COMMITS));
}
static void single(void) {
    BasisHost state = {.context=&state,.measure=no_plain,.rich=measure,.release=release,
                       .apply_editors=applying,.feedback=after_publish};
    BasisHost *h = &state;
    attempts = pulses = injected = measured = retired = 0;
    assert(basis_open(h,390,844,2) && basis_editor_viewport(h,390,844,2,0,47,0,34,0));
    frame(h,1,1);
    int tag = h->editors.rows[2].tag;
    EditorValue edit = {2,1,3,-1,-1,1,4,{0x4e2d,0xd83d,0xde42,0x6587}};
    assert(editor_send(h,h->generation,tag,EDITOR_SNAPSHOT,&edit,0));
    assert(editor_send(h,h->generation,tag,EDITOR_MOVE,NULL,3));
    assert(editor_scroll(h,h->generation,48));
    frame(h,1,1);
    int instance = h->instance, scopes = basis_stat(instance,BASIS_SCOPES);
    int row = EDITOR_ROW+3*EDITOR_STRIDE;
    int owner = basis_stat(instance,row+EDITOR_SCOPE_INDEX);
    assert(editor_send(h,h->generation,0,EDITOR_ACTIVATE,NULL,0));
    frame(h,1,1);
    if (with_drawer) {
        assert(send_at(h,1,EDITOR_OPENDRAWER,0,0,h->sequence+1));
        frame(h,1,1);
    }
    int page = 1+with_drawer;
    assert(send_at(h,page,EDITOR_BACKSTART,10,0,h->sequence+1));
    assert(send_at(h,page,EDITOR_BACKPROGRESS,10,0.75,h->sequence+1));
    frame(h,1,1);
    unsigned base=h->base;
    assert(send_at(h,page,EDITOR_BACKCOMMIT,10,0,h->sequence+1));
    injected=1;
    for (int n=0; n<refused; ++n) {
        frame(h,0,1);
        assert(!pulses && h->base == base && basis_stat(instance,BASIS_SCOPES) == scopes+page);
        assert(basis_stat(instance,EDITOR_CLOSES)==0 && basis_stat(instance,EDITOR_RETRY)==1);
        assert(basis_stat(instance,EDITOR_TRANSACTION)==10 && basis_stat(instance,EDITOR_PAGE)==page);
        assert(basis_stat(instance,BASIS_QUEUED)==4+(n==0 && variant));
    }
    frame(h,1,1);
    assert(h->base==base+1 && pulses==1 && basis_stat(instance,EDITOR_CLOSES)==1);
    assert(basis_stat(instance,BASIS_QUEUED)==4+2*with_drawer+(refused==0 && variant));
    frame(h,1,with_drawer);
    if (with_drawer) {
        assert(h->navigation.page==1 && !h->navigation.drawer && h->navigation.transaction==11);
        assert(h->navigation.progress==0.5 && pulses==1);
        assert(send_at(h,1,EDITOR_BACKCOMMIT,11,0,h->sequence+1));
        frame(h,1,1);
    }
    frame(h,1,0);
    assert(basis_stat(instance,EDITOR_PAGE_DISPOSALS)==page && pulses==page);
    assert(basis_stat(instance,BASIS_SCOPES)==scopes && !basis_stat(instance,BASIS_QUEUED));
    assert(h->editors.rows[3].tag==tag && owner==basis_stat(instance,row+EDITOR_SCOPE_INDEX));
    assert(basis_stat(instance,row+EDITOR_VERSION)==2+variant);
    assert(basis_stat(instance,row+EDITOR_TEXT)==(variant ? 0x597d : 0x4e2d));
    assert(basis_stat(instance,row+EDITOR_START)==1 && basis_stat(instance,row+EDITOR_END)==3);
    assert(basis_stat(instance,row+EDITOR_FOCUSED) && basis_stat(instance,EDITOR_FIRST)==2);
    assert(basis_close(h) && measured==retired && basis_stat(instance,BASIS_SCOPES)==-1);
    printf("page=%d refusals=%d nativeEdit=%d pulses=%d retired=%d clean=1\n",page,refused,variant,pulses,retired);
}
int main(void) {
    for (with_drawer=0;with_drawer<=1;++with_drawer)
        for (refused=0;refused<=2;++refused)
            for (variant=0;variant<=1;++variant) single();
}
END
clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum -DBASIS_ROOT=3 \
    -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared -I"$out" \
    -fwrapv -fno-strict-aliasing -ffp-contract=off platforms/shared/{basis,editor}.c \
    "$out/probe.c" _build/hosts/article/button_native.a -lm -o "$out/probe"
"$out/probe"
```

```text
page=1 refusals=0 nativeEdit=0 pulses=1 retired=2 clean=1
page=1 refusals=0 nativeEdit=1 pulses=1 retired=2 clean=1
page=1 refusals=1 nativeEdit=0 pulses=1 retired=2 clean=1
page=1 refusals=1 nativeEdit=1 pulses=1 retired=2 clean=1
page=1 refusals=2 nativeEdit=0 pulses=1 retired=2 clean=1
page=1 refusals=2 nativeEdit=1 pulses=1 retired=2 clean=1
page=2 refusals=0 nativeEdit=0 pulses=2 retired=2 clean=1
page=2 refusals=0 nativeEdit=1 pulses=2 retired=2 clean=1
page=2 refusals=1 nativeEdit=0 pulses=2 retired=2 clean=1
page=2 refusals=1 nativeEdit=1 pulses=2 retired=2 clean=1
page=2 refusals=2 nativeEdit=0 pulses=2 retired=2 clean=1
page=2 refusals=2 nativeEdit=1 pulses=2 retired=2 clean=1
```

再将下段保存为 `_build/check-probe.sh` 并运行 `bash _build/check-probe.sh`。依次允许跳号、把多次复制计为一次、重复调用反馈。三个故障各自在目标检查失败，恢复后 12 例均通过。

```bash
#!/usr/bin/env bash
set -eu
run=$(mktemp -d "$PWD/_build/accept7-negative.XXXXXX")
mkdir -p "$run/platforms" "$run/_build/hosts/article"
cp -R platforms/shared "$run/platforms/"
cp _build/hosts/article/button_native.a "$run/_build/hosts/article/"
cp _build/accept7-probe.sh "$run/"
ln -s "$PWD/src" "$run/src"
ln -s "$PWD/scripts" "$run/scripts"
cd "$run"
cp platforms/shared/basis.c original.c
for case_id in skipped copied feedback; do
    case $case_id in
      skipped) sed 's/sequence \&\& sequence != host->sequence + 1/sequence \&\& sequence <= host->sequence/' original.c > platforms/shared/basis.c;;
      copied) sed 's/if (p->deferred) ++copied;/if (p->deferred) copied = 1;/' original.c > platforms/shared/basis.c;;
      feedback) sed 's/running->feedback(context);/{running->feedback(context); running->feedback(context);}/' original.c > platforms/shared/basis.c;;
    esac
    rc=0; bash accept7-probe.sh > "$case_id.log" 2>&1 || rc=$?
    test "$rc" -ne 0
    echo "$case_id exit=$rc"
    grep 'Assertion failed: ' "$case_id.log"
done
cp original.c platforms/shared/basis.c
bash accept7-probe.sh > control.log
test "$(grep -c 'clean=1' control.log)" -eq 12
echo 'restored control cases=12'
```

```text
skipped exit=134
Assertion failed: (!send_at(h,page,EDITOR_BACKCANCEL,tx,0,seq+2)), function terminals, file probe.c, line 10.
copied exit=134
Assertion failed: (basis_tick(h)==ok), function frame, file probe.c, line 60.
feedback exit=134
Assertion failed: (h->base==base+1 && pulses==1 && basis_stat(instance,EDITOR_CLOSES)==1), function single, file probe.c, line 101.
restored control cases=12
```

## 五路逐帧和记录扰动

在 `audit.py` 提取三后端记录后，将下段保存为 `_build/accept7-records.py`，运行 `python3 _build/accept7-records.py`。按冻结操作本身核对步间关系。两种能力各 29 帧加一次退出，共 300 条 N3 观测。分别交换两次非法输入、重复一行、让迟到的确认占用序号、在拒收期增加反馈、漏掉一次退役，五路共 25 项。判定器以预期错误拒绝，恢复后接受。

```python
"""Independent N3 per-frame check, then wrong order, teardown and misuse of sequence."""
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
modes = [(mode, 'moon', Path('_build/n3-'+mode+'.txt')) for mode in ('native','js','wasm-gc')]
modes.extend((mode, mode, Path('_build/hosts/article/'+file+'.txt'))
             for mode,file in (('c11','roundtrip'),('ios','ios')))
for mode,kind,path in modes:
    original=path.read_text().splitlines()
    rows=[line for line in original if line.startswith('N3 ')]
    assert len(rows)==60
    for cap in (0,1):
        frames=[dict((k,[int(n) for n in v.split(',')]) for k,v in
                     (token.split('=') for token in r.split()[2:])) for r in rows[cap*30:(cap+1)*30]]
        first=frames[0]
        for i,f in enumerate(frames):
            assert f['cap']==[cap]
            if i==29:
                assert f==dict(cap=[cap],feedback=[2*cap],retired=[2],clean=[1])
                continue
            assert f['step']==[i] and f['calls'][0] in (0,1)
            assert f['feedback'][0]==cap*((i>=23)+(i>=27))
            assert f['edit'][1:7]==first['edit'][1:7] and f['edit'][1]==3
            if i>=2:
                assert f['edit'][7:]==[2,1,3,-1,-1,1,4,0x4e2d,0xd83d,0xde42,0x6587]
            if i>=4:
                assert f['anchor']==[2,0] and f['offset']==[48] and f['edit'][0]==144
                assert f['work'][2:8]==frames[4]['work'][2:8]
                assert f['native'][0:3]==frames[4]['native'][0:3]
                assert f['work'][11]==frames[4]['work'][11]+(5<=i<27)+(6<=i<23)
            if i>0:
                w=f['work']
                prev=frames[i-1]['work']
                assert w[10]-prev[10]==f['calls'][0]-(i==22)
                assert w[16]==w[23]==int(i==22)
                if i in (11,12,13,14,15,24,28):
                    assert w==prev
                if i>=5:
                    assert w[8]-prev[8]==f['calls'][0]
                    assert w[9]-prev[9]==f['calls'][0]*64+8*(i==5)
            if 5<=i<27:
                assert f['work'][51:53]==frames[5]['work'][51:53]
            if 6<=i<23:
                assert f['work'][57:]==frames[6]['work'][57:]
        assert frames[21]['page']==frames[22]['page']==[1,2,75,0,4]
        assert frames[21]['drawer']==frames[22]['drawer']==[2,240]
        assert frames[23]['page']==[1,0,0,0,4]
        assert frames[23]['drawer']==[0,0]
        assert frames[25]['work'][10]==frames[24]['work'][10]
        assert frames[26]['page']==[1,4,50,195,4]
        assert frames[27]['page']==frames[28]['page']==[0,0,0,0,0]
    print(mode,'frames=58 exits=2 passed')
    with TemporaryDirectory(dir='_build') as tmp:
        trial=Path(tmp)/'trial.txt'
        for what, step, diag in [('order',14,'wrong edit presentation'), ('duplicate',8,'missing or extra edit record'),
                                 ('input',24,'wrong edit lifecycle'), ('feedback',22,'wrong edit presentation'),
                                 ('exit',29,'wrong edit exit')]:
            mutated=original[:]
            at=mutated.index(rows[step])
            if what=='order': mutated[at],mutated[at+1]=mutated[at+1],mutated[at]
            if what=='duplicate': mutated.insert(at,rows[step])
            if what=='input': mutated[at]=mutated[at].replace('work=1,18,','work=1,19,')
            if what=='feedback': mutated[at]=mutated[at].replace('feedback=0','feedback=1')
            if what=='exit': mutated[at]=mutated[at].replace('retired=2','retired=1')
            assert mutated!=original
            trial.write_text('\n'.join(mutated)+'\n')
            result=subprocess.run(['python3','scripts/check-navigation.py',kind,trial],text=True,capture_output=True)
            assert result.returncode==1 and diag in result.stderr, result
            print(mode,what,'rejected',diag)
        subprocess.run(['python3','scripts/check-navigation.py',kind,path],check=True,stdout=subprocess.DEVNULL)
        print(mode,'restored pass')
```

```text
native frames=58 exits=2 passed
native order rejected wrong edit presentation
native duplicate rejected missing or extra edit record
native input rejected wrong edit lifecycle
native feedback rejected wrong edit presentation
native exit rejected wrong edit exit
native restored pass
js frames=58 exits=2 passed
js order rejected wrong edit presentation
js duplicate rejected missing or extra edit record
js input rejected wrong edit lifecycle
js feedback rejected wrong edit presentation
js exit rejected wrong edit exit
js restored pass
wasm-gc frames=58 exits=2 passed
wasm-gc order rejected wrong edit presentation
wasm-gc duplicate rejected missing or extra edit record
wasm-gc input rejected wrong edit lifecycle
wasm-gc feedback rejected wrong edit presentation
wasm-gc exit rejected wrong edit exit
wasm-gc restored pass
c11 frames=58 exits=2 passed
c11 order rejected wrong edit presentation
c11 duplicate rejected missing or extra edit record
c11 input rejected wrong edit lifecycle
c11 feedback rejected wrong edit presentation
c11 exit rejected wrong edit exit
c11 restored pass
ios frames=58 exits=2 passed
ios order rejected wrong edit presentation
ios duplicate rejected missing or extra edit record
ios input rejected wrong edit lifecycle
ios feedback rejected wrong edit presentation
ios exit rejected wrong edit exit
ios restored pass
```
