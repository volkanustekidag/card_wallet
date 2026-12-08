"""Store screenshots, Apple creative assets and the Play feature graphic.

The frames (December 2026, back to CardWallet) say plainly what the app does,
in this order:

  1 all your cards in one place   2 the barcode, ready at checkout
  3 share the IBAN, or copy card details where people have no IBAN (NO_IBAN)
  4 payment / expiry reminders    5 no account, offline, encrypted   6 Up Next

The header, search-results image and feature graphic carry frame 1's message:
the icon and "CardWallet", the headline, and a fan of the market's cards.
The demo cards carry made-up store names (demo_cards.json): no real brands.

Raw captures (from the simulators / emulators, see README.md) go in RAW;
the finished files land in the fastlane folders:

  fastlane/screenshots/<App Store locale>/          6 x 1290x2796 (6.9" slot) + watch_1.png (Apple Watch Ultra)
  fastlane/creative_assets/<App Store locale>/      header 5244x2950, search 3840x2560
  fastlane/metadata/android/<Play locale>/images/   phoneScreenshots 6 x 1080x1920,
                                                     featureGraphic 1024x500,
  fastlane/alt/android/<Play locale>/4_without_wear.png   frame 4 until Wear OS ships
  fastlane/later/wear/<Play locale>/                round Wear OS screenshots

Usage: python3 tools/store_shots/compose.py [RAW_DIR]
"""
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
HERE = os.path.dirname(os.path.abspath(__file__))
RAW = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, '.context', 'store_raw')
FONTS = os.path.join(RAW, 'fonts')
CARDS = json.load(open(os.path.join(HERE, 'demo_cards.json'), encoding='utf-8'))
# The app icon the creative assets show beside the name.
ICON = os.path.join(ROOT, 'docs', 'store', 'icon', 'app_store_1024.png')

MARKETS = ['us', 'de', 'tr', 'fr', 'es', 'it', 'nl', 'pl', 'br', 'gb', 'mx', 'pt', 'au', 'ca', 'cf']
APPSTORE_LOCALE = {'us': 'en-US', 'de': 'de-DE', 'tr': 'tr', 'fr': 'fr-FR', 'es': 'es-ES',
                   'it': 'it', 'nl': 'nl-NL', 'pl': 'pl', 'br': 'pt-BR',
                   'gb': 'en-GB', 'mx': 'es-MX', 'pt': 'pt-PT',
                   'au': 'en-AU', 'ca': 'en-CA', 'cf': 'fr-CA'}
PLAY_LOCALE = {'us': 'en-US', 'de': 'de-DE', 'tr': 'tr-TR', 'fr': 'fr-FR', 'es': 'es-ES',
               'it': 'it-IT', 'nl': 'nl-NL', 'pl': 'pl-PL', 'br': 'pt-BR',
               'gb': 'en-GB', 'mx': 'es-419', 'pt': 'pt-PT',
               'au': 'en-AU', 'ca': 'en-CA', 'cf': 'fr-CA'}
# First card of each market: checkout background and glows.
BRAND = {'us': '#006241', 'de': '#CC071E', 'tr': '#FF6600', 'fr': '#004E9F', 'es': '#00873D',
         'it': '#1E6CB5', 'nl': '#00ADE6', 'pl': '#00A651', 'br': '#00843D',
         'gb': '#00539F', 'mx': '#E30613', 'pt': '#E30613',
         'au': '#00843D', 'ca': '#C8102E', 'cf': '#C8102E'}
NO_IBAN = {'us', 'br', 'gb', 'mx', 'au', 'ca', 'cf'}

INK = (14, 15, 18)
LIGHT = (246, 246, 243)
DARK = (11, 12, 15)
TANGERINE = (255, 90, 31)

# Parts lifted out of the screen, in raw screenshot pixels, and where a
# frame's phone starts in the raw screen (src) so the part it shows is in view.
BOXES = {
    'ios': {'upnext': (48, 534, 1272, 770), 'barcode': (54, 740, 1266, 1730),
            'dock': (54, 2511, 1266, 2709), 'copyrow': (54, 1362, 1266, 1592),
            'ibancard': (54, 558, 1266, 2348), 'reminders': (54, 1722, 1266, 2090),
            'src_checkout': 500, 'src_iban': 300},
    'android': {'upnext': (40, 362, 1040, 578), 'barcode': (48, 540, 1032, 1418),
                'dock': (48, 2044, 1032, 2228), 'copyrow': (48, 1040, 1032, 1248),
                'ibancard': (48, 452, 1032, 1910), 'reminders': (48, 1358, 1032, 1722),
                'src_checkout': 600, 'src_iban': 350, 'src_bank': 190},
}


def font(weight, size):
    return ImageFont.truetype(os.path.join(FONTS, f'InstrumentSans-{weight}.ttf'), int(size))


def hex_rgb(h):
    h = h.lstrip('#')
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def draw_tracked(d, xy, text, f, fill, track):
    x, y = xy
    for i, ch in enumerate(text):
        d.text((x + f.getlength(text[:i]) + i * track, y), ch, font=f, fill=fill)


def tracked_width(text, f, track):
    return f.getlength(text) + max(0, len(text) - 1) * track


def wrap(text, f, width):
    words, lines, cur = text.split(), [], ''
    for w in words:
        t = (cur + ' ' + w).strip()
        if f.getlength(t) <= width:
            cur = t
        else:
            lines.append(cur)
            cur = w
    if cur:
        lines.append(cur)
    return lines


