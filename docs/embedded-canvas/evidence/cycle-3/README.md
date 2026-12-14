# M-01 S2 双端普通图表与 E1

产品检查点 `bd543f8`。[统一门禁摘录](gates.txt)及[接口核对](mbti.txt)均退出 0，未改公开接口。从仓库根按[运行说明](../../run.md)构建应用。按任务约定在本仓 `_build/` 中干净克隆，设置 `DELTA_DIR`、`LAYOUT_DIR`、`LOCUS_DIR` 和可选的 `BASIS_JAVA_DEPS` 后复验。每个命令预期退出 0，负例脚本内部核对下述失败。本轮环境见 [environment.txt](environment.txt)。

```bash
export PATH="$HOME/.moon/bin:$PATH"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
bash scripts/ensure-deps.sh
bash scripts/update-mbti.sh
git diff --exit-code -- '*.mbti'
bash scripts/ci.sh
e=docs/embedded-canvas/evidence/cycle-3
out=_build/hosts/canvas
python3 scripts/check-button-abi.py "$out"
python3 scripts/check-canvas.py c11 "$out/roundtrip.txt" "$out/memory.txt"
python3 scripts/check-canvas.py bounds "$out/bounds.txt"
python3 scripts/check-canvas.py ios "$out/ios.txt" "$out/roundtrip.txt"
python3 docs/embedded-canvas/evidence/cycle-1/measure.py
bash docs/embedded-canvas/evidence/cycle-1/accept1.sh
bash docs/embedded-canvas/evidence/cycle-2/accept2.sh
bash docs/embedded-canvas/evidence/cycle-2/qualify.sh
# macOS，模拟器串行运行
bash "$e/qualify-ios.sh"
bash "$e/clip-ios.sh"
# 使用本机缓存的 JDK 17、API 35 和测试依赖
bash "$e/compile-android.sh"
bash "$e/desktop-jni.sh"
bash "$e/qualify-jni.sh"
```

## 首挂、增量与恢复

统一门禁的 [Memory](memory.txt) 与 [C11](roundtrip.txt) 各 23 行，四次提交逐字节比对独立协议参考。两种渲染入口走同一控制器。上游声明、可选业务根、支持的三种操作与 14 种不支持操作、四种输入、两个合成事件、排除的 Wheel、生成归档、双端注册方法及五次中位见 [coverage.txt](coverage.txt)。Memory 与 C11 的单行耗时包含进程启动，其余的 ms/record 只计 Python 判定。iOS 从 xcresult 发现测试并与编译方法符号一一比对。Android 从 javac 编译产物发现两项用例，设备作业还须与连接测试报告逐项比对。

[iOS](ios.txt) 实际视口为 1206×2622 物理像素，密度 3。页面高 2814，图表边缘为 (219,144) 到 (987,624)，以 256×160 逻辑坐标派发。普通入口 XCUITest 对标记上下双向拖动并核对页面没动，随后原生滚动往返。确定性 XCTest 使用同一选根、同一提交和同一 UIResponder 方法。按共享表传入提供位置的测试对象，编号按触摸对象映射到轨迹 7。系统生成触摸由前述 XCUITest 另验。确认前的拒收仅由测试控制器注入。每个 input 行在回调返回后、tick 前采集，末列是实际父级是否禁用拦截。六次 `flags` 依次为 7、7、7、1、7、1。

frame 行依次为帧号、提交次数、确认基准、核对的展示位置、物理滚动、标记屏幕纵坐标、文本测量、31 项应用计数、呈现次数、画布原生测量与排版、逻辑损伤框和像素数。应用计数按 basis.h、canvas.h 顺序与基准复核，含输入、绑定、求解、缓存、变化框、命令、字节、活跃作用域、监听、指针、捕获、调度和退役。原生画布测量和排版由 UIKit 的 intrinsicContentSize、sizeThatFits、layoutSubviews 或 Android 的 onMeasure、onLayout 直接计数。

11 帧均用独立 Core Graphics 冷绘比较全部 368640 个 sRGB RGBA 像素，另在标记处核对颜色并对显示层采样。第 3、4 帧只提交 24×40 逻辑损伤。第 4 帧拒绝，业务值 48、展示 64、基准 2。第 5 帧全绘恢复到 48，基准 3。第 9 帧偏移 96 像素，标记从 288 移到 192。后三次输入无绘制批次。退出不再 tick，检查平台视图、背板、调度、会话、活跃触点和迟到输入。原生关闭经 App.dispose 检查树与运行时清洁、场景与路由严格清洁。

## 反例与还原

- 此前的 EC-C1-03 与 WL-C1-01 处理视口改变后偏移越界。这次在 640、820 高度，原内容恰好等于视口，合法偏移 32 也会被归零。按 E1 滚动 32 的需要，在同一处 canvas_styles 给内容至少额外 64 个单位，保持 320×480 参考页及 560 高时的上限不变。首挂、调整、换代同源，Memory 仍只按确认的页面高度计算上限和校正偏移，两端传给系统原生滚动容器。覆盖 4 高度 × 2 初始偏移 × 2 确认分支及超出上限的无效请求。[失败](scroll-red.txt) 与[修正](scroll-green.txt)使用同一断言。重跑 [c1](accept1.txt)、[c2](accept2.txt)、[c2 七项扰动](qualify.txt) 和 [C11 55 组边界](bounds.txt)。
- [iOS 实现负例](negative-ios.txt)各退出 65，漏画增量标记在 64 处首次比较失败，Cancel 改成 Up 触发错误的事件种类。最初两次核验脚本分别因 xcodebuild 的 quiet 输出省略断言和 xcresult 的用词差异而未命中预定字符串，见 [第一次](qualifier-before.txt)、[第二次](qualifier-pattern.txt)。现在直接取结果包中的实际断言。另在隔离副本用 [Core Graphics 实际裁剪探针](clip-ios.txt)核对局部写入范围。观察代码仅在副本间加入读取，测试撤去裁剪后再还原。
- [Android 编译](android.txt)与 [macOS JVM 的真实 JNI 往返](desktop-jni.txt)分别检查 Java 测试发现和桥接传输。补充检查使用 `javac -h`、JDK 实际头文件、普通画布归档和 `-Xcheck:jni`，密度 2.625，核对全部提交字段、同步返回、逻辑与确认基准、会话回收。把 RGBA 错传成有符号值或去掉禁止父级拦截位分别触发断言，[两次还原对照](negative-jni.txt)。JVM 仅覆盖传输，未执行 Android Views。

## Q-10 待验

- 本机缺少 Android SDK、NDK、Gradle 和设备。按 [CI 工具链](../../../../.github/workflows/ci.yml) 在连接 API 35 模拟器的 Linux 环境运行 `BASIS_ANDROID=required bash scripts/ci.sh`。要求两个 ABI 的 .so 及普通 APK、单元和连接测试均通过，ChartTest.gestures 与 journey 各一次，原生 View 拖动与滚动可用，逐帧 Bitmap 与全绘相同，实际触摸及释放与 E1 一致，缺项或错误令门禁失败。
- Linux 非 Android 作业在同样依赖下执行 `bash scripts/ci.sh`，要求 C11 真实归档及同构测试结果一致。双端真机按[运行说明](../../run.md)在授权测试目标安装对应应用，核对拖动与滚动往返，记录系统、设备、构建、负载、帧耗时与重复卸载资源。本轮没有 Android 设备结果、真机结果或整阶段验收结论。
