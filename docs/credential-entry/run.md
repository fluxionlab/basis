# 原生编辑器的验证码填充和 Passkey 登录

使用[稳定键编辑器](../keyed-editor/run.md)的应用根。应用负责配置身份、访问验证服务和处理结果。宿主通过系统 API 请求已有凭据的签名断言。登录不写入任何编辑框。默认样例没有域、签名测试身份或服务，不会自动请求登录。

## 独立启用验证码字段

在 editor 根首次挂载后、聚焦前，从 UI 线程选择**业务 key**。下面选择初始为空的 B，业务 key 为 66。每个宿主同一时间只标记一个字段，默认关闭。指定其他正数会切换目标，传 0 清除。重排、窗口内换绑和同一逻辑会话的宿主交接保留选择，目标不在窗口时没有控件带此提示。业务永久删除该字段并打算把同一 key 用于其他目的时，先清除配置。该入口不需要登录服务。

```objc
#import "Counter.h"

void configureCode(CounterController *host, BOOL enabled) {
    host.oneTimeCodeKey = enabled ? 66 : 0;
}
```

```java
import lab.fluxion.basis.CounterActivity;

final class CodeField {
    static boolean configure(CounterActivity activity, boolean enabled) {
        return activity.setOneTimeCodeKey(enabled ? 66 : 0);
    }
}
```