def caption(img, u, lines, sub, color, top=None, left=None, max_w=None, title_size=31, sub_size=12.5):
    """Title + subtitle in the template's type; returns the bottom y."""
    d = ImageDraw.Draw(img)
    left = 22 * u if left is None else left
    max_w = img.width - 2 * left if max_w is None else max_w
    size = title_size * u
    while True:
        f = font('Bold', size)
        track = -0.02 * size
        if all(tracked_width(l, f, track) <= max_w for l in lines) or size < 18 * u:
            break
        size *= 0.95
    y = 34 * u if top is None else top
    for l in lines:
        draw_tracked(d, (left, y), l, f, color, track)
        y += size * 1.05
    fs = font('Regular', sub_size * u)
    y += 8 * u
    sub_color = tuple(int(c * 0.72 + b * 0.28) for c, b in zip(color, img.getpixel((2, 2))[:3]))
    for l in wrap(sub, fs, min(max_w, 256 * u)):
        d.text((left, y), l, font=fs, fill=sub_color)
        y += sub_size * u * 1.35
    return y


def rounded(im, r):
    m = Image.new('L', im.size, 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, im.width - 1, im.height - 1), int(r), fill=255)
    out = im.convert('RGBA')
    out.putalpha(m)
    return out


def shadow(base, box, r, blur, alpha, offset):
    sh = Image.new('RGBA', base.size, (0, 0, 0, 0))
    x0, y0, x1, y1 = box
    ImageDraw.Draw(sh).rounded_rectangle((x0, y0 + offset, x1, y1 + offset), int(r), fill=(0, 0, 0, int(255 * alpha)))
    sh = sh.filter(ImageFilter.GaussianBlur(blur))
    base.alpha_composite(sh)


def phone(base, u, shot, top, shift=0.0, src_top=0, dim=False, left=None, width=None):
    """The template's phone: black bezel, screenshot inside, runs off the bottom."""
    left = 31 * u if left is None else left
    width = 238 * u if width is None else width
    border = 6 * u
    inner_w = int(width - 2 * border)
    raw = Image.open(shot).convert('RGB')
    if src_top:
        raw = raw.crop((0, src_top, raw.width, raw.height))
    scale = inner_w / raw.width
    scr = raw.resize((inner_w, int(raw.height * scale)), Image.LANCZOS)
    off = int(shift * inner_w)
    vis_h = int(base.height - top - border + 60 * u)
    screen = Image.new('RGB', (inner_w, vis_h), (17, 17, 17))
    screen.paste(scr, (0, -off))
    if dim:
        screen = Image.blend(screen, Image.new('RGB', screen.size, (10, 11, 14)), 0.34)
    body_h = vis_h + 2 * border
    shadow(base, (left, top, left + width, top + body_h), 30 * u, 20 * u, 0.25, 18 * u)
    body = Image.new('RGBA', (int(width), int(body_h)), (17, 17, 17, 255))
    body.alpha_composite(rounded(screen, 24 * u), (int(border), int(border)))
    base.alpha_composite(rounded(body, 30 * u), (int(left), int(top)))
    return {'left': left + border, 'top': top + border - off, 'scale': scale, 'src_top': src_top}


def pop(base, u, shot, box, geo, k=1.16, r=None):
    x0, y0, x1, y1 = box
    raw = Image.open(shot).convert('RGB').crop(box)
    s = geo['scale'] * k
    w, h = int((x1 - x0) * s), int((y1 - y0) * s)
    part = rounded(raw.resize((w, h), Image.LANCZOS), (r or 14 * u) * k)
    cx = geo['left'] + (x0 + x1) / 2 * geo['scale']
    cy = geo['top'] + ((y0 + y1) / 2 - geo['src_top']) * geo['scale']
    px, py = int(cx - w / 2), int(cy - h / 2)
    shadow(base, (px, py, px + w, py + h), 14 * u, 14 * u, 0.30, 12 * u)
    base.alpha_composite(part, (px, py))


def background(size, color, glow=None):
    img = Image.new('RGBA', size, color + (255,))
    if glow:
        g = Image.new('RGBA', size, (0, 0, 0, 0))
        w, h = size
        ImageDraw.Draw(g).ellipse((w * 0.25, -h * 0.15, w * 1.35, h * 0.45), fill=glow + (110,))
        img.alpha_composite(g.filter(ImageFilter.GaussianBlur(w * 0.18)))
    return img


def text_color(bg):
    return INK if sum(bg) > 600 else (255, 255, 255)


# --------------------------------------------------------------------------
# Captions
# --------------------------------------------------------------------------

# Every market's own focus, from compose.py: where people don't use an IBAN
# (NO_IBAN), frame 3 copies card details instead and frame 1 leaves the IBAN
# out. France says RIB.
LANG = {'us': 'en', 'gb': 'en', 'au': 'en', 'ca': 'en', 'de': 'de', 'tr': 'tr', 'fr': 'fr', 'cf': 'fr',
        'es': 'es', 'mx': 'es_mx', 'it': 'it', 'nl': 'nl', 'pl': 'pl', 'br': 'pt_br', 'pt': 'pt_pt'}
ORDER = ['us', 'tr', 'fr', 'de', 'es', 'it', 'nl', 'pl', 'br', 'pt', 'gb', 'mx', 'au', 'ca', 'cf']

