# Convert a 640x480 splash PNG into splash.hex (3 bits/pixel, cropped).
# Pixel code: bit2 = hue (0 blue, 1 gray), bits1:0 = brightness 0..3.
import sys
from PIL import Image
SX, SY, SW, SH = 72, 132, 496, 240        # crop window (must match splash_rom.v)
src, dst = sys.argv[1], sys.argv[2]
im = Image.open(src).convert("RGB")
assert im.size == (640, 480), im.size
px = im.load()
out, preview = [], Image.new("RGB", (640, 480))
BLUE, GRAY = (109, 133, 251), (170, 170, 170)
for y in range(SY, SY + SH):
    for x in range(SX, SX + SW):
        r, g, b = px[x, y]
        v = max(r, g, b)
        gray = (b - r) < 40                     # blue pixels have b >> r
        base = GRAY if gray else BLUE
        lvl = min(3, round(3 * v / max(base)))
        out.append((4 if gray else 0) | lvl)
        preview.putpixel((x, y), tuple(c * lvl // 3 for c in base))
open(dst, "w").write("\n".join("%x" % c for c in out) + "\n")
preview.save(dst.replace(".hex", "_preview.png"))
print(len(out), "pixels")
