"""The game's pictures: gift, wheel, target, trophy and so on, as small toys."""
from studio import *

import bmesh  # only exists once bpy is loaded

GOLD = '#ffbf2e'


def gloss(color, **k):
    """Soft clay: matt, with only a hint of shine."""
    base = dict(rough=0.5, coat=0.25, coat_rough=0.25, spec=0.3, emit=0.14, sss=0.25, sss_scale=0.25)
    k.pop('rough', None)
    k.pop('coat', None)
    return material(mix(color, '#ffffff', 0.26), **{**base, **k})


def shiny_gold(color='#ffbe2a', rough=0.42):
    return material(mix(color, '#ffffff', 0.2), rough=max(rough, 0.42), coat=0.35, coat_rough=0.2, spec=0.3, emit=0.2,
                    sss=0.2, sss_scale=0.25)


def tent():
    light_tent('#e6e0ff', '#c3aecb', 0.62, [
        ((-0.3, -0.75, 0.95), 0.5, 0.2, 0.25, '#ffffff', 5.0),
        ((0.95, -0.4, 0.3), 0.10, 0.4, 0.22, '#fff0dc', 2.0),
        ((-1, -0.3, 0.2), 0.08, 0.4, 0.22, '#e8e0ff', 1.3)])
    sun((0.25, 0.8, -0.8), 1.4, '#fff4e4', angle=0.3)


def look(zoom=2.5, up=0.24, loc_z=0.0):
    camera(ortho=zoom, loc=(0, -10, 10 * up + loc_z), target=(0, 0, loc_z))


def lathe(profile, mat, seg=72, loc=(0, 0, 0), rot=(0, 0, 0), smooth=True):
    """profile: (radius, z) from bottom to top."""
    verts, faces = [], []
    n = len(profile)
    for i in range(seg):
        a = 2 * math.pi * i / seg
        verts += [(r * math.cos(a), r * math.sin(a), z) for r, z in profile]
    for i in range(seg):
        for j in range(n - 1):
            a, b = i * n + j, ((i + 1) % seg) * n + j
            faces.append((a, b, b + 1, a + 1))
    ob = mesh('lathe', verts, faces)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    ob.location, ob.rotation_euler = loc, rot
    return add(ob, mat, smooth)


def disc(r, depth, mat, edge=0.05, loc=(0, 0, 0), rot=(math.pi / 2, 0, 0), seg=96):
    """A thick round plate with soft edges, facing the camera."""
    prof = [(0, -depth / 2)]
    for k in range(9):
        a = -math.pi / 2 + k * math.pi / 16
        prof.append((r - edge + edge * math.cos(a), -depth / 2 + edge + edge * math.sin(a)))
    for k in range(9):
        a = k * math.pi / 16
        prof.append((r - edge + edge * math.cos(a), depth / 2 - edge + edge * math.sin(a)))
    prof.append((0, depth / 2))
    return lathe(prof, mat, seg, loc, rot)


def shape(outline, depth, mat, bevel=0.05, loc=(0, 0, 0), rot=(math.pi / 2, 0, 0), holes=(), res=5):
    """An outline (x, y points) with thickness and round edges."""
    cu = bpy.data.curves.new('shape', 'CURVE')
    cu.dimensions = '2D'
    cu.fill_mode = 'BOTH'
    cu.extrude, cu.bevel_depth, cu.bevel_resolution = max(0, depth / 2 - bevel), bevel, res
    cu.offset = -bevel
    for line in (outline, *holes):
        sp = cu.splines.new('POLY')
        sp.points.add(len(line) - 1)
        for i, (x, y) in enumerate(line):
            sp.points[i].co = (x, y, 0, 1)
        sp.use_cyclic_u = True
    ob = bpy.data.objects.new('shape', cu)
    ob.location, ob.rotation_euler = loc, rot
    cu.materials.append(mat)
    bpy.context.collection.objects.link(ob)
    return ob


