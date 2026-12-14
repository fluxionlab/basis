# M-02 O1 本机验证

检查点 0851b15。在主仓下新建 `_build/credential-entry/o1/check` 干净克隆，把 `DELTA_DIR`、`LAYOUT_DIR`、`LOCUS_DIR` 和 `BASIS_JAVA_DEPS` 分别指向主仓的三个依赖和 `_build/android-source-check`。仅使用合成数据。真实系统建议、登录选择器和外部服务均未调用。

## 接入与环境

- macOS arm64，Node 26.13.0、Apple Clang 21、Xcode 27.2 (27B52)、iPhone 18 Pro 27.2 模拟器。moon 0.1.20261207，moonc 1.0.0-rc2+ca74ebe6d。delta 77b41bb、layout c36d709、locus bb7d918。重新核对了生成接口中的子作用域、释放和严格清理，以及 L2 接缝中 UTF-16、持有和退役约定。没有引入新的 MoonBit 导出、帧或事件种类。
- 主仓 `bash scripts/ensure-deps.sh`、`moon version --all`、`bash scripts/test-native-host-gate.sh`、`bash scripts/update-mbti.sh` 和 `git diff --exit-code -- '*.mbti'` 均退出 0。干净克隆重新执行依赖和接口检查，无差异。
- 在克隆根运行 [verify-examples.sh](verify-examples.sh)，从[接入说明](../../run.md)提取两个独立调用例，分别编译。iOS 设备与模拟器 arm64、部署目标 16，两个调用端各产生两个对象。Android JDK 17.0.21.1 以 API 35、Credentials 1.5.0 和注解 1.3.0 编译全部生产源，再独立编译调用例，检查 javap 中入口与提示、ID 重置调用。三份 JSON 和 XML 示例解析通过，应用、域名与服务对应且默认关闭。退出 0。Android 源集与 iOS 目标按现有门禁隔离回放实现。验证码入口只选择业务 key，不依赖 Passkey 服务。
- Q-10 尚需 [接入说明列出的追验](../../run.md#q-10-追验)。未发现本机 Android SDK、NDK、Gradle、adb 与设备，未构建 APK、运行 Gradle 单测或 Android 设备回放。未获授权的隔离关联域、签名测试身份与真实服务未用，未进行真实短信、系统建议、选择器、端到端或真机堆趋势实测。Linux、远程作业未跑。Android 代码和设备测试的真实编译不代表实机行为。

## F 和 W 回放

输入来自 [otp_fill 和 w1](../../../../src/app/editor_wbtest.mbt)，原动作表编译为两端测试数据。[内存记录](memory.txt)和 [iOS 记录](ios.txt)是本次干净检出 CI 的摘录。可在仓根执行以下比较，完整 W1 另由 `scripts/check-editor-coverage.py` 与独立窗口参考逐步核对。

```bash
python3 scripts/check-code-entry.py moon docs/credential-entry/evidence/cycle-2/memory.txt
python3 scripts/check-code-entry.py ios docs/credential-entry/evidence/cycle-2/ios.txt
```

- F 共 9 步和一次关闭。普通 A、空 B、C 同次挂载，只有 B 设置系统属性。聚焦后版本为 1。一次原生替换将版本升为 2，UTF-16 选区 [6,6]，焦点未丢，无组合。重复通知和空闲帧都保持版本 2。换序为 BAC 后对象、tag 2 和内容未变，基于版本 1 的写入被拒。移除后为 AC，旧对象无提示、失焦、无监听，旧 tag 的新版本快照被拒。每步按字段读原生属性、当前快照和业务状态，检查几何、实例和焦点以及无在途登录。追加独立挂载验证切换、交接、禁用与旧控件清理。
- F 的 work 为当步提交尝试、累计宿主文本测量、框写入、值写入。stats 按 [BasisStat](../../../../platforms/shared/basis.h) 和 [Editor 计数](../../../../platforms/shared/editor.h) 的 0–33 项，native 为累计原生排版、控件测量、快照、输入仲裁。内存和 UIKit 九条记录除 native 外逐项一致。首挂、换序和移除各一批，其余零批。填充仅增加一次事件、一次订阅读取，布局、命令和字节不增。快照共两次，零文本或选区回声。总布局求解 3，缓存命中和未命中 5 和 6，框 9，命令 15，896 字节。移除 B 后相对三行的作用域减少 3，效果、边和布局节点各减少 1，队列为零。UIKit 原生排版累计 9，控件测量 0，输入仲裁 1。
- W 沿用 W1 n=32、scale=2，初始只选 key 1。八步的几何、拓扑、工作量和 43 项统计在内存与 UIKit 一致。step 3 保留五对象，step 4 对象集合相同但键为 10..14，全部清空。step 5 旧 tag 快照失败且无提交。step 6 再次复用相同集合，仅 1 以新 tag 11 恢复提示。回到起点后带未处理滚动关根。分配上限 5，累计复用 10，无焦点变化。Android 设备测试还对比每次复用前后的自动填充 ID。
- 关根前后复用既有清理断言，检查当前根的行作用域与布局释放、控件移除、调度和引用清空。没有下一帧，没有画布或指针路由。K2 此次实测 25 条、86 步与 c1 脱敏记录逐行相符，旧确认、重复回调和关闭后的结果仍未生效。

## 负控

- 在 iOS 仅暴露字段选择属性、尚未接入控件时，以编辑器回放目标串行运行 `-only-testing:BasisTests/EditorTests/testOneTimeCode` 和 `-only-testing:BasisTests/EditorTests/testWindow`。xcodebuild 退出 65，两个断言均在指定字段的 `textContentType` 实际为空、期望 one-time-code 处失败。接线后相同两项退出 0。原始负控结果为主仓 `_build/hosts/run.7SwvvS/tests.xcresult`。最终干净克隆整组另验。
- 将内存和 iOS 记录中 F step 3 的输入数从 2 改为 3，各次 `check-code-entry.py` 均退出 1 并指向 F step 3。另在仓内归档副本中逐个改名 Android 的 `EditorTest.oneTimeCode`、`WindowTest.windows`，`check-android-results.py editorTest reports` 逐项报缺失，退出 1。以本次 31 条 XCTest 已发现方法重构符号列表，向 `test-ios.sh` 的必需用例判断分别隐去 `testOneTimeCode`、`testWindow`，两次均报 Missing one-time code test。此项只验证发现条件，实际二进制与 xcresult 比较由完整 G 执行。

## G 完整门禁

2026-12-14 01:42:08–01:59:12，在上述干净克隆运行一次 `bash scripts/ci.sh`，17 分 04 秒，退出 0，零编译警告。见[门禁摘录](gates.txt)，完整日志在主仓 `_build/credential-entry/o1/ci.log`。对应六套 C11 回放均核对 7 回调，编辑回放根 11 导出，其他根 10 导出。三个后端各 120/120，JNI 21 个方法、7 个回调。Android 三个根的所有权门禁均核对 69 个引用字段、17 处捕获，零违规。控件的弱引用组合监听器在 autofill 更换 Editable 后继续挂接，所有权门禁核验 watchMarks 和 detach 的注册与移除位置。editorTest 字节码发现 27 项，含两条验证码入口测试和登录。iOS 设备和模拟器链接含平台提示常量、入口及登录 API。XCTest 五组依次 31、3、9、9、5 项通过，原有编辑器 93 条、交接 7 条均通过。隔离故障注入共 336 条命中，包括 F 提示丢失、W 错误复用提示和 K2 过期成功。上游和干净克隆工作树均无改动。
