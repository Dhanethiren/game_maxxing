"""The name "Blox!" as pieces that close up without a gap, on a white tray.

The letters are drawn here (no font): the l is a game piece, and the ! is a
long piece with a single block below it. Needs shapely for the outlines.
"""
from shapely.geometry import LineString, box
from shapely.ops import unary_union

from icons import shape
from studio import *

CAP, LOW = 104, 76  # height of B, l, ! and of o, x

COLORS = {'B': '#639ae3', 'l': '#df768d', 'o': '#e3b550', 'x': '#5db681', '!': '#937cda'}


def pill(x0, y0, x1, y1, r):
    """A rectangle with round corners."""
    return box(x0 + r, y0 + r, x1 - r, y1 - r).buffer(r, quad_segs=24)


def soften(s, outer, inner):
    """Rounds the corners that point out and those that point in."""
    s = s.buffer(-outer, quad_segs=24).buffer(outer + inner, quad_segs=24)
    return s.buffer(-inner, quad_segs=24)


def letter_b():
    body = unary_union([box(0, 0, 40, CAP), pill(0, 46, 77, CAP, 27), pill(0, 0, 85, 60, 28)])
    return soften(body, 14, 7) - pill(32, 66, 52, 81, 7.4) - pill(32, 24, 56, 40, 7.9)


def letter_x():
    arm = [LineString([(45 - k, 38 - 60), (45 + k, 38 + 60)]).buffer(15.5) for k in (47, -47)]
    return soften(unary_union(arm) & box(-20, 0, 110, LOW), 9, 4)


def pieces():
    """(letter, outline) of every piece, in place."""
    from shapely.affinity import translate
    x = letter_x()
    left, _, right, _ = x.bounds
    at, out = 0, []
    for name, form, width in (
        ('B', letter_b(), 85),
        ('l', pill(0, 0, 35, CAP, 13.5), 35),
        ('o', pill(0, 0, 82, LOW, 34) - pill(30, 27, 52, 49, 9.5), 82),
        ('x', translate(x, -left), right - left),
        ('!', pill(0, 39, 36, CAP, 13.5), 0),
        ('!', pill(0, 0, 36, 37, 13), 36),
    ):
        out.append((name, translate(form, at)))
        at += width + (1.5 if width else 0)
    width = at - 1.5
    return [(n, translate(f, -width / 2, -CAP / 2)) for n, f in out], width


def points(ring):
    return [(x / 100, y / 100) for x, y in ring.coords[:-1]]


def solid(form, depth, mat, bevel, front):
    """An outline as a solid whose front lies at y = [front]."""
    form = form.simplify(0.05)
    return shape(points(form.exterior), depth, mat, bevel, loc=(0, front + depth / 2, 0),
                 holes=[points(r) for r in form.interiors], res=6)


def clay(color):
    """Even, soft and matt, with light only along the upper edges."""
    return material(color, rough=0.45, coat=0.3, coat_rough=0.25, spec=0.3, emit=0.06, sss=0.2, sss_scale=0.15)


def lights(power=1.0):
    light_tent('#f1eeff', '#b7a5cf', 0.5 * power, [
        ((-0.3, -0.75, 0.95), 0.5, 0.2, 0.3, '#ffffff', 3.2 * power),
        ((0.95, -0.4, 0.3), 0.10, 0.4, 0.25, '#fff0dc', 1.2 * power),
        ((-1, -0.3, 0.2), 0.08, 0.4, 0.25, '#e8e0ff', 0.8 * power)])
    sun((0.2, 0.75, -0.85), 1.1 * power, '#fff7ec', angle=0.35)


def build():
    parts, width = pieces()
    letters = [solid(f, 0.30, clay(COLORS[n]), 0.062, -0.30) for n, f in parts]
    whole = unary_union([f for _, f in parts])
    # The tray follows the tops of the letters; its lower edge is straight.
    x0, y0, x1, y1 = whole.bounds
    tray = unary_union([whole.buffer(70, quad_segs=32).buffer(-59, quad_segs=32),
                        pill(x0 - 11, y0 - 11, x1 + 11, y0 + 50, 24),
                        pill(x1 - 47, y0 - 11, x1 + 11, y1 + 11, 24)])
    base = solid(tray, 0.24, material('#ffffff', rough=0.5, coat=0.2, coat_rough=0.3, spec=0.3, emit=0.1), 0.045, -0.02)
    return letters, base, width / 100


def logo(out, px, samples, show='all', margin=0.16):
    """show: 'all', 'letters' or 'tray' (with the shadows of the letters)."""
    parts, width = pieces()
    w, h = width / 100 + 2 * margin, CAP / 100 + 2 * margin
    s = reset(samples, (px, round(px * h / w)))
    letters, base, _ = build()
    lights()
    camera(ortho=max(w, h), loc=(0, -10, -2.5), target=(0, 0, -0.02))
    for ob in letters:
        ob.visible_camera = show != 'tray'
    base.visible_camera = show != 'letters'
    render(out)
    return s


def write(folder, px=1260, samples=48, pad=0.05):
    """Writes the tray, with its shadow on whatever is behind it, and the
    letters as two pictures of the same size."""
    from PIL import Image, ImageFilter
    art = {}
    for show in ('letters', 'tray'):
        raw = f'{folder}/{show}.tmp.png'
        logo(raw, px, samples, show)
        art[show] = raw
    finish(folder, art, pad)


def finish(folder, art, pad=0.05):
    from PIL import Image, ImageFilter
    for show, raw in art.items():
        im = Image.open(raw).convert('RGBA')
        k = round(im.width * pad)
        big = Image.new('RGBA', (im.width + 2 * k, im.height + 2 * k))
        big.paste(im, (k, k))
        if show == 'letters':
            slots = big.getchannel('A').filter(ImageFilter.MinFilter(7)).filter(ImageFilter.GaussianBlur(1))
        else:
            # Where a letter will lie, the tray has a pale slot.
            pale = Image.blend(big, Image.new('RGBA', big.size, '#d9d2f6'), 0.8)
            pale.putalpha(big.getchannel('A'))
            big = Image.composite(pale, big, slots)
            soft = Image.new('L', big.size)
            soft.paste(im.getchannel('A'), (k, k + round(k * 0.55)))
            soft = soft.filter(ImageFilter.GaussianBlur(k * 0.32)).point(lambda v: round(v * 0.3))
            shadow = Image.new('RGBA', big.size, '#352a78')
            shadow.putalpha(soft)
            shadow.alpha_composite(big)
            big = shadow
        big.save(f'{folder}/logo_{show}.webp', quality=92, method=6, alpha_quality=95)
        os.remove(raw)
    parts, width = pieces()
    w = width / 100 + 0.32
    print('height / width', round(big.height / big.width, 5))
    for name, form in parts:
        a, _, b, _ = form.bounds
        x = [(v / 100 + w / 2 + pad * w) / (w * (1 + 2 * pad)) for v in (a, b)]
        print(name, *(round(v, 4) for v in x))


if __name__ == '__main__':
    logo(sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), *(sys.argv[4:5]))
