# c1 独立验收的换代反例

在代码检查点 `7ef9f76` 以普通 article 入口复现。执行 [N1 运行说明](run.md) 的检查与构建，在一次性仓内干净克隆中运行下方两个代码块。C 用普通归档和本次编译的宿主对象。MoonBit 仅在测试副本新增白盒探针。二者都让真实应用消费事件、提交和换代。

每种情况先确认详情，再换代，期望新宿主的首帧及下一帧成功，原详情仍在，原作用域未销毁，关闭数、销毁数均为零，且新代能使用事务 1 开始返回。最后关根并核对清理。

|编号|换代前或两次换代之间|预期偏差|
|---|---|---|
|0|无额外事件，换代一次|无|
|1–3|开始、开始加半程、开始加提交，各组入队后尚未执行帧就换代|首帧和重试都被拒绝|
|4、5|与 1、2 相同，换代前已确认进度或开始|无|
|6|与 3 相同，换代前关闭帧被拒|无|
|7–9|连续两次换代，中间分别无帧、有一次已确认帧、首帧被拒|7、9 提前卸载详情，8 正常|
|10|开始并取消，同批入队尚未执行帧就换代|新宿主的第一个事务没有生效|

## C11 归档

```bash
cat > _build/recover.c <<'END_C'
#include "recovery_fixture.h"
static int accept_batch(void *ctx, const EditorBatch *batch) {
  (void)ctx;
  (void)batch;
  return 1;
}
static int reject_batch(void *ctx, const EditorBatch *batch) {
  (void)ctx;
  (void)batch;
  return 0;
}
static int back(BasisHost *h,EditorEvent kind) {
  return editor_back(h,h->instance,h->generation,h->navigation.page,kind,1,
      kind==EDITOR_BACKPROGRESS ? .5 : 0);
}
int main(void) {
  int failures=0;
  for (int i=0; i<11; ++i) {
    BasisHost a = {.measure=no_plain, .rich=measure, .release=release, .apply_editors=accept_batch};
    BasisHost b = a, c = a;
    a.context = &a; b.context = &b; c.context = &c;
    assert(basis_open(&a,390,844,2));
    assert(basis_tick(&a));
    assert(editor_send(&a,a.generation,0,EDITOR_ACTIVATE,NULL,0) && basis_tick(&a));
    assert(a.navigation.page == 1);
    const int owner = basis_stat(a.instance,EDITOR_PAGE_SCOPE_INDEX);
    const int gen = basis_stat(a.instance,EDITOR_PAGE_SCOPE_GEN);
    if ((i>0 && i<7) || i==10) {
      assert(back(&a,EDITOR_BACKSTART));
      if (i==2 || i==5) assert(back(&a,EDITOR_BACKPROGRESS));
      if (i==3 || i==6) assert(back(&a,EDITOR_BACKCOMMIT));
      if (i==4 || i==5) assert(basis_tick(&a));
      if (i==6) { a.apply_editors=reject_batch; assert(!basis_tick(&a)); }
      if (i==10) assert(back(&a,EDITOR_BACKCANCEL));
    }
    assert(basis_replace(&a,&b,390,844,2));
    BasisHost *h=&b;
    if (i>=7 && i<10) {
      if (i==8) assert(basis_tick(&b));
      if (i==9) { b.apply_editors=reject_batch; assert(!basis_tick(&b)); }
      assert(basis_replace(&b,&c,390,844,2)); h=&c;
    }
    int ok=basis_tick(h);
    int retry=basis_tick(h);
    int page=h->navigation.page;
    int same=owner==basis_stat(h->instance,EDITOR_PAGE_SCOPE_INDEX) &&
      gen==basis_stat(h->instance,EDITOR_PAGE_SCOPE_GEN);
    int retired_before_close=basis_stat(h->instance,EDITOR_PAGE_DISPOSALS);
    int closes=basis_stat(h->instance,EDITOR_CLOSES);
    int start=back(h,EDITOR_BACKSTART)&&basis_tick(h)&&h->navigation.transaction==1;
    int clean=basis_close(h);
    printf("scenario=%d first=%d retry=%d page=%d owner_same=%d closes=%d disposals=%d new_start=%d clean=%d\n",i,ok,retry,page,same,closes,retired_before_close,start,clean);
    failures+=!(ok && retry && page==1 && same && !closes && !retired_before_close && start && clean);
  }
  printf("failures=%d\n",failures);
  return failures?1:0;
}
END_C
set -e
export TMPDIR="$PWD/_build/tmp"
sed -e '/^static int apply(/,$d' -e "/static int32_t first;/d" -e "/navigation_journey.h/d" platforms/shared/article_roundtrip.c > _build/recovery_fixture.h
clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared -I_build/hosts -fwrapv -fno-strict-aliasing -ffp-contract=off _build/recover.c _build/hosts/article/{basis.o,editor.o,button_native.a} -lm -o _build/recover
_build/recover
```

实测退出 1。

