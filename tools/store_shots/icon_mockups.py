"""App icon mockups (December 2026): three plain wallet icons that read as
"card wallet" at 60 px, plus an App Store search-result preview for each
(icon, name, subtitle, Get, and the first three screenshots).

  A  classic   the old CardWallet blue wallet, flat and simpler
  B  tangerine Deckard's palette: a white wallet on the brand orange
  C  cards     a tangerine wallet on ink with three coloured cards in it

Usage: python3 tools/store_shots/icon_mockups.py OUT_DIR
(the screenshots come from OUT_DIR/screenshots/<lang>/1-3.png)
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

OUT = sys.argv[1]
S = 2048  # drawn at 2x, saved at 1024
FONTS = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))),
                     '.context', 'store_raw', 'fonts')


def vgrad(size, top, bottom):
    w, h = size
    g = Image.new('RGB', (1, h))
    for y in range(h):
        t = y / max(1, h - 1)
        g.putpixel((0, y), tuple(int(a + (b - a) * t) for a, b in zip(top, bottom)))
    return g.resize((w, h))


def rrect_layer(box, r, fill):
    layer = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(layer).rounded_rectangle(box, int(r), fill=fill)
    return layer


def drop(img, box, r, blur, alpha, dy):
    sh = rrect_layer((box[0], box[1] + dy, box[2], box[3] + dy), r, (0, 0, 0, int(255 * alpha)))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(blur)))


def card(img, box, color, r, angle=0, chip=False):
    x0, y0, x1, y1 = box
    w, h = int(x1 - x0), int(y1 - y0)
    layer = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    g = vgrad((w, h), color, tuple(int(v * 0.86) for v in color))
    m = Image.new('L', (w, h), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, w - 1, h - 1), int(r), fill=255)
    layer.paste(g, (0, 0), m)
    if chip:
        ImageDraw.Draw(layer).rounded_rectangle((w * 0.1, h * 0.2, w * 0.24, h * 0.36), int(r * 0.35), fill=(226, 196, 120, 255))
    if angle:
        layer = layer.rotate(angle, expand=True, resample=Image.BICUBIC)
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    sh = Image.new('RGBA', layer.size, (0, 0, 0, 0))
    sh.putalpha(layer.getchannel('A').point(lambda a: a * 0.22))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(18)), (int(cx - layer.width / 2), int(cy - layer.height / 2 + 14)))
    img.alpha_composite(layer, (int(cx - layer.width / 2), int(cy - layer.height / 2)))


def wallet(img, body, flap, clasp, strap, r):
    """Body, a front flap line across the top, a strap with a clasp on the right."""
    x0, y0, x1, y1 = 0.15 * S, 0.40 * S, 0.85 * S, 0.80 * S
    drop(img, (x0, y0, x1, y1), r, 40, 0.28, 26)
    w, h = int(x1 - x0), int(y1 - y0)
    g = vgrad((w, h), body[0], body[1])
    m = Image.new('L', (w, h), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, w - 1, h - 1), int(r), fill=255)
    layer = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    layer.paste(g, (0, 0), m)
    d = ImageDraw.Draw(layer)
    # Pocket edge: a soft line a little under the top.
    d.line((r * 0.7, h * 0.2, w - r * 0.7, h * 0.2), fill=flap, width=int(S * 0.012))
    img.alpha_composite(layer, (int(x0), int(y0)))
    # Strap and clasp, over the right edge.
    sx0, sy0, sx1, sy1 = 0.60 * S, 0.53 * S, 0.89 * S, 0.68 * S
    drop(img, (sx0, sy0, sx1, sy1), (sy1 - sy0) / 2, 16, 0.25, 8)
    img.alpha_composite(rrect_layer((sx0, sy0, sx1, sy1), (sy1 - sy0) / 2, strap + (255,)))
    cr = 0.042 * S
    cx, cy = 0.80 * S, (sy0 + sy1) / 2
    ImageDraw.Draw(img).ellipse((cx - cr, cy - cr, cx + cr, cy + cr), fill=clasp + (255,))


def option_a():
    img = Image.new('RGBA', (S, S))
    img.paste(vgrad((S, S), (255, 255, 255), (232, 238, 243)))
    card(img, (0.25 * S, 0.24 * S, 0.70 * S, 0.52 * S), (214, 192, 132), 0.05 * S, angle=-4)
    wallet(img, body=((47, 110, 152), (27, 75, 110)), flap=(34, 88, 125, 255),
           clasp=(64, 196, 214), strap=(31, 83, 119), r=0.11 * S)
    return img


def option_b():
    img = Image.new('RGBA', (S, S))
    img.paste(vgrad((S, S), (255, 128, 64), (240, 80, 24)))
    card(img, (0.22 * S, 0.20 * S, 0.66 * S, 0.50 * S), (255, 214, 190), 0.05 * S, angle=-7)
    card(img, (0.34 * S, 0.22 * S, 0.78 * S, 0.52 * S), (255, 247, 240), 0.05 * S, angle=5, chip=True)
    wallet(img, body=((255, 255, 255), (244, 240, 236)), flap=(235, 225, 216, 255),
           clasp=(255, 90, 31), strap=(250, 246, 242), r=0.11 * S)
    return img


def option_c():
    img = Image.new('RGBA', (S, S))
    img.paste(vgrad((S, S), (34, 35, 41), (14, 15, 18)))
    card(img, (0.19 * S, 0.22 * S, 0.59 * S, 0.50 * S), (0, 150, 90), 0.05 * S, angle=-10)
    card(img, (0.31 * S, 0.18 * S, 0.71 * S, 0.47 * S), (228, 0, 43), 0.05 * S, angle=0)
    card(img, (0.43 * S, 0.22 * S, 0.83 * S, 0.50 * S), (30, 108, 181), 0.05 * S, angle=10)
    wallet(img, body=((255, 112, 52), (232, 72, 18)), flap=(214, 66, 16, 255),
           clasp=(255, 255, 255), strap=(222, 70, 18), r=0.11 * S)
    return img


def diag_grad(size, a, b):
    """Top-left a to bottom-right b."""
    n = 256
    t = Image.new('L', (n, n))
    t.putdata([int(255 * (x + y) / (2 * (n - 1))) for y in range(n) for x in range(n)])
    t = t.resize(size, Image.BICUBIC)
    return Image.composite(Image.new('RGB', size, b), Image.new('RGB', size, a), t)


def option_d(zoom=1.0):
    """The old CardWallet wallet, full bleed: the wallet's back is the whole
    canvas (no white square, no second rounded corner), the card peeks over
    the front pocket, the strap comes in from the right with its snap.

    zoom < 1 draws the same wallet smaller in the middle while the back and
    the pocket still reach every edge: Android's adaptive background, whose
    outer sixth only shows when the launcher moves it."""
    def P(v):
        return (0.5 + (v - 0.5) * zoom) * S

    def L(v):
        return v * zoom * S

    far = 1.05 if zoom >= 1 else 4.0  # off the canvas, at any zoom
    img = Image.new('RGBA', (S, S))
    img.paste(diag_grad((S, S), (54, 118, 165), (16, 52, 86)))
    # Card, peeking out of the pocket.
    cx0, cy0, cx1, cy1 = P(0.19), P(0.17), P(0.83), P(0.50)
    drop(img, (cx0, cy0, cx1, cy1), L(0.045), 30 * zoom, 0.30, 14 * zoom)
    card = Image.new('RGBA', (int(cx1 - cx0), int(cy1 - cy0)), (0, 0, 0, 0))
    g = vgrad(card.size, (222, 202, 150), (196, 174, 118))
    m = Image.new('L', card.size, 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, card.width - 1, card.height - 1), int(L(0.045)), fill=255)
    card.paste(g, (0, 0), m)
    ib = max(2, int(6 * zoom))
    ImageDraw.Draw(card).rounded_rectangle((ib, ib, card.width - 1 - ib, card.height - 1 - ib), int(L(0.045)),
                                           outline=(240, 226, 186, 255), width=ib)
    img.alpha_composite(card, (int(cx0), int(cy0)))
    # Front pocket: runs off the left, right and bottom edges; its top steps
    # down like the old icon's folder-tab curve.
    top, step, x_turn, x_end = P(0.33), P(0.40), P(0.40), P(0.53)
    pts = [(P(-far + 1) if zoom < 1 else -0.05 * S, top)]
    for k in range(41):
        t = k / 40
        e = t * t * (3 - 2 * t)
        pts.append((x_turn + (x_end - x_turn) * t, top + (step - top) * e))
    pts += [(P(far), step), (P(far), P(far)), (pts[0][0], P(far))]
    shade = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(shade).polygon([(x, y - L(0.012)) for x, y in pts], fill=(0, 0, 0, 110))
    img.alpha_composite(shade.filter(ImageFilter.GaussianBlur(L(0.02))))
    mask = Image.new('L', (S, S), 0)
    ImageDraw.Draw(mask).polygon(pts, fill=255)
    pocket = diag_grad((S, S), (58, 128, 178), (20, 62, 100)).convert('RGBA')
    img.paste(pocket, (0, 0), mask)
    # A light edge along the pocket's top.
    edge = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(edge).line(pts[:-2], fill=(140, 196, 232, 150), width=max(2, int(L(0.008))))
    img.alpha_composite(edge.filter(ImageFilter.GaussianBlur(3 * zoom)))
    # Strap from the right edge, the snap on it.
    sy0, sy1, sx0, sx1 = P(0.50), P(0.70), P(0.62), P(1.1 if zoom >= 1 else far)
    drop(img, (sx0, sy0, sx1, sy1), (sy1 - sy0) / 2, L(0.02), 0.40, L(0.016))
    img.alpha_composite(rrect_layer((sx0, sy0, sx1, sy1), (sy1 - sy0) / 2, (40, 104, 152, 255)))
    ImageDraw.Draw(img).rounded_rectangle((sx0, sy0, sx1, sy1), int((sy1 - sy0) / 2),
                                           outline=(110, 170, 210, 255), width=max(2, int(L(0.006))))
    r = L(0.06)
    kx, ky = sx0 + (sy1 - sy0) / 2 + L(0.02), (sy0 + sy1) / 2
    drop(img, (kx - r, ky - r, kx + r, ky + r), r, L(0.012), 0.45, L(0.012))
    snap = Image.new('RGBA', (int(2 * r), int(2 * r)), (0, 0, 0, 0))
    sg = vgrad(snap.size, (96, 214, 236), (24, 138, 182))
    sm = Image.new('L', snap.size, 0)
    ImageDraw.Draw(sm).ellipse((0, 0, snap.width - 1, snap.height - 1), fill=255)
    snap.paste(sg, (0, 0), sm)
    hl = Image.new('RGBA', snap.size, (0, 0, 0, 0))
    ImageDraw.Draw(hl).ellipse((r * 0.5, r * 0.32, r * 0.98, r * 0.72), fill=(225, 250, 255, 170))
    snap.alpha_composite(hl.filter(ImageFilter.GaussianBlur(r * 0.08)))
    img.alpha_composite(snap, (int(kx - r), int(ky - r)))
    return img


def option_d_mono(zoom=0.6):
    """D as one colour for Android's themed icon: the card, a gap, the pocket
    with its tab step and the strap, the snap cut out. White on transparent."""
    def P(v):
        return (0.5 + (v - 0.5) * zoom) * S

    def L(v):
        return v * zoom * S

    a = Image.new('L', (S, S), 0)
    d = ImageDraw.Draw(a)
    d.rounded_rectangle((P(0.19), P(0.17), P(0.83), P(0.50)), int(L(0.045)), fill=255)
    top, step, x_turn, x_end = P(0.33), P(0.40), P(0.40), P(0.53)
    pts = [(P(0.08), top)]
    for k in range(41):
        t = k / 40
        e = t * t * (3 - 2 * t)
        pts.append((x_turn + (x_end - x_turn) * t, top + (step - top) * e))
    pts += [(P(0.92), step), (P(0.92), P(0.86)), (P(0.08), P(0.86))]
    gap = [(x, y - L(0.035)) for x, y in pts[:-2]] + [(P(0.95), P(0.40) - L(0.035)), (P(0.95), P(0.30)), (P(0.05), P(0.30))]
    d.polygon(gap, fill=0)
    body = Image.new('L', (S, S), 0)
    ImageDraw.Draw(body).polygon(pts, fill=255)
    rmask = Image.new('L', (S, S), 0)
    ImageDraw.Draw(rmask).rounded_rectangle((P(0.08), P(0.20), P(0.92), P(0.86)), int(L(0.08)), fill=255)
    from PIL import ImageChops
    a = ImageChops.lighter(a, ImageChops.multiply(body, rmask))
    # The strap and its snap as a hole.
    sy0, sy1, sx0 = P(0.50), P(0.70), P(0.62)
    d = ImageDraw.Draw(a)
    d.rounded_rectangle((sx0 - L(0.03), sy0 - L(0.03), P(0.95), sy1 + L(0.03)), int((sy1 - sy0) / 2 + L(0.03)), fill=0)
    d.rounded_rectangle((sx0, sy0, P(0.95), sy1), int((sy1 - sy0) / 2), fill=255)
    r = L(0.06)
    kx, ky = sx0 + (sy1 - sy0) / 2 + L(0.02), (sy0 + sy1) / 2
    d.ellipse((kx - r, ky - r, kx + r, ky + r), fill=0)
    out = Image.new('RGBA', (S, S), (255, 255, 255, 0))
    out.putalpha(a)
    return out


OPTIONS = {
    'A_classic': option_a,
    'B_tangerine': option_b,
    'C_cards': option_c,
    'D_old_fullbleed': option_d,
}


def masked(icon, size):
    """The icon as iOS shows it: squircle-ish rounded corners."""
    im = icon.resize((size, size), Image.LANCZOS)
    m = Image.new('L', (size * 4, size * 4), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, size * 4 - 1, size * 4 - 1), int(size * 4 * 0.2237), fill=255)
    im.putalpha(m.resize((size, size), Image.LANCZOS))
    return im



def font(weight, size):
    return ImageFont.truetype(os.path.join(FONTS, f'InstrumentSans-{weight}.ttf'), int(size))


NAMES = {
    'en': ('CardWallet: Loyalty Card Wallet', 'Rewards, credit & store cards'),
    'tr': ('CardWallet: IBAN ve Kart Cüzdanı', 'Sadakat, kredi kartı ve barkod'),
    'fr': ('CardWallet : Cartes de fidélité', 'Cartes bancaires, RIB, codes'),
}
GET = {'en': 'Get', 'tr': 'Al', 'fr': 'Obtenir'}


def search_result(icon, lang, out):
    """An App Store search result at iPhone width (3x): icon, name, subtitle,
    Get, then the first three screenshots side by side (no rating: the listing
    has too few)."""
    W, pad = 1179, 48
    shots = [Image.open(os.path.join(OUT, 'screenshots', lang, f'{i}.png')).convert('RGB') for i in (1, 2, 3)]
    gap = 22
    sw = (W - 2 * pad - 2 * gap) // 3
    sh = int(sw * shots[0].height / shots[0].width)
    H = pad + 192 + 36 + sh + pad + 60
    img = Image.new('RGBA', (W, H), (255, 255, 255, 255))
    d = ImageDraw.Draw(img)
    ic = masked(icon, 192)
    edge = Image.new('RGBA', (196, 196), (0, 0, 0, 0))
    ImageDraw.Draw(edge).rounded_rectangle((0, 0, 195, 195), int(196 * 0.2237), outline=(220, 220, 224, 255), width=2)
    img.alpha_composite(ic, (pad, pad))
    img.alpha_composite(edge, (pad - 2, pad - 2))
    name, sub = NAMES[lang]
    tx = pad + 192 + 36
    btn_w = 190 if lang != 'fr' else 250
    maxw = W - pad - btn_w - 30 - tx
    fn = font('SemiBold', 50)
    while fn.getlength(name) > maxw and fn.size > 34:
        fn = font('SemiBold', fn.size - 2)
    lines = [name]
    if fn.getlength(name) > maxw:
        cut = name.rfind(' ', 0, int(len(name) * 0.6))
        lines = [name[:cut], name[cut + 1:]]
    y = pad + 6
    for l in lines:
        d.text((tx, y), l, font=fn, fill=(0, 0, 0))
        y += fn.size * 1.15
    d.text((tx, y + 4), sub, font=font('Regular', 40), fill=(134, 134, 139))
    y += 58
    # Get button.
    bx1, by0 = W - pad, pad + 66
    d.rounded_rectangle((bx1 - btn_w, by0, bx1, by0 + 72), 36, fill=(239, 239, 244))
    fg = font('Bold', 40)
    gw = fg.getlength(GET[lang])
    d.text((bx1 - btn_w / 2 - gw / 2, by0 + 12), GET[lang], font=fg, fill=(0, 122, 255))
    # Screenshots.
    sy = pad + 192 + 36
    for k, s in enumerate(shots):
        t = s.resize((sw, sh), Image.LANCZOS)
        m = Image.new('L', (sw, sh), 0)
        ImageDraw.Draw(m).rounded_rectangle((0, 0, sw - 1, sh - 1), 22, fill=255)
        x = pad + k * (sw + gap)
        img.paste(t, (x, sy), m)
        ImageDraw.Draw(img).rounded_rectangle((x, sy, x + sw - 1, sy + sh - 1), 22, outline=(225, 225, 228), width=2)
    img.convert('RGB').save(out)


def main():
    d = os.path.join(OUT, 'icons')
    os.makedirs(d, exist_ok=True)
    sheet = Image.new('RGB', (len(OPTIONS) * 560 + 80, 760), (246, 246, 243))
    sd = ImageDraw.Draw(sheet)
    for k, (key, make) in enumerate(OPTIONS.items()):
        icon = make().convert('RGB').resize((1024, 1024), Image.LANCZOS)
        icon.save(os.path.join(d, f'{key}_1024.png'))
        small = masked(icon, 60)
        small.save(os.path.join(d, f'{key}_60.png'))
        for lang in NAMES:
            search_result(icon, lang, os.path.join(d, f'{key}_search_{lang}.png'))
        x = 40 + k * 560
        sheet.paste(masked(icon, 400), (x + 40, 40), masked(icon, 400))
        sheet.paste(small, (x + 40, 500), small)
        s2 = masked(icon, 120)
        sheet.paste(s2, (x + 130, 470), s2)
        sd.text((x + 40, 640), key.replace('_', ' '), font=font('SemiBold', 40), fill=(14, 15, 18))
        sd.text((x + 280, 505), '60 px', font=font('Regular', 26), fill=(120, 120, 126))
    sheet.save(os.path.join(OUT, 'icons_overview.png'))
    # Per language: the three options' search results one under the other.
    for lang in NAMES:
        rows = [Image.open(os.path.join(d, f'{key}_search_{lang}.png')) for key in OPTIONS]
        out = Image.new('RGB', (rows[0].width, sum(r.height for r in rows) + 2 * 16), (210, 210, 214))
        y = 0
        for r in rows:
            out.paste(r, (0, y))
            y += r.height + 16
        out.save(os.path.join(OUT, f'search_compare_{lang}.png'))
    print('icons done')


if __name__ == '__main__':
    main()
