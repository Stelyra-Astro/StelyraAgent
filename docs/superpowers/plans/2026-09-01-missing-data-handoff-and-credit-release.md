# Stelyra Agent 缺资料接手与 Credits 退款修复计划

## 目标

让每一种影响占星计算的缺资料情况都进入可完成的原生输入流程，完成后在同一个 Run 中重新编译并继续本地计算；无法继续或技术失败时释放该 Run 的 Credits。只有本地 Evidence、有效 final 和 ACK 都完成时才 commit。

## 范围

- Runtime：结构化 `required_input`、canonical subject/location 绑定、action 结果校验、局部工具错误分类、无 Evidence final 拦截。
- iOS：Profile/地点/日期等原生接手表单、保存后更新本地计算上下文、重新提交 action、交互结果写入 Conversation。
- Credits：资料拒绝、不可恢复的本地错误、无有效 Evidence、Runtime 错误均 release；等待补资料的同一 Run 不重复收费。
- UI：修复 interaction 状态复用、用户/AI消息视觉层级和输入框最大高度。

## 不改变的边界

- 出生资料和 AstroCore/Swiss Ephemeris 计算仍留在 iOS；模型只接收必要的 Evidence 进行解释。
- 不增加服务器长期 Profile/Conversation 存储。
- 不绕过 capability、scope、Evidence、model 或 Credits policy。
- 不提前 ACK 或提前 finish StoreKit transaction。

## 统一流程

```text
AI/Compiler proposal
  -> deterministic required_input
  -> iOS native form / existing Profile / Add Profile
  -> canonical IDs + local context patch
  -> same Run action submission
  -> deterministic plan recompile
  -> local AstroCore calculation
  -> Evidence
  -> Runtime final validation
  -> iOS persistence
  -> ACK + commit
```

失败分支：

```text
missing profile/location/date -> another required_input
user declines required input  -> cancel/fail + release
malformed/unsupported/ephemeris/local calculation error -> fail + release
no usable Evidence final      -> fail + release
```

## 验收矩阵

- 未配置主 Profile：打开主 Profile 表单，保存后同一 Run 继续。
- 关系分析缺第二人：选择已有 Profile 或 Add Profile，绑定真实 ID 后 Synastry/Composite 继续。
- AI 返回 `partner`/`secondary` 等别名：不得直接调用本地工具，必须进入 Profile 选择。
- 缺地点：打开本地点选择器，保留本地 location patch 后继续。
- 缺日期/时间范围：打开原生日期输入，提交后继续。
- 空 required form：按钮不可用，Runtime 也拒绝空 action result。
- 缺 Swiss Ephemeris、malformed request、unsupported capability：Run failed，Credits release，不得生成/ACK“无法分析” final。
- 用户拒绝 required input：Run 结束并 release，不循环询问。
- 有效 Evidence：最终保存、ACK、commit 一次。
- 每个选项/确认/表单结果在本地 Conversation 可见。
- Consent 文案与真实 payload 一致：保存的原始生日不自动发送给模型；用户手动输入到问题的内容仍按主动输入发送。

