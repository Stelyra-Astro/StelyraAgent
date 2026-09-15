# Stelyra Agent iOS

Standalone iPhone client for Stelyra Agent.

This is **not** the Interstellar/Stelyra application with an Agent tab added. It is a separate app and product target. The project reuses only clean deterministic astrology capabilities (AstroCore / Swiss Ephemeris, chart calculation models, wheel rendering, relationship calculation, and shared astrology terminology).

## Product surface

The production app has one root experience:

```text
Stelyra Agent Chat
├── Themes
├── Charts
├── Profiles
├── Conversation History
├── Conversation Assets / Chart Detail
└── More
    ├── Profile
    ├── Profiles
    ├── Account
    ├── Credits
    ├── Settings
    ├── Privacy
    ├── Legal
    └── Support
```

Do not re-add the old Today / Charts tab / Ask / legacy Profile / Reports / Commerce shell.

## Identity

- Bundle ID: `com.xiaoguiwk.stelyraagent`
- Display name: `Stelyra Agent`
- Guest use does not create a server user.
- Sign in with Apple creates the Stelyra server account/wallet.
- Any local installation UUID is not a server user ID and must never be used as `appAccountToken`.

See `../docs/APPLE_SIGN_IN_SETUP.md` before testing Apple login on a device.

## Runtime

Debug currently points to the LAN Runtime configured in `ios/project.yml`:

```text
http://192.168.0.103:8787
```

The iOS app never stores DeepSeek/OpenRouter secrets. AI requests go through the independent Stelyra Runtime.

## Generate and build

`ios/project.yml` is authoritative for the Xcode project structure. The deployment
verification target is a connected physical iPhone; do not substitute a Simulator.

```sh
xcodegen generate --spec ios/project.yml

xcodebuild \
  -project ios/StelyraAgent.xcodeproj \
  -scheme 'StelyraAgent Live Sandbox' \
  -configuration Debug \
  -destination 'platform=iOS,id=<connected-device-udid>' \
  -allowProvisioningUpdates \
  build
```

Do not add an `App/` wildcard to `project.yml`; sources are intentionally whitelisted so copied legacy code cannot silently return to the production target.

## Tests

```sh
pytest -q tests/test_stelyraagent_*.py
swift test --package-path ios/Packages/AstroCore
```

The checked-in project may be opened directly, but after any project-structure change regenerate it with XcodeGen on macOS.

RevenueCat local Public SDK Key setup is documented in `../docs/REVENUECAT_SETUP.md`.

## Licensing

AstroCore includes Swiss Ephemeris under its bundled licensing terms. See `ios/LICENSE.md` and `ios/Packages/AstroCore/Sources/CSwissEphemeris/`.
