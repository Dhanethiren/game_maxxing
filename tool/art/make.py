"""Renders every picture the game uses into assets/art/, and the parts of the
app icon and the store banner into tool/icon/.

    pip install bpy pillow numpy shapely  # Blender as a Python module
    python tool/art/make.py               # everything (about half an hour)
    python tool/art/make.py icons         # one group: icons, scenes, map, logo, appicon
    python tool/art/make.py scenes dawn   # one picture

All pictures are made by these scripts; nothing is taken from anywhere else.
"""
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..', '..', 'assets', 'art')
ICON = os.path.join(HERE, '..', 'icon')


def jobs():
    import appicon
    import icons
    import journey
    import logo
    import world
    for name in icons.ICONS:
        yield 'icons', name, lambda n=name: icons.icon(n, f'{OUT}/icon_{n}.webp', 256, 56)
    for name in world.SCENES:
        yield 'scenes', name, lambda n=name: world.scene(n, f'{OUT}/scene_{n}.webp', (864, 1872), 48)
        yield 'scenes', name, lambda n=name: world.scene(n, f'{OUT}/scene_{n}_wide.webp', (1600, 1000), 40, wide=True)
    for k in range(-1, journey.LANDS):
        yield 'map', str(k), lambda k=k: journey.strip(k, f'{OUT}/map_{"start" if k < 0 else k}.webp', 2.0, 32)
    yield 'logo', 'logo', lambda: logo.write(OUT)
    yield 'appicon', 'blocks', lambda: appicon.blocks(f'{ICON}/blocks.webp')
    yield 'appicon', 'banner', lambda: world.banner(f'{ICON}/banner.webp', (1400, 684), 40)
    yield 'map', 'clouds', lambda: journey.clouds(f'{OUT}/map_clouds.webp', 1.5, 48)


if __name__ == '__main__':
    from studio import quiet
    group = sys.argv[1] if len(sys.argv) > 1 else None
    only = sys.argv[2:] or None
    for kind, name, run in jobs():
        if (group and kind != group) or (only and name not in only):
            continue
        t = time.time()
        fd = quiet()
        run()
        os.dup2(fd, 1)
        os.close(fd)
        print(f'{kind} {name}: {time.time() - t:.0f} s', flush=True)
