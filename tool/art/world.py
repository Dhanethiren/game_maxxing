"""The worlds behind the game. Everything in them, from the hills to the
clouds and the sun, is built from the same soft rounded blocks."""
import random

from studio import *

_meshes = {}
_mats = {}
SOFT = 0.30  # how far every colour is moved towards white
_fog = None  # (colour, distance where it starts, distance where it ends, strength)


def fresh(fog=None):
    global _fog
    _meshes.clear()
    _mats.clear()
    _fog = fog


def _add_fog(nt):
    """Things far away fade into the sky."""
    color, near, far, strength = _fog
    out = next(q for q in nt.nodes if q.type == 'OUTPUT_MATERIAL')
    surface = out.inputs['Surface'].links[0].from_socket
    cam, rng = nt.nodes.new('ShaderNodeCameraData'), nt.nodes.new('ShaderNodeMapRange')
    rng.interpolation_type = 'SMOOTHSTEP'
    for key, x in (('From Min', near), ('From Max', far), ('To Min', 0.0), ('To Max', strength)):
        rng.inputs[key].default_value = x
    glow, blend = nt.nodes.new('ShaderNodeEmission'), nt.nodes.new('ShaderNodeMixShader')
    glow.inputs['Color'].default_value = srgb(color)
    nt.links.new(cam.outputs['View Distance'], rng.inputs['Value'])
    nt.links.new(rng.outputs['Result'], blend.inputs[0])
    nt.links.new(surface, blend.inputs[1])
    nt.links.new(glow.outputs[0], blend.inputs[2])
    nt.links.new(blend.outputs[0], out.inputs['Surface'])


def _cube(sx, sy, sz, r):
    """A box with round edges, cached by its (rounded) proportions."""
    import bmesh
    key = tuple(round(v, 2) for v in (sx, sy, sz, r))
    if key not in _meshes:
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1)
        for v in bm.verts:
            v.co = Vector((v.co.x * key[0], v.co.y * key[1], v.co.z * key[2]))
        bmesh.ops.bevel(bm, geom=bm.edges[:] + bm.verts[:], offset=min(key[3], min(key[:3]) * 0.49),
                        segments=4, profile=0.5, affect='EDGES', clamp_overlap=True)
        me = bpy.data.meshes.new('c')
        bm.to_mesh(me)
        bm.free()
        me.polygons.foreach_set('use_smooth', np.ones(len(me.polygons), dtype=bool))
        _meshes[key] = me
    return _meshes[key]


def paint(kind='toy'):
    """One material for all blocks of a kind; the colour is the object's."""
    if kind not in _mats:
        settings = {
            'toy': dict(rough=0.6, coat=0.12, coat_rough=0.3, spec=0.25, emit=0.05),
            'cloud': dict(rough=0.8, spec=0.1, sss=0.6, sss_scale=0.8, emit=0.22),
            'water': dict(rough=0.12, coat=1, coat_rough=0.05, spec=0.6),
            'glow': dict(rough=1, spec=0, emit=1.6),
            'moon': dict(rough=0.8, spec=0.1, emit=0.5),
            'sun': dict(rough=0.9, spec=0, emit=0.12),
            'gloss': dict(rough=0.2, coat=1, coat_rough=0.04, emit=0.12, spec=0.35),
        }[kind]
        m = material('#ffffff', **settings)
        nt = m.node_tree
        info = nt.nodes.new('ShaderNodeObjectInfo')
        b = next(q for q in nt.nodes if q.type == 'BSDF_PRINCIPLED')
        nt.links.new(info.outputs['Color'], b.inputs['Base Color'])
        if settings.get('emit'):
            nt.links.new(info.outputs['Color'], b.inputs['Emission Color'])
        if _fog and kind not in ('glow', 'moon', 'sun'):
            _add_fog(nt)
        _mats[kind] = m
    return _mats[kind]


def block(x, y, z, size, color, kind='toy', r=0.2, rot=(0, 0, 0), jitter=0.0, rnd=random):
    """A block with its middle at x, y, z. size: number or (x, y, z)."""
    if isinstance(size, (int, float)):
        size = (size,) * 3
    me = _cube(*size, r * min(size))
    ob = bpy.data.objects.new('b', me)
    ob.location = (x, y, z)
    ob.rotation_euler = rot
    if jitter:
        color = mix(color, '#ffffff' if rnd.random() < 0.5 else deep(color, 0.8), rnd.random() * jitter)
    ob.color = srgb(mix(color, '#ffffff', SOFT) if kind != 'glow' else color)
    if not me.materials:
        me.materials.append(None)
    ob.material_slots[0].link = 'OBJECT'
    ob.material_slots[0].material = paint(kind)
    bpy.context.collection.objects.link(ob)
    return ob


