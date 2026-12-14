# AC-C3-01 复核

## 复现与接线

在主仓设置 `export BASIS_JAVA_DEPS="$PWD/_build/android-source-check"`，运行 `bash docs/adaptive-content/evidence/cycle-3/accept3-jni.sh`。脚本按三个历史提交的已知诊断断言，退出 0。其子进程中 adfb78d 显式路径下由 javac 先报 double 到 int 赋值错误，同一反例在无本机依赖的隔离目录命中 Clang 原型冲突，见[历史复现](history.txt)。上圈[完整失败日志](../cycle-3/accept3.txt)记录同一故障在整个 G 内的传播。

- [原生 runner](../../../../scripts/test-native-hosts.sh) 先由实际 Native.java 声明生成头，校验四个 GetMethodID 回调、Clang 编译完整 bridge.c 并用 nm 核对导出集合。通用桥一次覆盖全部 17 个声明。编辑页回放条件只改变部分函数体，后续仍编译两档编辑桥。再按原条件运行 Java 所有权检查，之后才打包宿主。因声明及其调用者可能被同一变更同时破坏，应先向声明与实现的边界报告失败。
- [7 个嵌套 CI 入口](../../../../scripts/test-host-failures.sh) 中，缺 runner 和返回 42 在分派层失败，空 MoonBit 在原生门禁前失败。链接故障、缺归档与零 XCTest 均不改 Java，ABI 及所有权可以先通过。只有改变 Native.open 的反例要求同一 Java 变更下的 C 诊断。保留该项原样执行完整嵌套 G，额外在隔离副本直接验证无依赖、显式路径与 Android 强制入口。原有四个所有权反例独立使用 Java 编译入口，再增加 ABI 正常、应用引用不存在的类型时实际 runner 传播 javac 失败的反例。[局部复跑](isolated.txt) 摘自相同故障分支。未更改判错文案、空报告、缺产物或未知分类的拒绝条件。
- 专用 [Android 作业](../../../../.github/workflows/ci.yml) 保留 `BASIS_ANDROID=required`，同样会进入所有权检查。设备作业继续以 JDK 17、API 35、指定 NDK 和 Gradle 运行 editor、counter、pairs 的构建与测试以及 windowed 构建。真实 javac 头、两种 ABI、设备加载与报告检查均保留。

## 同类与反向验证

运行 `python3 docs/adaptive-content/evidence/cycle-4/check-order.py`，退出 0。[独立脚本](check-order.py) 由 javac 头与编译类逐个派生 17 个导出和 4 个回调，分别改变返回类型，另改导出名。四种配置下 [88 项](order.txt) 均为预期诊断、退出 1。配置为无本机依赖、绝对路径、本机默认目录及 `BASIS_ANDROID=required` 缺 SDK。恢复原声明后，默认目录和绝对路径都命中预览回指，强制作业入口命中缺 SDK。后一分支只验证到首个所需资源，不能抵扣专用 Android 作业。未发现其他被所有权编译遮蔽的在用入口。历史 FR-01 的遗漏是包外 README 发现，和本项故障优先级无共同根因。

## 干净克隆与交接

检查点 b8d1421，主仓 `bash scripts/update-mbti.sh` [退出 0](mbti.txt)，无接口差异。在主仓根运行以下命令，克隆初始状态与 Java 复跑后 git status 均为空。

```bash
root="$PWD"
out=$(mktemp -d "$root/_build/worker-c4.XXXXXX")
git clone --quiet --no-local "$root" "$out"
export DELTA_DIR="$root/.deps/delta" LAYOUT_DIR="$root/.deps/layout" LOCUS_DIR="$root/.deps/locus"
export BASIS_JAVA_DEPS="$root/_build/android-source-check"
cd "$out"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
bash scripts/ensure-deps.sh
bash scripts/ci.sh
bash docs/adaptive-content/evidence/cycle-2/jni.sh
bash docs/adaptive-content/evidence/cycle-3/qualify.sh
bash docs/adaptive-content/evidence/cycle-2/accept2-owners.sh
```

[G 摘录](gates.txt) 记录命令、版本、故障与 A1/A2。编辑页归档生成后并行复跑三项 Java 相关脚本，均退出 0。[JUnit 和桌面 JNI](java.txt) 使用实际 javac 头及本轮导出库。4 项通过，A1 和 A2 各 32 轮，退出无会话。[两种普通根与六个所有权变体](qualify.txt) 和[编译字段诊断](fields.txt) 保留 AC-C2-01 的结构检查。本机缺 Android SDK、NDK、Gradle、adb 与设备，未验证 Android Views、设备堆或真机读屏。沿用 [Q-10](../cycle-2/run.md) 对应的 Android 专用 CI、两平台真机与远程固定环境追验。
