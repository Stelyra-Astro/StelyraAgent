# Stelyra Agent standalone-clean deployment report

Date: 2026-08-31  
Source checkpoint: `stelyra-agent-standalone-clean-2026-08-30.zip`  
Original ZIP: preserved and not overwritten.  
Test policy: physical iPhone only; Simulator testing was not run.

## Environment

| Item | Verified value |
| --- | --- |
| macOS | 26.6 (25G72) |
| Xcode | 26.6 (17F113) |
| Swift | 6.3.3 |
| Node | v22.14.0 |
| npm | 10.9.2 |
| Docker CLI | 29.4.2 |
| NAS Docker | QNAP Docker 27.1.2-qnap8, linux/amd64 |
| Device | iPhone 12 mini; CoreDevice display name HUAWEI PURA 70; iOS 26.6 (23G71) |
| Device UDID | `00008101-0001701A1180001E` |

## Independent App

| Check | Result |
| --- | --- |
| Production Bundle ID | PASS — `com.xiaoguiwk.stelyraagent` |
| Old app still installed | PASS — `Stelyra`, `com.xiaoguiwk.interstellar`, Version 1.0.1/build 2 |
| Stelyra Agent independently installed | PASS — Version 1.0/build 17 |
| Coexistence | PASS — both Bundle IDs appear in the same physical device app list |
| Overwrite observed | NO — installing the new app did not replace the old app |
| Final app launch | PASS — `devicectl` launched `com.xiaoguiwk.stelyraagent` |

## iOS Build

| Check | Result |
| --- | --- |
| Dependency resolution | PASS — `xcodebuild -resolvePackageDependencies`; AstroCore and RevenueCat 5.87.1 resolved |
| Compile | PASS — real `xcodebuild build` against the connected device after temporary test cleanup |
| Simulator | NOT RUN — explicitly excluded by user instruction |
| Device build/install | PASS — signed, installed and launched on the physical iPhone |
| Signing | PASS — Apple Development identity and matching `com.xiaoguiwk.stelyraagent` provisioning profile |
| Apple entitlement | PASS — signed app contains `com.apple.developer.applesignin = Default` |
| Resources | PASS — AppIcon/Assets, Localizable strings, AstroTerms, OfflineLocations.sqlite3 and Swiss Ephemeris files are in the built app |
| Final physical UI regression | PASS — 13/13 UI tests, result bundle `/private/tmp/stelyraagent-xcresult-live-scroll-regression-20260831.xcresult`; the four new scroll/cold-start tests were rerun separately in `/private/tmp/stelyraagent-xcresult-new-scroll-tests-20260831.xcresult`, with the strengthened cold-start assertion rerun in `/private/tmp/stelyraagent-xcresult-cold-final-20260831.xcresult` |

The final device build command was:

    xcodebuild -project stelyraagent-ios/ios/StelyraAgent.xcodeproj \
      -scheme 'StelyraAgent Live Sandbox' -configuration Debug \
      -destination 'platform=iOS,id=00008101-0001701A1180001E' \
      -derivedDataPath /private/tmp/stelyraagent-xcode-dd-live-final-build-20260831 \
      -allowProvisioningUpdates build

## UI

| Surface | Result |
| --- | --- |
| Single Agent root | PASS — no tab bar; the app launches into one Stelyra Agent conversation surface |
| Top title / Credits / History / More | PASS — physical root/top-bar controls are reachable |
| History | PASS — local History opens and New Conversation is reachable; full switch/delete sequence was not separately automated |
| Cold launch | PASS — after a seeded multi-round history exists, a physical process terminate/relaunch opens a new empty conversation instead of restoring the latest history |
| History latest position | PASS — selecting a local historical conversation positions its latest message in the visible chat area |
| More | PASS — Profile, Profiles, Account, Credits, Settings, Privacy, Legal and Support are all reachable |
| Plus | PASS — custom 2×2 sheet exposes Charts, Themes, Assets and Profiles |
| Draft context | PASS — chart/theme selections remain draft chips and do not auto-send in the live single-person test |
| Keyboard Return | PASS — Return remains newline and does not dismiss the keyboard |
| Keyboard tap dismissal | PASS — tapping chat blank space dismisses the keyboard |
| Keyboard downward swipe | PASS — downward swipe dismisses the keyboard |
| Keyboard/latest-chat position | PASS — focusing the composer with a multi-round conversation keeps the latest message visible above the physical keyboard |
| Multi-round local history | PASS — three local message rounds remained available after terminate/relaunch and reopening History; no server chat archive was used |
| Composer behavior | PASS — existing compact/long-text behavior remained within the current test contract; no further height tuning was made this round |
| Assets / Chart Detail | PASS — live single-person run retained `you.natal` and opened Natal/Wheel detail |
| Profile/location picker | PASS — Profile route and offline city/timezone location picker are reachable on device |
| Saved People | PASS — a saved person was selected for the two-person run; create/edit was not accepted as a standalone final UI case |
| Account / Credits screens | PASS — routes are reachable; real RevenueCat Offering/purchase was not tested |

