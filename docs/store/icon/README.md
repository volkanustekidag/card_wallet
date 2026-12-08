# App icon

Option D: the old CardWallet wallet (blue, beige card, turquoise snap), full
bleed. Drawn by `tools/store_shots/icon_mockups.py` (`option_d`) and written
everywhere by `python3 tools/store_shots/export_app_icon.py`.

| File | Where it goes |
|---|---|
| `app_store_1024.png` | App Store Connect (also the iOS / watchOS AppIcon source) |
| `play_store_512.png` | Play Console, store listing icon |
| `adaptive_foreground.png`, `adaptive_background.png` | Android adaptive icon sources (`flutter_icons` in pubspec) |
| `wallet_pass/icon*.png` | Wallet pass server: the directory behind `APPLE_ICON_PATH` |
| `wallet_pass/logo.png` | Wallet pass server: `APPLE_LOGO_PATH` |
| `wallet_pass/google-logo.png` | Wallet pass server: `GOOGLE_LOGO_PATH`, and the file at `GOOGLE_WALLET_LOGO_URL` |

The app itself (iOS AppIcon set, watch icon, Android mipmaps, monochrome
themed icon, notification glyph, splash logo) is already updated in the repo.
