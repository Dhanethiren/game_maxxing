"""The Journey map: one long world of blocks seen from above, rendered in
strips of ten levels that fit together without a seam.

Units: the game draws the map in "dp"; 50 dp are one unit here. Levels are
ROW dp apart, and the road swings left and right by ROAD dp.
"""
import random

from studio import *
from world import block, cactus, crystal, flower, mushroom, palm, pine, rock, tree

ROW, WIDTH, SWING = 112, 640, 101  # keep in step with journey_screen.dart
LANDS, PER_LAND = 6, 10
TURN = 2 * math.pi * 9 / (LANDS * PER_LAND)  # nine bends in sixty levels
ELEV = math.radians(54)  # how steeply the camera looks down
UNIT = 50.0
STEP = ROW / UNIT / math.sin(ELEV)  # world distance between two levels


def road(t):
    """x of the road at level t."""
    return math.sin((t - 1) * TURN) * SWING / UNIT


# land: two ground colours, path colours, soil
GROUND = [
    ('#8bd66c', '#9fdf80', '#ffe2a8'),  # meadow
    ('#ffd58a', '#ffe0a4', '#fff3d2'),  # beach
    ('#5fc2a4', '#74cfb4', '#ffe3bd'),  # mushroom wood
    ('#ffa877', '#ffb98c', '#ffe6c0'),  # canyon
    ('#c9e0fb', '#dcebff', '#a9c3ee'),  # snow
    ('#8069d8', '#917ce4', '#d8caff'),  # stars
]


def land_at(t):
    return int(math.floor((t - 0.5) / PER_LAND)) % LANDS


def hill(x, t):
    """Height of the ground: flat along the road, rolling beside it."""
    away = min(1, max(0, (abs(x - road(t)) - 1.3) / 1.6))
    y = t * STEP
    return away * (0.32 + 0.34 * math.sin(x * 0.7 + 1.3) * math.cos(y * 0.36) + 0.14 * math.sin(y * 0.9 + x))


def prop(kind, x, y, z, rnd):
    if kind == 0:
        rnd.choice((lambda: tree(x, y, z, rnd.uniform(1.3, 1.7), leaf=rnd.choice(('#3fae4a', '#57c04a', '#2f9f5c')), rnd=rnd),
                    lambda: tree(x, y, z, rnd.uniform(1.2, 1.5), leaf='#ff9cc8', rnd=rnd),
                    lambda: flower(x, y, z, 0.8, rnd.choice(('#ff8fbc', '#ffffff', '#ffd257')))))()
    elif kind == 1:
        rnd.choice((lambda: palm(x, y, z, rnd.uniform(1.5, 1.9), rnd=rnd),
                    lambda: palm(x, y, z, rnd.uniform(1.4, 1.7), rnd=rnd),
                    lambda: rock(x, y, z, rnd.uniform(0.6, 0.9), '#b9c6d8', rnd=rnd)))()
    elif kind == 2:
        rnd.choice((lambda: mushroom(x, y, z, rnd.uniform(0.9, 1.4), rnd=rnd),
                    lambda: mushroom(x, y, z, rnd.uniform(0.7, 1.0), rnd=rnd),
                    lambda: tree(x, y, z, rnd.uniform(1.4, 1.8), leaf=rnd.choice(('#1f8f78', '#2aa287')), rnd=rnd)))()
    elif kind == 3:
        rnd.choice((lambda: cactus(x, y, z, rnd.uniform(1.2, 1.6), rnd=rnd),
                    lambda: rock(x, y, z, rnd.uniform(0.7, 1.1), '#d9674e', rnd=rnd),
                    lambda: cactus(x, y, z, rnd.uniform(1.0, 1.3), rnd=rnd)))()
    elif kind == 4:
        rnd.choice((lambda: pine(x, y, z, rnd.uniform(1.4, 1.9), '#3f9a86', rnd=rnd),
                    lambda: pine(x, y, z, rnd.uniform(1.3, 1.7), '#5fb3a4', rnd=rnd),
                    lambda: crystal(x, y, z, rnd.uniform(0.7, 0.9), '#9fdcff', rnd=rnd)))()
    else:
        rnd.choice((lambda: crystal(x, y, z, rnd.uniform(0.8, 1.1), rnd.choice(('#8fe0ff', '#ffa0e0', '#ffe07a')), rnd=rnd),
                    lambda: pine(x, y, z, rnd.uniform(1.3, 1.8), '#4a3bb4', rnd=rnd)))()


def props(rnd, k):
    """Places for land k: (x, level, height it may reach)."""
    out = []
    lo, hi = k * PER_LAND + 0.7, (k + 1) * PER_LAND + 0.3
    half = WIDTH / UNIT / 2
    for _ in range(900):
        if len(out) >= 34:
            break
        x, t = rnd.uniform(-half - 0.3, half + 0.3), rnd.uniform(lo, hi)
        # Whatever stands here covers the picture upwards: keep the road free.
        tall = 2.0 * math.cos(ELEV) / (ROW / UNIT)
        if any(abs(x - road(t + tall * i / 5 - 0.1)) < 1.62 for i in range(6)):
            continue
        if any((x - a) ** 2 + ((t - b) * STEP) ** 2 < 1.7 ** 2 for a, b in out):
            continue
        out.append((x, t))
    return out


