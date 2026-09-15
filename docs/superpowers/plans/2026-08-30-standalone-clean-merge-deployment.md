# Stelyra Agent Standalone Clean Merge and Deployment Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Merge the authoritative standalone-clean ZIP into the existing Stelyra Agent checkout, preserve applicable LAN/NAS/device build fixes, and verify the independent app through real builds, deployment, and integration checks.

**Architecture:** The clean ZIP is authoritative for the product tree, independent iOS target, Agent UI, deterministic astrology layer, Runtime/Admin source, and tests. The existing checkout remains the protected baseline; only deployment/build/device corrections that are absent from clean and still applicable are retained. Runtime remains server-authoritative for sessions, Credits, policy, and temporary Runs; iOS retains private conversations, profiles, chart assets, calculations, and Evidence.

**Tech Stack:** SwiftUI/XcodeGen/Xcode, AstroCore/Swiss Ephemeris, Node.js 22, TypeScript, Hono, SQLite, Vercel AI SDK, DeepSeek provider abstraction, React/Vite Admin, Docker/Colima Buildx, QNAP NAS.

**Spec:** `AGENTS.md`, `/Users/xiaoguiwk/Downloads/AGENTS (1).md`, `_incoming/StelyraAgent-standalone-clean-2026-08-30/README.md`, `_incoming/StelyraAgent-standalone-clean-2026-08-30/DEVELOPMENT_STATUS.md`, `_incoming/StelyraAgent-standalone-clean-2026-08-30/docs/NAS_DOCKER_DEPLOYMENT.md`, `_incoming/StelyraAgent-standalone-clean-2026-08-30/docs/APPLE_SIGN_IN_SETUP.md`, `_incoming/StelyraAgent-standalone-clean-2026-08-30/docs/RELAY_POLICY_CONFIG.md`, and `_incoming/StelyraAgent-standalone-clean-2026-08-30/docs/reference/StelyraAgent_UI_Prototype_v3.html`.

## Global Constraints

- The production iOS Bundle ID is `com.xiaoguiwk.stelyraagent`.
- The production root is one Stelyra Agent conversation surface; no legacy five-tab shell.
- Sign in with Apple is the only server-account creation path; local installation ID is never an account, wallet, user, or StoreKit `appAccountToken`.
- `stelyraagent-ios/ios/project.yml` uses an explicit source whitelist; never restore an `App/` wildcard.
- AstroCore/local validated Evidence owns astrology facts; AI interprets and never calculates or invents chart facts.
- Runtime stays Node 22 + TypeScript + Hono + SQLite with provider abstraction and server-owned model/policy/Credits authority.
- NAS images target `linux/amd64`; build Runtime before Admin, keep the SQLite named volume, and use `192.168.0.103` for the Debug LAN Runtime URL.
- Provider/API/Apple secrets never enter source, images, logs, screenshots, reports, or delivery ZIPs.
- Do not change Credits reserve/commit/release, StoreKit transaction ownership, Reset/Delete, Run ACK/expiry, Evidence authorization, or prompt-policy architecture while fixing ordinary build/integration issues.

### Task 1: Protect baseline and stage source comparison

**Files:**
- Create: `/private/tmp/stelyra-agent-current-main-backup-2026-08-30.zip`
- Create: `_incoming/StelyraAgent-standalone-clean-2026-08-30/` from the supplied ZIP
- Read: `AGENTS.md`, `/Users/xiaoguiwk/Downloads/AGENTS (1).md`, and the clean specification/docs listed above

- [ ] Record clean `git status`, HEAD, tracked-file inventory, and clean ZIP inventory.
- [ ] Preserve the existing main checkout before any merge.
- [ ] Classify differences as clean-authoritative product changes, applicable deployment/build fixes, or legacy material to remove.

### Task 2: Merge project tree and instructions

**Files:**
- Modify: `AGENTS.md`
- Replace/add: `README.md`, `DEVELOPMENT_STATUS.md`, `docs/APPLE_SIGN_IN_SETUP.md`, `docs/NAS_DOCKER_DEPLOYMENT.md`, `docs/RELAY_POLICY_CONFIG.md`, `docs/reference/StelyraAgent_UI_Prototype_v3.html`, and clean source files
- Remove from production tree: legacy iOS shell, Commerce, Relay/report, ContentKit/private-copy, and legacy localization resources absent from clean