The physical UI run emitted a non-fatal Xcode CoreDevice diagnostic-collection warning
(`CoreDeviceCLISupport.DiagnoseError error 0`) after all 9 tests had passed. It did not
change the XCTest result.

## Apple Sign In

| Check | Result |
| --- | --- |
| Code | PASS — standalone Sign in with Apple path remains in the Agent target |
| Entitlement | PASS — `com.apple.developer.applesignin = Default` |
| App ID / Bundle ID | PASS — `com.xiaoguiwk.stelyraagent` |
| Provisioning | PASS — matching development profile signed and installed the device build |
| Runtime `APPLE_CLIENT_ID` | PASS — `com.xiaoguiwk.stelyraagent` |
| Real login | PASS — user-confirmed working on the physical device; no longer a blocker |

## Runtime

| Check | Result |
| --- | --- |
| Install/build/tests | PASS — `npm run test:core`: 112/112; `npm run build`: PASS |
| Docker | PASS — current NAS image `stelyraagent/runtime:deepseek-flash-low-20260830`, linux/amd64 |
| Health | PASS — `http://192.168.0.103:8787/health` returned `{"ok":true,"service":"stelyraagent-runtime"}` |
| SQLite | PASS — `stelyraagent_runtime_data` named volume is mounted at `/data`; persistence after Runtime recreate was previously verified |
| Admin health route | PASS — `http://192.168.0.103:8788/v1/admin/health` returned HTTP 200 |
| Capabilities/config | PASS — `/v1/capabilities` returned catalog version 2 and the supported Agent catalog |
| Product model list | PASS — `/v1/models` exposes only approved product model `standard` |
| Server model mapping | PASS — `standard` maps to DeepSeek `deepseek-v4-flash`, reasoning effort `low`, server-owned budgets |
| Identity/IAP config | PASS — independent Apple/App Store Bundle ID and `com.xiaoguiwk.stelyraagent.credits10` mapping are active |

No Runtime image rebuild was needed for this final iOS-only cleanup: the deployed image
already contains the current Runtime source/config. The current NAS `deployment.env`
selects the image above and `stelyraagent/admin:0c4d10e`.

## Admin

| Check | Result |
| --- | --- |
| Install/build/tests | PASS — `npm run test:contract`: 5/5; `npm run build`: PASS |
| Docker | PASS — `stelyraagent/admin:0c4d10e` is running on NAS |
| Static page | PASS — `http://192.168.0.103:8788/` returned HTTP 200 |
| Runtime connection | PASS — Admin health API route is reachable through the Runtime boundary |
| SQLite isolation | PASS by topology — Admin has no SQLite volume mount and uses Runtime Admin API |

## DeepSeek

| Check | Result |
| --- | --- |
| API key configured | PASS — configured in the NAS Runtime `.env`; the value is not printed, committed or packaged |
| Model catalog | PASS — one enabled Agent model; provider `deepseek`, provider model `deepseek-v4-flash`, reasoning `low` |
| Real provider request | PASS — completed live DeepSeek runs on the physical device |
| Local astrology tool call | PASS — live runs requested and received local chart artifacts/evidence |
| Final structured answer | PASS — two-person physical run produced a final answer and Runtime marked it acknowledged |
| Follow-up | PARTIAL — the follow-up Runtime run completed and was acknowledged, but one XCUITest visibility assertion did not observe the answer within its timeout; no Runtime failure was found |
| OpenRouter | NOT TESTED — not enabled or introduced |

## RevenueCat / StoreKit

| Check | Result |
| --- | --- |
| RevenueCat SPM | PASS — purchases-ios-spm 5.87.1 resolves and compiles |
| Local public SDK key boundary | PASS — user-provided key is in ignored `stelyraagent-ios/ios/Config/RevenueCat.local.xcconfig`; it is not in the report or ZIP |
| Account identity | PASS by code contract — RevenueCat activates only after Runtime returns an AstroAccount and uses the server `account_id` |
| Active app-owned `Transaction.updates` consumers | PASS — 0 in the production source scan |
| StoreKit owner | PASS — `AgentStoreKitCoordinator` is the only app-owned coordinator; RevenueCat remains the SDK observer |
| Unfinished transactions | PASS by design — one-shot delivery recovery/destructive-action preflight only |
| Purchase token | PASS by code contract — current Runtime wallet `appAccountToken`, never installation UUID |
| Finish boundary | PASS by code contract — Runtime delivery must succeed before StoreKit finish |
| Local product | PASS — only `com.xiaoguiwk.stelyraagent.credits10` is in the standalone StoreKit file |
| Offering/paywall | NOT TESTED — requires a configured RevenueCat Offering for this product |
| Sandbox/TestFlight purchase | NOT TESTED — requires App Store Connect/RevenueCat product availability and transaction-verification credentials |

