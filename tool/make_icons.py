"""Uygulama simgesini bütün platformlar için üretir: python tool/make_icons.py [önizleme.png]

Çizim 108 birimlik Android uyarlanabilir simge tuvalindedir; önemli kısım
ortadaki 66 birimlik dairenin içinde kalır.
"""

import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
GROUND = "#ECEFEE"
SHAPES = [
    # (renk, x0, y0, x1, y1, köşe)
    ("#7A2338", 31, 39, 44, 74, 1.5),  # güvez sırt
    ("#27407A", 46, 31, 63, 74, 1.5),  # çivit sırt
    ("#1F5B4A", 65, 43, 77, 74, 1.5),  # zümrüt sırt
]
STITCHES = [("#B9832A", 46), ("#ECEFEE", 49.4), ("#B9832A", 52.8), ("#ECEFEE", 56.2), ("#B9832A", 59.6)]
STITCH_TOP, STITCH_BOTTOM, STITCH_WIDTH = 36, 41, 3.4
RIBBON = [(51.5, 74), (57.5, 74), (57.5, 85), (54.5, 81.5), (51.5, 85)]


def draw(size, ground=GROUND, scale=1.0, single=None):
    """[scale] simgeyi ortadan büyütür: maskelenmeyen simgelerde kenar boşluğu azalır."""
    big = size * 4
    unit = big / 108 * scale
    shift = (big - 108 * unit) / 2
    image = Image.new("RGBA", (big, big), ground or (0, 0, 0, 0))
    pen = ImageDraw.Draw(image)
    at = lambda *v: [shift + n * unit for n in v]  # noqa: E731
    for color, x0, y0, x1, y1, corner in SHAPES:
        pen.rounded_rectangle(at(x0, y0, x1, y1), corner * unit, fill=single or color)
    if not single:
        for color, x in STITCHES:
            pen.rectangle(at(x, STITCH_TOP, x + STITCH_WIDTH, STITCH_BOTTOM), fill=color)
    pen.polygon([tuple(at(*p)) for p in RIBBON], fill=single or "#B9832A")
    return image.resize((size, size), Image.LANCZOS)


def rounded(image, share=0.22):
    size = image.width
    mask = Image.new("L", (size * 4, size * 4), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, size * 4 - 1, size * 4 - 1), size * 4 * share, fill=255)
    image.putalpha(mask.resize((size, size), Image.LANCZOS))
    return image


def _rect(x0, y0, x1, y1):
    return f"M{x0},{y0}H{x1:g}V{y1}H{x0}Z"


def vector(single=None):
    paths = [(c, _rect(a, b, d, e)) for c, a, b, d, e, _ in SHAPES]
    if not single:
        paths += [(c, _rect(x, STITCH_TOP, round(x + STITCH_WIDTH, 2), STITCH_BOTTOM)) for c, x in STITCHES]
    paths.append(("#B9832A", "M" + "L".join(f"{x},{y}" for x, y in RIBBON) + "Z"))
    body = "\n".join(
        f'    <path android:fillColor="{single or color}" android:pathData="{data}" />' for color, data in paths
    )
    return (
        '<vector xmlns:android="http://schemas.android.com/apk/res/android"\n'
        '    android:width="108dp"\n    android:height="108dp"\n'
        '    android:viewportWidth="108"\n    android:viewportHeight="108">\n'
        f"{body}\n</vector>\n"
    )


def write(path, content):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content, encoding="utf-8", newline="\n")


def main():
    if len(sys.argv) > 1:
        sheet = Image.new("RGBA", (1120, 280), "#8899AA")
        for i, image in enumerate(
            (rounded(draw(256, scale=1.35)), rounded(draw(256, scale=1.35), 0.5),
             draw(256, ground="#13181A"), draw(256, ground="#ECEFEE", single="#14201F"))
        ):  # fmt: skip
            sheet.paste(image, (12 + i * 276, 12), image)
        small = rounded(draw(48, scale=1.35))
        sheet.paste(small, (12, 230), small)
        sheet.save(sys.argv[1])
        return
    res = ROOT / "android/app/src/main/res"
    for folder, size in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
        rounded(draw(size, scale=1.35)).save(res / f"mipmap-{folder}/ic_launcher.png")
    write(res / "drawable/ic_launcher_foreground.xml", vector())
    write(res / "drawable/ic_launcher_monochrome.xml", vector("#FFFFFF"))
    write(
        res / "mipmap-anydpi-v26/ic_launcher.xml",
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@color/icon_ground" />\n'
        '    <foreground android:drawable="@drawable/ic_launcher_foreground" />\n'
        '    <monochrome android:drawable="@drawable/ic_launcher_monochrome" />\n'
        "</adaptive-icon>\n",
    )
    # iOS köşeyi kendisi yuvarlar ve saydamlık kabul etmez.
    for base in ("ios/Runner", "macos/Runner"):
        folder = ROOT / base / "Assets.xcassets/AppIcon.appiconset"
        for entry in json.loads((folder / "Contents.json").read_text(encoding="utf-8"))["images"]:
            if "filename" not in entry:
                continue
            size = round(float(entry["size"].split("x")[0]) * int(entry["scale"][0]))
            image = draw(size, scale=1.35)
            if base.startswith("macos"):
                image = rounded(image)
            else:
                image = image.convert("RGB")
            image.save(folder / entry["filename"])
    icon = ROOT / "windows/runner/resources/app_icon.ico"
    if icon.parent.exists():
        rounded(draw(256, scale=1.35)).save(icon, sizes=[(n, n) for n in (16, 24, 32, 48, 64, 128, 256)])


if __name__ == "__main__":
    main()
