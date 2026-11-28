# Stelyra Agent — standalone cleanup checkpoint — 2026-08-31

This checkpoint is based on the Luna deployment branch/workspace that successfully built and deployed the Runtime/Admin containers to the LAN and installed an iOS Debug build, followed by the standalone-product cleanup requested after device review.

## Current product identity

Stelyra Agent is now treated as an independent iOS application, not as a new tab or modification of the old Stelyra/Interstellar app.

- Bundle ID: `com.xiaoguiwk.stelyraagent`
- Display name: `Stelyra Agent`
- Server user creation: only after **Sign in with Apple**
- First launch: local state only; no server account/wallet is created
- Main product surface: single Stelyra Agent conversation UI based on `interstellar_astro_agent_prototype_v3`
- Runtime URL for the current LAN Debug configuration: `http://192.168.0.103:8787`

## Device-review issues addressed

### Standalone app identity
- Removed the old tab-shell startup path (Today / Charts / Ask / Profile).
- `RootView` now launches only `StelyraAgentChatView`.
- Replaced the old app Bundle ID with `com.xiaoguiwk.stelyraagent`, so the new app can coexist with the old app instead of overwriting it.
- Removed the old Interstellar iCloud entitlement from the Agent app.

### Apple sign-in source configuration
- Added `com.apple.developer.applesignin = Default` entitlement.
- Added Sign in with Apple system capability to the Xcode target.
- Runtime/App Store bundle defaults now use `com.xiaoguiwk.stelyraagent`.
- See `docs/APPLE_SIGN_IN_SETUP.md` for the Apple Developer/App ID/provisioning maintenance checklist. Real-device Sign in with Apple is now confirmed working on the current independent app.

### Chat UI / prototype alignment
- Added an explicit top bar with Credits, History and More buttons.
- More menu now exposes Profile, Profiles, Account, Credits, Settings, Privacy, Legal and Support.
- Added local conversation history: create, switch and delete conversations.
- Replaced the native `+` menu with the prototype-style 2×2 bottom sheet: Charts / Themes / Assets / Profiles.
- Added keyboard dismissal via interactive scroll, background tap and keyboard Done button.
- Maintained Draft Context chips rather than sending Chart/Theme/Profile selections immediately.

## Legacy isolation completed

The production target no longer compiles or references the old application shell/services.

Removed from the Stelyra Agent production source/resource path:

- legacy Commerce / anonymous-user purchase pipeline
- old `Transaction.updates` consumer
- old AI report generation / pending-report polling
- old Interstellar Relay fallback
- legacy AppModel / Today / Ask / Reports / Profile / Charts UI
- ContentKit and private report/copy-catalog resources
- old premium subscription StoreKit products
- old iCloud backup surface

`stelyraagent-ios/ios/project.yml` intentionally uses an explicit source whitelist. Do not replace it with an `App/` wildcard.

The Xcode project was additionally pruned of 258 unreachable/orphaned PBX objects. A pre-existing PBX defect was also found and fixed: five Stelyra Agent files were referenced by build phases/groups without corresponding `PBXFileReference` objects.

## Clean reusable astrology layer retained

The standalone target still reuses only deterministic capabilities needed by Stelyra Agent:

- AstroCore / Swiss Ephemeris
- relationship chart calculation service
- ChartDefinition / Theme / AstroTerms
- chart rendering and formatting
- Agent local tool executor / evidence / assets / planners

No old cloud AI/report/account behavior is retained merely for compatibility.

## StoreKit test identity

The local StoreKit configuration now uses the independent consumable:

```text
com.xiaoguiwk.stelyraagent.credits10
```

Legacy `premium_monthly` / `premium_annual` products are not inherited. Any future subscription catalog must be defined explicitly as Stelyra Agent product policy.

## Fresh source verification

Final standalone-clean source verification:

- Runtime core: **112 passed, 0 failed** via `npm run test:core`
- iOS contracts: **74 passed, 0 failed** via `pytest -q stelyraagent-ios/tests`
- iOS independent-app contracts: included in the 64-pass total, including no orphan legacy PBX refs and no dangling PBX object IDs
- Swift parser: **42 / 42 Swift files parsed successfully** via `swiftc -frontend -parse`
- Admin contracts: **5 passed, 0 failed** via Node test runner
- Production code legacy scan: no legacy Relay/Commerce/report/ContentKit/private-copy symbols found in the active iOS/Runtime/Admin/deploy source/config paths
- PBX file-reference sanity scan: no referenced source/resource file was missing

## Deployed LAN baseline

- Runtime: `http://192.168.0.103:8787` — healthy
- Admin: `http://192.168.0.103:8788` — running
- Runtime/Admin `linux/amd64` images built on Mac/Colima and transferred to NAS
- iOS Debug build installed and launched on the test iPhone; the old Interstellar app remains installed beside it
- Runtime `.env` has the user-provided DeepSeek key; the enabled product model resolves to DeepSeek Flash with low reasoning