## Credits / live Agent runs

The current Runtime wallet snapshot is:

    available 79 / reserved 2 / spent 19

This totals the 100 Credits previously assigned to the account. The two reserved rows
are historical test artifacts intentionally left untouched. During this acceptance pass:

- successful single-person runs were acknowledged and committed;
- the successful two-person Synastry + Love Theme run
  `7246c8a8-43e1-4184-8717-a12aae527352` was acknowledged and committed for one Credit;
- missing-person, short-input and random-input runs reached `requires_action` and were
  canceled through `RunService`, releasing their reservations;
- the attempted random-option continuation was stopped after repeated clarification
  actions and its reservation was released; no direct SQL ledger mutation was used.

## Legacy Isolation

The active production scan covers the standalone iOS source whitelist, Xcode project,
Runtime/Admin source and deployment configuration. `ACTIVE_PRODUCTION` is zero.

| Requested item | Repository classification | Active production |
| --- | --- | --- |
| `CommerceStore` / `CommerceIdentity` | DOC_REFERENCE / TEST_REFERENCE only | NO |
| `PendingReportManager` | DOC_REFERENCE / TEST_REFERENCE only | NO |
| `AppAIReportService` / `AIGenerationClient` | DOC_REFERENCE / TEST_REFERENCE only | NO |
| `INTERSTELLAR_RELAY_BASE_URL` | DOC_REFERENCE / TEST_REFERENCE only | NO |
| `aaadmin.xiaoguiwk.top` | NONE | NO |
| `premium_monthly` / `premium_annual` | DOC_REFERENCE / TEST_REFERENCE only | NO |
| `com.xiaoguiwk.interstellar` | DOC_REFERENCE / TEST_REFERENCE only | NO |
| Old five-tab shell | DOC_REFERENCE / TEST_REFERENCE only | NO |
| Old app-owned `Transaction.updates` listener | DOC_REFERENCE / TEST_REFERENCE only; no production consumer | NO |

The old sources remain deleted from the production target. The project continues to use
an explicit source/resource whitelist and does not restore the old `App/` wildcard.

## End-to-End

### Completed physical-device path

Evidence is anchored by the acknowledged two-person Run above and the two acknowledged
single-person Runs `1f260405-933d-42e2-ac40-81d97b98f501` and
`fade2c29-7677-4012-9b04-c620c8d93e33`:

    Question                 PASS
    -> Run admission         PASS
    -> Credit reserve        PASS
    -> AI reasoning          PASS — DeepSeek Flash / low
    -> local chart           PASS — natal/transit or relationship charts
    -> Evidence submit       PASS
    -> Runtime resume        PASS
    -> validated final       PASS
    -> iOS persistence       PASS — local Conversation/Asset evidence
    -> ACK                   PASS
    -> Credit commit         PASS

### Required-input/clarification paths

    Missing second person    PASS — physical UI showed a persisted interaction prompt
    Short input (`hi`)       PASS — physical UI showed a bounded clarification
    Random input             PASS — physical UI showed a bounded intent clarification
    Consent denied           PASS — physical UI blocked AI analysis until consent
    Generic coding request   PASS — physical UI returned an out-of-scope system message

The full random-option continuation was not accepted: selecting a real option was
possible, but the provider continued asking clarification questions during the harness
window. This is recorded as `SOL_RECOMMENDED`; no Credits/Run architecture was weakened
to force a result.

## Prompt Policy smoke coverage

Runtime red-team tests in the 112-test core suite passed for prompt injection, secret
disclosure, advanced capability escalation, 100+ year daily expansion, fake Evidence,
arbitrary provider/model selection and generic coding proxy requests. The physical
consent and out-of-scope paths also passed. No secret was placed in a prompt or log.

## Fixes Made