# -------------------------------------------------------------------- things

def tree(x, y, z, s, leaf='#4fbf3f', trunk='#9a6238', rnd=random):
    """Round-topped tree: a trunk and a stack of soft blocks."""
    a = rnd.uniform(-0.25, 0.25)
    block(x, y, z + s * 0.2, (s * 0.2, s * 0.2, s * 0.45), trunk, rot=(0, 0, a))
    block(x, y, z + s * 0.68, (s * 0.86, s * 0.86, s * 0.62), leaf, r=0.3, rot=(0, 0, a), jitter=0.12, rnd=rnd)
    block(x, y, z + s * 1.12, (s * 0.58, s * 0.58, s * 0.46), mix(leaf, '#ffffff', 0.12), r=0.32,
          rot=(0, 0, a + 0.3), jitter=0.1, rnd=rnd)


def pine(x, y, z, s, leaf='#2f9b6a', snow=False, trunk='#8a5a3c', rnd=random):
    a = rnd.uniform(-0.3, 0.3)
    block(x, y, z + s * 0.12, (s * 0.16, s * 0.16, s * 0.3), trunk, rot=(0, 0, a))
    for k, (w, h) in enumerate(((0.8, 0.36), (0.6, 0.72), (0.4, 1.06), (0.2, 1.36))):
        c = mix(leaf, '#ffffff', 0.05 * k)
        block(x, y, z + s * h, (s * w, s * w, s * 0.36), c, r=0.28, rot=(0, 0, a + 0.12 * k))
        if snow:
            block(x, y, z + s * (h + 0.15), (s * w * 0.86, s * w * 0.86, s * 0.12), '#ffffff', 'cloud',
                  r=0.4, rot=(0, 0, a + 0.12 * k))


def palm(x, y, z, s, rnd=random):
    lean = rnd.choice((-1, 1)) * 0.16
    top = None
    for k in range(6):
        t = k / 5
        top = (x + lean * s * t * t * 1.6, y, z + s * (0.1 + 0.2 * k))
        block(*top, s * (0.2 - 0.05 * t), mix('#b97a45', '#d89a5c', t), r=0.28)
    for k in range(7):
        a = k * 2 * math.pi / 7 + rnd.uniform(-0.2, 0.2)
        for j, (d, drop) in enumerate(((0.24, 0.10), (0.5, 0.05), (0.72, -0.12))):
            ob = block(top[0] + math.cos(a) * s * d, top[1] + math.sin(a) * s * d, top[2] + s * (0.12 + drop),
                       (s * 0.34, s * 0.2, s * 0.09), mix('#38b45a', '#7ddb5a', j / 3), r=0.45,
                       rot=(0, 0.2 + 0.45 * j, a))
    block(top[0] + 0.1 * s, top[1] - 0.12 * s, top[2] - 0.02 * s, s * 0.14, '#8a5330', r=0.4)


def cactus(x, y, z, s, color='#3fae6b', rnd=random):
    a = rnd.uniform(-0.4, 0.4)
    block(x, y, z + s * 0.5, (s * 0.34, s * 0.34, s * 1.05), color, r=0.42, rot=(0, 0, a))
    for side, h in ((-1, 0.5), (1, 0.68)):
        cx, cy = math.cos(a) * side, math.sin(a) * side
        block(x + cx * s * 0.26, y + cy * s * 0.26, z + s * h, (s * 0.3, s * 0.2, s * 0.2), color, r=0.45, rot=(0, 0, a))
        block(x + cx * s * 0.38, y + cy * s * 0.38, z + s * (h + 0.17), (s * 0.2, s * 0.2, s * 0.44), color, r=0.45,
              rot=(0, 0, a))
    block(x, y - 0.02 * s, z + s * 1.06, s * 0.15, '#ff6fa5', r=0.4, rot=(0, 0, a))


