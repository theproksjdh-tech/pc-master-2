"""PIL compositing: preview cards, transparent thumbnails and the contact sheet."""
import os

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

FONTS = ["/usr/share/fonts/opentype/inter/Inter-Bold.otf", "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"]


def font(size):
    for p in FONTS:
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def backdrop(w, h, top=(244, 248, 255), bottom=(196, 210, 236)):
    g = Image.new("RGB", (1, h))
    for y in range(h):
        t = y / max(1, h - 1)
        g.putpixel((0, y), tuple(round(a + (b - a) * t) for a, b in zip(top, bottom)))
    bg = g.resize((w, h)).convert("RGBA")
    glow = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(glow)
    d.ellipse((w * 0.1, h * 0.12, w * 0.9, h * 0.82), fill=150)
    glow = glow.filter(ImageFilter.GaussianBlur(w * 0.14))
    light = Image.new("RGBA", (w, h), (255, 255, 255, 255))
    bg = Image.composite(light, bg, glow)
    return bg


SHADOW_RGB = (23, 32, 60)


def with_shadow(rgba_path, shadow):
    """The render laid over its contact shadow (an L mask), as RGBA."""
    im = Image.open(rgba_path).convert("RGBA")
    if shadow is None:
        return im
    if shadow.size != im.size:
        shadow = shadow.resize(im.size, Image.LANCZOS)
    base = Image.new("RGBA", im.size, SHADOW_RGB + (0,))
    base.putalpha(shadow)
    base.alpha_composite(im)
    return base


def preview(rgba_path, out_path, title=None, size=768, shadow=None):
    im = with_shadow(rgba_path, shadow)
    if im.size != (size, size):
        im = im.resize((size, size), Image.LANCZOS)
    bg = backdrop(size, size)
    bg.alpha_composite(im)
    if title:
        d = ImageDraw.Draw(bg)
        f = font(max(18, size // 26))
        tw = d.textlength(title, font=f)
        x, y = (size - tw) / 2, size - size // 15
        d.rounded_rectangle((x - 18, y - 8, x + tw + 18, y + size // 24 + 8), radius=14, fill=(255, 255, 255, 220))
        d.text((x, y - 2), title, font=f, fill=(29, 39, 66, 255))
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    bg.convert("RGB").save(out_path, optimize=True)


def thumb(rgba_path, out_path, size=320, margin=0.05, shadow=None):
    """Crops the render to the object (and its soft shadow) and makes a square transparent thumbnail."""
    im = with_shadow(rgba_path, shadow)
    alpha = im.getchannel("A")
    box = alpha.point(lambda a: 255 if a > 14 else 0).getbbox()
    if box is None:
        box = (0, 0, im.width, im.height)
    crop = im.crop(box)
    side = max(crop.width, crop.height)
    side = round(side * (1 + 2 * margin))
    canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    canvas.paste(crop, ((side - crop.width) // 2, (side - crop.height) // 2))
    canvas = canvas.resize((size, size), Image.LANCZOS)
    # trim the invisible colour noise under fully transparent pixels so the PNG compresses well
    a = canvas.getchannel("A").point(lambda v: 0 if v < 3 else v)
    canvas.putalpha(a)
    black = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    canvas = Image.composite(canvas, black, a.point(lambda v: 255 if v > 0 else 0))
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    canvas.save(out_path, optimize=True)


def contact_sheet(items, out_path, cols=5, tile=384, title=None):
    """items = [(preview_png, caption), ...]"""
    rows = (len(items) + cols - 1) // cols
    pad = 12
    cap = 44
    head = 90 if title else 0
    W = cols * tile + (cols + 1) * pad
    H = head + rows * (tile + cap) + (rows + 1) * pad
    sheet = Image.new("RGB", (W, H), (221, 229, 240))
    d = ImageDraw.Draw(sheet)
    if title:
        f = font(46)
        d.text((pad * 2, 24), title, font=f, fill=(29, 39, 66))
    f = font(24)
    for i, (path, name) in enumerate(items):
        r, c = divmod(i, cols)
        x = pad + c * (tile + pad)
        y = head + pad + r * (tile + cap + pad)
        im = Image.open(path).convert("RGB").resize((tile, tile), Image.LANCZOS)
        d.rounded_rectangle((x, y, x + tile, y + tile + cap), radius=18, fill=(255, 255, 255))
        sheet.paste(im, (x, y))
        tw = d.textlength(name, font=f)
        while tw > tile - 16 and len(name) > 4:
            name = name[:-2] + "…"
            tw = d.textlength(name, font=f)
        d.text((x + (tile - tw) / 2, y + tile + 8), name, font=f, fill=(29, 39, 66))
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    sheet.save(out_path, optimize=True)
