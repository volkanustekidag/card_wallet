"""Writes the app icon (option D: the old CardWallet wallet, full bleed) to
every place the app and the stores read it from.

  iOS        ios/Runner/Assets.xcassets/AppIcon.appiconset (every size in its
             Contents.json, no alpha), the watch's AppIcon
  Android    app and Wear OS: legacy ic_launcher (rounded square) and the
             adaptive layers (background = the wallet drawn smaller with the
             back and pocket reaching the edges, transparent foreground, a
             one-colour monochrome for themed icons)
  In app     assets/images/logo_icon.png (splash; corners already rounded)
  Masters    docs/store/icon: app_store_1024, play_store_512, adaptive_*

Usage: python3 tools/store_shots/export_app_icon.py
"""
import json
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.argv = [sys.argv[0], os.path.join(ROOT, 'docs', 'store', 'mockups-2026-12')]
sys.path.insert(0, HERE)
import icon_mockups as im  # noqa: E402

DENSITIES = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}


def rounded(img, size, radius):
    out = img.resize((size, size), Image.LANCZOS).convert('RGBA')
    m = Image.new('L', (size * 4, size * 4), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, size * 4 - 1, size * 4 - 1), int(size * 4 * radius), fill=255)
    out.putalpha(m.resize((size, size), Image.LANCZOS))
    return out


def main():
    full = im.option_d().convert('RGB')
    background = im.option_d(zoom=2 / 3).convert('RGB')
    mono = im.option_d_mono()
    clear = Image.new('RGBA', (8, 8), (0, 0, 0, 0))

    # iOS app icon set.
    ios = os.path.join(ROOT, 'ios', 'Runner', 'Assets.xcassets', 'AppIcon.appiconset')
    contents = json.load(open(os.path.join(ios, 'Contents.json')))
    done = set()
    for entry in contents['images']:
        name = entry.get('filename')
        if not name or name in done:
            continue
        pts = float(entry['size'].split('x')[0])
        scale = float(entry.get('scale', '1x').rstrip('x'))
        px = int(round(pts * scale))
        full.resize((px, px), Image.LANCZOS).save(os.path.join(ios, name))
        done.add(name)
    watch = os.path.join(ROOT, 'ios', 'CardWalletWatch', 'Assets.xcassets', 'AppIcon.appiconset', 'icon.png')
    full.resize((1024, 1024), Image.LANCZOS).save(watch)

    # Android, phone and Wear OS.
    for module in ('app', 'wear'):
        res = os.path.join(ROOT, 'android', module, 'src', 'main', 'res')
        for dens, k in DENSITIES.items():
            d = os.path.join(res, f'mipmap-{dens}')
            os.makedirs(d, exist_ok=True)
            legacy, layer = int(48 * k), int(108 * k)
            rounded(full, legacy, 0.18).save(os.path.join(d, 'ic_launcher.png'))
            background.resize((layer, layer), Image.LANCZOS).save(os.path.join(d, 'ic_launcher_background.png'))
            clear.resize((layer, layer)).save(os.path.join(d, 'ic_launcher_foreground.png'))
            mono.resize((layer, layer), Image.LANCZOS).save(os.path.join(d, 'ic_launcher_monochrome.png'))
            drawable = os.path.join(res, f'drawable-{dens}', 'ic_launcher_foreground.png')
            if os.path.exists(drawable):
                clear.resize((layer, layer)).save(drawable)

    # The splash's logo.
    rounded(full, 512, 0.2237).save(os.path.join(ROOT, 'assets', 'images', 'logo_icon.png'))

    # Store and source masters.
    icon_dir = os.path.join(ROOT, 'docs', 'store', 'icon')
    full.resize((1024, 1024), Image.LANCZOS).save(os.path.join(icon_dir, 'app_store_1024.png'))
    full.resize((512, 512), Image.LANCZOS).save(os.path.join(icon_dir, 'play_store_512.png'))
    background.resize((1024, 1024), Image.LANCZOS).save(os.path.join(icon_dir, 'adaptive_background.png'))
    clear.resize((1024, 1024)).save(os.path.join(icon_dir, 'adaptive_foreground.png'))
    print('icon written:', len(done), 'iOS sizes, watch, Android app + wear, splash logo, masters')


if __name__ == '__main__':
    main()
