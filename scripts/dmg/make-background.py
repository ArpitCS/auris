"""Renders the DMG window background (920x460 @1x/@2x; newer Finder enforces a minimum window width) in the Auris light theme.
Usage: python3 make-background.py <outdir>   (needs Pillow)"""
import sys, math
from PIL import Image, ImageDraw, ImageFilter, ImageFont

W, H = 920, 460
OUT = sys.argv[1]
# Light theme: Finder draws DMG icon labels in dark text, so the background must be light.
BG, ACCENT, TEXT, MUTED = (245, 243, 238), (127, 29, 29), (34, 30, 27), (122, 114, 106)
GEORGIA_I = "/System/Library/Fonts/Supplemental/Georgia Italic.ttf"
SANS = "/System/Library/Fonts/Helvetica.ttc"

def render(s):
    w, h = W * s, H * s
    im = Image.new("RGB", (w, h), BG)
    glow = Image.new("RGB", (w, h), BG)
    d = ImageDraw.Draw(glow)
    d.ellipse((w * .5 - 260 * s, -150 * s, w * .5 + 260 * s, 190 * s), fill=(236, 222, 212))
    glow = glow.filter(ImageFilter.GaussianBlur(90 * s))
    im = Image.blend(im, glow, 1.0)
    d = ImageDraw.Draw(im)

    title = ImageFont.truetype(GEORGIA_I, 44 * s)
    sub = ImageFont.truetype(SANS, 12 * s)
    hint = ImageFont.truetype(SANS, 13 * s)
    def centered(y, text, font, fill):
        b = d.textbbox((0, 0), text, font=font)
        d.text(((w - (b[2] - b[0])) / 2 - b[0], y * s), text, font=font, fill=fill)
    centered(30, "Auris", title, ACCENT)
    centered(88, "THE SCHOLARLY ATELIER", sub, MUTED)

    # arrow between the two icon slots (icons sit at x=230 and x=690, y=205)
    y = 205 * s
    x0, x1 = 305 * s, 615 * s
    for i in range(int(x0), int(x1)):
        t = (i - x0) / (x1 - x0)
        a = 0.25 + 0.75 * t
        col = tuple(int(BG[k] + (ACCENT[k] - BG[k]) * a) for k in range(3))
        d.line((i, y, i + 1, y), fill=col, width=int(2.5 * s))
    d.line((x1 - 14 * s, y - 12 * s, x1, y), fill=ACCENT, width=int(2.5 * s))
    d.line((x1 - 14 * s, y + 12 * s, x1, y), fill=ACCENT, width=int(2.5 * s))

    centered(340, "Drag Auris into your Applications folder", hint, TEXT)
    centered(362, "Blocked on first launch? System Settings > Privacy & Security > Open Anyway.", sub, MUTED)
    return im

render(1).save(f"{OUT}/background.png")
render(2).save(f"{OUT}/background@2x.png")
