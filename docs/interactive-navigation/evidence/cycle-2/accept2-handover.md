# c2 独立复测换代

在仓内干净克隆 `be20ec3` 按 [S1 说明](../cycle-1/run.md) 构建。另在同一提交的临时副本运行白盒探针。复跑 [c1 原探针](../cycle-1/accept1-recovery.md) 的两个 Bash 代码块。三后端和普通 C11 各 11/11，无失败。以下保留 C11 全部输出和 MoonBit 三路退出结果。

```text
scenario=0 first=1 retry=1 page=1 owner_same=1 closes=0 disposals=0 new_start=1 clean=1
scenario=1 first=1 retry=1 page=1 owner_same=1 closes=0 disposals=0 new_start=1 clean=1
scenario=2 first=1 retry=1 page=1 owner_same=1 closes=0 disposals=0 new_start=1 clean=1
scenario=3 first=1 retry=1 page=1 owner_same=1 closes=0 disposals=0 new_start=1 clean=1
scenario=4 first=1 retry=1 page=1 owner_same=1 closes=0 disposals=0 new_start=1 clean=1
scenario=5 first=1 retry=1 page=1 owner_same=1 closes=0 disposals=0 new_start=1 clean=1
scenario=6 first=1 retry=1 page=1 owner_same=1 closes=0 disposals=0 new_start=1 clean=1
scenario=7 first=1 retry=1 page=1 owner_same=1 closes=0 disposals=0 new_start=1 clean=1
scenario=8 first=1 retry=1 page=1 owner_same=1 closes=0 disposals=0 new_start=1 clean=1
scenario=9 first=1 retry=1 page=1 owner_same=1 closes=0 disposals=0 new_start=1 clean=1
scenario=10 first=1 retry=1 page=1 owner_same=1 closes=0 disposals=0 new_start=1 clean=1
failures=0
native exit=0
js exit=0
wasm-gc exit=0
```

## 交错抽查

另从 `EditorEvent` 四个返回变体取开始、开始后进度、取消或提交四种前缀。在已确认详情的调色帧提交回调内发事务 9，在开始后插入编辑“中🙂文”与 UTF-16 选区 [1,3]。旧提交取拒收或接受，接着换代两次，中间宿主分别拒首帧、无帧或接受首帧。共 4 × 2 × 3 种。最终宿主应收到编辑，详情和原有作用域继续存在，能用事务 1 开始和关闭，只有一次卸载和一次反馈。旧回调无效，根销毁清理成功。下列为独立抽查，未计入固定 N1 的 43 条。

```text
native deferred handover passed=24 failed=0
js deferred handover passed=24 failed=0
wasm-gc deferred handover passed=24 failed=0
c deferred handover passed=24 failed=0 measured=128 retired=128
```

## 复跑命令

C11 用上述原探针生成的 `_build/recovery_fixture.h`，普通 article 归档及对象取自同轮门禁。仅在测试副本中追加白盒探针。

