# iLife798 iOS 客户端（SwiftUI · 可自签侧载）

一个精简的 iLife 798 手机端，**核心就是开始洗浴 / 结束洗浴**，另外带了设备列表、扫码加设备、钱包账单只读、积分任务（需要签名盐）。

不是官方 App，也不含任何破解逻辑——它只是按官方接口协议自己实现了一个客户端，登录用自己的手机号和短信验证码。

---

## 一、现成 ipa（推荐）

最新的可用 ipa 直接挂在 **Releases**：

- `ILife798-v1.0.0-adhoc.ipa` —— 已 ad-hoc 重签，Sideloadly / 爱思助手 / TrollStore 直接装；不需要开发者证书；
- `ILife798-v1.0.0-unsigned.ipa` —— 未签名原始包，自带证书自己签。

首次打开若提示「未受信任的开发者」：设置 → 通用 → VPN 与设备管理 → 信任该描述文件。Bundle ID 建议在自己的签名工具里改成唯一值，不影响接口。

**登录协议（2026-11 起服务端强制验签）**：登录必须伪装成官方 iOS 客户端身份——`User-Agent: iLife798/3.1.9 (iPhone; iOS 17.0; Scale/3.00) iOS_ilife798_3.1.9`、`VersionCode: 3.1.9`、**不发** `ApplicationType`；查询串只带 `?sign=md5("authCode=<短信码>&un=<手机号>" + 登录盐)`，请求体只带 `authCode` 与 `un`。本工程已按此实现，登录拿到的 token 不绑定登录身份，后续设备接口照常。

功能对照：

| 功能 | 状态 | 接口 |
| --- | --- | --- |
| 手机号 + 图形码 + 短信登录（设备通道） | ✅ | `POST /acc/login/code`、`POST /acc/login` |
| 设备列表 | ✅ | `GET /ui/app/master` |
| **开始洗浴** | ✅ | `GET /dev/start?did&upgrade=true&ptype=91&args=&rcp=false&cnt=1` |
| **结束洗浴** | ✅ | `GET /dev/end?did` |
| 运行状态显示 | ✅ | `GET /ui/app/dev/status?did&more=false` |
| 扫码加设备 | ✅ | `GET /qr/use?id` + `GET /dev/favo?did&remove=0` |
| 钱包 / 账单（只读） | ✅ | `GET /acc/wallet/owner?all=true`、`GET /bill/lst-owner` |
| 积分任务 / 签到 | ⚠️ 需签名盐 | `GET /acc/score/mission-lst`、`POST /acc/score/score-send` |
| 支付宝充值 / 退款 | ❌ 不做 | 需要官方商户授权与支付宝 SDK |
| 推送、官方云存档 | ❌ 不做 | 侧载包没有 APNs 描述文件 |

---

## 二、路线 A：有 Mac（最快 3 分钟）

```bash
brew install xcodegen          # 只需要装一次
cd ilife798-ios
chmod +x scripts/build-unsigned-ipa.sh
./scripts/build-unsigned-ipa.sh
# 产物：build/dist/ILife798-v1.0.0-unsigned.ipa
```

也可以直接双击打开发布：装好 xcodegen 后 `xcodegen generate`，用 Xcode 打开 `ILife798.xcodeproj`，选真机 → Product → Archive → 导出（此时 Xcode 会用自己的开发者账号签名，导出的就是可直接安装的 ipa，连 Sideloadly 都省了）。

要求：Xcode 16 或更新（工程用了 iOS 16 部署目标，Swift 5 语言模式）。

## 三、路线 B：没有 Mac（GitHub Actions 免费出包）

1. 在 GitHub 新建一个**私有**仓库（不要公开，这是自用工具）。
2. 把 `ilife798-ios/` 里的全部文件推上去（含隐藏目录 `.github/`）：
   ```bash
   cd ilife798-ios
   git init && git add -A && git commit -m "init"
   git branch -M main
   git remote add origin https://github.com/<你的用户名>/<仓库名>.git
   git push -u origin main
   ```
3. 打开仓库的 **Actions** 标签，`build-ios-ipa` 会自动跑（约 3–5 分钟）。
4. 跑完点进这次运行，页面底部 **Artifacts** 下载 `ILife798-unsigned-ipa.zip`，解压得到 `ILife798-v1.0.0-unsigned.ipa`。

私有仓库同样有免费 Actions 额度（macOS 机器按 10 倍计费，一个月 2000 分钟额度，这个工程一次约 3 分钟 = 30 额度，够用几十次）。

## 四、签名安装（你说你自己会签，这里是参数备忘）

- Sideloadly（Windows/Mac）：拖入 ipa → 填 Apple ID → Start。免费账号签名 7 天有效，到期重签一次。
- AltStore / SideStore：同上，可自动续签。
- ESign / 轻松签 + 企业证书：直接导入 ipa 签名安装，注意证书稳定性。
- 签名时 Bundle ID 可以改成任意唯一值（例如 `com.你的名字.ilife798`），不会影响接口使用。

