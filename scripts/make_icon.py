"""Draws the ACYVO app icon: an original design with "CAL", a large "Y" and
coloured bars in columns (the app's own motif). Writes all macOS icon sizes."""
import json, math, os, sys
import cairocffi as cairo

OUT = sys.argv[1]
S = 1024

def rounded(ctx, x, y, w, h, r):
    ctx.new_sub_path()
    ctx.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    ctx.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    ctx.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    ctx.arc(x + r, y + r, r, math.pi, 3 * math.pi / 2)
    ctx.close_path()

def draw(size):
    surface = cairo.ImageSurface(cairo.FORMAT_ARGB32, size, size)
    ctx = cairo.Context(surface)
    ctx.scale(size / S, size / S)

    # Body: the usual macOS icon footprint (824 pt square with margins), dark slate.
    x0, y0, w, r = 100, 100, 824, 186
    rounded(ctx, x0, y0 + 10, w, w, r)
    ctx.set_source_rgba(0, 0, 0, 0.22)
    ctx.fill()
    rounded(ctx, x0, y0, w, w, r)
    grad = cairo.LinearGradient(0, y0, 0, y0 + w)
    grad.add_color_stop_rgb(0, 0.20, 0.25, 0.36)
    grad.add_color_stop_rgb(1, 0.09, 0.12, 0.19)
    ctx.set_source(grad)
    ctx.fill_preserve()
    ctx.save()
    ctx.clip()

    # Faint month columns.
    ctx.set_source_rgba(1, 1, 1, 0.07)
    ctx.set_line_width(3)
    cols = 8
    for i in range(1, cols):
        cx = x0 + w * i / cols
        ctx.move_to(cx, y0 + 250)
        ctx.line_to(cx, y0 + w)
        ctx.stroke()

    # Coloured bars of different lengths in the outer columns.
    bars = [
        (0.5, 300, 560, (0.24, 0.56, 1.00)),
        (1.5, 430, 760, (1.00, 0.62, 0.20)),
        (6.5, 320, 520, (0.30, 0.78, 0.45)),
        (6.5, 590, 770, (0.72, 0.45, 0.95)),
        (7.5, 400, 700, (1.00, 0.36, 0.38)),
    ]
    for col, top, bottom, rgb in bars:
        cx = x0 + w * col / cols
        ctx.set_source_rgb(*rgb)
        rounded(ctx, cx - 17, y0 + top - 100, 34, bottom - top, 17)
        ctx.fill()
    ctx.restore()

    # "CAL", letter-spaced.
    ctx.select_font_face("Inter", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD)
    ctx.set_font_size(112)
    ctx.set_source_rgba(1, 1, 1, 0.78)
    spacing = 34
    letters = "CAL"
    widths = [ctx.text_extents(ch)[4] for ch in letters]
    total = sum(widths) + spacing * (len(letters) - 1)
    px = S / 2 - total / 2
    for ch, adv in zip(letters, widths):
        ctx.move_to(px, y0 + 190)
        ctx.show_text(ch)
        px += adv + spacing

    # Large "Y", drawn as three strokes with round ends.
    ctx.set_source_rgb(1, 1, 1)
    ctx.set_line_width(104)
    ctx.set_line_cap(cairo.LINE_CAP_ROUND)
    ctx.set_line_join(cairo.LINE_JOIN_ROUND)
    ctx.move_to(352, 400)
    ctx.line_to(512, 610)
    ctx.line_to(672, 400)
    ctx.stroke()
    ctx.move_to(512, 610)
    ctx.line_to(512, 800)
    ctx.stroke()
    return surface

sizes = [16, 32, 64, 128, 256, 512, 1024]
icon_dir = os.path.join(OUT, "AppIcon.appiconset")
os.makedirs(icon_dir, exist_ok=True)
for s in sizes:
    draw(s).write_to_png(os.path.join(icon_dir, f"icon_{s}.png"))

images = []
for base in [16, 32, 128, 256, 512]:
    images.append({"idiom": "mac", "size": f"{base}x{base}", "scale": "1x", "filename": f"icon_{base}.png"})
    images.append({"idiom": "mac", "size": f"{base}x{base}", "scale": "2x", "filename": f"icon_{base * 2}.png"})
json.dump({"images": images, "info": {"author": "xcode", "version": 1}}, open(os.path.join(icon_dir, "Contents.json"), "w"), indent=2)
json.dump({"info": {"author": "xcode", "version": 1}}, open(os.path.join(OUT, "Contents.json"), "w"), indent=2)
print("wrote", icon_dir)