The deployed Runtime image is `stelyraagent/runtime:deepseek-flash-low-20260830`; the Admin image remains `stelyraagent/admin:0c4d10e`.

The NAS Runtime `.env` must also be checked before Apple login testing so these values match the new independent app identity:

```env
APPLE_CLIENT_ID=com.xiaoguiwk.stelyraagent
APP_STORE_BUNDLE_ID=com.xiaoguiwk.stelyraagent
IAP_PRODUCT_CREDITS_JSON={"com.xiaoguiwk.stelyraagent.credits10":10}
```

Do not place real provider/Apple secrets in Git or delivery ZIP files.

## Still requires real-environment validation

1. Fill the RevenueCat iOS Public SDK Key in the ignored local xcconfig described in `docs/REVENUECAT_SETUP.md`, then verify the real Offering/paywall.
2. Keep the chosen provider API key only in the NAS Runtime `.env`; the live DeepSeek smoke and device Agent runs are now verified.
3. Continue the full question → tool → local chart → evidence → resume → final → save → ACK → Credit commit flow for any new interaction shape.
4. Create/confirm the final App Store Connect IAP(s) for the independent Stelyra Agent app before Sandbox/TestFlight IAP testing.

## Luna real-environment update — 2026-08-31

- Runtime `stelyraagent/runtime:deepseek-flash-low-20260830` is healthy on `192.168.0.103:8787`; Admin remains reachable on `192.168.0.103:8788`.
- NAS identity/IAP configuration is aligned to `com.xiaoguiwk.stelyraagent` and `com.xiaoguiwk.stelyraagent.credits10`; DeepSeek is configured as `deepseek-v4-flash` with `reasoningEffort=low`.
- Runtime core: **112 passed**; Admin: **5 passed**; iOS contracts: **74 passed**.
- Final Xcode device build, installation and launch passed on the connected iPhone 12 mini. Simulator testing was not run per the device-only requirement.
- RevenueCat SPM resolved to **5.87.1** and the user's public-key file is present locally and ignored; Offering/paywall and real StoreKit purchase remain untested.
- The final physical UI run passed **9/9**: Agent root, History, More, Profiles/location picker, Plus, keyboard Return/newline, tap dismissal, downward-swipe dismissal and existing composer behavior.
- Physical Agent coverage passed consent/out-of-scope, missing-person clarification, short/random clarification, two-person Synastry with Love theme, local chart assets/Chart Detail, and two committed DeepSeek runs. A follow-up answer was acknowledged by Runtime but was not observed by one UI visibility assertion; random-option continuation remains `SOL_RECOMMENDED` after repeated model clarification.

No new product architecture phase is required before these integration checks.

## 2026-11-28 待办：个性化 Try asking 生成

- [ ] 设计并实现根据用户过去提问偏好**生成新问题**的机制。当前主页只在四个默认问题中随机展示和切换；不得把旧问题原文抽出当作“动态生成”。
- 设计时先明确本地账号数据隔离、偏好提取与更新、生成频率、缓存和去重；保持聊天记录在 iPhone 本地，不在后台上传完整历史或自动产生收费 Agent Run。生成失败时回退到四个默认问题。

## 2026-11-28 待办：访客与本地账号数据隔离

- [ ] 退出 Apple 登录后，立即隐藏本机历史聊天、资料及其衍生内容；本地文件继续保留，不因退出而删除。重新登录后，只自动显示归属该 Apple 账号的本机记录和资料；访客不能查看或新增这些内容。切换到不同 Apple 账号时不得显示前一个账号的数据。现有无账号标记的本地数据需先设计安全归属/迁移方式，避免误归属。用户确认此项暂列待办，当前行为尚未实现，不得在隐私说明中声称已完成账号隔离。

## 2026-11-28 输出长度与 History 检查点修复

- Runtime 普通回复目标为约 800–1,500 字符，最终渲染文本上限为 4,000 字符；在交付前验证完整渲染结果，超限走一次修复或安全回退，不把回复直接截成半句。
- History 的 Clear 先核对本地 Run 检查点对应的服务端终态；已 ACK / 失败 / 取消 / 过期的检查点可清理，已完成但未 ACK 的先恢复本地保存与 ACK。只有未结算或无法验证的检查点才阻止删除，并显示准确提示。未选中的其他正在运行会话不再挡住所选记录的清除。
- NAS Runtime 镜像 `stelyraagent/runtime:output-20261128` 已部署并 healthy，公开配置报告 `max_final_characters=4000`、Prompt Policy v4、Output Policy v2；Admin 镜像未变，SQLite 数据在 Runtime 重建后仍可读。实体 iPhone 12 mini 的 Debug 构建已安装。按用户要求未运行测试。
- 自动审批拒绝复制手机完整会话文件到 Mac 进行诊断，因此当前手机具体残留检查点未读取；NAS 检查时所有 Run 均为终态，不能据此断言手机本地不存在旧检查点。