| File/scope | Root cause | Fix | Verification |
| --- | --- | --- | --- |
| `AGENTS.md` | Updated standalone instructions needed to coexist with the previous NAS/iPhone deployment notes | Merged the new independent-app rules while retaining deployment/device instructions | Source review; all following checks use the merged rules |
| iOS project/PBX/schemes | Clean standalone target required explicit membership/resources and independent identity | Preserved source/resource whitelists, cleaned PBX references, independent Bundle ID, entitlement, StoreKit file and Root UI | Package resolution, device build, install and app-list coexistence check |
| `StelyraAgentChatView.swift` | UI automation could not distinguish a final answer from an interaction/system message | Added behavior-neutral `agent.final-answer`, `agent.interaction-message` and `agent.system-message` identifiers | 13/13 physical UI tests; live clarification/answer tests |
| `StelyraAgentChatView.swift` | The chat had no deterministic latest-message anchor, and cold launch reused the first persisted conversation | Added a bottom scroll anchor, scroll-to-latest on conversation selection/message/keyboard focus, and creation of a fresh local conversation on each cold process launch | Physical `testColdLaunchStartsFreshConversationAfterExistingConversation`, `testHistorySelectionShowsLatestMessage`, `testKeyboardFocusKeepsLatestMessageVisible` and full 13-test device run; strengthened cold-start assertion also passed in `/private/tmp/stelyraagent-xcresult-cold-final-20260831.xcresult` |
| `AgentConversationStore.swift` / UI tests | Repeated device runs made a multi-round fixture stale or off-screen after restart | Added a Debug-only persisted three-round fixture that refreshes its timestamp and stays discoverable without affecting Release builds | Physical `testMultipleLocalRoundsSurviveRestartAndHistoryReopen` and the four-test device rerun |
| RevenueCat integration | Public key, account identity and SDK transaction observation needed a local boundary | Added ignored local xcconfig, post-AstroAccount activation and paywall/StoreKit bridge without a second app listener | RevenueCat 5.87.1 dependency resolution and device build |
| Runtime model/config | Provider and independent App Store identity needed to be explicit | NAS uses independent Bundle/IAP IDs and DeepSeek Flash/low server policy | NAS env status, `/health`, `/v1/models`, live acknowledged Runs |
| Documentation | Status snapshots lagged behind the real keyed deployment and device results | Updated `DEVELOPMENT_STATUS.md`, `docs/NAS_DOCKER_DEPLOYMENT.md` and this report | Sensitive-value scan and final verification record |

No input-box height change was made in this final pass, following the user's instruction
to stop adjusting that area.

## Remaining

| Status | Meaning |
| --- | --- |
| `LUNA_CAN_CONTINUE` | YES — ordinary build, deployment and physical smoke work is complete |
| `SOL_RECOMMENDED` | Follow-up UI visibility observation and random-option continuation need a focused pass; do not alter Credits/Run/Evidence semantics by guesswork |
| `REQUIRES_USER` | RevenueCat Offering/product configuration if the paywall purchase path is to be accepted |
| `REQUIRES_APPLE` | App Store Connect/Sandbox/TestFlight product availability and production transaction-verification credentials |
| `REQUIRES_SECRET` | NO for current DeepSeek smoke — the key is configured only on NAS and is intentionally not recorded |

## Verification commands

    cd stelyraagent-runtime && npm run test:core && npm run build
      PASS — 112 Runtime tests + TypeScript build

    cd stelyraagent-admin && npm run test:contract && npm run build
      PASS — 5 Admin contract tests + Vite build

    cd stelyraagent-ios && pytest -q tests
      PASS — 74 iOS contract tests

    xcodebuild -resolvePackageDependencies \
      -project stelyraagent-ios/ios/StelyraAgent.xcodeproj \
      -scheme 'StelyraAgent Live Sandbox'
      PASS — AstroCore + RevenueCat 5.87.1

    xcodebuild build -destination 'platform=iOS,id=00008101-0001701A1180001E'
      PASS — physical device build/signing

    xcodebuild test -destination 'platform=iOS,id=00008101-0001701A1180001E'
      PASS — full physical UI run 13/13; no Simulator invocation

    xcodebuild test -only-testing:StelyraAgentUITests/StelyraAgentSmokeUITests/testColdLaunchStartsFreshConversationAfterExistingConversation \
      -only-testing:StelyraAgentUITests/StelyraAgentSmokeUITests/testHistorySelectionShowsLatestMessage \
      -only-testing:StelyraAgentUITests/StelyraAgentSmokeUITests/testKeyboardFocusKeepsLatestMessageVisible \
      -only-testing:StelyraAgentUITests/StelyraAgentSmokeUITests/testMultipleLocalRoundsSurviveRestartAndHistoryReopen \
      -destination 'platform=iOS,id=00008101-0001701A1180001E'
      PASS — four new cold-start/history/keyboard/multi-round tests on the physical iPhone; result bundle `/private/tmp/stelyraagent-xcresult-new-scroll-tests-20260831.xcresult`

## Delivery

The post-Luna checkpoint ZIP is created separately from the original:

    `/Users/xiaoguiwk/Documents/ChatGPT/Stelyra Agent/stelyra-agent-post-luna-standalone-deployment.zip`

The ignored RevenueCat local key file, NAS `.env`, Git metadata, incoming ZIP extraction,
derived data and other secrets are excluded from the delivery archive.
