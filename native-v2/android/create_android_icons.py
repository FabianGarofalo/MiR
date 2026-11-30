#!/usr/bin/env python3
"""Create density-adjusted Android launcher icons from the already approved MiR artwork."""
from pathlib import Path
import argparse
from PIL import Image, ImageOps


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--source", type=Path, required=True)
    p.add_argument("--android", type=Path, required=True)
    args = p.parse_args()
    if not args.source.is_file():
        raise SystemExit("Falta el isotipo original de MiR.")
    with Image.open(args.source) as im:
        im = im.convert("RGBA")
        if im.width < 96 or im.height < 96:
            raise SystemExit("El icono MiR original tiene poca resolución.")
        dims = {"mdpi": 48, "hdpi": 72, "xhdpi": 96,
                "xxhdpi": 144, "xxxhdpi": 192}
        for density, px in dims.items():
            folder = args.android / ("mipmap-" + density)
            if not folder.is_dir():
                raise SystemExit("Falta el directorio de iconos Android: " + str(folder))
            scaled = ImageOps.contain(im, (px, px), Image.Resampling.LANCZOS)
            canvas = Image.new("RGBA", (px, px), (19, 38, 41, 255))
            canvas.alpha_composite(scaled, ((px-scaled.width)//2, (px-scaled.height)//2))
            for name in ("ic_launcher.png", "ic_launcher_round.png",
                         "ic_launcher_foreground.png"):
                canvas.save(folder / name)
    print("Iconos MiR Android generados para 5 densidades.")


if __name__ == "__main__":
    main()
