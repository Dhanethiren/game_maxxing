"""A small photo studio in Blender: camera, lights, materials and shapes that
every picture in the game is made with. Needs the `bpy` module (Blender as a
Python package):  pip install bpy pillow numpy
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector


def srgb(hex_color):
    """'#RRGGBB' as linear RGBA for Blender."""
    h = hex_color.lstrip('#')
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c] + [1.0]


def deep(hex_color, amount=1.0):
    """The colour as a painter would shade it: darker, richer and turned
    towards the next deeper hue (yellow to orange, green to teal ...), never
    towards grey or brown."""
    import colorsys
    h = hex_color.lstrip('#')
    r, g, b = (int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
    hue, sat, val = colorsys.rgb_to_hsv(r, g, b)
    d = hue * 360
    table = [(0, -14), (30, -17), (48, -19), (75, 10), (135, 20), (175, 17), (210, 17),
             (245, 8), (275, -6), (300, -10), (335, -15), (360, -14)]
    for (a, x), (c, y) in zip(table, table[1:]):
        if a <= d <= c:
            shift = x + (y - x) * (d - a) / (c - a)
            break
    rgb = colorsys.hsv_to_rgb(((d + shift * amount) % 360) / 360,
                              min(1, sat + 0.16 * amount), val * (1 - 0.13 * amount))
    return '#' + ''.join('%02x' % round(x * 255) for x in rgb)


def mix(a, b, t):
    """Mixes two '#RRGGBB' colours."""
    pa, pb = ([int(h.lstrip('#')[i:i + 2], 16) for i in (0, 2, 4)] for h in (a, b))
    return '#' + ''.join('%02x' % round(x + (y - x) * t) for x, y in zip(pa, pb))


def reset(samples=96, size=(512, 512), transparent=True, exposure=0.0, look='Standard'):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = 'CYCLES'
    s.cycles.device = 'CPU'
    s.cycles.samples = samples
    s.cycles.use_adaptive_sampling = True
    s.cycles.adaptive_threshold = 0.02
    s.cycles.use_denoising = True
    s.cycles.denoiser = 'OPENIMAGEDENOISE'
    s.cycles.max_bounces = 8
    s.cycles.caustics_reflective = False
    s.cycles.caustics_refractive = False
    s.render.film_transparent = transparent
    s.render.resolution_x, s.render.resolution_y = size
    s.render.resolution_percentage = 100
    s.render.image_settings.file_format = 'PNG'
    s.render.image_settings.color_mode = 'RGBA'
    s.render.image_settings.color_depth = '8'
    s.view_settings.view_transform = look
    s.view_settings.exposure = exposure
    s.world = bpy.data.worlds.new('w')
    return s


def world(top='#dfe6ff', bottom='#5a4a8a', strength=0.6):
    """Soft sky light from above, coloured bounce from below."""
    w = bpy.context.scene.world
    if w.node_tree is None:
        w.use_nodes = True
    n, l = w.node_tree.nodes, w.node_tree.links
    n.clear()
    out = n.new('ShaderNodeOutputWorld')
    bg = n.new('ShaderNodeBackground')
    bg.inputs['Strength'].default_value = strength
    ramp = n.new('ShaderNodeValToRGB')
    ramp.color_ramp.elements[0].color = srgb(bottom)
    ramp.color_ramp.elements[0].position = 0.35
    ramp.color_ramp.elements[1].color = srgb(top)
    ramp.color_ramp.elements[1].position = 0.75
    sep = n.new('ShaderNodeSeparateXYZ')
    tc = n.new('ShaderNodeTexCoord')
    m = n.new('ShaderNodeMapRange')
    m.inputs['From Min'].default_value = -1
    l.new(tc.outputs['Generated'], sep.inputs[0])
    l.new(sep.outputs['Z'], m.inputs['Value'])
    l.new(m.outputs['Result'], ramp.inputs['Fac'])
    l.new(ramp.outputs['Color'], bg.inputs['Color'])
    l.new(bg.outputs[0], out.inputs[0])


def light_tent(base_top='#cfc4ff', base_bottom='#ff9fd0', strength=0.55, boxes=()):
    """Light from all around with soft-edged light boxes, as in a photo tent.

    Each box is (direction, half width, half height, softness, colour, power).
    Their edges fade out, so reflections look like light, not like windows.
    """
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

    def dot(v):
        d = n.new('ShaderNodeVectorMath')
        d.operation = 'DOT_PRODUCT'
        d.inputs[1].default_value = v
        l.new(norm.outputs[0], d.inputs[0])
        return d.outputs['Value']

    def smooth(value, a, b, lo=0.0, hi=1.0):
        m = n.new('ShaderNodeMapRange')
        m.interpolation_type = 'SMOOTHSTEP'
        for key, x in (('From Min', a), ('From Max', b), ('To Min', lo), ('To Max', hi)):
            m.inputs[key].default_value = x
        l.new(value, m.inputs['Value'])
        return m.outputs['Result']

    def math_node(op, a, b=None):
        m = n.new('ShaderNodeMath')
        m.operation = op
        for i, x in enumerate((a, b)):
            if x is None:
                continue
            if isinstance(x, (int, float)):
                m.inputs[i].default_value = x
            else:
                l.new(x, m.inputs[i])
        return m.outputs[0]

    def background(color, power):
        b = n.new('ShaderNodeBackground')
        if isinstance(color, str):
            b.inputs['Color'].default_value = srgb(color)
        else:
            l.new(color, b.inputs['Color'])
        if isinstance(power, (int, float)):
            b.inputs['Strength'].default_value = power
        else:
            l.new(power, b.inputs['Strength'])
        return b.outputs[0]

    ramp = n.new('ShaderNodeMix')
    ramp.data_type = 'RGBA'
    ramp.inputs['A'].default_value = srgb(base_bottom)
    ramp.inputs['B'].default_value = srgb(base_top)
    l.new(smooth(dot((0, 0, 1)), -0.9, 0.9), ramp.inputs['Factor'])
    total = background(ramp.outputs['Result'], strength)
    for direction, hw, hh, soft, color, power in boxes:
        c = Vector(direction).normalized()
        right = c.cross(Vector((0, 0, 1)))
        right = right.normalized() if right.length > 0.01 else Vector((1, 0, 0))
        up = right.cross(c).normalized()
        u = math_node('ABSOLUTE', dot(right))
        v = math_node('ABSOLUTE', dot(up))
        mask = math_node(
            'MULTIPLY',
            math_node('MULTIPLY', smooth(u, hw, hw + soft, 1, 0), smooth(v, hh, hh + soft, 1, 0)),
            smooth(dot(c), 0.0, 0.05),
        )
        add_ = n.new('ShaderNodeAddShader')
        l.new(total, add_.inputs[0])
        l.new(background(color, math_node('MULTIPLY', mask, power)), add_.inputs[1])
        total = add_.outputs[0]
    l.new(total, out.inputs[0])


def camera(ortho=None, loc=(0, -10, 0), target=(0, 0, 0), lens=50, dof=None):
    cam = bpy.data.cameras.new('cam')
    ob = bpy.data.objects.new('cam', cam)
    bpy.context.collection.objects.link(ob)
    ob.location = loc
    ob.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    if ortho:
        cam.type = 'ORTHO'
        cam.ortho_scale = ortho
    else:
        cam.lens = lens
    if dof:
        cam.dof.use_dof = True
        cam.dof.focus_distance, cam.dof.aperture_fstop = dof
    bpy.context.scene.camera = ob
    return ob


def area(loc, target=(0, 0, 0), size=3, power=300, color='#ffffff', size_y=None, shadow=True):
    li = bpy.data.lights.new('area', 'AREA')
    li.energy = power
    li.color = srgb(color)[:3]
    li.shape = 'RECTANGLE' if size_y else 'SQUARE'
    li.size = size
    if size_y:
        li.size_y = size_y
    li.use_shadow = shadow
    ob = bpy.data.objects.new('area', li)
    ob.location = loc
    ob.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    bpy.context.collection.objects.link(ob)
    return ob


def sun(direction=(0.3, 0.5, -1), power=3, color='#fff2dd', angle=0.1):
    li = bpy.data.lights.new('sun', 'SUN')
    li.energy, li.angle = power, angle
    li.color = srgb(color)[:3]
    ob = bpy.data.objects.new('sun', li)
    ob.rotation_euler = Vector(direction).to_track_quat('-Z', 'Y').to_euler()
    bpy.context.collection.objects.link(ob)
    return ob


# ------------------------------------------------------------------ materials

def material(color, rough=0.35, metal=0.0, coat=0.0, coat_rough=0.05, sss=0.0,
             sss_scale=0.3, emit=0.0, emit_color=None, spec=0.5, bump=0.0,
             bump_scale=18.0, transmission=0.0, alpha=1.0, sheen=0.0, ior=1.5,
             fade=None):
    """fade = (colour at the bottom, z of the bottom, z where it ends)."""
    m = bpy.data.materials.new('m')
    if m.node_tree is None:
        m.use_nodes = True
    nt = m.node_tree
    b = next(x for x in nt.nodes if x.type == 'BSDF_PRINCIPLED')
    i = b.inputs
    col = srgb(color) if isinstance(color, str) else color
    i['Base Color'].default_value = col
    i['Roughness'].default_value = rough
    i['Metallic'].default_value = metal
    i['IOR'].default_value = ior
    i['Specular IOR Level'].default_value = spec
    i['Coat Weight'].default_value = coat
    i['Coat Roughness'].default_value = coat_rough
    i['Subsurface Weight'].default_value = sss
    i['Subsurface Radius'].default_value = [0.4 + c for c in col[:3]]
    i['Subsurface Scale'].default_value = sss_scale
    i['Transmission Weight'].default_value = transmission
    i['Sheen Weight'].default_value = sheen
    i['Alpha'].default_value = alpha
    if emit:
        i['Emission Color'].default_value = srgb(emit_color) if emit_color else col
        i['Emission Strength'].default_value = emit
    if fade:
        low, z0, z1 = fade
        geo = nt.nodes.new('ShaderNodeNewGeometry')
        xyz = nt.nodes.new('ShaderNodeSeparateXYZ')
        rng = nt.nodes.new('ShaderNodeMapRange')
        rng.interpolation_type = 'SMOOTHSTEP'
        rng.inputs['From Min'].default_value = z0
        rng.inputs['From Max'].default_value = z1
        blend = nt.nodes.new('ShaderNodeMix')
        blend.data_type = 'RGBA'
        blend.inputs['A'].default_value = srgb(low)
        blend.inputs['B'].default_value = col
        nt.links.new(geo.outputs['Position'], xyz.inputs[0])
        nt.links.new(xyz.outputs['Z'], rng.inputs['Value'])
        nt.links.new(rng.outputs['Result'], blend.inputs['Factor'])
        nt.links.new(blend.outputs['Result'], i['Base Color'])
        if emit and not emit_color:
            nt.links.new(blend.outputs['Result'], i['Emission Color'])
    if bump:
        noise = nt.nodes.new('ShaderNodeTexNoise')
        noise.inputs['Scale'].default_value = bump_scale
        noise.inputs['Detail'].default_value = 3
        bp = nt.nodes.new('ShaderNodeBump')
        bp.inputs['Strength'].default_value = bump
        bp.inputs['Distance'].default_value = 0.02
        nt.links.new(noise.outputs[0], bp.inputs['Height'])
        nt.links.new(bp.outputs[0], i['Normal'])
    return m


def gold(rough=0.18, color='#ffb21e'):
    return material(color, rough=rough, metal=1.0, coat=0.4)


# -------------------------------------------------------------------- shapes

def add(ob, mat=None, smooth=True):
    if ob.name not in bpy.context.collection.objects:
        bpy.context.collection.objects.link(ob)
    if mat:
        ob.data.materials.clear()
        ob.data.materials.append(mat)
    if smooth and ob.type == 'MESH':
        for p in ob.data.polygons:
            p.use_smooth = True
    return ob


def mesh(name, verts, faces):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], [tuple(f) for f in faces])
    me.update()
    return bpy.data.objects.new(name, me)


def rounded_box(size=(2, 1.2, 2), radius=0.42, puff=0.06, mat=None, seg=10, loc=(0, 0, 0)):
    """A box with big soft corners whose sides bulge slightly, like a toy."""
    import bmesh
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    bmesh.ops.bevel(bm, geom=bm.edges[:] + bm.verts[:], offset=radius, segments=seg,
                    profile=0.5, affect='EDGES', clamp_overlap=True)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    me = bpy.data.meshes.new('box')
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new('box', me)
    add(ob, mat)
    r = ob.modifiers.new('r', 'REMESH')
    r.mode = 'VOXEL'
    r.voxel_size = min(size) / 34
    r.use_smooth_shade = True
    sm = ob.modifiers.new('s', 'SMOOTH')
    sm.factor, sm.iterations = 0.5, 8
    if puff:
        c = ob.modifiers.new('c', 'CAST')
        c.factor = puff
        c.cast_type = 'SPHERE'
        c.size = max(size) * 0.62
        c.use_radius_as_size = False
    su = ob.modifiers.new('ss', 'SUBSURF')
    su.levels = su.render_levels = 1
    ob.location = loc
    return ob


def ball(r=(1, 1, 1), loc=(0, 0, 0), mat=None, seg=64, rot=(0, 0, 0)):
    import bmesh
    if isinstance(r, (int, float)):
        r = (r, r, r)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=seg // 2, radius=1)
    me = bpy.data.meshes.new('ball')
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new('ball', me)
    ob.scale, ob.location, ob.rotation_euler = r, loc, rot
    return add(ob, mat)


def tube(points, radius, mat=None, closed=False, res=24):
    """A round tube through [points]; radius may be one number or a list."""
    cu = bpy.data.curves.new('tube', 'CURVE')
    cu.dimensions = '3D'
    cu.bevel_depth = 1
    cu.bevel_resolution = 8
    cu.resolution_u = res
    cu.use_fill_caps = True
    sp = cu.splines.new('BEZIER')
    sp.bezier_points.add(len(points) - 1)
    for k, p in enumerate(points):
        bp = sp.bezier_points[k]
        bp.co = p
        bp.handle_left_type = bp.handle_right_type = 'AUTO'
        bp.radius = radius[k] if isinstance(radius, (list, tuple)) else radius
    sp.use_cyclic_u = closed
    ob = bpy.data.objects.new('tube', cu)
    bpy.context.collection.objects.link(ob)
    if mat:
        cu.materials.append(mat)
    return ob


def heightfield(width, height, res, shape, mat):
    """A relief facing the camera. shape(x, z) gets numpy grids and returns
    (depth towards the camera, colour array (..., 3) in 0..1 sRGB or None,
    mask of the part to keep)."""
    nx, nz = max(2, round(width * res)), max(2, round(height * res))
    x = np.linspace(-width / 2, width / 2, nx)
    z = np.linspace(-height / 2, height / 2, nz)
    gx, gz = np.meshgrid(x, z)
    d, color, keep = shape(gx, gz)
    verts = np.stack([gx, -d, gz], -1).reshape(-1, 3).astype(np.float32)
    i = np.arange(nx * nz).reshape(nz, nx)
    quads = np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 4)
    if keep is not None:
        k = keep.reshape(-1)
        quads = quads[k[quads].all(1)]
    me = bpy.data.meshes.new('relief')
    me.vertices.add(len(verts))
    me.vertices.foreach_set('co', verts.reshape(-1))
    me.loops.add(quads.size)
    me.loops.foreach_set('vertex_index', quads.reshape(-1).astype(np.int32))
    me.polygons.add(len(quads))
    me.polygons.foreach_set('loop_start', np.arange(0, quads.size, 4, dtype=np.int32))
    me.polygons.foreach_set('use_smooth', np.ones(len(quads), dtype=bool))
    me.update(calc_edges=True)
    if color is not None:
        lin = np.where(color <= 0.04045, color / 12.92, ((color + 0.055) / 1.055) ** 2.4)
        rgba = np.concatenate([lin.reshape(-1, 3), np.ones((nx * nz, 1))], 1).astype(np.float32)
        at = me.color_attributes.new('Col', 'FLOAT_COLOR', 'POINT')
        at.data.foreach_set('color', rgba.reshape(-1))
        nt = mat.node_tree
        attr = nt.nodes.new('ShaderNodeVertexColor')
        attr.layer_name = 'Col'
        b = next(q for q in nt.nodes if q.type == 'BSDF_PRINCIPLED')
        nt.links.new(attr.outputs['Color'], b.inputs['Base Color'])
        if b.inputs['Emission Strength'].default_value:
            nt.links.new(attr.outputs['Color'], b.inputs['Emission Color'])
    ob = bpy.data.objects.new('relief', me)
    return add(ob, mat, smooth=False)


def box_distance(x, z, hw, hh, r):
    """Signed distance to a rounded rectangle (negative inside)."""
    qx, qz = np.abs(x) - hw + r, np.abs(z) - hh + r
    return np.hypot(np.maximum(qx, 0), np.maximum(qz, 0)) + np.minimum(np.maximum(qx, qz), 0) - r


def step(v, a, b):
    """0 below a, 1 above b, smooth in between."""
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def rgb(hex_color):
    h = hex_color.lstrip('#')
    return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])


def ring(hw, hh, r, radius, mat, y=0.0, n=16):
    """A round bar that follows a rounded rectangle."""
    pts = []
    for cx, cz, a0 in ((hw - r, hh - r, 0), (-hw + r, hh - r, 90), (-hw + r, -hh + r, 180), (hw - r, -hh + r, 270)):
        for k in range(n + 1):
            a = math.radians(a0 + 90 * k / n)
            pts.append((cx + r * math.cos(a), y, cz + r * math.sin(a)))
    cu = bpy.data.curves.new('ring', 'CURVE')
    cu.dimensions = '3D'
    cu.bevel_depth = radius
    cu.bevel_resolution = 8
    sp = cu.splines.new('POLY')
    sp.points.add(len(pts) - 1)
    for k, p in enumerate(pts):
        sp.points[k].co = (*p, 1)
        sp.points[k].radius = 1
    sp.use_cyclic_u = True
    cu.materials.append(mat)
    ob = bpy.data.objects.new('ring', cu)
    bpy.context.collection.objects.link(ob)
    return ob


def render(path, quality=None):
    """Renders to [path]; .webp files are written through Pillow."""
    from PIL import Image
    s = bpy.context.scene
    tmp = path if path.endswith('.png') else path + '.tmp.png'
    os.makedirs(os.path.dirname(path) or '.', exist_ok=True)
    s.render.filepath = tmp
    bpy.ops.render.render(write_still=True)
    if tmp != path:
        Image.open(tmp).save(path, quality=quality or 90, method=6, alpha_quality=95)
        os.remove(tmp)


def quiet():
    """Blender prints a line per tile; keep the console readable."""
    sys.stdout.flush()
    fd = os.dup(1)
    null = os.open(os.devnull, os.O_WRONLY)
    os.dup2(null, 1)
    return fd