def mushroom(x, y, z, s, cap='#f0484f', rnd=random):
    a = rnd.uniform(-0.5, 0.5)
    block(x, y, z + s * 0.28, (s * 0.34, s * 0.34, s * 0.6), '#fff3df', r=0.4, rot=(0, 0, a))
    block(x, y, z + s * 0.72, (s * 1.0, s * 1.0, s * 0.46), cap, 'gloss', r=0.42, rot=(0, 0, a))
    for dx, dy, dz in ((0.22, -0.46, 0.72), (-0.24, -0.45, 0.8), (0.08, -0.12, 0.93), (-0.28, 0.1, 0.92), (0.3, 0.0, 0.9)):
        px, py = dx * math.cos(a) - dy * math.sin(a), dx * math.sin(a) + dy * math.cos(a)
        block(x + px * s, y + py * s, z + dz * s, (s * 0.17, s * 0.13, s * 0.15), '#ffffff', r=0.45, rot=(0, 0, a))


def rock(x, y, z, s, color='#a9b3c6', rnd=random):
    a = rnd.uniform(0, 1.5)
    block(x, y, z + s * 0.26, (s * 0.8, s * 0.66, s * 0.56), color, r=0.3, rot=(0.05, 0.08, a), jitter=0.12, rnd=rnd)
    block(x + s * 0.42, y - s * 0.16, z + s * 0.14, s * 0.34, color, r=0.3, rot=(0.1, 0, a + 0.7), jitter=0.12, rnd=rnd)


def flower(x, y, z, s, color='#ff6fa5'):
    block(x, y, z + s * 0.3, (s * 0.1, s * 0.1, s * 0.6), '#3fa348', r=0.4)
    for dx, dz in ((-1, 0), (1, 0), (0, 1), (0, -1)):
        block(x + dx * s * 0.2, y - 0.02 * s, z + s * (0.7 + dz * 0.2), s * 0.24, color, r=0.42)
    block(x, y - s * 0.08, z + s * 0.7, s * 0.2, '#ffd23c', r=0.42)


def crystal(x, y, z, s, color='#8fe6ff', rnd=random):
    for dx, h, w, t in ((0, 1.0, 0.34, 0.0), (0.26, 0.62, 0.26, 0.35), (-0.24, 0.7, 0.24, -0.3)):
        block(x + dx * s, y, z + s * h * 0.45, (s * w, s * w, s * h), color, 'gloss', r=0.24, rot=(0, t, rnd.uniform(0, 1)))


def cloud(x, y, z, s, color='#ffffff', rnd=random, depth=0.8):
    """Three to five soft blocks that have grown together."""
    parts = [(0, 0, 0.62), (-0.52, -0.1, 0.46), (0.5, -0.08, 0.5), (0.14, 0.26, 0.42), (-0.9, -0.17, 0.3), (0.9, -0.16, 0.32)]
    for dx, dz, w in parts:
        w *= rnd.uniform(0.92, 1.08)
        block(x + dx * s, y + rnd.uniform(-0.08, 0.08) * s, z + dz * s, (w * s, w * s * depth, w * s * 0.86), color,
              'cloud', r=0.36, rot=(0, 0, rnd.uniform(-0.12, 0.12)))


def island(x, y, z, s, grass='#6fd05a', soil='#b98a5e', deep_soil='#8d5f8f', what=tree, rnd=random):
    """A floating island: grass blocks on top, rock blocks that taper off."""
    layers = [(1.0, 0, grass, 0.34), (0.86, -0.32, soil, 0.34), (0.62, -0.62, mix(soil, deep_soil, 0.5), 0.34),
              (0.36, -0.94, deep_soil, 0.36), (0.16, -1.24, deep_soil, 0.3)]
    for w, dz, c, h in layers:
        n = 3 if w > 0.5 else (2 if w > 0.3 else 1)
        cell = 2 * w * s / n
        for i in range(n):
            for j in range(n):
                if n == 3 and i in (0, 2) and j in (0, 2) and w > 0.9 and rnd.random() < 0.35:
                    continue
                px, py = x - w * s + (i + 0.5) * cell, y - w * s + (j + 0.5) * cell
                block(px, py, z + dz * s + rnd.uniform(-0.05, 0.05) * s, (cell * 0.98, cell * 0.98, h * s * rnd.uniform(1, 1.2)),
                      c, r=0.24, jitter=0.14, rnd=rnd)
    top = z + 0.18 * s
    if what:
        what(x + 0.22 * s, y + 0.1 * s, top, s * 0.95, rnd=rnd)
    return top


