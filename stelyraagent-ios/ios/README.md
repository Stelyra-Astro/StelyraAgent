# Stelyra Agent native target

This directory is the standalone Stelyra Agent iOS target.

The production target intentionally compiles only:

- the Stelyra Agent app shell and Agent UI;
- local conversation/profile/asset state;
- Agent account/StoreKit/runtime bridge;
- clean chart/profile types extracted for this app;
- AstroCore / Swiss Ephemeris;
- chart wheel rendering and relationship calculation required by Agent tools.

It intentionally does **not** compile the old Interstellar/Stelyra Today, Ask, Reports, Commerce, cloud-backup, report-generation, or legacy account UI/pipelines.

`project.yml` is the source of truth. Keep explicit source paths; never replace them with `- path: App`.

## Bundle and signing

```text
Bundle ID: com.xiaoguiwk.stelyraagent
Entitlement: Sign in with Apple
```

The Apple Developer App ID/provisioning profile and Runtime `APPLE_CLIENT_ID` must match this Bundle ID. See `../../docs/APPLE_SIGN_IN_SETUP.md`.

## Local StoreKit test product

The local StoreKit configuration contains only the independent Stelyra Agent consumable test product:

```text
com.xiaoguiwk.stelyraagent.credits10
```

Legacy Interstellar subscription products are intentionally not inherited. A future Stelyra Agent subscription catalog must be defined explicitly as Stelyra Agent product policy.
