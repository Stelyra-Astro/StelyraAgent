# Stelyra Agent RevenueCat 配置

## 本地公钥填写位置

请把 RevenueCat 的 **Stelyra Agent iOS Public SDK Key** 填在这个本机未跟踪文件：

```text
/Users/xiaoguiwk/Documents/ChatGPT/Stelyra Agent/stelyraagent-ios/ios/Config/RevenueCat.local.xcconfig
```

第一次配置可以执行：

```sh
cd "/Users/xiaoguiwk/Documents/ChatGPT/Stelyra Agent"
cp stelyraagent-ios/ios/Config/RevenueCat.local.xcconfig.example \
   stelyraagent-ios/ios/Config/RevenueCat.local.xcconfig
```

然后只替换这一行：

```xcconfig
REVENUECAT_PUBLIC_SDK_KEY = appl_your_stelyra_agent_public_sdk_key
```

填入 `appl_...` 开头的 Public SDK Key。不要填写 RevenueCat Secret API Key，
也不要把真实值放进 `project.yml`、Git、Admin、Runtime `.env`、日志或交付 ZIP。
`RevenueCat.local.xcconfig` 已加入 `.gitignore`；当前工作区和交付包不会包含它。

## RevenueCat 控制台配置

RevenueCat 项目中的 iOS App Bundle ID 必须是：

```text
com.xiaoguiwk.stelyraagent
```

Credits 是一次性 Consumable，当前本地 StoreKit 测试商品为：

```text
com.xiaoguiwk.stelyraagent.credits10
```

在 RevenueCat 中将该 App Store product 放入当前 Offering/Package。iOS 不硬编码
价格或 Package；Paywall 从 RevenueCat 当前 Offering 读取商品。

## 身份和交易边界

- Guest/纯本地首次启动不会初始化 RevenueCat，也不会创建服务器账户。
- Sign in with Apple 成功后，Runtime 返回的 `AstroAccount.account_id` 才作为
  RevenueCat `appUserID`。
- Runtime 返回的当前 Credits wallet `appAccountToken` 用于 StoreKit 购买归属。
- RevenueCat 负责 iOS Offering/Paywall 和 SDK 交易观察；Stelyra production
  target 没有第二个 `Transaction.updates` listener。
- Runtime 仍负责 Apple JWS 验证、product→Credits 映射、钱包入账和幂等性。
  只有 Runtime 确认入账后，iOS 才 finish StoreKit transaction。
- Consumable Credits 不通过 RevenueCat 历史做恢复。UI 的检查动作只重试尚未
  完成 Runtime 入账的 StoreKit unfinished transaction。

## 真机验证命令

填入 Key 后，在连接的 iPhone 12 mini 上重新构建并安装。不要用模拟器替代真机
验证：

```sh
cd "/Users/xiaoguiwk/Documents/ChatGPT/Stelyra Agent/stelyraagent-ios/ios"
xcodebuild -project StelyraAgent.xcodeproj \
  -scheme "StelyraAgent Live Sandbox" \
  -configuration Debug \
  -destination 'platform=iOS,id=00008101-0001701A1180001E' \
  -allowProvisioningUpdates build
```

然后在已登录的 Stelyra Agent Account 中打开 Credits，确认 Offering 能加载。
本次交付时尚未收到真实 Public SDK Key，因此 RevenueCat Offering、Sandbox
购买和真实入账仍标记为 `REQUIRES_USER`，没有伪造 PASS。

官方参考：

- [RevenueCat iOS installation](https://www.revenuecat.com/docs/getting-started/installation/ios)
- [RevenueCat SDK configuration](https://www.revenuecat.com/docs/getting-started/configuring-sdk)
- [RevenueCat offerings](https://www.revenuecat.com/docs/offerings/overview)