def ground(xs, ys, height, size, color, kind='toy', r=0.14, jitter=0.05, thick=1.2, turn=0.5, rnd=random):
    """A landscape of columns, turned a little so it doesn't look ruled.
    height(x, y) gives the top (or None: no column), color(x, y, h) its colour."""
    cx, cy = (xs[0] + xs[1]) / 2, (ys[0] + ys[1]) / 2
    n = math.ceil(math.hypot(xs[1] - xs[0], ys[1] - ys[0]) / 2 / size)
    c, s = math.cos(turn), math.sin(turn)
    for i in range(-n, n + 1):
        for j in range(-n, n + 1):
            x, y = cx + (i * c - j * s) * size, cy + (i * s + j * c) * size
            if not (xs[0] <= x <= xs[1] and ys[0] <= y <= ys[1]):
                continue
            h = height(x, y)
            if h is None:
                continue
            block(x, y, h - thick * size / 2, (size * 0.985, size * 0.985, thick * size),
                  color(x, y, h) if callable(color) else color, kind, r=r, rot=(0, 0, turn), jitter=jitter, rnd=rnd)


def sky(top, bottom, glow_dir=None, glow='#fff6cf', power=1.0, light=1.0, horizon=0.0):
    """Backdrop gradient (seen by the camera) and soft light on the scene."""
    w = bpy.context.scene.world
    if w.node_tree is None:
        w.use_nodes = True
    n, l = w.node_tree.nodes, w.node_tree.links
    n.clear()
    out = n.new('ShaderNodeOutputWorld')
    tc = n.new('ShaderNodeTexCoord')
    norm = n.new('ShaderNodeVectorMath')
    norm.operation = 'NORMALIZE'
    l.new(tc.outputs['Generated'], norm.inputs[0])
    sep = n.new('ShaderNodeSeparateXYZ')
    l.new(norm.outputs[0], sep.inputs[0])
    m = n.new('ShaderNodeMapRange')
    m.interpolation_type = 'SMOOTHSTEP'
    m.inputs['From Min'].default_value = horizon - 0.25
    m.inputs['From Max'].default_value = horizon + 0.6
    l.new(sep.outputs['Z'], m.inputs['Value'])
    ramp = n.new('ShaderNodeMix')
    ramp.data_type = 'RGBA'
    ramp.inputs['A'].default_value = srgb(bottom)
    ramp.inputs['B'].default_value = srgb(top)
    l.new(m.outputs['Result'], ramp.inputs['Factor'])
    col = ramp.outputs['Result']
    if glow_dir:
        d = n.new('ShaderNodeVectorMath')
        d.operation = 'DOT_PRODUCT'
        d.inputs[1].default_value = Vector(glow_dir).normalized()
        l.new(norm.outputs[0], d.inputs[0])
        g = n.new('ShaderNodeMapRange')
        g.interpolation_type = 'SMOOTHSTEP'
        g.inputs['From Min'].default_value = 0.72
        g.inputs['From Max'].default_value = 1.0
        g.inputs['To Max'].default_value = power
        l.new(d.outputs['Value'], g.inputs['Value'])
        halo = n.new('ShaderNodeMix')
        halo.data_type = 'RGBA'
        halo.inputs['B'].default_value = srgb(glow)
        l.new(g.outputs['Result'], halo.inputs['Factor'])
        l.new(col, halo.inputs['A'])
        col = halo.outputs['Result']
    bg = n.new('ShaderNodeBackground')
    path = n.new('ShaderNodeLightPath')
    st = n.new('ShaderNodeMapRange')  # 1 for the camera, `light` for the scene
    st.inputs['To Min'].default_value = light
    st.inputs['To Max'].default_value = 1
    l.new(path.outputs['Is Camera Ray'], st.inputs['Value'])
    l.new(st.outputs['Result'], bg.inputs['Strength'])
    l.new(col, bg.inputs['Color'])
    l.new(bg.outputs[0], out.inputs[0])


# ------------------------------------------------------------------- scenes
# Calm on purpose: the middle stays free for the game, the interest sits at
# the edges and near the horizon.

def ramp(a, b, t):
    return mix(a, b, min(1, max(0, t)))


