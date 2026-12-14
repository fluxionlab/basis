# M-01 S2 续修 WL-C2-01

检查点 `a11503d`。宿主与工具见 [environment.txt](environment.txt)。在仓根复验。

```bash
export PATH="$HOME/.moon/bin:$PATH"
bash scripts/update-mbti.sh
git diff --exit-code -- '*.mbti'
bash scripts/ci.sh
```

[interfaces.txt](interfaces.txt) 记录接口检查，[ci.txt](ci.txt) 摘录最终 CI 的发现、检查与负例，工作树中完整日志为 `_build/s3-ci.log`。三后端、C11 与 iOS 的 W1 分别见 [memory.txt](memory.txt)、[c11.txt](c11.txt)、[ios.txt](ios.txt)，列定义和测量方法沿用 [c2](../cycle-2/README.md)。本轮平台判定额外要求 PixelEdge 记录。

## 先红后绿

新增测试和共用输入后，先以 c2 的产品代码执行，再修正 `src/app/editor_window.mbt` 和 `src/app/editor.mbt`，以同一命令复跑。重现红灯可在检查点的仓内克隆里单独把这两个文件还原到 `ce3bb00`，按下列顺序独立跑三道，失败后继续下一道。最后恢复检查点。脚本及测试均采用本圈版本。

```bash
export PATH="$HOME/.moon/bin:$PATH"
for target in native js wasm-gc; do
  moon test --target "$target" src/app/editor_window_wbtest.mbt --filter '*pixel edges*'
done
out="$PWD/_build/hosts"
mkdir -p "$out/tmp"
export TMPDIR="$out/tmp"
python3 scripts/editor-journey.py > "$out/editor_journey.h"
bash scripts/build-button-root.sh editor replay
clang -std=c11 -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared -I"$out" \
  -Wall -Wextra -Werror -Wswitch-enum -DBASIS_ROOT=1 \
  platforms/shared/{basis,editor,editor_roundtrip}.c "$out/editor/button_native.a" -lm -o "$out/editor/s3-edges"
"$out/editor/s3-edges"
bash scripts/test-ios.sh "$out/editor/button_native.c" 3
```

- 固定回放从 MoonBit 的 `window_edges` 生成共享输入。3 倍下第 4 行顶是 434 像素。以 73、74、75、74、73 像素双向经过视口下沿，屏幕位置依次是 361、360、359、360、361。只有 359 位于视口内，此时第 5 行才应预取。三档共 15 帧，各侧独立读实际顺序、行数和第 4 行框。UIKit 用坐标转换读取屏幕位置。脚本再核对输入人口与每帧输出。首次编写测试时的枚举 API 和日志格式问题已在获取红灯前排除。
- [内存修前](memory-red.txt) 三后端各退出 2，[修后](memory-green.txt) 各退出 0。[C11 修前](c11-red.txt) 退出 1，[修后](c11-green.txt) 退出 0。C11 混合日志仅摘取 PixelEdge、标准错误诊断及退出码。[UIKit 修前](ios-red.txt) 退出 65，失败时由 `xcresulttool get log --type action` 提取用例输出，由 `get test-results summary` 确认目标断言。[修后](ios-green.txt) 退出 0。三侧每档 74 像素处的正反向两条修前均多挂 key 5，修后均只见 key 1–4。73、75 保持正确。

## 同类检查

- 二分查首见和向后查末见通过同一 boundary 取上游 `round_rect_to_pixel_grid` 的绝对边缘，按整数物理像素比较。避开 3 倍下像素折成点再相加产生的末位误差。偏移限幅、空隔高度和内容尺寸仍用逻辑距离。普通滚动不强写偏移，不复制源，不新增计量外的索引重建。密度单独变化亦会使投影失效。附加 289/3 点测试从 3 倍切 2 倍再切回，不追加滚动，首见由 2 切 3 再回 2。
- 每个后端每档在 2 倍 5697 个、3 倍 8545 个位置进行上沿、下沿和两侧预取验证，逐像素从 0 走到 1424 点后返回。覆盖小表全范围，大表取同样前缀。独立整数累计半点尺寸，按半开区间得首末行并对照实际物化的每个 key、持有数、首见、索引工作与原生测量。另在 `_build/s3-recheck` 复跑验收者原样的 [矩阵代码](../cycle-2/accept-boundary.txt)，命令为 `moon test --target native src/app/accept_matrix_wbtest.mbt`。该轮每个位置都调用 fixture 90，32 行全程与独立冷求解比，见 [matrix.txt](matrix.txt)。
- 编译器枚举累计行底、原始距离和共用边缘函数的引用。允许累计行底只在建索引处写入、原始距离函数读取。空隔与限幅保留逻辑距离，判交经过像素换算。恢复旧下沿比较时，`check-editor-writer.py` 拒绝原始距离绕过共用边缘，三档运行测试重现 6 次临界错误和 88 次矩阵偏差，见 [bypass.txt](bypass.txt)。G 也会主动变异原始距离读取和 74 像素输出。交集身份、清理、实际减速、视口夹紧和替换失焦仍由 W1 与原 XCTest 覆盖。该问题与 c1 的偏移回写、c2 的卸载时序分别处理，基线 d7507e9 无窗口选择器。

Linux、完整 Android 和双端真机未运行。本机执行 Clang C/JNI 和归档、iOS SDK 构建与模拟器。Linux 复跑 `bash scripts/ci.sh`，Android 按工作流工具链复跑 `BASIS_ANDROID=required bash scripts/ci.sh`，Views 窗口轨迹归 M-03。
