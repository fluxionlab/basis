# M-04 4.1（c5）· 交付版本锁定、R-05 全量复核与支持范围收口证据

2026-12-14，锁定交付源码提交 `cc7be6faa26fc7f36d6ab09c46eec021a6bcc03f`（`cc7be6f..HEAD` 在 `src/`、`platforms/`、`scripts/`、`moon.mod`、`moon.work`、`README.mbt.md`、`.github/workflows/ci.yml` 上零差异），三上游只读且与 [`.github/workflows/ci.yml`](../../../../.github/workflows/ci.yml) 锁定 SHA 完全一致。

## 证据索引

- [外部准入全量脱敏探测](eligibility.txt)：当轮重新探测全部 5 类 R-05 外部准入条件（物理 iOS/Android 真机 `0/6`、iOS 真机代码签名身份 `0`、Android SDK/NDK/Gradle/adb/模拟器缺失且三场景 `build-android.sh` 均退出 1、`origin` 与 `gh run list` 匹配交付提交的托管 CI 作业为 `0`、隔离自动填充与 Passkey 认证环境缺失），UUID 扫描命中 `0`。
- [本地一致性与桌面 JNI 核验](consistency.txt)：`update-mbti.sh` 零差异、`test-native-host-gate.sh` 通过、三阶段 K2 原始记录（[cycle-4](../cycle-4/README.md)）以 `cc7be6f` 复算逐字节一致、`check-button-java.sh`（`counter`/`article`/`canvas`）、`check-editor-java.sh`（27 项 + API 35 `View.java` 自动填充 ID 6 组）、`check-android-owners.sh`（28 类 0 违规）、`verify-examples.sh`、`packages.py`（9/9）、以及基于本轮新鲜归档的 `desktop.sh`、`editor-jni.sh`、`canvas-jni.sh` 全绿。
- [macOS 统一门禁摘录](mac-ci-summary.txt)：`BASIS_IOS=required bash scripts/ci.sh`（Node `v22.24.0`、MoonBit `1.0.0-rc2+ca74ebe6d`、Xcode `27.2`）用时 996 秒（16 分 36 秒），退出 0、零警告、121×3、57/57 XCTest、全量故障注入通过、上游干净，UUID 已脱敏。
- [自动化脱敏、链接与数值自查](self-check.txt)：全目录扫描 UUID 命中 `0`、相对链接与锚点断链 `0`、[支持范围矩阵](../../support-matrix.md) 对原始 `cycle-4` 报告的 207 项指标交叉核对失败 `0`、零代码漂移。

## 最终支持范围与缺口处置

完整双平台三阶段支持范围表、全部指定指标汇总、5 类 R-05 缺口精确复跑命令与恢复前置条件见[双平台三阶段支持范围矩阵](../../support-matrix.md)及更新后的[移交核对表](../../handoff.md)。因 5 类外部准入条件均缺失且严禁擅自推送、使用生产身份或新增付费资源，本轮保持 M-04 `开放` 并在[验收记录](../../device-acceptance-acceptance.md#工作者提案)中提请独立复评。