def dawn(rnd, wide, plain=False):
    sky('#b7a4ff', '#ffe3f1', (0.35, 1, 0.5), '#fff6dc', 0.7, light=1.2, horizon=0.0)
    sun((-0.5, 0.75, -0.62), 2.6, '#fff0d8', angle=0.2)
    if not plain:
        for x, y, z, s in ((-7.4, 26, 14.0, 3.4), (8.4, 28, 17.2, 2.8), (9.2, 26, 6.6, 3.0), (-9.6, 30, 5.2, 3.2)):
            cloud(x, y, z, s, rnd=rnd)
        island(-6.3, 20, 1.6, 1.9, grass='#8be07a', soil='#c9a3e8', deep_soil='#9a7fe0', rnd=rnd)
        island(7.0, 25, 3.4, 1.7, grass='#8be07a', soil='#c9a3e8', deep_soil='#9a7fe0', rnd=rnd)

    def h(x, y):
        return -7.4 + 0.05 * (y - 10) + 0.8 * math.sin(x * 0.4 + 0.6) * math.cos(y * 0.28) + 0.16 * abs(x)
    ground((-24, 24), (4, 44), h, 2.7, lambda x, y, z: ramp('#a48bf2', '#e6cffc', (y - 8) / 24), rnd=rnd)
    for x, y, s in ((-5.6, 13, 1.9), (5.9, 14, 2.1), (-8.0, 20, 2.4), (8.6, 21, 2.3), (-2.4, 27, 1.6), (3.4, 30, 1.7),
                    (-13, 24, 2.4), (13.5, 26, 2.4)):
        tree(x, y, h(x, y) - 0.1, s, leaf=rnd.choice(('#ff9ccb', '#ffb3d6', '#ffc4b8')), trunk='#8a62b0', rnd=rnd)


def ocean(rnd, wide):
    sky('#6fcbff', '#e9fbff', (-0.35, 1, 0.55), '#fffbe0', 0.8, light=1.2, horizon=0.0)
    sun((0.45, 0.75, -0.62), 2.8, '#fff4dc', angle=0.2)
    for x, y, z, s in ((7.6, 26, 15.0, 3.4), (-8.6, 28, 11.0, 3.0), (9.6, 30, 6.4, 2.8), (-9.0, 32, 3.6, 2.6)):
        cloud(x, y, z, s, rnd=rnd)

    def h(x, y):
        return -6.6 + 0.32 * math.sin(x * 0.55 + y * 0.35) + 0.2 * math.sin(y * 0.8 - x * 0.3)

    def c(x, y, z):
        foam = max(0, (z + 6.6 - 0.28) / 0.24)
        return ramp(ramp('#1c9be8', '#8fe3f7', (y - 6) / 26), '#ffffff', foam * 0.6)
    ground((-26, 26), (3, 50), h, 2.6, c, 'water', jitter=0.03, rnd=rnd)

    def sand(cx, cy, rad):
        def z(x, y):
            d = math.hypot(x - cx, (y - cy) * 1.1) / rad
            return None if d > 1 else -6.2 + 1.3 * math.cos(d * math.pi / 2) ** 0.8
        ground((cx - rad, cx + rad), (cy - rad, cy + rad), z, 1.05, lambda x, y, q: ramp('#ffd98a', '#fff0c4', q + 6), rnd=rnd)
        return z(cx, cy)
    t = sand(-5.8, 15, 3.4)
    palm(-5.4, 15, t - 0.1, 3.5, rnd=rnd)
    rock(-3.8, 13.4, t - 0.9, 0.9, '#c3cddb', rnd=rnd)
    t = sand(7.6, 24, 4.2)
    palm(6.7, 24, t - 0.1, 3.8, rnd=rnd)
    palm(8.6, 25, t - 0.1, 3.0, rnd=rnd)


