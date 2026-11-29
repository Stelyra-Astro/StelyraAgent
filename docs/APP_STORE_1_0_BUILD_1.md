# App Store Connect handoff — Stelyra Agent 1.0 (1)

Use the English localization below. The user will capture device screenshots, enter the fields, and submit the build for review.

## Product page text

**App name:** Stelyra: Astrology Agent

**Subtitle:** Astrology, with context

**Promotional text:** Explore your charts through a private conversation. Calculations stay on your iPhone; AI interprets selected evidence when you ask for an analysis.

**Keywords:** astrology,birth chart,natal chart,transits,relationships,horoscope,star chart

**Description:**

Stelyra Agent is a conversation space for exploring astrology with your own chart context.

Ask about your natal chart, a relationship, or a period of time. Stelyra calculates supported charts on your iPhone and uses AI to interpret selected chart evidence. You can add people, choose a theme, and return to your local conversation history.

Your profiles, conversations, saved charts, and analyses stay on this iPhone. Sign in with Apple manages your account and Credits; it does not sync your chats. Signing out hides local content until you sign back into the same account on this iPhone. If you uninstall the app, your local history is removed from the device and Stelyra cannot restore it.

AI analysis is optional and requires your permission. Your current question, selected context, bounded relevant conversation memory, and calculated evidence are sent to the Stelyra Runtime and its current AI provider, DeepSeek. The app does not send your complete chat archive or raw chart calculation payload by default.

Some AI analyses use Credits. The number of Credits required is shown before a Run. Credits are reserved before analysis and committed only after a valid result is saved and acknowledged. Credit packs are available through Apple in-app purchase.

Astrology and AI interpretations are for reflection and entertainment. They are not guaranteed predictions or professional medical, legal, or financial advice.

Terms of Use (Apple Standard EULA): https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Privacy Policy: https://stelyra-astro.github.io/StelyraAgent/privacy/

**What's New:** First release of Stelyra Agent: local chart calculation, private conversations, AI interpretation, Credits, and light/dark appearance.

**Support URL:** `https://stelyra-astro.github.io/StelyraAgent/`

**Privacy Policy URL:** `https://stelyra-astro.github.io/StelyraAgent/privacy/`

**Terms of Use (Apple Standard EULA):** `https://www.apple.com/legal/internet-services/itunes/dev/stdeula/`

Keep **License Agreement** set to Apple's standard agreement in App Store Connect; do not submit a custom EULA. If a Terms of Use link is needed in Description, paste the Apple Standard EULA URL above. The separate Stelyra service-terms page is not the app's EULA.

**Copyright:** `© 2026 Stelyra`

**Suggested primary category:** Lifestyle. Complete Apple's age-rating questionnaire from the actual shipped content; do not infer a rating from this document.

## Suggested screenshot sequence (user captures these)

1. Light Home with the single Try asking suggestion.
2. A completed grounded analysis showing Markdown headings and chart references.
3. Charts or Chart Detail with a local wheel.
4. History sidebar with saved conversations.
5. Profiles and Settings showing privacy, appearance, and open-source information.

Use actual device captures. Do not fabricate conversation results or account balances in App Store screenshots.

## App Review notes — reference copy

The version 1.0 App Store Connect review notes retain the earlier testing instructions and include the [Guideline 4.3 differentiator addendum](APP_REVIEW_4_3_ADDENDUM.txt). The addendum was saved through the App Store Connect API and read back successfully. The following is a consolidated reference copy.

```text
Stelyra: Astrology Agent is a native iPhone astrology conversation app. Its distinctive interaction is an Agent workflow centered on the user's question. The user asks in natural language; the Agent identifies the intent and proposes a bounded analysis plan. The Runtime checks each proposed capability and required input against server policy before authorizing a tool request. The iPhone then calculates chart facts locally. The Agent receives selected, validated chart evidence and interprets it in a response specific to that question. AI does not calculate planetary positions or invent missing chart data.

This is an iterative conversation: the Agent can ask for a missing date or birth detail, request authorized natal, transit, progression, return, or relationship chart calculations as relevant, and use the resulting chart references in later turns. Users may add a chart, theme, or person as draft context, inspect chart assets, and return to separate local conversation histories. The experience is designed for question answering and follow-up exploration, with tool use driven by the user's intent and deterministic authorization.

Suggested review path: Sign in with Apple, create a personal profile with a birth date, time, and place, then ask “What is my Moon sign?” Follow up in the same conversation with a question about a current life theme. Use the + button to add Charts or Themes as context, inspect the chart references in a response, and open the History sidebar to switch conversations. Sign in with Apple is the only account method; there is no separate app username or password.

Profiles, conversation history, and chart assets are saved on the iPhone. The server manages authentication, temporary Agent runs, and Credits. The first AI analysis asks for explicit consent before selected question/context/evidence is sent to the current AI provider, DeepSeek. Privacy Policy and Terms of Use are in Settings and on the Credits paywall; Terms of Use opens Apple's standard EULA.

For the 10 Credits consumable, use the App Store Sandbox. Open Credits from the top bar or More menu, purchase the pack, and check that the balance updates. Apple transaction verification and the Credits ledger run on the server. For review assistance, contact Stelyra-Astro@proton.me through App Store Connect.
```