```text
scenario=0 first=1 retry=1 page=1 owner_same=1 closes=0 disposals=0 new_start=1 clean=1
scenario=1 first=0 retry=0 page=0 owner_same=1 closes=0 disposals=0 new_start=0 clean=1
scenario=2 first=0 retry=0 page=0 owner_same=1 closes=0 disposals=0 new_start=0 clean=1
scenario=3 first=0 retry=0 page=0 owner_same=1 closes=0 disposals=0 new_start=0 clean=1
scenario=4 first=1 retry=1 page=1 owner_same=1 closes=0 disposals=0 new_start=1 clean=1
scenario=5 first=1 retry=1 page=1 owner_same=1 closes=0 disposals=0 new_start=1 clean=1
scenario=6 first=1 retry=1 page=1 owner_same=1 closes=0 disposals=0 new_start=1 clean=1
scenario=7 first=1 retry=1 page=0 owner_same=0 closes=0 disposals=1 new_start=0 clean=1
scenario=8 first=1 retry=1 page=1 owner_same=1 closes=0 disposals=0 new_start=1 clean=1
scenario=9 first=1 retry=1 page=0 owner_same=0 closes=0 disposals=1 new_start=0 clean=1
scenario=10 first=1 retry=1 page=1 owner_same=1 closes=0 disposals=0 new_start=0 clean=1
failures=6
```

## 三后端

```bash
cat > src/app/accept_wbtest.mbt <<'END_MBT'
///|
test "reconnect retained detail" {
  let mut failures = 0
  for scenario in 0..<11 {
    let app = mount(article, 17, 390, 844, 2).unwrap()
    let old = Memory::new(app, (_, _) => (64, 24, 16), haptics=true)
    assert_true(old.tick() && old.edit(Activate) && old.tick())
    let initial = old.preview().unwrap()
    let owner = app.editors.unwrap().navigation.detail.unwrap().owner
    if (scenario > 0 && scenario < 7) || scenario == 10 {
      assert_true(old.edit(BackStart(1, 1)))
      if scenario == 2 || scenario == 5 {
        assert_true(old.edit(BackProgress(1, 1, 0.5)))
      }
      if scenario == 3 || scenario == 6 {
        assert_true(old.edit(BackCommit(1, 1)))
      }
      if scenario == 4 || scenario == 5 {
        assert_true(old.tick())
      }
      if scenario == 10 {
        assert_true(old.edit(BackCancel(1, 1)))
      }
      if scenario == 6 {
        assert_false(app.flush(old, bytes => old.apply(bytes, accept=() => false)))
      }
    }
    let next = old.reconnect(18, 390, 844, 2).unwrap()
    let live = if scenario >= 7 && scenario < 10 {
      if scenario == 8 {
        assert_true(next.tick())
      }
      if scenario == 9 {
        assert_false(app.flush(next, bytes => next.apply(bytes, accept=() => false)))
      }
      next.reconnect(19, 390, 844, 2).unwrap()
    } else {
      next
    }
    let first = live.tick()
    let retry = live.tick()
    let restored = live.preview() == Some(initial)
    let alive = owner.is_alive()
    let closes = app.stat(50)
    let disposals = app.stat(49)
    let started = live.edit(BackStart(1, 1)) && live.tick() && app.stat(54) == 1
    let clean = live.close()
    if !(first && retry && restored && alive && closes == 0 && disposals == 0 && started && clean) {
      failures += 1
    }
    println("probe scenario=\{scenario} first=\{first} retry=\{retry} restored=\{restored} alive=\{alive} closes=\{closes} disposals=\{disposals} new_start=\{started} clean=\{clean}")
  }
  assert_eq(failures, 0)
}
END_MBT
for target in native js wasm-gc; do
  status=0
  moon test --target "$target" ./src/app/accept_wbtest.mbt -v || status=$?
  echo "$target exit=$status"
done
```

三后端分别退出 2。逐项观察相同，以下列其中一份及各后端断言结果。

```text
probe scenario=0 first=true retry=true restored=true alive=true closes=0 disposals=0 new_start=true clean=true
probe scenario=1 first=false retry=false restored=false alive=true closes=0 disposals=0 new_start=false clean=true
probe scenario=2 first=false retry=false restored=false alive=true closes=0 disposals=0 new_start=false clean=true
probe scenario=3 first=false retry=false restored=false alive=true closes=0 disposals=0 new_start=false clean=true
probe scenario=4 first=true retry=true restored=true alive=true closes=0 disposals=0 new_start=true clean=true
probe scenario=5 first=true retry=true restored=true alive=true closes=0 disposals=0 new_start=true clean=true
probe scenario=6 first=true retry=true restored=true alive=true closes=0 disposals=0 new_start=true clean=true
probe scenario=7 first=true retry=true restored=false alive=false closes=0 disposals=1 new_start=false clean=true
probe scenario=8 first=true retry=true restored=true alive=true closes=0 disposals=0 new_start=true clean=true
probe scenario=9 first=true retry=true restored=false alive=false closes=0 disposals=1 new_start=false clean=true
probe scenario=10 first=true retry=true restored=true alive=true closes=0 disposals=0 new_start=false clean=true
native [fluxionlab/basis] test app/accept_wbtest.mbt:2 ("reconnect retained detail") failed: src/app/accept_wbtest.mbt:53:3-53:25@fluxionlab/basis FAILED: `6 != 0`
js [fluxionlab/basis] test app/accept_wbtest.mbt:2 ("reconnect retained detail") failed: src/app/accept_wbtest.mbt:53:3-53:25@fluxionlab/basis FAILED: `6 != 0`
wasm-gc [fluxionlab/basis] test app/accept_wbtest.mbt:2 ("reconnect retained detail") failed: src/app/accept_wbtest.mbt:53:3-53:25@fluxionlab/basis FAILED: `6 != 0`
```