装好后第一次打开：**设置 → 通用 → VPN与设备管理 → 信任你的开发者证书**。

---

## 五、App 内使用流程

1. 打开 App → 填手机号 → 点验证码图片刷新 → 填图形码 → 点「获取」收短信 → 填短信码 → 通道选「设备控制」→ 登录。
2. 「设备」页能看到账号下收藏的设备。每台设备两个按钮：
   - **开始洗浴** → `GET /dev/start`
   - **结束洗浴** → `GET /dev/end`
3. 右上/下拉刷新可同步运行状态（`运行中` / `空闲`）。
4. 没有设备时点左上「扫码」，扫设备机身上的二维码 → 自动 `/qr/use` + `/dev/favo` 加入账号。

## 六、参数（设置页可改，不用重编译）

| 项 | 默认值 | 说明 |
| --- | --- | --- |
| 网关 | `https://i.ilife798.com/api/v1` | 必须到 `/api/v1` 为止 |
| 版本号 | `3.1.10` | 官方 2026-10-20 起强制核验，别往低改（低于 3.1.9 直接回"请升级"） |
| UA 前缀 | `iOS` | 实际 UA：`iOS_ilife798_3.1.10`，可切 Android |
| 积分签名盐 | 空 | 见下一节 |

每次请求都会带齐四个头：`User-Agent`、`VersionCode`、`ApplicationType`（`1,1` 设备通道 / `1,5` 积分通道）、`The Authorization: <裸 token>`（无 Bearer）。缺 `VersionCode` 或 `cnt=1` 时 `/dev/start` 会回「启动失败：请升级最新版app」——这就是老版本第三方客户端在 10 月后集体失效的原因。

## 七、积分为什么默认不可用

积分提交接口 `POST /acc/score/score-send` 要求 query 里带签名：

```
timeBucket = 10 * (nowMs / 10000)
sign = md5( adId + timeBucket + token末8位 + uid末8位 + salt )
```

`salt` 是服务端下发的私有常量，公开仓库里全都在构建期靠 `secrets.properties` 注入、示例文件留空、代码无兜底。也就是说：谁能拿到盐，谁才能刷积分；拿不到就只能做设备控制——设备启停与账单完全不校验签名。

所以这个工程的做法是：盐留空 → 积分页提示不可用；你在「设置 → 积分签名盐」填进去后立刻生效，无需重新编译。

## 八、排错

| 现象 | 原因 / 处理 |
| --- | --- |
| `-99 登录状态已过期` | token 失效，退出重登 |
| `-100 系统错误` | 图形验证码不对或过期，点图片刷新后重填 |
| `启动失败：请升级最新版app` | 版本头低于 3.1.9（本包发的是 3.1.10），或 `cnt=1` 缺失（设置页确认版本号） |
| `请升级最新版应用`（登录时） | 请求里塞了 `cid` 广告渠道，本工程已不带 |
| 扫码提示二维码失效 | 设备已被别的账号绑定，先在官方端解绑 |
| 设备列表空 | 账号下没有收藏设备，用扫码添加 |
| 编译报 `xcodegen: command not found` | `brew install xcodegen` |
| Actions 报 signing 错误 | 工程默认 `CODE_SIGNING_ALLOWED=NO`，出的是未签名包，属正常 |

## 九、目录

```
ilife798-ios/
├── project.yml                     # XcodeGen 工程描述（唯一工程定义）
├── Sources/
│   ├── ILife798App.swift           # 入口 + TabView + 顶部提示
│   ├── AppConfig.swift             # 网关/版本/UA/盐（UserDefaults 可改）
│   ├── ApiClient.swift             # 全部接口 + 宽松 JSON 解析
│   ├── Signer.swift                # md5 签名（积分用）
│   ├── Session.swift               # 登录态/设备/钱包/积分 状态管理
│   ├── LoginView.swift             # 手机号+图形码+短信码
│   ├── DevicesView.swift           # 设备列表 + 开始/结束洗浴
│   ├── MissionsView.swift          # 积分任务
│   ├── WalletView.swift            # 钱包 + 账单只读
│   ├── SettingsView.swift          # 参数、日志、退出
│   └── ScannerView.swift           # AVFoundation 扫码
├── scripts/build-unsigned-ipa.sh   # archive → Payload → ipa
└── .github/workflows/build-ios.yml # 零 Mac 出包
```

## 十、边界

- 自签/侧载包与官方 App 无关，账号风控、设备保修、支付纠纷都不由这个客户端负责；登录用的是你自己的手机号和短信码。
- 不碰资金链路（不实现充值/退款/提现），钱包页只读。
- 服务端随时可能改协议或加校验，改法是调 `Sources/ApiClient.swift` 与「设置」页参数，不用改工程结构。