```bash
set -e
export TMPDIR="$PWD/_build/tmp"
cat > _build/check-deferred.c <<'END_C'
#include "recovery_fixture.h"

typedef struct {
  BasisHost host;
  int op, injected, pulses, accepted;
} Probe;

static void feedback(void *ctx) {
  ((Probe *)ctx)->pulses++;
}

static int send_back(BasisHost *h, int op, int tx) {
  return editor_back(h,h->instance,h->generation,1,(EditorEvent)op,tx,
                     op==EDITOR_BACKPROGRESS ? .5 : 0);
}

static int apply_copy(void *ctx, const EditorBatch *batch) {
  Probe *p = ctx;
  BasisHost *h = &p->host;
  if (p->op) {
    assert(!p->injected++);
    assert(send_back(h,EDITOR_BACKSTART,9));
    EditorValue edit = {1,1,3,-1,-1,1,4,{0x4e2d,0xd83d,0xde42,0x6587}};
    assert(editor_send(h,h->generation,h->editors.rows[0].tag,EDITOR_SNAPSHOT,&edit,0));
    if (p->op != EDITOR_BACKSTART) assert(send_back(h,p->op,9));
  }
  if (!h->base && batch->navigation.page) {
    const EditorValue *v = &batch->changes[0].value;
    assert(batch->changes[0].has_value && v->version==1 && v->focused==1);
    assert(v->units==4 && v->text[1]==0xd83d && v->text[2]==0xde42);
    assert(v->start==1 && v->end==3 && !batch->navigation.progress && !batch->navigation.transaction);
  }
  return p->accepted;
}

int main(void) {
  int count=0;
  for (int op=EDITOR_BACKSTART; op<=EDITOR_BACKCOMMIT; ++op)
  for (int old=0; old<=1; ++old)
  for (int mid=-1; mid<=1; ++mid) {
    Probe a={.host={.measure=no_plain,.rich=measure,.release=release,.apply_editors=apply_copy,
                    .feedback=feedback},.accepted=1}, b=a, c=a;
    a.host.context=&a; b.host.context=&b; c.host.context=&c;
    BasisHost *h=&a.host;
    assert(basis_open(h,390,844,2) && basis_tick(h));
    assert(editor_send(h,h->generation,0,EDITOR_ACTIVATE,NULL,0) && basis_tick(h));
    const int instance=h->instance;
    const int idx=basis_stat(instance,EDITOR_PAGE_SCOPE_INDEX);
    const int gen=basis_stat(instance,EDITOR_PAGE_SCOPE_GEN);
    a.op=op; a.accepted=old;
    assert(editor_send(h,h->generation,0,EDITOR_ACCENT,NULL,0));
    assert(basis_tick(h)==old && a.injected==1);
    assert(basis_replace(h,&b.host,390,844,2));
    assert(!send_back(h,EDITOR_BACKCOMMIT,9));
    b.accepted=mid>0;
    if (mid) assert(basis_tick(&b.host)==b.accepted);
    assert(basis_replace(&b.host,&c.host,390,844,2));
    h=&c.host;
    assert(basis_tick(h) && basis_tick(h) && h->base==1 && h->navigation.page==1);
    assert(idx==basis_stat(instance,EDITOR_PAGE_SCOPE_INDEX));
    assert(gen==basis_stat(instance,EDITOR_PAGE_SCOPE_GEN));
    assert(basis_stat(instance,EDITOR_PAGE_DISPOSALS)==0);
    assert(send_back(h,EDITOR_BACKSTART,1) && basis_tick(h) && h->navigation.transaction==1);
    assert(send_back(h,EDITOR_BACKCOMMIT,1) && basis_tick(h) && !h->navigation.page);
    assert(!a.pulses && !b.pulses && c.pulses==1 && basis_stat(instance,EDITOR_CLOSES)==1);
    assert(basis_stat(instance,EDITOR_PAGE_DISPOSALS)==1 && basis_close(h) && retired==measured);
    ++count;
  }
  printf("deferred handover passed=%d failed=0 measured=%d retired=%d\n",count,measured,retired);
}
END_C
clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared -I_build/hosts -fwrapv -fno-strict-aliasing -ffp-contract=off _build/check-deferred.c _build/hosts/article/{basis.o,editor.o,button_native.a} -lm -o _build/check-deferred
_build/check-deferred
cat > src/app/deferred_wbtest.mbt <<'END_MBT'
///|
test "deferred handover" {
  let mut count = 0
  for op in 16..<20 {
    for old in [false, true] {
      for middle in [-1, 0, 1] {
        let app = mount(article, 17, 390, 844, 2).unwrap()
        let a = Memory::new(app, (_, _) => (64, 24, 16), haptics=true)
        assert_true(a.tick() && a.edit(Activate) && a.tick())
        let original = a.preview()
        let owner = app.editors.unwrap().navigation.detail.unwrap().owner
        let snapshot : Editing = { version: 1, text: "中🙂文", start: 1, end: 3, marked_start: -1, marked_end: -1, focused: true }
        let tag = a.editor_at(0).unwrap().tag
        assert_true(a.edit(Accent))
        let copied = Ref(false)
        let ok = app.flush(a, bytes => a.apply(bytes, accept=() => {
          copied.val = a.edit(BackStart(1,9)) && a.edit(Snapshot(tag,snapshot)) &&
            (match op {
              16 => true
              17 => a.edit(BackProgress(1,9,0.5))
              18 => a.edit(BackCancel(1,9))
              19 => a.edit(BackCommit(1,9))
              _ => false
            })
          old
        }))
        assert_true(ok == old && copied.val)
        let b = a.reconnect(18,390,844,2).unwrap()
        assert_false(a.edit(BackCommit(1,9)))
        handover_tick(b,middle)
        let c = b.reconnect(19,390,844,2).unwrap()
        assert_true(c.tick() && c.tick() && app.base == 1 && c.preview() == original)
        assert_true(c.editor_at(0).unwrap().edit == snapshot)
        assert_true(owner.is_alive() && owner.id()==app.editors.unwrap().navigation.detail.unwrap().owner.id())
        assert_true(c.edit(BackStart(1,1)) && c.tick() && app.stat(54)==1)
        assert_true(c.edit(BackCommit(1,1)) && c.tick() && !owner.is_alive() && c.preview() is None)
        assert_true(a.feedback==0 && b.feedback==0 && c.feedback==1 && app.stat(50)==1 && app.stat(49)==1)
        assert_true(a.is_drained() && b.is_drained() && c.close() && c.is_drained())
        count += 1
      }
    }
  }
  println("deferred handover passed=\{count} failed=0")
}
END_MBT
for target in native js wasm-gc; do
  moon test --target "$target" ./src/app/deferred_wbtest.mbt -v
done
```

## 既有门禁的独立负对照

在隔离副本分别改变两处状态，执行 `moon test --target native ./src/app/navigation_wbtest.mbt -v`。两者均退出 2，命中交接测试断言。每次还原源码，最终四项均通过，`check-navigation.py moon` 复核 43 条通过，失败和未知均为 0。

- `Navigation::target` 在 `app.base == 0` 时返回 `self.confirmed.map(f => f.page).unwrap_or(0)`，导致首帧前可输入，命中第 243 行。
- `Navigation::disconnect` 中静止候选的事务保留为 `frame.transaction`，导致非静止恢复，命中第 252 行。

```text
[fluxionlab/basis] test app/navigation_wbtest.mbt:207 ("N1 host replacement retains only the accepted page and pending edits") failed: src/app/navigation_wbtest.mbt:243:5-243:60@fluxionlab/basis FAILED: `false` is not true
Total tests: 4, passed: 3, failed: 1.
[fluxionlab/basis] test app/navigation_wbtest.mbt:207 ("N1 host replacement retains only the accepted page and pending edits") failed: src/app/navigation_wbtest.mbt:252:5-252:75@fluxionlab/basis FAILED: `false` is not true
Total tests: 4, passed: 3, failed: 1.
Total tests: 4, passed: 4, failed: 0.
```
