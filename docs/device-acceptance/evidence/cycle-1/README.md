# M-01 1.1 按钮 · 2026-12-14

交付源码 `22d66f52425157a8347ae1e9d77fc163b930cc5a`，本机 macOS arm64，iPhone 18 Pro 模拟器，iOS 27.2，402 × 874 pt，3 倍，最大 60 Hz，Release。本文只记录本机工作。真机配对 0，托管作业未取得，Android 设备与真实系统服务未运行。设备结论须同时满足两份契约并在最终交付版复跑。

## 复算

从仓库根运行。[匿名原始记录](ios.jsonl)和[分布](pair.txt)是同一次采集。完整重采见[操作指南](../../buttons.md)，换提交后按新 SHA 验证，另存文件。为避免遗漏，参考脚本的校验按文件原顺序执行。

```bash
export PATH="$HOME/.moon/bin:$PATH"
e=docs/device-acceptance/evidence/cycle-1
revision=22d66f52425157a8347ae1e9d77fc163b930cc5a
python3 scripts/button-benchmark.py check ios simulator A1 "$e/ios.jsonl" --revision "$revision" | diff - "$e/pair.txt"
for sample in counter pairs; do
  root=1
  if test "$sample" = pairs; then root=2; fi
  python3 scripts/check-frame-coverage.py "$e/$sample-c11.txt" "$root" || exit 1
  python3 scripts/check-platform-replay.py "$e/$sample-c11.txt" "$e/$sample-ios.txt" "$root" || exit 1
done
# 在完整 macOS 门禁后，使用当次 _build/hosts 复验 K1 和本次采集的 K2
python3 docs/device-acceptance/reference/qualify-button.py "$e/ios.jsonl" "$revision"
```

## K1 观察

两份归档各覆盖 11 个事件、3 种命令和 3 个控件槽。每根逐项重核普通旅程 6 行、恢复 39 行、FR03 4 行，以及 FR02 的 176 个边界结果。见[复算](replay.txt)、[counter 归档](counter-c11.txt)、[counter UIKit](counter-ios.txt)、[pairs 归档](pairs-c11.txt)、[pairs UIKit](pairs-ios.txt)。变化框数随字体度量变化。原生套件用实际几何与绘制断言，跨宿主对比时分开该字段。计数向量与业务值逐行保留。

[旧检查器漏检](old-vs-new.txt)以基线 `151a336` 的 `git show 151a336:scripts/check-platform-replay.py` 运行。删除普通 step 2，或把普通 176 字节改为 177，两根均漏检。原因是平台对照只处理 path 行与 FR03。新检查沿用编入两端及 C11 的同一份 journey 表，逐步约束普通值、提交与统计。Android 同样记录步骤号、视图测量与绘制。设备日志须用 `--android` 解析。两端按钮仅有 counter 与 pairs 两根，其余根由专门的旅程负责。新旧对照使用同一份当次 UIKit 数据。额外 [21 项负控](negative.txt)覆盖两根各 5 项和配对 11 项，含缺行、重复、未知、错序、异条件、错版、失效统计和资源残留，原样还原后通过。

[前项回归](handoff.txt)使用当前代码重新编译外部业务根、两条 Android 独立测试路径和四组设备测试源集。桌面另编译[计数测试与基准](android-source.txt)，用真实 JDK 头文件编译 JNI，与当次两根归档链接，在 `-Xcheck:jni` 下得到[双根和 JUnit 记录](desktop.txt)。实际 JNI 事件与释放未执行 Views。各项复跑前提与阻塞见[移交表](../../handoff.md)和[环境](eligibility.txt)。

## K2 观察