# Per language: frames 1-6 as (title lines, subtitle). '1n' and '3n' are the
# frame 1 subtitle and frame 3 for markets without an IBAN.
TEXT = {
    'en': {
        '1n': 'Credit, debit and loyalty cards, together.',
        2: (['Your barcode,', 'ready at checkout'], 'Bright barcode in one tap. Add it to Apple Wallet too.'),
        '3n': (['Copy card details', 'in one tap'], 'Number and expiry date, ready to paste.'),
        4: (['Never miss', 'a payment'], 'Reminders before the due date and before your card expires.'),
        5: (['No account.', 'No internet.', 'Encrypted.'], ''),
        6: (['The right card', 'on top'], 'Up Next learns which store you visit and when.'),
        't1': ['All your cards', 'in one place'],
        'rows': [('No sign-up, no ads', 'Open it and add a card. That\'s it.'),
                 ('Works offline', 'Your cards open without a connection.'),
                 ('Encrypted on your phone', 'Nothing is uploaded, ever.')],
    },
    'tr': {
        '1': 'Kredi, banka ve sadakat kartların, IBAN\'ın da.',
        2: (['Barkodun', 'kasada hazır'], 'Tek dokunuşla parlak barkod. Apple Wallet\'a da ekle.'),
        3: (['IBAN\'ını saniyede', 'paylaş'], 'Görsel, metin ya da QR kod olarak.'),
        4: (['Ödeme gününü', 'kaçırma'], 'Son ödeme ve son kullanma tarihinden önce hatırlatma.'),
        5: (['Hesap yok.', 'İnternet yok.', 'Şifreli.'], ''),
        6: (['Doğru kart', 'en üstte'], 'Sıradaki, hangi mağazaya ne zaman gittiğini öğrenir.'),
        't1': ['Tüm kartların', 'tek yerde'],
        'rows': [('Kayıt yok, reklam yok', 'Aç ve kartını ekle. Bu kadar.'),
                 ('İnternetsiz çalışır', 'Kartların bağlantı olmadan açılır.'),
                 ('Telefonunda şifreli', 'Hiçbir şey yüklenmez.')],
    },
    'fr': {
        '1': 'Cartes bancaires, de fidélité et votre RIB.',
        '1n': 'Cartes bancaires et de fidélité, réunies.',
        2: (['Votre code-barres,', 'prêt en caisse'], 'Code lumineux en un geste. Ajoutez-le aussi à Apple Wallet.'),
        3: (['Partagez votre RIB', 'en un instant'], 'En image, en texte ou en QR code.'),
        '3n': (['Copiez vos infos', 'de carte en un geste'], 'Numéro et date d\'expiration, prêts à coller.'),
        4: (['N\'oubliez plus', 'une échéance'], 'Rappels avant le prélèvement et avant l\'expiration de la carte.'),
        5: (['Sans compte.', 'Hors ligne.', 'Chiffré.'], ''),
        6: (['La bonne carte', 'en premier'], '« À suivre » apprend où vous allez, et quand.'),
        't1': ['Toutes vos cartes', 'au même endroit'],
        'rows': [('Pas d\'inscription, pas de pub', 'Ouvrez l\'app, ajoutez une carte. C\'est tout.'),
                 ('Fonctionne hors ligne', 'Vos cartes s\'ouvrent sans connexion.'),
                 ('Chiffré sur votre téléphone', 'Rien n\'est jamais envoyé.')],
    },
    'de': {
        '1': 'Bank-, Kredit- und Kundenkarten, dazu deine IBAN.',
        2: (['Dein Barcode,', 'bereit an der Kasse'], 'Heller Barcode mit einem Tipp. Auch in Apple Wallet.'),
        3: (['IBAN teilen', 'in Sekunden'], 'Als Bild, als Text oder als QR-Code.'),
        4: (['Keine Zahlung', 'mehr verpassen'], 'Erinnerung vor der Abbuchung und bevor die Karte abläuft.'),
        5: (['Kein Konto.', 'Kein Internet.', 'Verschlüsselt.'], ''),
        6: (['Die richtige Karte', 'ganz oben'], '„Als Nächstes“ lernt, wann du wo einkaufst.'),
        't1': ['Alle Karten', 'an einem Ort'],
        'rows': [('Keine Anmeldung, keine Werbung', 'App öffnen, Karte hinzufügen. Fertig.'),
                 ('Funktioniert offline', 'Deine Karten öffnen auch ohne Netz.'),
                 ('Verschlüsselt auf deinem Handy', 'Nichts wird hochgeladen.')],
    },
    'es': {
        '1': 'Tarjetas bancarias y de fidelidad, y también tu IBAN.',
        2: (['Tu código,', 'listo en la caja'], 'Código brillante con un toque. Añádelo también a Apple Wallet.'),
        3: (['Comparte tu IBAN', 'en segundos'], 'Como imagen, como texto o en código QR.'),
        4: (['Que no se te pase', 'ningún pago'], 'Avisos antes del cargo y antes de que caduque la tarjeta.'),
        5: (['Sin cuenta.', 'Sin internet.', 'Cifrado.'], ''),
        6: (['La tarjeta correcta,', 'arriba'], '«Siguiente» aprende dónde compras y cuándo.'),
        't1': ['Todas tus tarjetas', 'en un solo lugar'],
        'rows': [('Sin registro, sin anuncios', 'Abre la app y añade una tarjeta. Listo.'),
                 ('Funciona sin conexión', 'Tus tarjetas se abren sin internet.'),
                 ('Cifrado en tu teléfono', 'Nunca se sube nada.')],
    },
    'es_mx': {
        '1n': 'Tarjetas bancarias y de lealtad, todas juntas.',
        2: (['Tu código,', 'listo en la caja'], 'Código brillante con un toque. Agrégalo también a Apple Wallet.'),
        '3n': (['Copia los datos', 'de tu tarjeta'], 'Número y vencimiento, listos para pegar.'),
        4: (['Que no se te pase', 'ningún pago'], 'Avisos antes de la fecha de pago y antes de que venza la tarjeta.'),
        5: (['Sin cuenta.', 'Sin internet.', 'Cifrado.'], ''),
        6: (['La tarjeta correcta,', 'arriba'], '«Siguiente» aprende dónde compras y cuándo.'),
        't1': ['Todas tus tarjetas', 'en un solo lugar'],
        'rows': [('Sin registro, sin anuncios', 'Abre la app y agrega una tarjeta. Listo.'),
                 ('Funciona sin conexión', 'Tus tarjetas se abren sin internet.'),
                 ('Cifrado en tu celular', 'Nunca se sube nada.')],
    },
    'it': {
        '1': 'Carte di pagamento e fedeltà, e anche il tuo IBAN.',
        2: (['Il tuo codice,', 'pronto alla cassa'], 'Codice luminoso con un tocco. Aggiungilo anche ad Apple Wallet.'),
        3: (['Condividi l\'IBAN', 'in un attimo'], 'Come immagine, come testo o come codice QR.'),
        4: (['Mai più una', 'scadenza persa'], 'Promemoria prima dell\'addebito e prima che la carta scada.'),
        5: (['Nessun account.', 'Niente internet.', 'Cifrato.'], ''),
        6: (['La carta giusta', 'in cima'], '«Prossima» impara dove fai acquisti e quando.'),
        't1': ['Tutte le tue carte', 'in un unico posto'],
        'rows': [('Niente registrazione, niente pubblicità', 'Apri l\'app e aggiungi una carta. Fatto.'),
                 ('Funziona offline', 'Le tue carte si aprono anche senza rete.'),
                 ('Cifrato sul tuo telefono', 'Non viene caricato nulla.')],
    },
    'nl': {
        '1': 'Bankpassen, creditcards en klantenkaarten, plus je IBAN.',
        2: (['Je barcode,', 'klaar bij de kassa'], 'Heldere barcode met één tik. Ook in Apple Wallet.'),
        3: (['Deel je IBAN', 'in seconden'], 'Als afbeelding, als tekst of als QR-code.'),
        4: (['Mis nooit meer', 'een betaling'], 'Herinnering vóór de afschrijving en vóór je kaart verloopt.'),
        5: (['Geen account.', 'Geen internet.', 'Versleuteld.'], ''),
        6: (['De juiste kaart', 'bovenaan'], '‘Volgende’ leert waar je wanneer winkelt.'),
        't1': ['Al je kaarten', 'op één plek'],
        'rows': [('Geen aanmelding, geen reclame', 'Open de app en voeg een kaart toe. Klaar.'),
                 ('Werkt offline', 'Je kaarten openen zonder verbinding.'),
                 ('Versleuteld op je telefoon', 'Er wordt niets geüpload.')],
    },
    'pl': {
        '1': 'Karty płatnicze i lojalnościowe, a do tego Twój IBAN.',
        2: (['Kod kreskowy', 'gotowy przy kasie'], 'Jasny kod jednym dotknięciem. Dodaj go też do Apple Wallet.'),
        3: (['Udostępnij IBAN', 'w kilka sekund'], 'Jako obraz, tekst lub kod QR.'),
        4: (['Nie przegap', 'żadnej płatności'], 'Przypomnienie przed terminem spłaty i przed wygaśnięciem karty.'),
        5: (['Bez konta.', 'Bez internetu.', 'Zaszyfrowane.'], ''),
        6: (['Właściwa karta', 'na wierzchu'], '„Następna” uczy się, gdzie i kiedy robisz zakupy.'),
        't1': ['Wszystkie karty', 'w jednym miejscu'],
        'rows': [('Bez rejestracji, bez reklam', 'Otwórz aplikację i dodaj kartę. Gotowe.'),
                 ('Działa offline', 'Karty otwierają się bez internetu.'),
                 ('Zaszyfrowane w telefonie', 'Nic nie jest wysyłane.')],
    },
    'pt_br': {
        '1n': 'Cartões de crédito, débito e fidelidade, todos juntos.',
        2: (['Seu código,', 'pronto no caixa'], 'Código brilhante com um toque. Adicione também à Apple Wallet.'),
        '3n': (['Copie os dados', 'do cartão num toque'], 'Número e validade, prontos para colar.'),
        4: (['Nunca mais perca', 'um vencimento'], 'Lembretes antes do vencimento da fatura e da validade do cartão.'),
        5: (['Sem conta.', 'Sem internet.', 'Criptografado.'], ''),
        6: (['O cartão certo', 'no topo'], 'O “A seguir” aprende onde e quando você compra.'),
        't1': ['Todos os seus cartões', 'em um só lugar'],
        'rows': [('Sem cadastro, sem anúncios', 'Abra o app e adicione um cartão. Pronto.'),
                 ('Funciona offline', 'Seus cartões abrem sem conexão.'),
                 ('Criptografado no seu celular', 'Nada é enviado.')],
    },
    'pt_pt': {
        '1': 'Cartões bancários e de cliente, e também o seu IBAN.',
        2: (['O seu código,', 'pronto na caixa'], 'Código luminoso com um toque. Adicione-o também à Apple Wallet.'),
        3: (['Partilhe o IBAN', 'em segundos'], 'Como imagem, texto ou código QR.'),
        4: (['Nunca mais falhe', 'um pagamento'], 'Lembretes antes do débito e antes de o cartão expirar.'),
        5: (['Sem conta.', 'Sem internet.', 'Cifrado.'], ''),
        6: (['O cartão certo', 'no topo'], 'O «A seguir» aprende onde e quando faz compras.'),
        't1': ['Todos os seus cartões', 'num só lugar'],
        'rows': [('Sem registo, sem anúncios', 'Abra a app e adicione um cartão. Já está.'),
                 ('Funciona offline', 'Os seus cartões abrem sem ligação.'),
                 ('Cifrado no telemóvel', 'Nada é enviado.')],
    },
}


