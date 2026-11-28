# App Store creative assets

- `title-5244x2950-v2.png`: finished title-placement creative, 5244 × 2950 pixels, with copy on the left.
- `search-1920x1280-v2.png`: finished search-result creative, 1920 × 1280 pixels, with copy on the left.
- `title-5244x2950.png` and `search-1920x1280.png`: original art backgrounds for the finished versions.
- `screenshots-6.1/`: four real iPhone captures resized from 1125 × 2436 to the accepted 1179 × 2556 screenshot size. Original captures remain in Downloads.

These are brand illustrations, not app screenshots. They were generated with the built-in image generation tool from the user's nebula reference. The production AppIcon uses the user's original image directly. Keep screenshots captured from the real iPhone separate from these assets.

Generation prompts for the art backgrounds: a premium white-to-navy landscape with the reference nebula on the right and empty space on the left; a quieter white/gray landscape with a compact cyan nebula on the right. The finished versions add legible product copy to that space. Run `swift -module-cache-path /private/tmp/stelyra-swift-cache assets/app-store/render-brand-assets.swift` from the repository root to regenerate them.
