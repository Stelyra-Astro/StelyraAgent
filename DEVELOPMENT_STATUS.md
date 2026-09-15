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