def build(t0, t1):
    """Everything between two levels, plus a little more for the shadows."""
    lo, hi = t0 - 1.6, t1 + 1.6
    size, turn = 1.12, 0.5
    c, s = math.cos(turn), math.sin(turn)
    half = WIDTH / UNIT / 2 + 0.8
    # The ground grid is the same for every strip.
    y0, y1 = lo * STEP, hi * STEP
    corners = [(x * c + y * s, -x * s + y * c) for x in (-half, half) for y in (y0, y1)]
    i0, i1 = (int(f(q[0] for q in corners) / size) for f in (min, max))
    j0, j1 = (int(f(q[1] for q in corners) / size) for f in (min, max))
    for i in range(i0 - 1, i1 + 2):
        for j in range(j0 - 1, j1 + 2):
            x, y = (i * c - j * s) * size, (i * s + j * c) * size
            if abs(x) > half or not y0 <= y <= y1:
                continue
            t = y / STEP
            r = random.Random((i * 73856093) ^ (j * 19349663))
            land = land_at(t + (r.random() - 0.5) * 0.9 if t > 1 else t)  # blocks mingle at a border
            if t < 0.5:
                land = 0
            a, b, _ = GROUND[land]
            h = hill(x, t)
            block(x, y, h - 0.6, (size * 0.985, size * 0.985, 1.2), mix(a, b, r.random()), 'toy', r=0.12,
                  rot=(0, 0, turn), jitter=0.03, rnd=r)
    # The road: flat stones along the bends.
    k0, k1 = int(math.floor(lo * 5)), int(math.ceil(hi * 5))
    for k in range(k0, k1):
        t = k / 5 + 0.1
        dx, dy = (road(t + 0.05) - road(t - 0.05)), 0.1 * STEP
        r = random.Random(k)
        path = GROUND[land_at(t) if t > 0.5 else 0][2]
        length = math.hypot(road(t + 0.1) - road(t - 0.1), 0.2 * STEP)
        block(road(t), t * STEP, 0.035, (1.12, length * 0.97, 0.22), mix(path, '#ffffff', (k % 2) * 0.22), 'toy', r=0.24,
              rot=(0, 0, math.atan2(-dx, dy)), jitter=0.0, rnd=r)
    for k in range(-1, LANDS + 1):
        rnd = random.Random(400 + k % LANDS)
        for x, t in props(random.Random(90 + k % LANDS), k % LANDS):
            t += (k - k % LANDS) * PER_LAND
            q = random.Random(int(x * 1000) + int(t * 1000))
            if k == -1:  # below the first level: more meadow
                if lo <= t <= hi:
                    prop(0, x, t * STEP, hill(x, t) - 0.05, q)
            elif lo <= t <= hi:
                prop(k % LANDS, x, t * STEP, hill(x, t) - 0.05, q)


def lights():
    light_tent('#e9f1ff', '#cdbce6', 0.72, [((-0.3, -0.3, 1.0), 0.6, 0.4, 0.4, '#ffffff', 1.3)])
    sun((0.5, 0.42, -0.95), 2.3, '#fff1d8', angle=0.22)


def shoot(path, t0, t1, scale, samples):
    """Renders the levels t0..t1 at [scale] pixels per dp."""
    from world import fresh
    fresh()
    w, h = WIDTH, (t1 - t0) * ROW
    s = reset(samples=samples, size=(round(w * scale), round(h * scale)), transparent=False, exposure=-0.5)
    s.cycles.max_bounces = 5
    lights()
    build(t0, t1)
    mid = Vector((0, (t0 + t1) / 2 * STEP, 0))
    away = Vector((0, -math.cos(ELEV), math.sin(ELEV))) * 40
    cam = camera(ortho=max(w, h) / UNIT, loc=mid + away, target=mid)
    cam.data.clip_end = 200
    render(path, 84)


def strip(k, path, scale, samples):
    """Land k (0..5), or -1 for the ground below level 1."""
    if k < 0:
        shoot(path, -2.5, 0.5, scale, samples)
    else:
        shoot(path, k * PER_LAND + 0.5, (k + 1) * PER_LAND + 0.5, scale, samples)


def clouds(path, scale, samples):
    """A bank of clouds that hides the end of the road."""
    from world import cloud, fresh
    fresh()
    w, h = WIDTH, 200
    reset(samples=samples, size=(round(w * scale), round(h * scale)))
    lights()
    rnd = random.Random(5)
    for row in range(3):
        for i in range(-5, 6):
            cloud(i * 1.5 + 0.7 * (row % 2), row * 1.3, rnd.uniform(-0.2, 0.2), rnd.uniform(1.9, 2.4), '#ffffff', rnd=rnd)
    mid = Vector((0, 2.2, 0))
    away = Vector((0, -math.cos(ELEV), math.sin(ELEV))) * 40
    cam = camera(ortho=w / UNIT, loc=mid + away, target=mid)
    cam.data.clip_end = 200
    render(path, 88)