def caption_for(m, i):
    """Frame i's (title lines, subtitle) in market m, by its focus."""
    t = TEXT[LANG[m]]
    no_iban = m in NO_IBAN
    if i == 1:
        return t['t1'], t['1n' if no_iban else '1']
    if i == 3:
        return t['3n' if no_iban else 3]
    return t[i]


# --------------------------------------------------------------------------
# The six frames
# --------------------------------------------------------------------------

def glyph(img, kind, cx, cy, r, fg):
    """Simple line icons for the privacy frame: person (no account), wifi (offline), lock."""
    d = ImageDraw.Draw(img)
    w = max(2, int(r * 0.16))
    if kind == 'person':
        d.ellipse((cx - r * 0.32, cy - r * 0.78, cx + r * 0.32, cy - r * 0.14), outline=fg, width=w)
        d.arc((cx - r * 0.7, cy + r * 0.02, cx + r * 0.7, cy + r * 1.3), 180, 360, fill=fg, width=w)
        d.line((cx - r * 0.82, cy - r * 0.82, cx + r * 0.82, cy + r * 0.82), fill=fg, width=w)
    elif kind == 'wifi':
        for k in (1.0, 0.66, 0.32):
            d.arc((cx - r * k, cy - r * k + r * 0.35, cx + r * k, cy + r * k + r * 0.35), 225, 315, fill=fg, width=w)
        d.ellipse((cx - w, cy + r * 0.3 - w, cx + w, cy + r * 0.3 + w), fill=fg)
        d.line((cx - r * 0.82, cy - r * 0.82, cx + r * 0.82, cy + r * 0.82), fill=fg, width=w)
    elif kind == 'lock':
        d.rounded_rectangle((cx - r * 0.62, cy - r * 0.1, cx + r * 0.62, cy + r * 0.8), int(r * 0.16), outline=fg, width=w)
        d.arc((cx - r * 0.4, cy - r * 0.78, cx + r * 0.4, cy + r * 0.02), 180, 360, fill=fg, width=w)
        d.line((cx - r * 0.4, cy - r * 0.38, cx - r * 0.4, cy - r * 0.1), fill=fg, width=w)
        d.line((cx + r * 0.4, cy - r * 0.38, cx + r * 0.4, cy - r * 0.1), fill=fg, width=w)
        d.ellipse((cx - w, cy + r * 0.28 - w, cx + w, cy + r * 0.28 + w), fill=fg)


