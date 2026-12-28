"""Disegna l'icona di SecureVault e la esporta per Android e iOS.

Un foglio con l'angolo piegato che e' anche il corpo di un lucchetto.
Uso, dalla cartella del progetto:  python tool/make_icons.py   (richiede Pillow)
"""
import json
from pathlib import Path

from PIL import Image, ImageDraw

BLUE, DEEP_BLUE = "#4285F4", "#1967D2"
YELLOW, GREEN, RED = "#FBBC04", "#34A853", "#EA4335"
WHITE = "#FFFFFF"
N = 2160  # lato di disegno; il marchio e' definito su una griglia 108x108
K = N / 108


def box(*v):
    return [round(x * K) for x in v]


def mask(draw_fn):
    m = Image.new("L", (N, N), 0)
    draw_fn(ImageDraw.Draw(m))
    return m


def mark(mono=False):
    """Il marchio, su trasparente, dentro la zona sicura delle icone adattive."""
    img = Image.new("RGBA", (N, N), (0, 0, 0, 0))

    def fill(m, color):
        img.paste(Image.new("RGBA", (N, N), WHITE if mono else color), (0, 0), m)

    # Arco del lucchetto: anello superiore piu' due gambe, a meta' fra due colori.
    def shackle(x0, x1):
        def draw(d):
            d.ellipse(box(38, 24, 70, 56), fill=255)
            d.rectangle(box(38, 40, 70, 54), fill=255)
            d.ellipse(box(46, 32, 62, 48), fill=0)
            d.rectangle(box(46, 40, 62, 54), fill=0)
            d.rectangle(box(0, 0, x0, 108), fill=0)
            d.rectangle(box(x1, 0, 108, 108), fill=0)
        return mask(draw)

    if mono:
        fill(shackle(0, 108), WHITE)
    else:
        fill(shackle(0, 54), RED)
        fill(shackle(54, 108), YELLOW)

    # Corpo: foglio con l'angolo in basso a destra tagliato.
    fold = 14

    def body(d):
        d.rounded_rectangle(box(30, 46, 78, 84), radius=6 * K, fill=255)
        d.polygon(box(61, 86, 80, 67, 80, 86), fill=0)
        # Righe di testo della nota.
        if mono:
            lines(d, 0)

    def lines(d, value):
        d.rounded_rectangle(box(39, 57, 69, 61.5), radius=2.25 * K, fill=value)
        d.rounded_rectangle(box(39, 67, 57, 71.5), radius=2.25 * K, fill=value)

    fill(mask(body), BLUE)
    if not mono:
        fill(mask(lambda d: lines(d, 255)), WHITE)

    # Angolo piegato.
    def corner(d):
        x, y = 78 - fold, 84 - fold
        d.rounded_rectangle(box(x, y, x + 2 * fold, y + 2 * fold), radius=3 * K, fill=255)
        d.polygon(box(x, 84, 78, y, 120, y, 120, 120, x, 120), fill=0)

    fill(mask(corner), GREEN)
    if mono:  # stacca la piega dal corpo
        gap = Image.new("L", (N, N), 0)
        d = ImageDraw.Draw(gap)
        x, y = 78 - fold, 84 - fold
        d.line(box(x - 1, 85, x - 1, y + 2), fill=255, width=round(2 * K))
        d.line(box(x + 2, y - 1, 79, y - 1), fill=255, width=round(2 * K))
        d.arc(box(x - 2, y - 2, x + 6, y + 6), 180, 270, fill=255, width=round(2 * K))
        img.paste((0, 0, 0, 0), (0, 0), gap)

    # Rimpicciolito e centrato: gli angoli restano dentro le maschere tonde.
    side = round(N * 0.84)
    out = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    out.paste(img.resize((side, side), Image.LANCZOS), ((N - side) // 2,) * 2)
    return out


def crop(img, scale):
    """Ritaglia il centro cosi' che il marchio riempia di piu' l'icona."""
    side = N / scale
    a = (N - side) / 2
    return img.crop([round(v) for v in (a, a, a + side, a + side)])


def on_white(img, shape):
    base = Image.new("RGBA", img.size, (0, 0, 0, 0))
    w = img.size[0]
    m = Image.new("L", img.size, 0)
    d = ImageDraw.Draw(m)
    if shape == "round":
        d.ellipse((0, 0, w - 1, w - 1), fill=255)
    else:
        d.rounded_rectangle((0, 0, w - 1, w - 1), radius=w * 0.22, fill=255)
    base.paste(Image.new("RGBA", img.size, WHITE), (0, 0), m)
    return Image.alpha_composite(base, img)


def main():
    color, mono = mark(), mark(mono=True)
    legacy = crop(color, 1.5)
    res = Path("android/app/src/main/res")
    for name, f in {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}.items():
        out = res / f"mipmap-{name}"
        for file, img, dp in [
            ("ic_launcher_foreground", color, 108),
            ("ic_launcher_monochrome", mono, 108),
            ("ic_launcher_background", Image.new("RGBA", (N, N), WHITE), 108),
            ("ic_launcher", on_white(legacy, "square"), 48),
            ("ic_launcher_round", on_white(legacy, "round"), 48),
        ]:
            px = round(dp * f)
            img.resize((px, px), Image.LANCZOS).save(out / f"{file}.webp", lossless=True)

    ios = Path("ios/Runner/Assets.xcassets/AppIcon.appiconset")
    flat = Image.alpha_composite(Image.new("RGBA", legacy.size, WHITE), legacy).convert("RGB")
    for i in json.loads((ios / "Contents.json").read_text())["images"]:
        px = round(float(i["size"].split("x")[0]) * float(i["scale"][:-1]))
        flat.resize((px, px), Image.LANCZOS).save(ios / i["filename"])
    flat.resize((512, 512), Image.LANCZOS).save("tool/icon_512.png")


if __name__ == "__main__":
    main()