Android 返回值表示已接受配置。未挂载、非 UI 线程或负 key 返回 false。iOS 使用 [UITextContentTypeOneTimeCode](https://developer.apple.com/documentation/uikit/uitextcontenttype/onetimecode)，Android 使用单框的 [smsOTPCode](https://developer.android.com/reference/androidx/autofill/HintConstants#AUTOFILL_HINT_SMS_OTP) 提示，复用控件前在脱离窗口时显式赋回当前[自动填充 ID](https://developer.android.com/reference/android/view/View#setAutofillId(android.view.autofill.AutofillId)) 并清空，让下一次访问分配新 ID。[Android 15 的 View 实现](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-15.0.0_r1/core/java/android/view/View.java#L10201-L10224) 会忽略对隐式 ID 的直接清空。是否出现建议取决于系统、输入法和自动填充服务。这里无需短信读取权限。填入后只产生普通编辑快照，不发起 Passkey 请求，也不会表示认证成功。应用仍须独立完成业务验证。

## 先跑离线样例

从仓库根运行。下面的[模拟器调用端](../../platforms/ios/PasskeyTests.m)和[设备调用端](../../platforms/android/app/src/editorTest/java/lab/fluxion/basis/PasskeyTest.java)可直接重放。两者只在测试目标中替换系统展示和服务，保留真实 SDK 请求构造、回调适配、宿主交接和关闭。全程使用合成输入，无须域名、账号或网络验证服务。

在 macOS 使用完整 Xcode 和 iOS 17 以上可启动的 iPhone 模拟器。

```bash
set -eo pipefail
export PATH="$HOME/.moon/bin:$PATH"
bash scripts/ensure-deps.sh
bash scripts/build-button-root.sh editor replay
bash scripts/test-ios.sh "$PWD/_build/hosts/editor/button_native.c" 3 | tee _build/hosts/editor/ios.txt
python3 scripts/check-code-entry.py ios _build/hosts/editor/ios.txt
python3 scripts/check-editor-coverage.py --ios _build/hosts/editor/ios.txt
python3 scripts/passkey-journey.py check _build/hosts/editor/ios.txt
```

Android 使用[CI 的指定版本和设备](../../.github/workflows/ci.yml)，包括 API 35、JDK 17、Gradle 8.9。首次构建需要访问 Google Maven 和 Maven Central。工程引入 AndroidX Credentials 和 Play Services 适配包 1.5.0。完整命令会构建两套 ABI 并检查单测及设备测试报告。只有 SDK 声明与测试类库的开发机可按下节单独编译，不能由此推断设备测试通过。

```bash
BASIS_ANDROID=required bash scripts/ci.sh
python3 scripts/check-code-entry.py android _build/hosts/editor/android.txt
python3 scripts/passkey-journey.py check _build/hosts/editor/android.txt
```

验证码回放使用[共享编辑输入](../../src/app/editor_wbtest.mbt)和[独立计数对照](../../scripts/check-code-entry.py)。iOS 在 `EditorTests/testOneTimeCode` 和 `testWindow` 中执行，Android 在 `EditorTest.oneTimeCode` 和 `WindowTest.windows` 中执行。检查结果应含 `F=9 exits=1 W=8 failed=0 unknown=0`。F 用原生替换或 autofill 写入合成测试值，聚焦与填充各升一次编辑版本，光标在 UTF-16 第 6 位。重复通知和旧写不改变内容，移除后旧 tag 无效。W 复用五个控件时先清除提示，滚回后仅 key 1 的新 tag 恢复提示。两条都检查无在途登录。完整门禁还会运行内存对照、编译与测试发现检查及故障注入。

两端应分别发现 `PasskeyTests/testLogin`、`PasskeyTest.login`，比较结果为 `Passkey paths=25 passed=86 failed=0 unknown=0`。[共享输入和期望](../../scripts/passkey-journey.py)中每条路径从新宿主开始。每步 `counts` 的前六位按顺序为挑战请求数、系统请求数、服务验证数、服务取消数、系统取消数、当前在途数。后缀 `-` 表示没有业务结果，S、C、U、E 依次表示成功、取消、不可用、错误。路径 14 的第 7 步须保持 `222101C`，第 8 步变为 `222100CE`。这表明第一次请求的迟到确认没有替第二次请求登录。

仅做本地 Android 编译时，设置 `BASIS_JAVA_DEPS` 为已有的仓内类库目录绝对路径，默认取 `_build/android-source-check`。目录内需要 `jdk/Contents/Home` 的 JDK 17、`api35.jar` 和[测试编译脚本](../../scripts/check-editor-java.sh)所列的 JUnit 4.13.2、Hamcrest、AndroidX Test core 1.6.1、ext.junit 1.2.1、runner 1.6.2 类库。AAR 取其中的 classes.jar。脚本从 Google Maven 取真实 Credentials AAR 和注解 JAR，核对 SHA-256 并在当前检出的 `_build/credential-libs` 缓存。首次本机编译还会从 android.googlesource.com 取 Android 15 r1 的 View.java，核对 SHA-256 并缓存于同一目录。JDK 直接运行其中的身份分配、重置和查找方法与本仓 Field.bind。W 的三轮应各有五个活跃 ID，累计不同 ID 依次 5、10、15，旧 ID 与查找命中均为 0，选择 key 1 和未选择两种情况都要满足。这项检查隔离了视图挂接和系统服务，设备端仍需运行 `WindowTest.windows` 和 `EditorTest.oneTimeCode` 验证真实复用与同一绑定重排。

```bash
bash scripts/check-android-owners.sh
bash scripts/check-editor-java.sh
```

## 配置应用和验证服务

以下域名及大写占位符只说明配置形状。真实验证需要一套**已经获授权、完成关联且注册过测试 Passkey** 的隔离环境。仓库不会修改外部域、发布关联文件、安装证书或部署服务。

1. iOS 参考 [Apple 的 Passkey 登录说明](https://developer.apple.com/documentation/authenticationservices/supporting-passkeys)和[关联域配置](https://developer.apple.com/documentation/xcode/supporting-associated-domains)。对签名应用核对 Associated Domains 中的 `webcredentials:login.invalid`，以及该域 `/.well-known/apple-app-site-association` 中的应用标识前缀和 bundle ID。示例如下。

   ```json
   {"webcredentials":{"apps":["APP_ID_PREFIX.lab.fluxion.basis"]}}
   ```

2. Android 参考 [Digital Asset Links](https://developer.android.com/identity/credential-manager/prerequisites)。核对应用实际包名、对应签名证书的 SHA-256 指纹与 `/.well-known/assetlinks.json`，并核对应用的 `asset_statements` 元数据。实际联网的服务适配器需要应用声明网络权限。下面是凭据关联和应用配置的形状。

   ```json
   [{"relation":["delegate_permission/common.get_login_creds"],
     "target":{"namespace":"android_app","package_name":"lab.fluxion.basis",
               "sha256_cert_fingerprints":["TEST_CERT_SHA256"]}}]
   ```

   ```xml
   <!-- AndroidManifest.xml 的 application 内 -->
   <meta-data android:name="asset_statements" android:resource="@string/asset_statements" />
   <!-- res/values/strings.xml 的 resources 内 -->
   <string name="asset_statements" translatable="false">[{\"include\":\"https://login.invalid/.well-known/assetlinks.json\"}]</string>
   ```

3. 根据应用自己的验证服务实现 [BasisPasskeyService](../../platforms/ios/Passkey.h) 或 [Passkey.Service](../../platforms/android/app/src/main/java/lab/fluxion/basis/Passkey.java)。下列配置示例属于应用适配器，键名和 HTTP 路径可替换。保持默认关闭，确认关联、签名、测试账号和端点均已就绪再启用。

   ```json
   {
     "enabled": false,
     "rpId": "login.invalid",
     "application": "lab.fluxion.basis",
     "testAccountConfigured": false,
     "begin": "https://login.invalid/passkeys/options",
     "verify": "https://login.invalid/passkeys/verify"
   }
   ```

### 服务接口

所有入口和回调均在 UI 线程执行。网络请求在后台进行，完成后切回主线程。允许服务同步回调。适配器把失败转成明确的空结果，设置请求超时，在结束时释放网络任务和临时数据。

- `availableForDomain:application:` 或 `available` 只读本地配置。缺关联、签名、测试账号或服务配置就返回假，不发起网络请求。宿主另核对当前 bundle ID 或包名。该检查依赖应用提供的配置，无法检测远端关联文件的实时状态。
- `begin` 收到每次登录独立的 UUID。以它关联本次服务器会话和短期挑战，返回服务给出的 RP ID 和**原始挑战字节**。获取失败传 nil 或 null。宿主要求 RP 与配置一致。Android 按 [Credential Manager 登录格式](https://developer.android.com/identity/passkeys/sign-in-with-passkeys)转换为无填充 Base64URL。
- `verify` 收到同一 UUID 和平台断言。iOS 读取 credentialID、rawClientDataJSON、rawAuthenticatorData、signature、userID，按服务协议编码。Android 传递 SDK 的 authenticationResponseJson。参照[服务端认证说明](https://developers.google.com/identity/passkeys/developer-guides/server-authentication)，由服务器核对该次的一次性挑战、RP、允许的来源、凭据归属、用户验证策略和签名。只有收到本次明确的验证通过结果才回复真。拒绝回复假，传输或解析失败回复 nil 或 null。应用将会话保存在自己的服务层。
- `cancel` 终止该 UUID 对应的在途交换，清理本地关联。服务回调和业务完成处理不可强持有宿主。测试实现只供上述目标使用，应用构建不链接测试实现。

## 独立调用 Passkey 登录

在编辑器已挂载到窗口后，从登录按钮等明确操作调用。每个宿主同一时间接受一次请求。配置不完整、尚未挂载或已有请求时，本次调用直接得到不可用。处理结果的闭包由应用提供，避免捕获控制器或 Activity 的强引用。

```objc
#import "Counter.h"

void requestLogin(CounterController *host, NSString *rpID, NSString *appID,
                  id<BasisPasskeyService> service, BasisPasskeyCompletion receive) {
    [host signInWithDomain:rpID application:appID service:service completion:receive];
}
// 主动取消时调用 [host cancelPasskey]
```

```java
import java.util.function.Consumer;
import lab.fluxion.basis.CounterActivity;
import lab.fluxion.basis.Passkey;

final class SignIn {
    static void request(CounterActivity activity, String rpId, String appId,
                        Passkey.Service service, Consumer<Passkey.Result> receive) {
        activity.signInWithPasskey(rpId, appId, service, receive);
    }
    // 主动取消时调用 activity.cancelPasskey()
}
```

| 观察结果 | iOS | Android |
|---|---|---|
| 服务确认一次 | BasisPasskeySuccess | SUCCESS |
| 主动或系统取消 | BasisPasskeyCancelled | CANCELLED |
| 配置缺失或平台明确不可用 | BasisPasskeyUnavailable | UNAVAILABLE |
| 挑战、断言或验证失败，及其他平台错误 | BasisPasskeyError | ERROR |

Android 的 NoCredential、Unsupported 和 ProviderConfiguration 属于不可用。iOS 的 NotHandled 和 NotInteractive 属于不可用，Canceled 归取消。当前 iOS SDK 没有专门表示登录无凭据的错误码，不能由通用错误或取消推断账号状态。宿主卸载、窗口交接或配置变化导致旧宿主退出时，旧请求静默取消，已在途的旧回复不能推进新请求。

## Q-10 追验

- 运行上面的 Android 专用命令和 `BASIS_IOS=required bash scripts/ci.sh`，另在 Linux 运行 `bash scripts/ci.sh`。保存对应版本、平台、编译及测试数量和脱敏结果。远程 CI、Android 安装与设备回放、真机内存趋势均需独立核验。
- 在已授权的隔离双端设备上运行调用了 `configureCode` 或 `CodeField.configure` 的 editor 根，使用已配置的系统键盘或自动填充服务和获准的合成测试建议。聚焦 B 并接受建议，核对平台是否显示、是否只填入 B、单次版本递增、末尾选区、保持焦点及登录次数零。关闭提示后复查普通字段。缺少授权环境或系统建议时单列未跑，不能以合成替换推断真实建议可用。不要发短信、读取真实验证码或记录码值。
- 在已授权的隔离双端设备上使用上述真实配置与真实服务调用入口。分别核对缺配置、系统选择器展示、用户取消、无可用凭据、服务拒绝和确认。选择器出现和取得断言时成功计数仍为零，服务确认后恰为一。另在等待挑战、选择器、服务验证时分别取消、卸载和交接，确认旧回复无效。关闭后检查在途和引用，按[架构指南](../mobile-architecture-overview.md)核对反复挂卸趋势。
- 只记录阶段、计数、系统错误类别和结果。挑战、断言、账号、签名材料、令牌和含身份信息的截图均不进入证据。离线重放不能证明真实关联、选择器体验和服务端到端登录。