def shot(platform, m, k):
    return os.path.join(RAW, platform, f'{m}_{k}.png')


def frame(platform, m, i, size):
    t = TEXT[LANG[m]]
    W, H = size
    bx = BOXES[platform]
    shot_ = lambda k: shot(platform, m, k)  # noqa: E731
    u = W / 300
    brand = hex_rgb(BRAND[m])
    # A shade deeper than the brand, so the subtitle reads on orange too.
    deep = tuple(int(v * 0.82) for v in brand)
    bg = {1: LIGHT, 2: deep, 3: LIGHT, 4: LIGHT, 5: DARK, 6: LIGHT}[i]
    img = background(size, bg, glow=TANGERINE if i == 5 else None)
    fg = text_color(bg)
    title, sub = caption_for(m, i)
    bottom = caption(img, u, title, sub, fg, title_size=33, sub_size=13)
    top = max(170 * u, bottom + 18 * u)
    if i == 1:
        phone(img, u, shot_('grid'), top)
    elif i == 2:
        g = phone(img, u, shot_('checkout'), top, src_top=bx['src_checkout'], dim=True)
        pop(img, u, shot_('checkout'), bx['barcode'], g, k=1.1)
        # The app's own Wallet button sits in the dock (no badge of our own).
        pop(img, u, shot_('checkout'), bx['dock'], g, k=1.04)
    elif i == 3 and m in NO_IBAN:
        g = phone(img, u, shot_('bank'), top, src_top=bx.get('src_bank', 0), dim=True)
        pop(img, u, shot_('bank'), bx['copyrow'], g, k=1.14)
    elif i == 3:
        g = phone(img, u, shot_('iban'), top, src_top=bx['src_iban'])
        pop(img, u, shot_('iban'), bx['ibancard'], g, k=1.03, r=18 * u)
    elif i == 4:
        g = phone(img, u, shot_('bank'), top, src_top=bx.get('src_bank', 0), dim=True)
        pop(img, u, shot_('bank'), bx['reminders'], g, k=1.12)
    elif i == 5:
        privacy(img, u, platform, m, t['rows'], top + 6 * u)
    elif i == 6:
        g = phone(img, u, shot_('home'), top, dim=True)
        pop(img, u, shot_('home'), bx['upnext'], g)
    return img.convert('RGB')


