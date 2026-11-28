# Stelyra Agent 1.0 (1) release checklist

## Release work

- [x] Use the supplied nebula image as the iOS AppIcon.
- [x] Use an opaque white Light canvas with pale blue user messages and gray-white chrome; keep System / Light / Dark switching. Pending user visual check on device.
- [x] Tighten the More drawer and show Me, saved people count, account identity when available, and remaining Credits. Apple only supplies email on some sign-ins; show Apple ID when unavailable.
- [x] Set AI replies to English in both iOS requests and Runtime policy.
- [x] Increase the composer text container from 5 to 50 lines, with a taller scrolling viewport.
- [x] Set `sa.xiaoguiwk.top` as primary and `as.xiaoguiwk.top` as the backup in Debug/Release; fail over after a three-second primary health check without replaying uncertain paid requests. `sa` DNS/TLS route still pending.
- [x] Publish accurate Privacy Policy and Terms of Use for local-only conversations, profiles, charts, and summaries; temporary AI context; Apple login/Credits; RevenueCat and DeepSeek. GitHub Pages completed successfully, and both public pages show the November 28 version.
- [x] Add open-source and license information in Settings and repository documentation.
- [x] Set version 1.0 build 1. Debug device and generic iOS Release builds compile; Debug build is installed on the connected iPhone. Release currently uses Apple Development signing and is not an App Store distribution archive.
- [ ] Complete network, privacy, entitlement, purchase, and data-path release gates. The user will do functional testing and App Store submission.
- [x] Prepare App Store listing text, review notes, privacy disclosure worksheet, and non-screenshot marketing graphics. User will capture device screenshots.
- [x] Deploy English Runtime image `stelyraagent/runtime:english-v2-20261128` on NAS; the current container is healthy, `as` HTTPS exposes prompt policy 6, and SQLite data is preserved.
- [x] Stage Apple Root CA G2/G3 certificates in the NAS Runtime secrets directory and verify their SHA-256 checksums against the downloaded official certificates. Certificate paths are not yet enabled in Runtime configuration.
- [ ] Switch Runtime to production configuration. Read-only inspection of the running NAS container on 2026-11-28 confirmed `NODE_ENV=development`; `APPLE_CLIENT_SECRET`, `DATA_ENCRYPTION_KEY`, `APPLE_ROOT_CA_PATHS`, and numeric `APP_STORE_APP_APPLE_ID` are all missing. Do not treat this as a public release.
- [x] Commit and push the reviewed release files to the StelyraAgent GitHub repository (`b3d874f` on `main`).

## Product backlog after 1.0

- [ ] On Apple sign-out, hide local conversations, profiles, and derived content without deleting local files. On sign-in, show only the local data owned by that Apple account; never show a previous account's content to a guest or another account, and do not let guests add content. Design safe attribution or quarantine for existing untagged local data. The user explicitly deferred implementation; current behavior must not be described as account-isolated.
- [ ] Make History edge swipes follow the finger, settling open or closed at a defined width/velocity threshold.
- [ ] Evaluate RevenueCat purchase history as a purchase receipt source while keeping Runtime as the only Credits ledger and Apple JWS verification authority. Do not use RevenueCat consumable history as a Credits restore path.
- [ ] Measure long analysis time by Run phase (admission, AI reasoning, local chart calculation, Evidence submit, finalization, ACK) and NAS/network latency. Investigate frequent repeated date confirmations and the exact validation/budget causes of the “could not produce a verifiable result” fallback.
- [ ] Design an optional progress and evidence view: show the charts calculated, then deterministic chart facts or changes when applicable, while the bounded final interpretation is generated. Reuse local chart comparison if suitable. Do not issue parallel paid model calls or alter Credits/Run budget without a separate approved policy design.
- [ ] Design a deterministic routing step for direct fact questions (for example, ascendant or Moon sign) versus interpretive reports. Ensure all answers use validated AstroCore Evidence and that missing data is reported precisely.
- [ ] Design multiple reply formats and a server-owned 1–3 Credit price policy based on authorized work scope, including explicit price before reserve and no mid-Run extra charge.
