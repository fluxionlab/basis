# FR-02 重挂时的输入来源

代码 f3b67d5，修前 36ed72a。依赖与环境见 tools.txt。两个提交在仓内副本中用同一份 `cycle-3/accept-memory.txt` 与 `cycle-3/accept-probe.inc`，命令见 `cycle-3/accept-probes.txt` 末尾。先执行 `bash scripts/build-button-root.sh counter` 和 `bash scripts/build-button-root.sh pairs`，也可在探针编译命令里用 `platforms/shared/basis.c` 替换 `"$out"/basis.o`。red.txt 和 green.txt 每根 C11 由 3 处误收或漏收降至 0，每个 MoonBit 后端由 8 处降至 0。检查 tag 7 合法且 3 已过期，隐藏与删除后 0/10 不变。

本次新回归的修前复现见 matrix-before.txt。取 36ed72a 的仓内副本，保留其所有产品代码，仅从 f3b67d5 覆盖 `src/app/{attachment,journey}_wbtest.mbt`、`platforms/shared/roundtrip.c` 和 `scripts/journey.py`。明细使用下列命令。matrix-red.txt 为最初的 native 切片。

```bash
export PATH="$HOME/.moon/bin:$PATH"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
python3 scripts/journey.py > "$TMPDIR/journey.h"
for target in native js wasm-gc; do
    moon test --target "$target" ./src/app --filter '*FR-02*'
done
for name in counter pairs; do
    root=1
    if [[ $name = pairs ]]; then root=2; fi
    bash scripts/build-button-root.sh "$name"
    clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum -I"$HOME/.moon/include" \
      -Isrc/button_native -Iplatforms/shared -I"$TMPDIR" -DBASIS_ROOT="$root" \
      platforms/shared/{basis,roundtrip}.c "_build/hosts/$name/button_native.a" -lm -o "$TMPDIR/$name"
    "$TMPDIR/$name"
done
```

修后运行 `bash scripts/update-mbti.sh` 并核对接口无差异，再执行 `bash scripts/ci.sh`。见 interfaces.txt 和 ci.txt。

- 共同输入表 attachments 的八行覆盖首挂、普通换池、换绑、隐藏、移除按钮、移除标签、换绑后隐藏、两者都移除。每一行在首次成功和写入后中断各跑全部 11 种输入，每根 176 次。K2 从实际 MoonBit 和 Clang 类型派生事件，按按钮、标签和常驻列分组，核对每行尝试与成功掩码。重复、漏项、未知或掩码错误均失败。首帧中断时检查未推进基准、清除挂接、保留已复制的合法输入和树持有。重试后按实际可见框、控件内容、拓扑、序号、资源和无故障重放核对。首次即隐藏的按钮尚无已显示框，曾显示再隐藏的按钮保留旧框。先比较可见控件，再显示按钮比较所有框。
- 在仓内副本逐个变异对应条件，结果见 probes.txt。四处 MoonBit、四处 C11 以及原生归档复制回放的错误均被断言捕获。missing-apply.txt 记录首次自查时普通更新提前采用新映射未触发失败。原 C 测试在调用 apply 前和后发输入，补上函数内的合法旧槽和非法新槽后，同一变异在 route_during_rebind 失败。pre-ci-summary.txt 为补断言前的一次 G。发现该验证缺口后在最终检查点重新运行全套。
- iOS 模拟器仅运行两份原旅程。Clang 验证 JNI 方法及回调，未在本机运行 Android SDK、NDK、Gradle、JDK 和设备测试，未跑 Linux、远端 CI 和双端真机。真实恢复依 M-03，Q-10 复跑命令及预期沿用 `../cycle-3/replay.md`。