def privacy(img, u, platform, m, rows, top):
    d = ImageDraw.Draw(img)
    left = 22 * u
    y = top
    tsz = 46 * u
    room = img.width - (left + tsz + 14 * u) - 18 * u

    def fit(weight, size, texts):
        while any(font(weight, size).getlength(x) > room for x in texts) and size > 9 * u:
            size *= 0.96
        return font(weight, size)

    # One size for every row, so they line up.
    ft = fit('Bold', 19 * u, [r[0] for r in rows])
    fs = fit('Regular', 13 * u, [r[1] for r in rows])
    for (head, sub), kind in zip(rows, ['person', 'wifi', 'lock']):
        d.rounded_rectangle((left, y, left + tsz, y + tsz), int(13 * u), fill=TANGERINE)
        glyph(img, kind, left + tsz / 2, y + tsz / 2, tsz * 0.36, (255, 255, 255))
        d.text((left + tsz + 14 * u, y + 3 * u), head, font=ft, fill=(255, 255, 255))
        d.text((left + tsz + 14 * u, y + 27 * u), sub, font=fs, fill=(170, 172, 178))
        y += tsz + 24 * u
    # The wallet itself under it: three of the market's cards, a lock on them.
    label = strings(m).get('filterLoyalty', 'Loyalty').upper()
    tw = int(118 * u)
    cards = [loyalty_card(tw, nm, col, label) for nm, col in CARDS[m]['cards'][:3]]
    th = cards[0].height
    b = 54 * u
    # On the shorter Play frame, lift the cards so the lock stays in view.
    y0 = int(min(y + 26 * u, img.height - th - 2 * u - b - 14 * u))
    for card, dx, rot in zip(cards, (-62, 62, 0), (-8, 8, 0)):
        part = card.rotate(rot, expand=True, resample=Image.BICUBIC)
        x = int(img.width / 2 + dx * u - part.width / 2)
        yy = int(y0 + abs(rot) * 2 * u)
        shadow(img, (x + 10, yy + 10, x + part.width - 10, yy + part.height - 10), 14 * u, 14 * u, 0.4, 10 * u)
        img.alpha_composite(part, (x, yy))
    lx, ly = img.width / 2 - b / 2, y0 + th + 2 * u
    d.ellipse((lx, ly, lx + b, ly + b), fill=(255, 255, 255))
    glyph(img, 'lock', lx + b / 2, ly + b / 2, b * 0.36, INK)


# --------------------------------------------------------------------------
# Header, search results, feature graphic
# --------------------------------------------------------------------------

# The app's language each market's screens are in (it ships nine).
APP_LANG = {'us': 'en-US', 'gb': 'en-US', 'au': 'en-US', 'ca': 'en-US', 'tr': 'tr-TR', 'fr': 'fr-FR',
            'cf': 'fr-FR', 'de': 'de-DE', 'es': 'es-ES', 'mx': 'es-ES', 'it': 'it-IT', 'nl': 'nl-NL',
            'pl': 'pl-PL', 'br': 'pt-BR', 'pt': 'pt-BR'}


def strings(m):
    p = os.path.join(ROOT, 'assets', 'docs', 'lang', APP_LANG[m] + '.json')
    return json.load(open(p, encoding='utf-8'))


def darker(rgb, k):
    return tuple(int(v * k) for v in rgb)


def gradient_card(w, h, top, bottom):
    """A card face: diagonal gradient, rounded, a soft sheen across the top."""
    n = 128
    t = Image.new('L', (n, n))
    t.putdata([int(255 * (x * 0.6 + y * 0.4) / (n - 1)) for y in range(n) for x in range(n)])
    g = Image.composite(Image.new('RGB', (w, h), bottom), Image.new('RGB', (w, h), top), t.resize((w, h), Image.BICUBIC))
    sheen = Image.new('L', (w, h), 0)
    ImageDraw.Draw(sheen).ellipse((-w * 0.3, -h * 0.9, w * 1.1, h * 0.55), fill=38)
    g = Image.composite(Image.new('RGB', (w, h), (255, 255, 255)), g, sheen.filter(ImageFilter.GaussianBlur(w * 0.05)))
    face = g.convert('RGBA')
    m = Image.new('L', (w, h), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, w - 1, h - 1), int(w * 0.065), fill=255)
    face.putalpha(m)
    return face


def tile(d, x, y, s, letter, color):
    d.rounded_rectangle((x, y, x + s, y + s), int(s * 0.26), fill=(255, 255, 255))
    f = font('Bold', s * 0.56)
    tw = f.getlength(letter)
    d.text((x + (s - tw) / 2, y + s * 0.14), letter, font=f, fill=color)


def loyalty_card(w, name, color, label):
    h = int(w / 1.586)
    rgb = hex_rgb(color)
    face = gradient_card(w, h, rgb, darker(rgb, 0.68))
    d = ImageDraw.Draw(face)
    s = w * 0.12
    tile(d, w * 0.06, h * 0.09, s, name[0].upper(), rgb)
    fl = font('SemiBold', w * 0.038)
    draw_tracked(d, (w * 0.94 - tracked_width(label, fl, w * 0.006), h * 0.12), label, fl,
                   (255, 255, 255, 200), w * 0.006)
    fn = font('SemiBold', w * 0.058)
    while fn.getlength(name) > w * 0.50:
        fn = font('SemiBold', fn.size * 0.94)
    d.text((w * 0.21, h * 0.115), name, font=fn, fill=(255, 255, 255))
    # A plain barcode strip: it is a loyalty card.
    d.rounded_rectangle((w * 0.06, h * 0.56, w * 0.94, h * 0.88), int(w * 0.03), fill=(255, 255, 255))
    x, k = w * 0.11, 0
    widths = [3, 1, 2, 1, 1, 3, 2, 1, 1, 2, 3, 1, 2, 1, 1, 2, 1, 3, 1, 2, 2, 1, 1, 3, 1, 2]
    while x < w * 0.89:
        bw = widths[k % len(widths)] * w * 0.0062
        if k % 2 == 0:
            d.rectangle((x, h * 0.61, x + bw, h * 0.83), fill=(18, 18, 22))
        x += bw
        k += 1
    return face