- [ ] Sync clean files into the checkout and remove tracked files absent from clean when they are legacy production sources/resources/tests.
- [ ] Merge the attached AGENTS standalone UI/identity/legacy-zero-tolerance sections into the current AGENTS while preserving current NAS, LAN address, Docker, phone, and deployment guidance.
- [ ] Keep current applicable build/deployment fixes only when clean already contains them or the diff proves they remain necessary.
- [ ] Confirm no duplicate old product files are reintroduced by the merge.

### Task 3: Validate identity, target membership, and legacy isolation

**Files:**
- Inspect: `stelyraagent-ios/ios/project.yml`, `stelyraagent-ios/ios/StelyraAgent.xcodeproj/project.pbxproj`, schemes, `Info.plist`, entitlements, StoreKit config, Root UI, and Runtime config defaults
- Inspect: active iOS/Runtime/Admin/deploy paths for legacy symbols

- [ ] Verify Bundle ID, Apple entitlement, StoreKit product, Runtime Apple client ID, App Store bundle ID, and IAP mapping.
- [ ] Verify exactly one active `Transaction.updates` consumer and `AgentStoreKitCoordinator` ownership using `wallet.appAccountToken`.
- [ ] Scan legacy symbols and classify active production vs documentation/test/reference; active production must be zero.
- [ ] Verify installation ID is local-only and first launch does not create a server account.

### Task 4: Run source tests and real Xcode builds

**Files:**
- Modify only files proven necessary by a failing test or compiler/build diagnostic.
- Update: `DEVELOPMENT_STATUS.md` and `DEPLOYMENT_REPORT.md` with fresh evidence.

- [ ] Run `npm run test:core` and `npm run build` in `stelyraagent-runtime`.
- [ ] Run `npm run test:contract` and `npm run build` in `stelyraagent-admin`.
- [ ] Run `python3 -m pytest -q stelyraagent-ios/tests`.
- [ ] Run `swift package resolve`, `swift test --package-path Packages/AstroCore`, and Xcode project regeneration only when needed.
- [ ] Run clean iOS Simulator and generic Device builds with real `xcodebuild`; report signing/device blockers separately.
- [ ] For each ordinary bug, add or identify a failing regression test, observe the failure, apply the smallest fix, then rerun focused and regression tests.

### Task 5: Compare and deploy changed Runtime/Admin images

**Files:**
- Inspect/modify only: `deploy/nas/deployment.env`, `docker-compose.yml`, `docs/NAS_DOCKER_DEPLOYMENT.md`
- External state: NAS `/share/CACHEDEV4_DATA/homes/xiaoguiwk/stelyraagent/`

- [ ] Diff Runtime/Admin source against the deployed image/source evidence before rebuilding.
- [ ] If changes affect runtime source/config/API/identity, build Runtime then Admin for `linux/amd64` with Colima Buildx, transfer images, and recreate only affected services.
- [ ] Verify `/health`, Admin page/API connectivity, container health/logs, named volume, and SQLite persistence after restart.
- [ ] Verify pre-key fail-closed behavior; never invent or print a provider key.

### Task 6: Install and verify the independent iOS app

**Files:**
- Inspect: built app bundle metadata/entitlements, device-installed bundle IDs, and app UI behavior

- [ ] Confirm old Stelyra/Interstellar bundle remains installed and the new `com.xiaoguiwk.stelyraagent` app installs beside it.
- [ ] Verify single Agent root, History local create/switch/delete, all More destinations, custom 2×2 Plus sheet, Assets, Chart Detail, Profiles, Account, Credits, and keyboard dismissal.
- [ ] Verify Profile/Saved People flow and local `you.natal` and `you.transit` calculations, artifacts, Assets, and Evidence.
- [ ] Test real Apple login only when App ID/signing/provisioning and Runtime configuration are valid; otherwise record the exact external user action.

### Task 7: Provider/E2E/policy smoke and handoff

**Files:**
- Update: `DEPLOYMENT_REPORT.md`, `DEVELOPMENT_STATUS.md`, and `docs/NAS_DOCKER_DEPLOYMENT.md` only with observed state
- Create: `stelyra-agent-post-luna-standalone-deployment.zip`

- [ ] If `DEEPSEEK_API_KEY` exists on NAS, restart Runtime and execute one simple DeepSeek question through Run → local tool → Evidence → resume → structured final → iOS save → ACK → Credit commit.
- [ ] Run the four requested prompt-policy smoke tests and verify no secret leakage, no capability escalation, bounded long-range handling, and `out_of_scope` generic coding rejection.
- [ ] Mark each environment dimension PASS/FAIL/BLOCKED/NOT TESTED with exact last successful E2E step.
- [ ] Package the merged tracked project without secrets, generated dependencies, `.git`, or `_incoming`; retain the original clean ZIP unchanged.

