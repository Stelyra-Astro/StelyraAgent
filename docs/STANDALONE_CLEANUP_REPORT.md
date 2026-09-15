# Stelyra Agent standalone cleanup report

Date: 2026-08-30

## Why this cleanup was required

The first deployed iOS build still inherited the old app identity and application shell. On device this caused the Agent build to overwrite the old Stelyra app, expose the old Today/Charts/Ask/Profile tabs, retain obsolete account/AI infrastructure, and fail Sign in with Apple under an unclean app identity.

## Root causes fixed

1. **Same Bundle identity** — changed to `com.xiaoguiwk.stelyraagent`.
2. **Old root shell** — replaced by a single Stelyra Agent conversation root.
3. **Legacy target wildcard/copy** — production target now uses an explicit source whitelist.
4. **Dual/legacy account and StoreKit paths** — legacy Commerce path removed from the standalone target.
5. **Legacy AI/Relay path** — old report generation/polling/Relay fallback removed from the standalone target.
6. **Apple entitlement mismatch** — independent Sign in with Apple entitlement/capability added; external Apple Developer configuration remains required.
7. **Prototype mismatch** — custom top bar, More sheet, Add sheet and History entry aligned to the supplied prototype structure.
8. **Keyboard trap** — explicit keyboard dismissal paths added.
9. **Dirty Xcode project metadata** — unreachable legacy PBX objects pruned; dangling Stelyra file references fixed.

## What was deliberately retained

Only reusable deterministic astrology capabilities remain in the standalone production dependency surface: AstroCore/Swiss Ephemeris, relationship calculation, chart definitions/rendering/formatting and the new Agent-specific local stores/tool bridge.

## Non-goals

This cleanup did not reintroduce the old Today/Charts/Ask application tabs, old Premium subscription rules, old cloud report system, old account identity, old iCloud backup, or old Relay compatibility.

## Verification

See `DEVELOPMENT_STATUS.md` for the fresh test counts and remaining real-device/deployment steps.
