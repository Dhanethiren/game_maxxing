"""The app icon: a gold piece drops into the one gap it fits exactly."""
from logo import clay, lights
from studio import *

# Cells as (column, row), row 0 at the bottom: together they close a 3 x 3
# square without a gap.
PIECES = {
    'gold': ('#eab13f', [(0, 2), (1, 2), (2, 2), (1, 1)]),
    'blue': ('#5b97e8', [(0, 1), (0, 0), (1, 0)]),
    'pink': ('#e8718b', [(2, 1), (2, 0)]),
}
HOVER = 0.42  # how far the gold piece still has to go


def blocks(out, px=1024, samples=32):
    reset(samples, (px, px))
    for name, (color, cells) in PIECES.items():
        mat = clay(color)
        for col, row in cells:
            up = HOVER if name == 'gold' else 0
            rounded_box((1.0, 1.0, 1.0), 0.17, 0.0, mat, seg=8, loc=(col - 1, 0, row - 1 + up))
    # Light comes out of the gap.
    light = bpy.data.materials.new('light')
    light.use_nodes = True
    nodes, links = light.node_tree.nodes, light.node_tree.links
    nodes.clear()
    glow, end = nodes.new('ShaderNodeEmission'), nodes.new('ShaderNodeOutputMaterial')
    glow.inputs['Color'].default_value, glow.inputs['Strength'].default_value = srgb('#ffe7a0'), 2.6
    links.new(glow.outputs[0], end.inputs[0])
    rounded_box((0.96, 0.5, 0.96), 0.1, 0.0, light, seg=4, loc=(0, 0.1, 0.0))
    lights()
    middle = HOVER / 2
    camera(loc=(3.6, -10.5, 3.9), target=(0.04, 0, middle + 0.02), lens=100)
    render(out)


if __name__ == '__main__':
    blocks(sys.argv[1], *(int(v) for v in sys.argv[2:4]))