def forest(rnd, wide):
    sky('#8fdcc0', '#fff8d8', (0.1, 1, 0.5), '#fffbe0', 0.8, light=1.15, horizon=0.0)
    sun((-0.4, 0.75, -0.65), 2.8, '#fff2cc', angle=0.2)
    for x, y, z, s in ((-7.4, 28, 14.0, 3.0), (8.0, 30, 11.6, 3.0)):
        cloud(x, y, z, s, rnd=rnd)

    def h(x, y):
        return -7.2 + 0.09 * (y - 8) + 0.7 * math.sin(x * 0.4 + 1) * math.cos(y * 0.25) + 0.24 * abs(x)
    ground((-26, 26), (4, 46), h, 2.6, lambda x, y, z: ramp('#63bd48', '#c8eda0', (y - 8) / 26), rnd=rnd)
    spots = [(-5.4, 13, 2.6), (5.6, 14, 2.8), (-8.2, 19, 3.2), (8.4, 20, 3.4), (-4.4, 25, 2.6), (5.0, 27, 2.8), (-10, 27, 3.4),
             (10.5, 28, 3.6), (0.6, 33, 2.6), (-14, 24, 3.4), (15, 25, 3.4)]
    for i, (x, y, s) in enumerate(spots):
        (pine if i % 3 == 2 else tree)(x, y, h(x, y) - 0.1, s, leaf=('#2fa368', '#4fbf3f', '#7ed04c')[i % 3], rnd=rnd)
    mushroom(-3.0, 10.4, h(-3.0, 10.4) - 0.1, 1.0, rnd=rnd)
    mushroom(3.5, 10.8, h(3.5, 10.8) - 0.1, 0.8, rnd=rnd)


def sunset(rnd, wide):
    sky('#ffb8a6', '#fff3d6', (0.0, 1, 0.12), '#fff6d2', 0.8, light=1.15, horizon=0.0)
    sun((-0.45, 0.7, -0.5), 2.8, '#ffdcae', angle=0.2)
    block(0, 44, -1.9, 8.8, '#ffb45c', 'sun', r=0.3, rot=(0, 0.12, 0))
    for x, y, z, s in ((-7.4, 28, 15.0, 3.2), (8.4, 30, 12.0, 3.0), (-9.8, 32, 7.6, 2.6)):
        cloud(x, y, z, s, '#fff0e8', rnd=rnd)

    def h(x, y):
        return -7.2 + 0.07 * (y - 8) + 0.9 * math.sin(x * 0.33 + 0.4) * math.cos(y * 0.22) + 0.2 * abs(x)
    ground((-26, 26), (4, 46), h, 2.7, lambda x, y, z: ramp('#f3957c', '#ffdcb0', (y - 8) / 26), rnd=rnd)
    for x, y, w, n in ((-9.0, 31, 3.0, 4), (9.4, 34, 3.6, 5)):
        for k in range(n):
            q = w * (1 - 0.13 * k)
            block(x, y, h(x, y) + 0.8 + 1.5 * k, (q * 1.3, q, 1.6), mix('#e0644f', '#f59a68', k / n), r=0.16,
                  rot=(0, 0, 0.2 + 0.1 * k), rnd=rnd)
    for x, y, s in ((-5.2, 13, 2.1), (5.7, 14.5, 2.5), (8.2, 21, 2.2), (-7.6, 21, 2.0)):
        cactus(x, y, h(x, y) - 0.1, s, rnd=rnd)
    rock(3.4, 11, h(3.4, 11) - 0.1, 0.9, '#d9705c', rnd=rnd)


def night(rnd, wide):
    sky('#1b1440', '#6b459c', (0.4, 1, 0.75), '#7d5cc0', 0.5, light=1.5, horizon=0.0)
    sun((-0.4, 0.75, -0.62), 1.5, '#b9b4ff', angle=0.2)
    area((-6, 4, 10), (0, 18, -4), size=8, power=700, color='#8d7bff')
    block(5.6, 40, 20.5, 4.0, '#fbe3b0', 'moon', r=0.3, rot=(0.12, 0.2, 0.32))
    for _ in range(90):
        x, z = rnd.uniform(-24, 24), rnd.uniform(-1, 32)
        block(x, 46, z, rnd.choice((0.10, 0.14, 0.2)), rnd.choice(('#fff3d0', '#ffffff', '#d9ccff')), 'glow', r=0.3,
              rot=(0, rnd.uniform(0, 1.5), 0))
    for x, y, z, s in ((-8.0, 30, 9.5, 3.0), (9.4, 32, 6.4, 2.8)):
        cloud(x, y, z, s, '#7a68c4', rnd=rnd)

    def h(x, y):
        return -7.2 + 0.07 * (y - 8) + 0.9 * math.sin(x * 0.36 + 2) * math.cos(y * 0.24) + 0.2 * abs(x)
    ground((-26, 26), (4, 46), h, 2.7, lambda x, y, z: ramp('#4b3798', '#8468cf', (y - 8) / 28), rnd=rnd)
    for x, y, s in ((-5.6, 13, 2.2), (5.9, 14, 2.5), (-8.2, 20, 2.8), (8.6, 21, 3.0), (3.6, 28, 2.2), (-3.4, 30, 2.2)):
        pine(x, y, h(x, y) - 0.1, s, '#5a49c0', rnd=rnd)
    crystal(-3.2, 10.8, h(-3.2, 10.8), 1.0, '#9adfff', rnd=rnd)
    crystal(3.9, 11.4, h(3.9, 11.4), 0.8, '#ffa6e0', rnd=rnd)