def lump(layers, mat, soft=0.1, loc=(0, 0, 0), rot=(math.pi / 2, 0, 0), grid=0.02):
    """Layers of (outline, depth) melted into one piece of clay. Every edge and
    corner is round, also where an outline is too tight for a bevel."""
    verts, faces = [], []
    for outline, depth in layers:
        k, n = len(verts), len(outline)
        verts += [(x, y, z) for z in (-depth / 2, depth / 2) for x, y in outline]
        faces += [tuple(range(k, k + n))[::-1], tuple(range(k + n, k + 2 * n))]
        faces += [(k + i, k + (i + 1) % n, k + n + (i + 1) % n, k + n + i) for i in range(n)]
    ob = mesh('lump', verts, faces)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    even = ob.modifiers.new('even', 'REMESH')
    even.mode, even.voxel_size, even.use_smooth_shade = 'VOXEL', grid, True
    melt = ob.modifiers.new('melt', 'SMOOTH')
    melt.factor, melt.iterations = 0.5, round((2 * soft / grid) ** 2)
    ob.location, ob.rotation_euler = loc, rot
    return add(ob, mat)


def scaled(points, k, dy=0.0):
    return [(x * k, y * k + dy) for x, y in points]


def round_poly(points, r, n=8):
    """Rounds the corners of a polygon."""
    out = []
    m = len(points)
    for i in range(m):
        p0, p1, p2 = (Vector((*points[(i + d) % m], 0)) for d in (-1, 0, 1))
        a, b = (p0 - p1), (p2 - p1)
        t = min(r, a.length * 0.48, b.length * 0.48)
        s, e = p1 + a.normalized() * t, p1 + b.normalized() * t
        for k in range(n + 1):
            u = k / n
            q = s * (1 - u) ** 2 + p1 * 2 * u * (1 - u) + e * u * u
            out.append((q.x, q.y))
    return out


def star_points(r, inner=0.56, turn=0.0):
    return [((r if i % 2 == 0 else r * inner) * math.sin(math.pi * i / 5 + turn),
             (r if i % 2 == 0 else r * inner) * math.cos(math.pi * i / 5 + turn)) for i in range(10)]


def group(rot=(0, 0, 0), loc=(0, 0, 0), scale=1.0):
    """Everything made so far that has no parent turns together."""
    e = bpy.data.objects.new('g', None)
    bpy.context.collection.objects.link(e)
    for ob in list(bpy.context.collection.objects):
        if ob is not e and ob.parent is None and ob.type in ('MESH', 'CURVE', 'FONT', 'EMPTY'):
            ob.parent = e
    e.rotation_euler, e.location, e.scale = rot, loc, (scale,) * 3
    return e


# --------------------------------------------------------------------- icons

def coin():
    disc(1.0, 0.36, shiny_gold('#ffab1c'), edge=0.14)
    disc(0.79, 0.41, shiny_gold('#ffc832'), edge=0.05)
    # The stamp: a plain block.
    ob = rounded_box((0.74, 0.22, 0.74), 0.2, 0.0, shiny_gold('#ffe27a'), seg=8)
    ob.location = (0, -0.21, 0)
    group((0, 0, math.radians(12)))
    look(2.2, 0.1)


def soft_star(mat, r=1.15, high=0.62):
    """A plump star with a gentle ridge towards every point."""
    form = round_poly(star_points(r, 0.57), 0.24 * r)
    steps = [1 - 0.05 * i for i in range(16)]
    return lump([(scaled(form, k), high * (0.55 + 0.45 * (1 - k) / 0.75)) for k in steps], mat, 0.06 * r, grid=0.02 * r)


def star():
    soft_star(shiny_gold('#ffa814'))
    group((0, 0, 0), (0, 0, -0.08))
    look(2.24, 0.1)


def star_empty():
    """A star still to be won: the same shape, pale and matt."""
    soft_star(material('#bab2d8', rough=0.8, coat=0.0, spec=0.1))
    group((0, 0, 0), (0, 0, -0.08))
    look(2.24, 0.1)


def gift():
    pink, gold = gloss('#ff4f93'), shiny_gold()
    rounded_box((1.5, 1.5, 1.05), 0.16, 0.02, pink, loc=(0, 0, -0.36))
    rounded_box((1.72, 1.72, 0.42), 0.14, 0.0, gloss('#ff78ad'), loc=(0, 0, 0.30))
    for w, d in ((0.34, 1.55), (1.55, 0.34)):
        rounded_box((w, d, 1.0), 0.05, 0, gold, seg=4, loc=(0, 0, -0.36))
    for w, d in ((0.36, 1.78), (1.78, 0.36)):
        rounded_box((w, d, 0.47), 0.05, 0, gold, seg=4, loc=(0, 0, 0.30))
    for s in (-1, 1):
        loop = [(0, 0, 0.55), (s * 0.28, -0.05, 0.93), (s * 0.66, -0.02, 0.98), (s * 0.7, 0, 0.72), (s * 0.34, 0.02, 0.56)]
        ob = tube(loop, [0.12, 0.15, 0.16, 0.15, 0.12], gold, closed=True)
    ball((0.2, 0.2, 0.17), (0, -0.05, 0.62), gold)
    group((0, 0, math.radians(28)), (0, 0, -0.02))
    look(2.5, 0.36)


