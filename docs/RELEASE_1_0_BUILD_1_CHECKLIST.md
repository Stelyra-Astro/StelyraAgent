# Stelyra Agent 1.0 (1) release checklist

## Release work

- [x] Use the supplied nebula image as the iOS AppIcon.
- [x] Use an opaque white Light canvas with pale blue user messages and gray-white chrome; keep System / Light / Dark switching. Pending user visual check on device.
- [x] Tighten the More drawer and show Me, saved people count, account identity when available, and remaining Credits. Apple only supplies email on some sign-ins; show Apple ID when unavailable.
- [x] Set AI replies to English in both iOS requests and Runtime policy.
- [x] Increase the composer text container from 5 to 50 lines, with a taller scrolling viewport.
- [x] Set `as.xiaoguiwk.top` as the default in Debug/Release and reserve `sa.xiaoguiwk.top` as a three-second failover target for a future separate server. `sa` is not configured yet. Paid requests are not replayed after uncertain timeout.
- [x] Publish accurate Privacy Policy and Terms of Use for local-only conversations, profiles, charts, and summaries; temporary AI context; Apple login/Credits; RevenueCat and DeepSeek. GitHub Pages completed successfully, and both public pages show the November 28 version.
- [x] Keep the in-app label “Terms of Use” and link it to Apple's Standard EULA, including in Settings and the Credits paywall. Privacy Policy is also in Settings and the paywall; More has no duplicate Privacy/Legal destinations. No custom EULA is submitted in App Store Connect.
- [x] Add open-source and license information in Settings and repository documentation.
- [x] Set version 1.0 build 1. The updated Debug device and generic iOS builds compile; Debug is installed on the connected iPhone 12 mini. The final Release archive succeeded on November 28 with iPhone `arm64`, Bundle ID `com.xiaoguiwk.stelyraagent`, and version `1.0 (1)`. App Store distribution export/upload succeeded on November 29 at 00:01 CST; the App Store Connect API later reported build 1 as `VALID`. Version 1.0 review notes include the five-point Guideline 4.3 differentiator and were verified by API read-back. The listing name is `Stelyra: Astrology Agent`; the short home-screen name is `Stelyra`.
- [ ] Complete network, privacy, entitlement, purchase, and data-path release gates. The user will do functional testing and App Store submission.
- [x] Prepare App Store listing text, review notes, privacy disclosure worksheet, and non-screenshot marketing graphics. User will capture device screenshots.
- [x] Deploy English Runtime image `stelyraagent/runtime:english-v2-20261128` on NAS; the current container is healthy, `as` HTTPS exposes prompt policy 6, and SQLite data is preserved.
- [x] Stage Apple Root CA G2/G3 paths, a 32-byte encryption key, numeric App Apple ID `6806758838`, and online verification in a protected NAS configuration copy. The attempted client secret used an App Store Connect API key, which Apple says cannot serve other Apple services; obtain a separate Sign in with Apple key bound to this App ID before enabling it.
- [x] Restore production configuration with the Sign in with Apple key `THZKKRSS94`. Runtime image `aa7ab15` runs healthy in `NODE_ENV=production`, `as/health` returns 200, and the user confirmed a real Apple login succeeded. The prior development configuration and SQLite each have a protected NAS backup. A later sign-out briefly displayed a network error even though local sign-out completed; error presentation is tracked separately.
- [ ] Correct the published App Privacy label: the Runtime and RevenueCat persist an account User ID and Purchase History, so “No data collected” is inaccurate. Complete the categories, purposes and identity linkage in App Store Connect, then Publish again. Confirm DeepSeek API data retention before deciding whether AI prompt content also needs disclosure.
- [x] Verify one real Sandbox purchase: the `credits10` transaction added 10 Credits to the current wallet with exactly one matching ledger entry; Runtime balance was 109 afterward.
- [x] Verify a recent device Agent Run reached the server `acknowledged` state: read-only NAS SQLite inspection found 2 chart requests, 2 tool rounds, 4 submitted actions, a committed 1-Credit reservation, and one matching reserve/commit ledger pair. The iOS save step is inferred from the ACK protocol; local file persistence and the uploaded release build have not been independently exercised.
- [ ] Switch StoreKit verification from `Sandbox` to `Production` **after App Review**, before public App Store availability. Apple App Review uses the Sandbox environment for IAP; switching the sole verifier now would break review purchases. Production transaction delivery remains unverified until a genuine production transaction exists.
- [x] Gate local conversations and profiles behind the signed-in Apple account; sign-out hides the chat immediately, same-account sign-in restores local content, and a different account is denied access. Legacy unowned test data is discarded because the user confirmed no real users exist.
- [x] Commit and push the reviewed release files to the StelyraAgent GitHub repository (`b3d874f` on `main`).

## Product backlog after 1.0

- [ ] If multi-account switching becomes a supported product flow, replace the current single-owner local gate with distinct per-account local stores and migration rules. The current release gate hides content from guests and locks it from a different account; only the original account can use the existing local stores.
- [ ] Make History edge swipes follow the finger, settling open or closed at a defined width/velocity threshold.
- [ ] Replace raw account/network errors such as `cancelled` and URLSession messages with user-facing sign-in and sign-out states. Distinguish voluntary cancellation from failed remote revocation; do not change financial/session semantics.
- [ ] Evaluate RevenueCat purchase history as a purchase receipt source while keeping Runtime as the only Credits ledger and Apple JWS verification authority. Do not use RevenueCat consumable history as a Credits restore path.
- [ ] Measure long analysis time by Run phase (admission, AI reasoning, local chart calculation, Evidence submit, finalization, ACK) and NAS/network latency. Investigate frequent repeated date confirmations and the exact validation/budget causes of the “could not produce a verifiable result” fallback.
- [ ] Design an optional progress and evidence view: show the charts calculated, then deterministic chart facts or changes when applicable, while the bounded final interpretation is generated. Reuse local chart comparison if suitable. Do not issue parallel paid model calls or alter Credits/Run budget without a separate approved policy design.
- [ ] Design a deterministic routing step for direct fact questions (for example, ascendant or Moon sign) versus interpretive reports. Ensure all answers use validated AstroCore Evidence and that missing data is reported precisely.
- [ ] Design multiple reply formats and a server-owned 1–3 Credit price policy based on authorized work scope, including explicit price before reserve and no mid-Run extra charge.
