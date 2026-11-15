#!/usr/bin/env python3
"""Generate the Dynamic Island app icon (requires Pillow + macOS iconutil)."""
from __future__ import annotations

import math
import shutil
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

SIZE = 1024
ROOT = Path(__file__).resolve().parent.parent
ICONSET = ROOT / "build" / "AppIcon.iconset"
OUTPUT = ROOT / "Resources" / "AppIcon.icns"


def rounded_mask(size: tuple[int, int], radius: int) -> Image.Image:
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, size[0] - 1, size[1] - 1), radius=radius, fill=255)
    return mask


def vertical_gradient(size: tuple[int, int], top: tuple[int, int, int], bottom: tuple[int, int, int]) -> Image.Image:
    image = Image.new("RGB", size)
    pixels = image.load()
    for y in range(size[1]):
        t = y / max(1, size[1] - 1)
        # ease the blend a little so the top stays rich
        t = t ** 0.9
        color = tuple(round(top[i] + (bottom[i] - top[i]) * t) for i in range(3))
        for x in range(size[0]):
            pixels[x, y] = color
    return image


def main() -> int:
    canvas = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))

    # macOS-style rounded square with generous transparent margin.
    tile_box = (58, 58, 966, 966)
    tile_size = (tile_box[2] - tile_box[0], tile_box[3] - tile_box[1])
    tile = vertical_gradient(tile_size, (24, 27, 34), (4, 5, 8)).convert("RGBA")

    # Colored ambient glow, kept inside the tile.
    glow = Image.new("RGBA", tile_size, (0, 0, 0, 0))
    glow_draw = ImageDraw.Draw(glow)

    def soft_blob(cx: int, cy: int, radius: int, color: tuple[int, int, int, int]) -> None:
        layer = Image.new("RGBA", tile_size, (0, 0, 0, 0))
        draw = ImageDraw.Draw(layer)
        draw.ellipse((cx - radius, cy - radius, cx + radius, cy + radius), fill=color)
        layer = layer.filter(ImageFilter.GaussianBlur(radius // 2))
        glow.alpha_composite(layer)

    soft_blob(180, 110, 300, (53, 242, 181, 78))
    soft_blob(820, 880, 360, (124, 101, 255, 72))
    soft_blob(820, 130, 220, (68, 210, 255, 38))
    tile.alpha_composite(glow)

    # Fine inner border.
    tile_draw = ImageDraw.Draw(tile)
    tile_draw.rounded_rectangle(
        (2, 2, tile_size[0] - 3, tile_size[1] - 3),
        radius=212,
        outline=(43, 46, 54, 255),
        width=3,
    )

    # Camera housing / notch cue at the top.
    notch = Image.new("RGBA", tile_size, (0, 0, 0, 0))
    notch_draw = ImageDraw.Draw(notch)
    notch_draw.rounded_rectangle((282, -74, 626, 82), radius=44, fill=(0, 0, 0, 255))
    notch_draw.rounded_rectangle((282, -74, 626, 82), radius=44, outline=(44, 48, 58, 255), width=3)
    tile.alpha_composite(notch)

    # Two wings flanking the camera area: CPU on the left, memory on the right.
    pill_boxes = [(160, 380, 490, 548), (534, 380, 864, 548)]
    shadow = Image.new("RGBA", tile_size, (0, 0, 0, 0))
    shadow_draw = ImageDraw.Draw(shadow)
    for box in pill_boxes:
        shadow_draw.rounded_rectangle(
            (box[0] + 4, box[1] + 14, box[2] + 4, box[3] + 14),
            radius=84,
            fill=(0, 0, 0, 135),
        )
    shadow = shadow.filter(ImageFilter.GaussianBlur(18))
    tile.alpha_composite(shadow)

    for index, box in enumerate(pill_boxes):
        pill = Image.new("RGBA", tile_size, (0, 0, 0, 0))
        pill_draw = ImageDraw.Draw(pill)
        accent = (70, 210, 164, 255) if index == 0 else (140, 120, 240, 255)
        border = (48, 104, 88, 255) if index == 0 else (84, 76, 128, 255)
        pill_draw.rounded_rectangle(box, radius=84, fill=(5, 6, 9, 255))
        pill_draw.rounded_rectangle(box, radius=84, outline=border, width=3)
        tile.alpha_composite(pill)

        draw = ImageDraw.Draw(tile)

        # Live dot.
        cx = box[0] + 60
        cy = box[1] + 80
        glow_layer = Image.new("RGBA", tile_size, (0, 0, 0, 0))
        glow_draw = ImageDraw.Draw(glow_layer)
        glow_draw.ellipse((cx - 44, cy - 44, cx + 44, cy + 44), fill=(*accent[:3], 92))
        glow_layer = glow_layer.filter(ImageFilter.GaussianBlur(18))
        tile.alpha_composite(glow_layer)
        draw.ellipse((cx - 19, cy - 19, cx + 19, cy + 19), fill=accent)

        # Chip glyph.
        chip_cx = box[0] + 155
        chip_cy = box[1] + 82
        half = 27
        draw.rounded_rectangle(
            (chip_cx - half, chip_cy - half, chip_cx + half, chip_cy + half),
            radius=8,
            outline=accent,
            width=4,
        )
        if index == 0:
            inner = 13
            draw.rounded_rectangle(
                (chip_cx - inner, chip_cy - inner, chip_cx + inner, chip_cy + inner),
                radius=3,
                outline=accent,
                width=3,
            )
        else:
            for offset in (-12, 0, 12):
                draw.line((chip_cx - 14, chip_cy + offset, chip_cx + 14, chip_cy + offset), fill=accent, width=3)
        for pin_offset in (-18, 0, 18):
            draw.line((chip_cx + pin_offset, chip_cy - half - 8, chip_cx + pin_offset, chip_cy - half - 2), fill=accent, width=3)
            draw.line((chip_cx + pin_offset, chip_cy + half + 2, chip_cx + pin_offset, chip_cy + half + 8), fill=accent, width=3)
            draw.line((chip_cx - half - 8, chip_cy + pin_offset, chip_cx - half - 2, chip_cy + pin_offset), fill=accent, width=3)
            draw.line((chip_cx + half + 2, chip_cy + pin_offset, chip_cx + half + 8, chip_cy + pin_offset), fill=accent, width=3)

        # Sparkline.
        graph_start = box[0] + 212
        points = []
        for point_index in range(6):
            x = graph_start + point_index * 18
            y = box[1] + 82 - int(13 * math.sin(point_index * 1.25 + index) + point_index * 1.2)
            points.append((x, y))
        draw.line(points, fill=accent, width=5, joint="curve")
        draw.ellipse((points[-1][0] - 5, points[-1][1] - 5, points[-1][0] + 5, points[-1][1] + 5), fill=accent)

        # Bottom level bar.
        bar_start = box[0] + 38
        bar_end = box[0] + 248
        draw.rounded_rectangle((bar_start, box[3] - 40, bar_end, box[3] - 32), radius=4, fill=(45, 49, 58, 255))
        fill_end = bar_start + int((bar_end - bar_start) * (0.46 if index == 0 else 0.78))
        draw.rounded_rectangle((bar_start, box[3] - 40, fill_end, box[3] - 32), radius=4, fill=accent)

    mask = rounded_mask(tile_size, 220)
    tile.putalpha(mask)
    canvas.alpha_composite(tile, dest=tile_box[:2])

    ICONSET.mkdir(parents=True, exist_ok=True)
    if ICONSET.exists():
        shutil.rmtree(ICONSET)
    ICONSET.mkdir(parents=True)

    sizes = {
        "16x16": 16,
        "16x16@2x": 32,
        "32x32": 32,
        "32x32@2x": 64,
        "128x128": 128,
        "128x128@2x": 256,
        "256x256": 256,
        "256x256@2x": 512,
        "512x512": 512,
        "512x512@2x": 1024,
    }
    for name, px in sizes.items():
        canvas.resize((px, px), Image.Resampling.LANCZOS).save(ICONSET / f"icon_{name}.png")

    subprocess.run(["iconutil", "-c", "icns", str(ICONSET), "-o", str(OUTPUT)], check=True)
    print(f"Wrote {OUTPUT}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