WHEEL = ['#2f9bff', '#ff4f93', '#35c65a', '#9150ff', '#ff8a1f', '#12c7b4', '#f2407a', '#ffc21a']


def wedge(a0, a1, r0, r1, depth, mat, loc=(0, 0, 0), bevel=0.02):
    n = 24
    pts = [(r1 * math.sin(a0 + (a1 - a0) * i / n), r1 * math.cos(a0 + (a1 - a0) * i / n)) for i in range(n + 1)]
    pts += [(r0 * math.sin(a1 + (a0 - a1) * i / 6), r0 * math.cos(a1 + (a0 - a1) * i / 6)) for i in range(7)] if r0 else [(0, 0)]
    return shape(pts[::-1], depth, mat, bevel, loc)


def wheel():
    disc(1.02, 0.36, shiny_gold(), edge=0.14)
    disc(0.86, 0.38, gloss('#7a3200'), edge=0.02)
    for i in range(8):
        wedge(i * math.pi / 4, (i + 1) * math.pi / 4, 0, 0.85, 0.12, gloss(WHEEL[i]), (0, -0.2, 0), 0.03)
    ball((0.24, 0.16, 0.24), (0, -0.28, 0), shiny_gold())
    for i in range(12):
        a = (i + 0.5) * math.pi / 6
        ball(0.05, (0.94 * math.sin(a), -0.19, 0.94 * math.cos(a)), material('#ffffff', emit=1.1))
    shape(round_poly([(-0.24, 1.26), (0.24, 1.26), (0, 0.66)], 0.1), 0.2, gloss('#ff2f55'), 0.06, (0, -0.36, 0))
    group((0, 0, math.radians(20)), (0, 0, -0.1))
    look(2.5, 0.12)


