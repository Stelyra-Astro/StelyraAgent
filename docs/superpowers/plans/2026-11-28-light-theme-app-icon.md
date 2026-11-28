# Stelyra iOS light theme and app icon

## Scope

Use the user's supplied square nebula image as the iOS AppIcon. Make Light the default appearance, using cool white/blue surfaces and dark readable text. Keep the existing System / Light / Dark selector and ensure every surface follows the selected appearance. Fix model replies to English independent of the user's question language.

## Implementation

1. Resize the supplied 1254×1254 PNG to the required 1024×1024 AppIcon asset. Keep the full square composition; iOS applies the icon mask.
2. Default new installations to Light while preserving a saved System / Light / Dark choice. Use adaptive `AppTheme` tokens for the background, chat bubbles, composer, sidebar, sheets, and child surfaces.
3. Set the iOS requested reply language to English and enforce English in Runtime normalization and the model system prompt, including resumed runs.
4. Update the visual reference and development status.
5. Check diffs and build/install on the connected iPhone 12 mini. Do not run tests, per the user's prior instruction.

## Risks to check during build

- The icon must remain opaque and square at 1024×1024.
- Text and icon contrast must remain readable on pale surfaces.
- Native sheets/forms must follow the selected color scheme.
