# 运行稳定键编辑器

沿用[原生示例的依赖和两端工具版本](../native-button-app/run.md)。[应用入口](../../src/button_native/entry.mbt)在构建时选择 [editor 根](../../src/app/editor.mbt)。列表初值为 A、空白的 B 和 C。每行高 48 个逻辑单位，最多同时挂载 64 行。单行文本上限和选区、组合范围按 UTF-16 代码单元计，最多 256 个单元。原生输入产生新快照时序号前进，只有组合结束也会产生新快照。活动组合期间暂存的应用回写在新的快照到达时作废。

## 同输入验证

从仓库根运行。macOS 要求有可启动的 iPhone 模拟器。Android 专用命令要求一台已连接的兼容设备。使用 CI 中的 Linux、macOS 与 Android 三个环境分别执行。

```bash
bash scripts/ci.sh
BASIS_IOS=required bash scripts/ci.sh
BASIS_ANDROID=required bash scripts/ci.sh
```

[共同输入表](../../src/app/editor_wbtest.mbt)生成原生测试的 C 与 Java 数据。测试构建才导出 `basis_editor_fixture`，通过实际应用修改列表和发起版本化回写。Android 正常构建不链接该入口。每次 `ci.sh` 在 `_build/hosts/editor/` 留下当前平台的输出。工作量计数、业务与展示差异按[契约](keyed-editor.md)和[独立参考](../../scripts/check-editor-coverage.py)检查。

| 核对对象 | 应取得的结果 |
| --- | --- |
| native、js、wasm-gc 内存和真实 C11 归档 | E1 拒帧、两种恢复顺序和立即退出，E2 批量更新与拒重复，E3 输入版本和选区，E4 释放，KE2、KE3 刷新交错均通过。错误输入、丢字段和未知命令遭拒 |
| iOS | 设备目标链接，模拟器编辑器 XCTest 8/8。核对 `ios.txt` 与 `roundtrip.txt` 的 93 条记录，另有 7 条宿主交接。保留两套按钮回归 |
| Android | CMake 和 Gradle 生成 x86_64、arm64-v8a 两个 ABI 的库，分别检查 12 个 JNI 方法、4 个回调、单一初始化和测试导出。编辑器应执行 3 项 BoundsTest、6 项 EditorTest。按钮根各执行 3 项 BoundsTest 和 6 项 CounterTest。核对 `android.txt` 的 93 条共同记录及 E4 的 18 条，另有 7 条宿主交接 |
| 平台资源 | 检查局部移除后的控件、挂卸计数、待执行帧、宿主会话与平台持有。覆盖拒帧、组合暂存和有待执行工作时无下一帧退出。计数总量独立于活跃量 |

每条轨迹以实际控件和行实例核对业务 key、tag、作用域和布局节点，拒帧时允许业务顺序先于展示。字段 `work` 按轨迹记录提交、框和回写等计数，`stats` 读取应用诊断。`layouts` 和 `measures` 统计编辑控件的排版和测量回调，`snapshots` 仅统计发出的原生快照，`setters` 统计增量回写时实际调用的选区设置，`decisions` 统计平台同步检查替换长度的次数。Android 通过 [InputConnectionWrapper](https://developer.android.com/reference/android/view/inputmethod/InputConnectionWrapper) 处理输入，通过 [SpanWatcher](https://developer.android.com/reference/android/text/SpanWatcher) 观察没有改动文本的组合结束。

## 单独运行编辑器

Android 示例可用以下命令构建。在获授权的测试设备上安装运行。

```bash
bash scripts/build-android.sh editor
adb install -r _build/hosts/editor/android/outputs/apk/debug/app-debug.apk
adb shell am start -n lab.fluxion.basis/.CounterActivity
```

iOS 重新选取编辑器并执行专用测试。完整门禁最后构建的示例是 pairs，安装编辑器前须重跑下列命令。使用脚本输出的模拟器 UDID，按[模拟器安装步骤](../native-button-app/run.md#ios)启动。

```bash
bash scripts/ensure-deps.sh
bash scripts/build-button-root.sh editor replay
bash scripts/test-ios.sh "$PWD/_build/hosts/editor/button_native.c" 3
```

## Q-10 追验

- 在 CI 指定的三个依赖提交及工具链上补跑 Linux 和 Android 专用作业。保存 Gradle 报告、两套 ABI 符号与设备日志。Android API 35 x86_64 模拟器和 arm64-v8a 真机分别验证。任一工具、产物、测试或记录缺失均需解决后复验。
- 自动注入走 UIKit 的 UITextInput 与 Android 的 InputConnection。它们验证真实系统控件的组合范围、选区、焦点和应用回写。真输入法候选需独立核验。在各端授权的测试设备上启用中文拼音，聚焦 B，输入 ni 保留候选。使用调试测试入口触发与 E1、E2 相同的移位、拒帧与恢复、其他行刷新和分支开关，观察原控件与输入会话保持、候选可继续选字。选择“你”后应只留一个字、光标为 1、组合消失，过期回写无效。另从组合态取消、保留 ni 结束、换宿主和立即退出，逐次保存系统输入法、版本、操作和结果。普通样例仅提供编辑框，结构变化由测试驱动。
- 按[指南第 7.2 节](../mobile-architecture-overview.md#72-逐阶段提供运行证据)记录运行条件、双端真机延迟与资源趋势。不可把桌面编译、JNI 往返或可重复注入当作真实候选、整阶段或项目验收。
