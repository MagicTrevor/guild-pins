#!/usr/bin/env python3
"""Builds Media/digits.tga and Digits.lua: the counts in badges and stacks.

Counts are drawn from this image instead of a font, because the game never
tells an addon where a font draws a digit's ink, only its text box. Here
every glyph's ink (outline included) is centered in its cell, so a count is
centered by plain math at any size.

Glyphs: 0-9 and "+", white with a dark outline, from Inter Bold (SIL Open
Font License 1.1, https://rsms.me/inter/). Each is drawn 4x larger and
scaled down, so it can be centered to a quarter pixel.

Run from the repository: python3 tools/make_digits.py [path/to/Inter-Bold.ttf]
"""
import sys
from PIL import Image, ImageDraw, ImageFont

FONT = sys.argv[1] if len(sys.argv) > 1 else "/usr/share/fonts/rsms-inter-fonts/Inter-Bold.ttf"
GLYPHS = "0123456789+"
CELL = 32          # cell size in the image
SS = 4             # supersampling
INK = 21           # digit height in the cell, outline not included
STROKE = 2         # outline width in the cell

big = CELL * SS
font = ImageFont.truetype(FONT, 10)
# Find the font size whose "0" is INK * SS tall.
size = 10
while True:
    font = ImageFont.truetype(FONT, size)
    l, t, r, b = font.getbbox("0")
    if b - t >= INK * SS:
        break
    size += 1

atlas = Image.new("LA", (CELL * 16, CELL), (0, 0))
widths = {}
for i, ch in enumerate(GLYPHS):
    tile = Image.new("LA", (big * 2, big * 2), (0, 0))
    d = ImageDraw.Draw(tile)
    d.text((big // 2, big // 2), ch, font=font, fill=(255, 255), stroke_width=STROKE * SS,
           stroke_fill=(0, 255))
    l, t, r, b = tile.getbbox()
    glyph = tile.crop((l, t, r, b))
    # Center the ink in a cell (in supersampled pixels), then scale down.
    cell = Image.new("LA", (big, big), (0, 0))
    cell.paste(glyph, ((big - glyph.width) // 2, (big - glyph.height) // 2), glyph)
    small = cell.resize((CELL, CELL), Image.LANCZOS)
    atlas.paste(small, (i * CELL, 0))
    widths[ch] = glyph.width / big     # ink width, as a share of the cell
    if ch == "0":
        height = glyph.height / big

atlas.convert("RGBA").save("Media/digits.tga", compression=None)

with open("Digits.lua", "w") as f:
    f.write("-- Made by tools/make_digits.py; don't edit by hand.\n")
    f.write("-- The counts' image: cells of %d px in a %d x %d image, 0-9 then +.\n" % (CELL, CELL * 16, CELL))
    f.write("-- width: each glyph's ink width (outline included), as a share of its cell.\n")
    f.write("-- height: a digit's ink height, as a share of its cell.\n\n")
    f.write("local _, ns = ...\n\n")
    f.write("ns.Digits = {\n")
    f.write('    file = "Interface\\\\AddOns\\\\DaylightUI_GuildPins\\\\Media\\\\digits",\n')
    f.write("    cells = 16,\n")
    f.write("    order = %r,\n" % GLYPHS)
    f.write("    height = %.4f,\n" % height)
    f.write("    width = {\n")
    for ch in GLYPHS:
        f.write('        ["%s"] = %.4f,\n' % (ch, widths[ch]))
    f.write("    },\n}\n")
print("font size", size, "digit height", height)
