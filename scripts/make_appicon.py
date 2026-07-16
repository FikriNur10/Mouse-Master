"""Generate the macOS AppIcon set from the provided crown-mouse source image.

The source (2000x1000) has a transparent background with the dark rounded-square
art centered. We crop to the art's alpha bounding box (no colour-keying needed —
the background is already transparent), add a small macOS-style margin, and emit
every size the asset catalog needs. Run with the shared venv python.
"""
import sys
from PIL import Image

SRC = sys.argv[1]
OUT = sys.argv[2]

img = Image.open(SRC).convert("RGBA")

# Crop to the art's alpha bounding box (background is already transparent).
crop = img.crop(img.getchannel("A").getbbox())

# Pad to a square canvas.
cw, ch = crop.size
side = max(cw, ch)
square = Image.new("RGBA", (side, side), (0, 0, 0, 0))
square.paste(crop, ((side - cw) // 2, (side - ch) // 2), crop)

# Compose onto 1024 with ~8% transparent margin (macOS icons aren't edge-to-edge).
CANVAS = 1024
inner = int(CANVAS * 0.84)
art = square.resize((inner, inner), Image.LANCZOS)
master = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
master.paste(art, ((CANVAS - inner) // 2, (CANVAS - inner) // 2), art)

for size in [16, 32, 64, 128, 256, 512, 1024]:
    master.resize((size, size), Image.LANCZOS).save(f"{OUT}/icon_{size}.png")

print("crop:", crop.size, "-> icons written to", OUT)