def bank_card(w, name, holder):
    h = int(w / 1.586)
    face = gradient_card(w, h, (70, 72, 80), (20, 21, 25))
    d = ImageDraw.Draw(face)
    tile(d, w * 0.06, h * 0.09, w * 0.12, name[0].upper(), (40, 41, 46))
    d.text((w * 0.21, h * 0.115), name, font=font('SemiBold', w * 0.058), fill=(255, 255, 255))
    d.rounded_rectangle((w * 0.07, h * 0.42, w * 0.19, h * 0.58), int(w * 0.018), fill=(214, 186, 118))
    fd = font('Medium', w * 0.064)
    d.text((w * 0.07, h * 0.66), '••••  ••••  ••••  4242', font=fd, fill=(240, 240, 244))
    d.text((w * 0.07, h * 0.84), holder.upper(), font=font('SemiBold', w * 0.034), fill=(200, 200, 206))
    return face


def iban_card(w, name, iban, holder):
    h = int(w / 1.586)
    face = gradient_card(w, h, (40, 96, 140), (14, 46, 78))
    d = ImageDraw.Draw(face)
    tile(d, w * 0.06, h * 0.09, w * 0.12, name[0].upper(), (24, 66, 104))
    d.text((w * 0.21, h * 0.115), name, font=font('SemiBold', w * 0.058), fill=(255, 255, 255))
    fl = font('SemiBold', w * 0.038)
    draw_tracked(d, (w * 0.94 - tracked_width('IBAN', fl, w * 0.006), h * 0.12), 'IBAN', fl,
                   (255, 255, 255, 200), w * 0.006)
    d.text((w * 0.07, h * 0.52), holder, font=font('SemiBold', w * 0.05), fill=(225, 235, 245))
    parts = iban.split()
    masked = ' '.join([parts[0]] + ['••••'] * (len(parts) - 3) + parts[-2:]) if len(parts) > 3 else iban
    fi = font('Medium', w * 0.056)
    while fi.getlength(masked) > w * 0.86:
        fi = font('Medium', fi.size * 0.95)
    d.text((w * 0.07, h * 0.7), masked, font=fi, fill=(255, 255, 255))
    return face


def deck(m, w, n_loyalty):
    """The market's cards for the fan, back to front: mixed, the bank card and
    the IBAN among the loyalty cards."""
    data = CARDS[m]
    label = strings(m).get('filterLoyalty', 'Loyalty').upper()
    loyal = [loyalty_card(w, nm, col, label) for nm, col in data['cards'][:n_loyalty]]
    bank = bank_card(w, data['bank'][0], data['holder'])
    # Front (last) card fully in view: the IBAN where it is one of the
    # market's messages, else the bank card; loyalty cards around them.
    if data['iban'] and m not in NO_IBAN:
        return [loyal[0], bank] + loyal[1:] + [iban_card(w, data['iban'][0], data['iban'][1], data['holder'])]
    return loyal[:1] + loyal[2:] + loyal[1:2] + [bank] if len(loyal) > 2 else loyal + [bank]


def fan(img, cards, cx, top, spread, u):
    k = len(cards)
    for i, card in enumerate(cards):
        t = i - (k - 1) / 2
        ang = -t * spread
        rot = card.rotate(ang, expand=True, resample=Image.BICUBIC)
        x = int(cx + t * card.width * 0.40 - rot.width / 2)
        y = int(top + abs(t) ** 1.6 * card.height * 0.07 - (rot.height - card.height) / 2)
        sh = Image.new('RGBA', rot.size, (0, 0, 0, 0))
        sh.putalpha(rot.getchannel('A').point(lambda a: int(a * 0.45)))
        img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(8 * u)), (x, int(y + 6 * u)))
        img.alpha_composite(rot, (x, y))


def phone_front(img, m, cx, top, pw, ph, u):
    """The "all cards" screen in a black bezel, its bottom running off the image."""
    raw = Image.open(shot('ios', m, 'grid')).convert('RGB')
    scr = raw.resize((pw, int(raw.height * pw / raw.width)), Image.LANCZOS).crop((0, 0, pw, ph))
    bez = int(pw * 0.035)
    x = int(cx - pw / 2 - bez)
    shadow(img, (x, int(top), x + pw + 2 * bez, int(top + ph + 2 * bez)), pw * 0.12, 18 * u, 0.5, 10 * u)
    body = Image.new('RGBA', (pw + 2 * bez, ph + 2 * bez), (17, 17, 17, 255))
    body.alpha_composite(rounded(scr, pw * 0.1), (bez, bez))
    img.alpha_composite(rounded(body, pw * 0.12), (x, int(top)))