## 2026-11-28 会话可读性与交互更新

- `+` 和 `•••` 抽屉为拖动横条增加顶部空间；首页与空白页品牌标题显示 `Stelyra`。点击顶栏会话名可编辑本地标题，之后模型标题不会覆盖用户手动命名。
- 付费墙商品行移除 StoreKit 商品描述副文案。Agent 回复改用 MarkdownUI 渲染标题、段落、加粗、列表；远程 Markdown 图片不会自动下载。MarkdownUI 2.4.1 由 SwiftPM 解析并用于 iOS 17 实体目标。
- iOS 界面固定英文，设置中不再显示语言切换；Agent 回复语言现固定英文，客户端请求与 Runtime 语言归一化均采用 `en`。会话外的本地错误文案维持英文。
- Runtime 对同一次 Run 中已回答的结构化交互按要求与选项比对，不依赖模型提示文字完全相同；同一会话先前 Run 的已回答原提示也会从有界本地历史中检查。模型提示明确要求复用同一会话已有答案，独立的无关输入每次重新提示。不同会话不共享该检查。语义改写和超过有界历史的旧提问仍需用户实测，不能宣称已完全消除重复。
- NAS Runtime 镜像 `stelyraagent/runtime:markdown-20261128` 已重建并达到 healthy，公开配置显示 Prompt Policy v5、Output Policy v3、`max_final_characters=4000`；Admin 镜像不变，SQLite 卷保留。最终 Debug 构建已安装到连接的实体 iPhone 12 mini。按用户要求未运行功能测试。
- 对“这条会话半天没回复”的只读检查：对应新 Run 于 2026-11-28 16:33:44（北京时间）创建、16:38:07 完成并 ACK，期间有两次交互。另有一条不同 Run 停在 `requires_action` 等待 iPhone 的本地星盘 Evidence；未改动其 Run 或 Credits 状态。

## 2026-11-28 1.0 (1) 发布准备

- AppIcon 使用用户给的蓝色星云图；Light 默认白底、灰白顶栏/底栏/History、淡蓝用户气泡，仍保留 System / Light / Dark 外观切换。More 菜单压缩行距，显示 Me、Profiles 人数、可用时 Apple 邮箱及 Credits。
- 聊天输入的 `UITextView` 排版上限由 5 行增到 50 行，输入框显示高度上限由 92 增到 160 点，超出后内部滚动；Runtime 单题请求的 20,000 字符上限保持不变。
- iOS 请求和 Runtime 归一化均固定英文回复。NAS 最终 Runtime 镜像 `stelyraagent/runtime:english-v2-20261128` 已按热修复手册部署并 healthy；部署前数据库一致性备份保存在 NAS 的 Runtime 数据卷中，重建后账号、钱包、Run 和 Credits 账本表仍可读。`as.xiaoguiwk.top/health` 经 HTTPS 返回 200，公开配置为 Prompt Policy 6；`sa.xiaoguiwk.top` 仍待 Cloudflare 配置。双域名指向同一 NAS，不提供物理冗余。
- Release 项目设为 1.0 (1)，Debug/Release 主 API 地址为 `sa.xiaoguiwk.top`，备用 `as.xiaoguiwk.top`。主地址健康检查 3 秒超时切备用；付费请求不在不确定超时后自动重放，以保护 Credits 幂等性。
- App Store 文字、审核备注、隐私填写草稿与两张非截图的标题/搜索素材见 `docs/APP_STORE_1_0_BUILD_1.md`、`assets/app-store/`。Privacy/Terms 已按本地数据与当前服务商改写，GitHub Pages 部署成功，两个公开页面均显示 2026-11-28 版本。公开源码许可与 Settings 入口已添加。
- **正式发布阻塞**：2026-11-28 再次读取运行中的 NAS 容器，状态为 running/healthy，但 `NODE_ENV=development`，`APPLE_CLIENT_SECRET`、`DATA_ENCRYPTION_KEY`、`APPLE_ROOT_CA_PATHS`、`APP_STORE_APP_APPLE_ID` 均未设置。Apple Root CA G2/G3 证书文件已放入 NAS Runtime secrets 目录并校验 SHA-256，但尚未启用。RevenueCat Offering / Sandbox 购买、Apple 登录与完整 Agent Run 尚需按发布要求验证；退出登录隐藏本地数据与账号归属按用户最新决定暂列待办，当前未实现，发布前隐私披露需如实反映。不能仅凭编译/健康检查宣称 1.0 可提交审核。按用户此前要求，本轮不运行功能测试。
- 最新 iOS Debug 版已在连接的 iPhone 12 mini 安装；generic iOS Release 配置也编译通过，Info.plist 显示 1.0 (1) 与 `sa`/`as` 地址。但当前 Release 仅使用 Apple Development 签名，尚不是 App Store 分发归档。
