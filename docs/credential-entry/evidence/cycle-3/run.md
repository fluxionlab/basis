# M-02 O1 返修实测

产品检查点 be79d5e，针对 CE-C2-01。未更换输入、契约、平台级别或服务配置。

## 旧自动填充身份隔离

先运行 c2 验收留下的 Rebind.java，复现两次换绑各有 5 个旧 ID，合计只有 5 个不同 ID，退出 1。修改后用原 probe.py 对新 bind 重新提取，原断言两次均为 0，15 个不同 ID，退出 0。

现已将相同行为检查放入本机 [check-editor-java.sh](../../../../scripts/check-editor-java.sh)。[新增检查](../../../../scripts/check-editor-autofill.py)对固定的 [API 35 View.java](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-15.0.0_r1/core/java/android/view/View.java#L10201-L10224) 校验 SHA-256 后提取四个方法。保留平台的 getAutofillId、getAutofillViewId、setAutofillId 和 findViewByAutofillIdTraversal，连同当前生产 Field.bind 在 JDK 17 上执行。五个对象按顺序绑定三组业务键和 tag。每轮读取身份，检查集合交集并对每个对象执行旧 ID 查找。前提是对象已脱窗、上下文按需分配唯一非虚拟 ID。UI、日志和服务被隔离。真实设备上的窗口挂接、服务送达与系统分配仍由单独的设备验证负责。

在仓根按下列命令可重跑修复前后对照，JDK 和 API 路径同[接入说明](../../run.md)。[结果](rebind.txt)包括启用 key 1 和普通输入两种情况。两者在原代码下 step 4、6 均命中 5 个旧 ID，修复后各步均为 0，累计不同 ID 依次 5、10、15。再让新代码仅在 tag 大于等于 11 时漏掉显式赋值，第一次复用通过，第二次复用被拒。篡改源码缓存同样被拒。

```bash
set -eu
export PATH="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}/jdk/Contents/Home/bin:$PATH"
mkdir -p _build
d=$(mktemp -d "$PWD/_build/code-rebind.XXXXXX")
export TMPDIR="$d"
file=platforms/android/app/src/main/java/lab/fluxion/basis/EditorColumn.java
git archive be79d5e scripts/check-editor-autofill.py "$file" | tar -xf - -C "$d"
git show 8b32539:"$file" > "$d/$file"
rc=0
(cd "$d" && python3 scripts/check-editor-autofill.py) > "$d/red.txt" 2>&1 || rc=$?
test "$rc" = 1
grep -F 'step=6 live=5 stale=5 oldHits=5 distinct=5' "$d/red.txt"
git show be79d5e:"$file" > "$d/$file"
(cd "$d" && python3 scripts/check-editor-autofill.py)
```

## 同类范围

按 [EditorColumn.apply 和 Field.bind](../../../../platforms/android/app/src/main/java/lab/fluxion/basis/EditorColumn.java) 及 DEX 控件枚举核对。Android 仅有一种编辑字段。窗口离开并立即换绑走 detach、bind、addView，覆盖目标变普通、普通变目标和普通互换。在换绑且已有安装值时先显式赋回当前 ID，再清空。这样能触发 API 35 对显式 ID 的重置，下一次读取由系统按需分配。没有保留旧 ID 的池或额外系统服务依赖。单独清空提示不能使自动生成的 ID 退役。

初建和交接时构造新对象，永久删除不再绑定，同 tag 的移动只调整视图顺序。它们均未进入已安装字段的复用分支。保留 WindowTest.windows 原有的三组五 ID 不相交断言，在 EditorTest.oneTimeCode 增加同一绑定的 ID 在聚焦、填充和重排中保持不变的断言。UIKit 没有这类系统 ID。检索各任务运行记录未见同因复发。

## K1、K2 和 G 回归

使用 be79d5e 仓内干净克隆 `_build/credential-entry/o1-r1/check`，按 [c2 的路径设置](../cycle-2/run.md) 指向同一主仓依赖。主仓与干净检出 `bash scripts/ensure-deps.sh`、`bash scripts/update-mbti.sh`、`git diff --exit-code -- '*.mbti'` 均退出 0，无生成接口差异。moon 0.1.20261207、moonc 1.0.0-rc2+ca74ebe6d，delta 77b41bb、layout c36d709、locus bb7d918 干净。主仓分派自测通过。克隆中执行 `bash docs/credential-entry/evidence/cycle-2/verify-examples.sh`，退出 0。两端验证码与登录各自独立编译，三个 JSON 和 XML 片段解析通过。JDK 17.0.21.1、API 35、Credentials 1.5.0，iOS arm64、部署目标 16，设备与模拟器各编译两份对象。

02:20:56–02:38:03，干净检出 `bash scripts/ci.sh` 17 分 07 秒，退出 0，零编译警告。见[门禁摘要](gates.txt)，本机原始日志位于主仓 `_build/credential-entry/o1-r1/ci.log`。三后端各 120/120，六套 C11 回放、JNI 21 方法和 7 回调。Android 三个根引用检查零违规，editorTest 实编并发现 27 项，新增 API 35 检查实测两种配置各 15 个不同 ID。XCTest 五组依次 31、3、9、9、5 项通过。隔离故障注入 336 项按预期被拒。

本次 CI 的三后端内存 F/W 与 [c2 记录](../cycle-2/memory.txt)、UIKit 的 F/W 与 [c2 记录](../cycle-2/ios.txt)、K2 25 条路径 86 步与 [c1 记录](../cycle-1/ios.txt) 各自逐行相同。对照内存时首次取到完整日志中的 UIKit 同名前缀，限定到三后端测试段后重新核对，三个后端的整组输出均匹配。填充后版本 2、选区 [6,6]，不回声，无在途登录。八步窗口回放提示随 tag 1、0、11 变化，聚焦和重排同一绑定，换绑两次均各复用五个对象。增量读数、清理断言同 [c2 测法](../cycle-2/run.md)，没有新增持有或调度。

本机仍缺完整 Android SDK、NDK、Gradle、adb、设备和授权真实服务。未运行 Android APK、设备自动填充、真实建议、登录选择器和端到端、真机内存、Linux 与远程 CI。保留 `BASIS_ANDROID=required bash scripts/ci.sh` 的设备断言及[原追验清单](../../run.md#q-10-追验)，API 源码切片不抵扣设备验证。
