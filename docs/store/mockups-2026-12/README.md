# Store mockups, December 2026

The December 2026 mockups. Since 2.2.4 the same layout is the real store output, built by `tools/store_shots/compose.py` into `fastlane/`; this folder keeps the mockups as they were reviewed.

## Why

After the rename on 24 October:
- search tap-through fell from 4.5% to 2.9%;
- page conversion fell from 68% to 29%.

The old CardWallet frames said at a glance what the app does. These frames keep the 2.2.3 screens and bring that order back.

## Files

| File | What it shows |
|---|---|
| `screenshots/<folder>/1.png` … `6.png` | App Store 6.9" frames (1290 × 2796). Folders: `en` (us), `tr`, `fr`, `de`, `es`, `it`, `nl`, `pl`, `br`, `pt`, `gb`, `mx`, `au`, `ca`, `cf` |
| `screenshots_<folder>_overview.png` | The six frames side by side |
| `icons/<A_classic\|B_tangerine\|C_cards\|D_old_fullbleed>_1024.png` | The icon at 1024 px. D is the old CardWallet wallet, full bleed |
| `icons/<…>_60.png` | The icon at 60 px, with the iOS mask |
| `icons/<…>_search_<lang>.png` | An App Store search result: icon, name, subtitle, Get, the first 3 frames |
| `search_compare_<lang>.png` | The three icon options' search results stacked |
| `icons_overview.png` | The icons at 400, 120 and 60 px |
| `creative/<us\|tr\|fr>/header.png` | App Store header, 5244 × 2950 |
| `creative/<us\|tr\|fr>/search.png` | App Store search results image, 3840 × 2560 |
| `creative/<us\|tr\|fr>/feature.png` | Play feature graphic, 1024 × 500 |

These frames are now the real store output. `tools/store_shots/compose.py` builds them, together with the Play frames and the creative assets, straight into `fastlane/` (see its docstring). `tools/store_shots/icon_mockups.py` still builds the icons and the search previews.

The raw captures come from iPhone 17 Pro Max with the 2.2.3 code and the demo seed.

- **Store names:** every market uses made-up names that fit its country (Brewhouse Coffee, Bereket Market, Marché Bleu, Frischmarkt…), in the same colours as before. No real store logos appear.
- **The two kinds of market** (compose.py's `NO_IBAN`):
  - IBAN markets (tr, de, fr, es, it, nl, pl, pt): frame 3 shares the IBAN (RIB in France).
  - NO_IBAN markets (us, gb, au, ca, cf, br, mx): frame 3 copies card details, and frame 1's subtitle doesn't mention the IBAN.
- **UI language:** the app has nine languages, so gb/au/ca are captured in en-US, mx in es-ES, cf in fr-FR and pt in pt-BR.

## Captions

| # | EN | TR | FR |
|---|---|---|---|
| 1 | All your cards in one place: *Credit, debit and loyalty cards, together.* | Tüm kartların tek yerde: *Kredi, banka ve sadakat kartların, IBAN'ın da.* | Toutes vos cartes au même endroit : *Cartes bancaires, de fidélité et votre RIB.* |
| 2 | Your barcode, ready at checkout: *Bright barcode in one tap. Add it to Apple Wallet too.* | Barkodun kasada hazır: *Tek dokunuşla parlak barkod. Apple Wallet'a da ekle.* | Votre code-barres, prêt en caisse : *Code lumineux en un geste. Ajoutez-le aussi à Apple Wallet.* |
| 3 (IBAN markets) | Share your IBAN in seconds: *As an image, as text or as a QR code.* | IBAN'ını saniyede paylaş: *Görsel, metin ya da QR kod olarak.* | Partagez votre RIB en un instant : *En image, en texte ou en QR code.* |
| 3 (NO_IBAN markets) | Copy card details in one tap: *Number and expiry date, ready to paste.* | — | (cf) Copiez vos infos de carte en un geste : *Numéro et date d'expiration, prêts à coller.* |
| 4 | Never miss a payment: *Reminders before the due date and before your card expires.* | Ödeme gününü kaçırma: *Son ödeme ve son kullanma tarihinden önce hatırlatma.* | N'oubliez plus une échéance : *Rappels avant le prélèvement et avant l'expiration de la carte.* |
| 5 | No account. No internet. Encrypted. | Hesap yok. İnternet yok. Şifreli. | Sans compte. Hors ligne. Chiffré. |
| 6 | The right card on top: *Up Next learns which store you visit and when.* | Doğru kart en üstte: *Sıradaki, hangi mağazaya ne zaman gittiğini öğrenir.* | La bonne carte en premier : *« À suivre » apprend où vous allez, et quand.* |

Frame 5's three rows:

| EN | TR | FR |
|---|---|---|
| No sign-up, no ads | Kayıt yok, reklam yok | Pas d'inscription, pas de pub |
| Works offline | İnternetsiz çalışır | Fonctionne hors ligne |
| Encrypted on your phone | Telefonunda şifreli | Chiffré sur votre téléphone |

## Before these go live

- **Frame 2:** the repo has no official "Add to Apple Wallet" badge, only the Wallet app icon. So there's no label of our own here either: the app's own Wallet button stands out in the dock. If Apple's badge (from developer.apple.com) is added to the repo, it can go here.
- **Other languages' captions:** they're in `tools/store_shots/compose.py` (`TEXT`). A native speaker should check them before they go live.
- **Search previews:** the rating stars are left out because the listing has too few ratings.