def target():
    for k, (r, c) in enumerate(((1.0, '#ff3355'), (0.76, '#ffffff'), (0.52, '#ff3355'), (0.27, '#ffc92e'))):
        disc(r, 0.26 + 0.07 * k, gloss(c), edge=0.06, loc=(0, -0.035 * k, 0))
    shaft = material('#a8622e', rough=0.4, coat=0.6)
    d = Vector((0.80, -0.62, 0.80)).normalized()
    p0, p1 = Vector((0, -0.2, 0)), Vector((0, -0.2, 0)) + d * 1.5
    tube([p0, (p0 + p1) / 2, p1], 0.08, shaft)
    for k in range(3):
        side = d.cross(Vector((0, 0, 1))).normalized()
        up = side.cross(d).normalized()
        a = k * 2 * math.pi / 3 + 0.5
        o = side * math.cos(a) + up * math.sin(a)
        q = [p1 - d * 0.5, p1 - d * 0.34 + o * 0.32, p1 + d * 0.2 + o * 0.32, p1 + d * 0.02]
        t = d.cross(o) * 0.025
        verts = [v + t for v in q] + [v - t for v in q]
        faces = [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
        ob = add(mesh('f', verts, faces), gloss('#12c7b4'), smooth=False)
        b = ob.modifiers.new('b', 'BEVEL')
        b.width, b.segments = 0.02, 3
    group((0, 0, math.radians(-14)), (-0.14, 0, -0.14), 0.96)
    look(2.5, 0.14)


def palette():
    n = 72
    out = []
    for i in range(n):
        a = 2 * math.pi * i / n
        r = 1.0 + 0.05 * math.cos(3 * a + 0.6)
        dent = 0.34 * math.exp(-((a - 5.35) / 0.32) ** 2)
        out.append((1.1 * (r - dent) * math.cos(a), 0.88 * (r - dent) * math.sin(a)))
    hole = [(0.36 + 0.15 * math.cos(-2 * math.pi * i / 24), -0.36 + 0.13 * math.sin(-2 * math.pi * i / 24)) for i in range(24)]
    shape(out, 0.24, material('#ffd9a0', rough=0.35, coat=0.8, emit=0.1), 0.07, holes=[hole])
    for x, z, c in ((-0.62, 0.14, '#ff4f93'), (-0.25, 0.47, '#2f9bff'), (0.24, 0.5, '#35c65a'), (0.66, 0.2, '#ffc21a'),
                    (-0.46, -0.32, '#9150ff')):
        ball((0.2, 0.13, 0.18), (x, -0.13, z), gloss(c, rough=0.1))
    # Brush.
    p = [Vector((-0.12, -0.42, -0.16)), Vector((0.5, -0.5, -0.72)), Vector((0.98, -0.55, -1.1))]
    tube(p, [0.07, 0.085, 0.05], gloss('#7a45e6'))
    d = (p[0] - p[1]).normalized()
    tube([p[0], p[0] + d * 0.16], 0.09, shiny_gold())
    tube([p[0] + d * 0.14, p[0] + d * 0.3, p[0] + d * 0.5], [0.09, 0.11, 0.015], gloss('#ff4f93'))
    group((math.radians(-6), 0, math.radians(10)), (0, 0, 0.1))
    look(2.6, 0.2)


def trophy():
    g = shiny_gold()
    cup = [(0.0, -0.12), (0.18, -0.1), (0.34, 0.0), (0.52, 0.2), (0.62, 0.48), (0.66, 0.82), (0.71, 0.9), (0.72, 0.95),
           (0.68, 0.98), (0.61, 0.95), (0.57, 0.8), (0.5, 0.45), (0.0, 0.2)]
    lathe(cup, g)
    lathe([(0.0, -0.5), (0.24, -0.5), (0.13, -0.4), (0.10, -0.25), (0.15, -0.14), (0.2, -0.08), (0, -0.05)], g)
    lathe([(0, -0.62), (0.4, -0.62), (0.43, -0.58), (0.4, -0.52), (0.26, -0.47), (0, -0.47)], g)
    rounded_box((1.02, 1.02, 0.42), 0.1, 0, gloss('#7a45e6'), seg=6, loc=(0, 0, -0.82))
    for s in (-1, 1):
        tube([(s * 0.6, 0, 0.74), (s * 0.92, 0, 0.78), (s * 1.0, 0, 0.5), (s * 0.78, 0, 0.18), (s * 0.44, 0, 0.1)],
             [0.07, 0.085, 0.09, 0.085, 0.07], g)
    lump([(round_poly(star_points(0.29), 0.06), 0.15)], material('#ffffff', rough=0.4, coat=0.3, emit=0.3), 0.02,
         (0, -0.6, 0.5), (math.pi / 2 - 0.16, 0, 0), grid=0.008)
    group((0, 0, math.radians(8)), (0, 0, 0.03))
    look(2.36, 0.16)


def gem():
    top, mid, low = [], [], []
    n = 8
    for i in range(n):
        a = 2 * math.pi * (i + 0.5) / n
        top.append((0.56 * math.cos(a), 0.4 * math.sin(a) * 1.0, 0.56))
        mid.append((1.0 * math.cos(a), 0.72 * math.sin(a), 0.2))
    verts = top + mid + [(0, 0, -0.95), (0, 0, 0.60)]
    faces = []
    for i in range(n):
        j = (i + 1) % n
        faces += [(i, j, 17), (i, n + i, n + j), (i, n + j, j), (n + i, 16, n + j)]
    ob = add(mesh('gem', verts, faces), None, smooth=False)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    for q in ('#7ff0ff', '#39c6ff', '#1a9cff', '#b7f8ff', '#5ad8ff'):
        ob.data.materials.append(gloss(q, rough=0.06, emit=0.22))
    rnd = [3, 1, 0, 2, 4, 1, 3, 0, 4, 2, 0, 1]
    for k, p in enumerate(ob.data.polygons):
        p.material_index = rnd[k % len(rnd)]
        p.use_smooth = False
    b = ob.modifiers.new('b', 'BEVEL')
    b.width, b.segments = 0.03, 2
    group((0, 0, math.radians(11)), (0, 0, 0.14))
    look(2.2, 0.22)


def lock():
    """Quiet on purpose: it marks what is still to come."""
    tube([(-0.42, 0, 0.0), (-0.42, 0, 0.45), (-0.3, 0, 0.8), (0, 0, 0.94), (0.3, 0, 0.8), (0.42, 0, 0.45), (0.42, 0, 0.0)],
         0.13, material('#d3cfe6', rough=0.5, coat=0.2, emit=0.12))
    rounded_box((1.5, 0.8, 1.16), 0.26, 0.04, gloss('#a59fc8'), loc=(0, 0, -0.36))
    dark = material('#6d669b', rough=0.5, coat=0.2, emit=0.05)
    ball((0.17, 0.08, 0.17), (0, -0.42, -0.24), dark)
    shape(round_poly([(-0.09, -0.24), (0.09, -0.24), (0.14, -0.68), (-0.14, -0.68)], 0.05), 0.1, dark, 0.03, (0, -0.43, 0))
    group((0, 0, math.radians(14)))
    look(2.3, 0.16)


def video():
    """Marks buttons that play an ad."""
    rounded_box((2.0, 0.55, 1.5), 0.36, 0.03, gloss('#7a2fe8'))
    rounded_box((1.72, 0.3, 1.22), 0.28, 0.02, gloss('#ffffff', emit=0.25), loc=(0, -0.2, 0))
    shape(round_poly([(-0.27, 0.42), (-0.27, -0.42), (0.46, 0)], 0.13), 0.3, gloss('#ff2f6e'), 0.08, (0, -0.42, 0))
    group((0, 0, math.radians(12)))
    look(2.2, 0.12)


def heart():
    n = 90
    pts = []
    for i in range(n):
        a = 2 * math.pi * i / n
        pts.append((16 * math.sin(a) ** 3 / 17.5,
                    (13 * math.cos(a) - 5 * math.cos(2 * a) - 2 * math.cos(3 * a) - math.cos(4 * a)) / 17.5 + 0.12))
    lump([(scaled(pts, k, 0.04 * (1 - k)), 0.42 + 0.5 * (1 - k)) for k in (1, 0.92, 0.84, 0.76, 0.68, 0.6, 0.52, 0.44, 0.36)],
         gloss('#ff5f86'), 0.1, grid=0.025)
    group((0, 0, math.radians(10)))
    look(2.2, 0.12)


def map_():
    paper = [gloss('#ffd98f', emit=0.0), gloss('#ffc061', emit=0.0)]
    w = 0.62
    for i in range(3):
        x0 = -0.93 + i * w
        y0, y1 = (0.12, -0.12) if i % 2 == 0 else (-0.12, 0.12)
        q = [(x0, y0, -0.72), (x0 + w, y1, -0.72), (x0 + w, y1, 0.62), (x0, y0, 0.62)]
        verts = q + [(a, b + 0.1, c) for a, b, c in q]
        faces = [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
        ob = add(mesh('p', verts, faces), paper[i % 2], smooth=False)
        b = ob.modifiers.new('b', 'BEVEL')
        b.width, b.segments = 0.03, 3
    for k, (x, z) in enumerate(((-0.72, -0.46), (-0.5, -0.34), (-0.3, -0.2), (-0.12, -0.32), (0.1, -0.4), (0.3, -0.26))):
        y = {0: 0.0, 1: -0.09, 2: -0.1, 3: -0.05, 4: 0.0, 5: -0.03}[k]
        ball((0.07, 0.05, 0.06), (x, y - 0.03, z), gloss('#ff8a1f'))
    pin = [(0, -0.64), (0.04, -0.60)]
    pin += [(0.43 * math.cos(a), 0.36 + 0.43 * math.sin(a)) for a in (math.radians(d) for d in range(-28, 91, 6))]
    lathe(pin, gloss('#ff2f55'), loc=(0.52, -0.42, 0.22))
    ball(0.17, (0.52, -0.80, 0.60), gloss('#ffffff', emit=0.3))
    group((0, 0, math.radians(-10)), (0, 0, -0.08), 1.08)
    look(2.4, 0.22)


ICONS = {f.__name__.strip('_'): f for f in (coin, star, star_empty, gift, wheel, target, palette, map_, trophy, gem, heart,
                                            lock, video)}


def icon(name, path, px, samples):
    reset(samples=samples, size=(px, px))
    tent()
    ICONS[name]()
    render(path)
