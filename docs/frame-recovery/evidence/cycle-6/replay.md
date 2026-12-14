# FR-03 复跑与 Q-10 移交

起点 `0b924b0`，代码 `44ce1c5`。工具及依赖见 [tools.txt](tools.txt)。工作区在仓库根按以下命令复跑。接口与全量输出分别在 [interfaces.txt](interfaces.txt) 和 [ci.txt](ci.txt)。

```bash
export PATH="$HOME/.moon/bin:$PATH"
bash scripts/ensure-deps.sh
bash scripts/update-mbti.sh
git diff --exit-code -- '*.mbti'
bash scripts/ci.sh
```

## 复现

- [red.txt](red.txt) 在原代码以 [上一圈 C11 命令](../cycle-5/accept-c11.txt) 和 [内存探针](../cycle-5/accept-memory.inc) 复现。内存探针在仓内副本作为 `src/app/accept_extra_wbtest.mbt`，三后端分别执行 `moon test --target <target> ./src/app/accept_extra_wbtest.mbt`。拒绝 Press 和 Tint 后再输入 U+200B，@2 宽度 0 和 0.125 持续失败，宽度 1 成功。两归档各 2 处错，三后端各 4 处错。[green.txt](green.txt) 以重建的两份归档和同样输入复跑，错误归零。
- [上一圈 UIKit 原反例](../cycle-5/accept-ios.txt) 与 [修正后复跑](green-ios.txt) 使用相同 [XCTest 补充代码](../cycle-5/accept-extra.inc)。将该代码插入仓内副本 CounterTests.m 最后一个 @end 前，按 pairs 构建，执行 `bash scripts/test-ios.sh "$PWD/_build/hosts/pairs/button_native.c" 2`。修后两项补充测试通过，U+200B、U+200D、换行及 A 均确认基准 2，输入 3，无遗留调度。
- 新 UIKit 回归最初按 PNG 文件字节比较空白图层，出现两份编码不同，见 [renderer.txt](renderer.txt)。PNG 编码并非本项判据。改由 CGBitmapContext 在真实屏幕比例下读取恰好一列物理像素，逐字节要求全白且不透明，独立验证颜色属性和显示字符串。A 仍核对实际字形、墨色和错误对照。修改后 testCaptionRecovery 在两根实跑。

## 同类范围与判定

实际三槽只有文本节点从测量得到视图大小。Caption 是 11 种事件中能传任意合法短文本的输入，Press 恢复业务数字，Share 令按钮持有同一段落。根与按钮仍按原约束求解。内存与 C11 从同一表取短文本，合成宽 0、0.125、1，UIKit 与 Android 用相同字符和本端实际字体。文本框由布局引擎取一物理像素最小尺寸，创建、改变比例和换池走同一规则。保留原测量值、基线、句柄和协议。原生桩及内存在布局前拒绝非法测量，解码仍拒绝非正框。另测正的亚像素高度、非法宽高、非有限宽度和越界基线。

每根四行检查拒后继续输入、确认、空闲、共享、换池、归还旧池绘制、局部换色、再次按压与无下一帧关闭。内存和归档另做 @2 → @1 → @4，内存增加 @1.5 小数比例及相邻边缘。每行和无故障实例对比，在退出后才报告 FR03。实际输出由 check-frame-coverage.py 和 check-platform-replay.py 核对。原 S1–S5 和 FR-02 判定保留。

[probes.txt](probes.txt) 取仓内副本，逐一执行其中所列单点替换，逐个运行 `moon test --target native ./src/app/caption_wbtest.mbt`，每次还原。移除最小宽或高、遗漏改比例、锁死初始比例、容许非法宽度均在目标断言失败。锁定比例的变异另有变量未用警告，验证依据是运行时几何差异。还原后 2/2。删除平台 FR03 第 2 行亦被拒。G 另含丢失窄字符行的内存故障注入。

## Q-10 补验

沿用 [前圈移交](../cycle-5/replay.md) 和 [原生运行说明](../../../native-button-app/run.md) 的设备与工具版本。下列测试数以本轮为准。

- Linux 与远端 CI 未跑。执行 `bash scripts/ci.sh`，三后端各 30 项，两根各 14 个坏事件、60 个坏帧、1000 次清理、176 次 FR-02 和 4 行 FR-03，门禁负例均须拦下。
- macOS CI 执行 `BASIS_IOS=required bash scripts/ci.sh`，设备链接和模拟器每根 9 项 XCTest、39 行恢复、4 行 FR-03。本站只跑本机设备交叉链接与模拟器。
- 本机缺 Android SDK、NDK、Gradle、可用 JDK、adb 与设备。专用作业执行 `BASIS_ANDROID=required bash scripts/ci.sh`，核对两个 ABI、真实加载动态库、每根 2 项 BoundsTest 与 6 项 CounterTest，包含 captionRecovery、配置变化、N-01 恢复、39 行恢复与 4 行 FR-03。另在 arm64-v8a 设备复验。本机 Clang 检查不等同于 Android 工程执行。
- 两端真机未跑。按架构指南 §7.2 追验旋转、重连、窄字符、释放与真机性能。未做真机或阶段验收。