## In-app purchase review notes — 10 Credits consumable

Product ID: `com.xiaoguiwk.stelyraagent.credits10`

> This is a consumable pack of 10 Credits for Stelyra Agent. Sign in with Apple, open Credits from the top bar or More menu, choose the 10 Credits pack, and complete the purchase using the App Store Sandbox. After Apple verifies the transaction, the Credits balance updates in the app. Credits are used for optional AI astrology analyses; the required amount is shown before an analysis starts. Each verified transaction is delivered only once. Consumed Credits are not restored. For review assistance, contact Stelyra-Astro@proton.me.

## App Privacy worksheet — confirm in App Store Connect

Do **not** answer “No data collected.” The Runtime persistently stores Apple-linked account identifiers, Credits and purchase records. RevenueCat's [Apple App Privacy guide](https://www.revenuecat.com/docs/platform-resources/apple-platform-resources/apple-app-privacy) requires **Purchase History** and, because the app supplies the Runtime account ID as the RevenueCat app user ID, **User ID**. Mark these as linked to the user and used for App Functionality; RevenueCat's dashboard also calls for Analytics on Purchase History. DeepSeek's [Open Platform Privacy Policy](https://cdn.deepseek.com/policies/zh-CN/deepseek-open-platform-privacy-policy.html) says API input and output may be used for model/service development after de-identification unless separately agreed in writing. Conservatively disclose the selected AI prompt text as **Other User Content**; confirm identity linkage and purposes against the actual submitted payload and provider agreement. Do not mark Tracking unless cross-app advertising tracking is actually used. Local-only profiles and full chat history are not automatically “collected”; payment card details are handled by Apple, not Stelyra. Apple Sign in with Apple email is stored locally by the current implementation; verify this and all SDK behavior against the final binary before selecting any additional categories. If “No data collected” has already been published, edit App Privacy and republish the corrected response before app submission.

The in-app AI consent must remain enabled before sending personal content to DeepSeek; [Apple App Review Guideline 5.1.2](https://developer.apple.com/app-store/review/guidelines/) requires clear disclosure and explicit permission before sharing personal data with third-party AI. Review DeepSeek's [API privacy policy](https://platform.deepseek.com/downloads/DeepSeek%20%E9%9A%90%E7%A7%81%E6%94%BF%E7%AD%96.pdf) before confirming the final privacy answers. The listing and screenshots must not promise cross-device sync, credit restoration from RevenueCat, guaranteed outcomes, or clinical/financial guidance.

## Release gates to verify before submission

- `https://as.xiaoguiwk.top/health` returns HTTPS 200 and is the default iOS endpoint. `sa.xiaoguiwk.top` is reserved as a future backup endpoint on another server; it is not yet configured and cannot be counted as available redundancy.
- The NAS Runtime now runs healthy in `NODE_ENV=production` with a client secret signed by the Sign in with Apple key `THZKKRSS94`; the user confirmed a real Apple login. The protected NAS configuration contains the 32-byte encryption key, mounted Apple root certificate paths, numeric App Apple ID `6806758838`, and online StoreKit checks. Keep secrets only in protected NAS configuration. StoreKit remains in `Sandbox` for pre-release validation and must switch to `Production` before App Store availability.
- Release build is 1.0 (1), Bundle ID `com.xiaoguiwk.stelyraagent`, matching Sign in with Apple, App Store product, RevenueCat offering, and Runtime Apple verification settings.
- The final Release archive was built for iPhone `arm64` with Bundle ID `com.xiaoguiwk.stelyraagent` and version `1.0 (1)`. App Store distribution export and upload succeeded on November 29, 2026 at 00:01 CST. App Store Connect API subsequently reported build 1 as `VALID`.
- The Privacy Policy URL has the November 29 provider-processing clarification; the Terms of Use link points to Apple's standard EULA.
- Confirm real Sign in with Apple, RevenueCat Offering, Sandbox purchase, credit delivery, account reset/delete, and one full Agent Run on a release-distribution build. These require user/device testing; compiling alone does not satisfy them.
- User captures and uploads App Store screenshots and completes App Store Connect review fields. No submission action is performed by this repository change.

Apple's current [metadata limits](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/), [privacy disclosure guidance](https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/), and [App Review privacy rule 5.1.2](https://developer.apple.com/app-store/review/guidelines/) should be checked again when the submission is entered.