def sakura(rnd, wide):
    sky('#a9dcff', '#fff0f6', (0.1, 1, 0.5), '#ffffff', 0.8, light=1.2, horizon=0.0)
    sun((-0.45, 0.75, -0.62), 2.7, '#fff2e6', angle=0.2)
    for x, y, z, s in ((-7.6, 28, 15.0, 3.0), (8.6, 30, 12.4, 3.0)):
        cloud(x, y, z, s, rnd=rnd)
    for k in range(9):
        q = 13.0 * (1 - k / 9.6) ** 1.25
        snow = k >= 6
        block(0, 46, -4.6 + 1.5 * k, (q + 0.6, q + 0.6, 1.6), '#ffffff' if snow else mix('#a9b2ee', '#c9d0fb', k / 6), r=0.12,
              rot=(0, 0, 0.35), rnd=rnd)

    def h(x, y):
        return -7.2 + 0.06 * (y - 8) + 0.7 * math.sin(x * 0.38 + 0.4) * math.cos(y * 0.26) + 0.2 * abs(x)
    ground((-26, 26), (4, 46), h, 2.6, lambda x, y, z: ramp('#a5dc86', '#dff5cc', (y - 8) / 26), rnd=rnd)
    for x, y, s in ((-5.2, 13, 2.6), (5.6, 14, 2.9), (-8.2, 20, 3.2), (8.6, 21, 3.4), (-4.4, 27, 2.6), (5.2, 29, 2.8), (-14, 25, 3.2),
                    (14.5, 26, 3.2)):
        tree(x, y, h(x, y) - 0.1, s, leaf=rnd.choice(('#ff8fbc', '#ffa8cb', '#ff9cc6')), trunk='#8a5a4a', rnd=rnd)
    for _ in range(26):
        x, y, z = rnd.uniform(-7, 7), rnd.uniform(9, 22), rnd.uniform(-5, 14)
        block(x, y, z, (0.2, 0.2, 0.07), '#ffa3c8', r=0.4, rot=(rnd.uniform(0, 3), rnd.uniform(0, 3), rnd.uniform(0, 3)))


SCENES = {'dawn': dawn, 'ocean': ocean, 'forest': forest, 'sunset': sunset, 'night': night, 'sakura': sakura}


# scene: colour of the haze
HAZE = {'dawn': '#efe2fb', 'ocean': '#dff5ff', 'forest': '#eef7da', 'sunset': '#ffe9cf', 'night': '#5b4691', 'sakura': '#fdf0f7'}


def banner(path, size, samples):
    """The dawn land under an empty sky, with room for the logo."""
    fresh((HAZE['dawn'], 16, 62, 0.88))
    reset(samples=samples, size=size, transparent=False).cycles.max_bounces = 5
    dawn(random.Random(7), True, plain=True)
    camera(loc=(0, -14, 4.6), target=(0, 12, 5.0), lens=34)
    render(path, 98)


def scene(name, path, size, samples, wide=False):
    fresh((HAZE[name], 16, 62, 0.72 if name == 'sakura' else 0.88))
    s = reset(samples=samples, size=size, transparent=False)
    s.cycles.max_bounces = 5
    SCENES[name](random.Random(7), wide)
    if wide:
        camera(loc=(0, -14, 3.4), target=(0, 12, 2.6), lens=34)
    else:
        cam = camera(loc=(0, -12, 3.6), target=(0, 12, 3.2), lens=36)
        cam.data.sensor_fit = 'VERTICAL'
        cam.data.sensor_height = 36
    render(path)
