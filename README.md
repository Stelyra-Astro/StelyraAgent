# Stelyra Agent

Standalone astrology Agent project. This repository is **not** the old Stelyra/Interstellar app with an Agent tab.

```text
stelyraagent-ios/       standalone iOS app + local AstroCore/tools/assets
stelyraagent-runtime/   Node 22 / TypeScript / Hono / SQLite Agent Runtime + AI relay
stelyraagent-admin/     React/Vite operational Admin
```

## Product boundary

- iOS Bundle ID: `com.xiaoguiwk.stelyraagent`
- Main UI: one Stelyra Agent conversation surface, following the supplied HTML prototype
- Sign in with Apple is the only server-account creation path
- Profiles, conversations, chart assets and long-term memory remain local by default
- Astrology calculation is local/deterministic; AI interprets validated Evidence
- Runtime owns Auth, Account/Wallet, Credits/IAP, Model/Scope/Safety policy and temporary Agent Runs
- Admin only talks to Runtime Admin APIs

Legacy Interstellar Commerce, Relay, Reports, Today/Ask tab shell, ContentKit/private report resources and old Premium StoreKit products are intentionally excluded from the production target.

## Deployment

The LAN deployment procedure is documented in `docs/NAS_DOCKER_DEPLOYMENT.md`.

Current Runtime origins in both Debug and Release builds:

```text
https://sa.xiaoguiwk.top (primary)
https://as.xiaoguiwk.top (backup after a three-second primary health check)
```

Both public names currently route to the same NAS Runtime at `http://192.168.0.103:8787`; they do not provide a second physical backend. Provider secrets belong only in the NAS Runtime `.env`; never put them in iOS, Git, screenshots, logs or delivery ZIPs.

Before device Apple-login testing, follow `docs/APPLE_SIGN_IN_SETUP.md`.

To provide the local RevenueCat iOS Public SDK Key, follow `docs/REVENUECAT_SETUP.md`.

See `DEVELOPMENT_STATUS.md` for the latest verified state and remaining integration work.

## Open source

The original application, Runtime, and Admin source code is available under AGPL-3.0. See [LICENSING.md](LICENSING.md) for artwork exclusions and third-party notices. Provider secrets, user data, and local Runtime configuration are not published.
