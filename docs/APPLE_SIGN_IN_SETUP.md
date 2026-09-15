# Stelyra Agent — Sign in with Apple setup

The iOS source now uses an independent app identity:

```text
Bundle ID / Apple client ID: com.xiaoguiwk.stelyraagent
```

`AuthorizationError 1000` can occur before the request reaches Runtime when the installed binary's signing/App ID does not have the matching Sign in with Apple capability. Source code alone cannot create the Apple Developer configuration.

## Apple Developer / Xcode

Before device testing:

1. Register or confirm the App ID `com.xiaoguiwk.stelyraagent` in the Apple Developer account.
2. Enable **Sign in with Apple** for that App ID.
3. Use the same Team as the Xcode target (`KCC8FFFAA5` in the current project unless intentionally changed).
4. Regenerate/refresh the provisioning profile, or let Xcode Automatic Signing create the matching profile.
5. Confirm the built app contains the entitlement:

```text
com.apple.developer.applesignin = [Default]
```

6. Remove/reinstall the new Stelyra Agent build if the device still has a build signed under the old application identity.

Because the Bundle ID is independent, Stelyra Agent must install alongside the old Stelyra/Interstellar app rather than overwrite it.

## Runtime

The Runtime must use the same Apple audience/client ID:

```env
APPLE_CLIENT_ID=com.xiaoguiwk.stelyraagent
```

Production authentication additionally requires the real Apple client secret and Runtime encryption key. Do not commit them to Git or put them into the iOS app.

## StoreKit identity

Server-side StoreKit verification must use:

```env
APP_STORE_BUNDLE_ID=com.xiaoguiwk.stelyraagent
```

The local development StoreKit consumable is:

```text
com.xiaoguiwk.stelyraagent.credits10
```

Create the final App Store Connect IAPs under the independent Stelyra Agent app before Sandbox/TestFlight IAP testing. The server-side `IAP_PRODUCT_CREDITS_JSON` remains authoritative for how many Credits a product grants.