def brand_row(img, x, y, size):
    """The icon and "CardWallet"."""
    ic = Image.open(ICON).convert('RGBA').resize((int(size), int(size)), Image.LANCZOS)
    m = Image.new('L', ic.size, 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, ic.width - 1, ic.height - 1), int(ic.width * 0.2237), fill=255)
    ic.putalpha(m)
    img.alpha_composite(ic, (int(x), int(y)))
    f = font('Bold', size * 0.62)
    ImageDraw.Draw(img).text((x + size * 1.28, y + size * 0.12), 'CardWallet', font=f, fill=(255, 255, 255))


def subtitle(img, text, x, y, max_w, size):
    """The subtitle in as few lines as fit, their lengths balanced (no lone last word)."""
    f = font('Regular', size)
    words = text.split()
    n = 1
    while True:
        best = None
        # Try every split into n lines; keep the one whose longest line is shortest.
        def splits(ws, k):
            if k == 1:
                yield [' '.join(ws)]
                return
            for i in range(1, len(ws) - k + 2):
                for rest in splits(ws[i:], k - 1):
                    yield [' '.join(ws[:i])] + rest
        for lines in splits(words, n):
            wmax = max(f.getlength(l) for l in lines)
            if wmax <= max_w and (best is None or wmax < best[0]):
                best = (wmax, lines)
        if best or n >= len(words):
            break
        n += 1
    d = ImageDraw.Draw(img)
    for l in (best[1] if best else [text]):
        d.text((x, y), l, font=f, fill=(205, 206, 212))
        y += size * 1.3


def creative(m, size, kind):
    W, H = size
    u = H / 300
    brand = hex_rgb(BRAND[m])
    img = background(size, DARK, glow=brand)
    title, sub = caption_for(m, 1)
    left = W * (0.07 if kind != 'feature' else 0.06)
    if kind == 'header':
        icon, ts, ss, text_w = 30 * u, 40, 14, W * 0.40
    elif kind == 'search':
        icon, ts, ss, text_w = 36 * u, 50, 17, W * 0.44
    else:
        icon, ts, ss, text_w = 34 * u, 38, 13.5, W * 0.46
    ty = H * (0.30 if kind != 'feature' else 0.33)
    brand_row(img, left, ty - icon - 18 * u, icon)
    bottom = caption(img, u, title, '', (255, 255, 255), top=ty, left=left, max_w=text_w,
                       title_size=ts, sub_size=ss)
    subtitle(img, sub, left, bottom, text_w, ss * u)
    if kind == 'header':
        cw = int(H * 0.30)
        fan(img, deck(m, cw, 3), W * 0.725, H * 0.15, 10, u)
        phone_front(img, m, W * 0.725, H * 0.42, int(H * 0.34), int(H * 0.62), u)
    elif kind == 'search':
        cw = int(H * 0.36)
        cards = deck(m, cw, 2)
        fan(img, cards[-3:], W * 0.765, H * 0.15, 11, u)
        phone_front(img, m, W * 0.765, H * 0.44, int(H * 0.36), int(H * 0.60), u)
    else:
        cw = int(H * 0.40)
        fan(img, deck(m, cw, 2), W * 0.765, H * 0.28, 11, u)
    return img.convert('RGB')


def main():
    only = sys.argv[2:]  # optional market codes after RAW_DIR
    for m in MARKETS:
        if only and m not in only:
            continue
        a_loc, p_loc = APPSTORE_LOCALE[m], PLAY_LOCALE[m]
        ios_dir = os.path.join(ROOT, 'fastlane', 'screenshots', a_loc)
        ca_dir = os.path.join(ROOT, 'fastlane', 'creative_assets', a_loc)
        play_dir = os.path.join(ROOT, 'fastlane', 'metadata', 'android', p_loc, 'images')
        alt_dir = os.path.join(ROOT, 'fastlane', 'alt', 'android', p_loc)
        wear_dir = os.path.join(ROOT, 'fastlane', 'later', 'wear', p_loc)
        for d in (ios_dir, ca_dir, os.path.join(play_dir, 'phoneScreenshots'), alt_dir, wear_dir):
            os.makedirs(d, exist_ok=True)
        for i in range(1, 7):
            frame('ios', m, i, (1290, 2796)).save(os.path.join(ios_dir, f'iPhone69_{i}.png'), optimize=True)
            android = frame('android', m, i, (1080, 1920))
            android.save(os.path.join(play_dir, 'phoneScreenshots', f'{i}.png'), optimize=True)
            if i == 4:
                # Frame 4 no longer shows the watch, so the Play lane's
                # "without Wear OS" swap gets the same frame.
                android.save(os.path.join(alt_dir, '4_without_wear.png'), optimize=True)
        creative(m, (5244, 2950), 'header').save(os.path.join(ca_dir, 'header_5244x2950.png'), optimize=True)
        creative(m, (3840, 2560), 'search').save(os.path.join(ca_dir, 'search_3840x2560.png'), optimize=True)
        creative(m, (1024, 500), 'feature').save(os.path.join(play_dir, 'featureGraphic.png'), optimize=True)
        # Apple Watch screenshot for the App Store (Ultra, 410x502, unframed).
        ultra = os.path.join(RAW, 'watch_ultra', f'{m}.png')
        if os.path.exists(ultra):
            Image.open(ultra).convert('RGB').save(os.path.join(ios_dir, 'watch_1.png'))
        src = os.path.join(RAW, 'wear', f'{m}_card.png')
        if os.path.exists(src):
            Image.open(src).convert('RGB').save(os.path.join(wear_dir, '1.png'))
        print('done', m)


if __name__ == '__main__':
    main()