执行 `python3 scripts/button-benchmark.py collect ios simulator A1 docs/device-acceptance/evidence/cycle-1/ios.jsonl`，07:09:19 至 07:13:25，退出 0。每变体两次预热、十次正式启动，另在一个新进程内连续十次挂卸，合计 26 个进程、44 条记录。按[采集边界](../../buttons.md#读原始记录)复算。模拟器与开发工具运行开销在内。iOS 每组只有 20 个可用活动显示间隔。正式组全部间隔和对应预算均为 16667 微秒，单独按间隔严格大于预算统计，两边也都是 0/20。不能据此给出刷新率承诺。

|该模拟器正式样本|Basis|UIKit|
|---|---:|---:|
|冷启动 p50 / p95 / p99，微秒|1472113 / 1532772 / 1532772|1464071 / 1524061 / 1524061|
|首个可操作帧 p50 / p95 / p99，微秒|1752488 / 1837465 / 1837465|1735459 / 1865064 / 1865064|
|输入到绘制后回调 p50 / p95 / p99，微秒|16694 / 16783 / 16783|16708 / 16816 / 16816|
|超预算 1.5 倍的显示间隔|0 / 20|0 / 20|
|标签测量、排版、绘制总数|20、20、20|20、20、20|
|首帧和点击累计提交字节|2560|无桥|
|进程驻留峰值，字节|337330176|336478208|
|卸载端点驻留最大值，字节|336887808|336003072|
|同步卸载最大耗时，微秒|262|204|

连续挂卸组中，两种页面每轮都观察到控制器、按钮与标签弱引用清空。十轮原生堆数列均有升降，完整数列见 pair.txt，不据此宣称长期无泄漏。初次试采两种页面都有按钮被持有。延长到 2 秒、额外点击测试控件、延后卸载均未消除。Clang AST 确认同一行声明的第二个对象指针被推断为 strong。拆开三份弱声明后复跑原始单击，保留[试采整组、定位与修正对照](weak-probe.txt)。`rg '__weak .*\*.*,.*\*' platforms/ios` 未再发现同类声明。失败试采没有拼入正式批次。

## 门禁环境

- [本机探测](../../reference/probe.sh)、`bash scripts/ensure-deps.sh`、`bash scripts/update-mbti.sh` 和 `git diff --exit-code -- '*.mbti'`，无接口变化。三份本机上游与 CI 固定树比对见[立项](../d0/baseline.txt)，Linux 另实际检出固定提交。
- macOS 使用 `bash scripts/test-native-host-gate.sh` 和 `BASIS_IOS=required bash scripts/ci.sh`。本机 Node 26.13.0 与托管 Node 22 分开。
- Linux 使用本地缓存 Debian 12 arm64 镜像，Debian 的 Clang 14 包解至仓内，Node 22.24.0 对照发行 SHA，MoonBit 1.0.0-rc2+ca74ebe6d Linux arm64 二进制，core 取同版本本机源码去掉构建目录并在 Linux 重新 bundle。上游检出只读挂载，容器只写仓内临时目录与工具目录。当前机器在原仓用 `bash docs/device-acceptance/reference/linux.sh` 复跑，独立检查点克隆可传 `BASIS_LINUX_ROOT` 指向原仓 `_build/da1` 绝对路径。此脚本需要本次已准备好的本地镜像及工具，只复用工具与上游源码，重新克隆并重建项目。其它 Linux 机器按[工作流](../../../../.github/workflows/ci.yml)准备环境后直接运行 `bash scripts/ci.sh`。预备检查点 151a336 首次探测在仓库门禁成功标记后临时外层脚本返回 2，原因是运行过程中替换了该临时脚本，末行解析失败。该次不计入。交付版本单独使用固定脚本和全新克隆。
- 单独重算归档时首次未在调用 shell 加入 MoonBit 路径，未找到 moon。按上述命令加 PATH 后用相同摘录重算。环境探测脚本也已显式加入 PATH。

[macOS 的 Node 22 单独重跑](mac-js22.txt)在仓内新克隆使用相同三个 CI 固定提交。版本 22.24.0 的 darwin-arm64 发行包核对发行 SHA 后解到原仓 `_build/da1/darwin`。完整 macOS 作业可在运行前将其 bin 目录加到 PATH 开头。以下命令复跑本次额外 JS 核对。

```bash
set -e
export PATH="$PWD/_build/da1/darwin/bin:$HOME/.moon/bin:$PATH"
export DELTA_DIR="$PWD/_build/da1/delta" LAYOUT_DIR="$PWD/_build/da1/layout" LOCUS_DIR="$PWD/_build/da1/locus"
dir=$(mktemp -d "$PWD/_build/da1/js.XXXXXX")
git clone --no-local -q . "$dir"
cd "$dir"
export TMPDIR="$dir/_build/tmp"
mkdir -p "$TMPDIR"
node --version
bash scripts/ensure-deps.sh
moon check --target js --deny-warn ./src ./src/app
bash scripts/test-moon.sh --target js ./src ./src/app
```

## 门禁结果

[Linux 实测](linux-ci.txt)用时 7 分 7 秒，三后端各 121 项、六根归档及 232 项故障注入通过。[macOS 实测](mac-ci.txt)用时 16 分 43 秒，三后端各 121 项、六根归档、57 项 XCTest 及 336 项故障注入通过。两组退出 0，警告 0。Android 专用作业、托管环境、签名真机和线上认证均不在该通过范围。
