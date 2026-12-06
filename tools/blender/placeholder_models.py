"""Procedural placeholder buildings for render_sprite.py (stand-ins until the Gemini .glb models exist).

Units: 1 tile = 1 Blender unit. The N x N footprint is centred on the origin, x/y in [-N/2, N/2].
The camera sees the -y wall on the left of the screen and the +x wall on the right, so doors go on -y.
mat(name) returns a material whose base colour is the palette entry `<name>_1` (or `name` itself).
"""
import math

import bmesh
import bpy


def poly(mat, verts, faces):
    me = bpy.data.meshes.new("part")
    me.from_pydata(verts, [], faces)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)  # lets the helpers below ignore winding
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    ob = bpy.data.objects.new("part", me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def box(mat, cx, cy, z, sx, sy, sz, rot=0.0):
    c, s = math.cos(rot), math.sin(rot)
    corners = [(-sx / 2, -sy / 2), (sx / 2, -sy / 2), (sx / 2, sy / 2), (-sx / 2, sy / 2)]
    ring = [(cx + x * c - y * s, cy + x * s + y * c) for x, y in corners]
    v = [(x, y, z) for x, y in ring] + [(x, y, z + sz) for x, y in ring]
    f = [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    return poly(mat, v, f)


def frustum(mat, cx, cy, z, r0, r1, h, segs=12, rot=0.0):
    """Cylinder (r1 == r0), cone (r1 == 0), pyramid (segs=4, rot=pi/4)."""
    def ring(r, zz):
        return [(cx + r * math.cos(rot + 2 * math.pi * i / segs), cy + r * math.sin(rot + 2 * math.pi * i / segs), zz)
                for i in range(segs)]
    if r1 > 0:
        v = ring(r0, z) + ring(r1, z + h)
        f = [tuple(range(segs)), tuple(range(segs, 2 * segs))]
        f += [(i, (i + 1) % segs, segs + (i + 1) % segs, segs + i) for i in range(segs)]
    else:
        v = ring(r0, z) + [(cx, cy, z + h)]
        f = [tuple(range(segs))] + [(i, (i + 1) % segs, segs) for i in range(segs)]
    return poly(mat, v, f)


def gable(mat, cx, cy, z, sx, sy, h, along_x=True):
    """Triangular prism roof, ridge along x (or y)."""
    if not along_x:
        sx, sy = sy, sx
    pts = [(-sx / 2, -sy / 2, 0), (sx / 2, -sy / 2, 0), (sx / 2, sy / 2, 0), (-sx / 2, sy / 2, 0),
           (-sx / 2, 0, h), (sx / 2, 0, h)]
    if not along_x:
        pts = [(y, x, zz) for x, y, zz in pts]
    v = [(cx + x, cy + y, z + zz) for x, y, zz in pts]
    f = [(0, 1, 2, 3), (0, 1, 5, 4), (3, 2, 5, 4), (0, 3, 4), (1, 2, 5)]
    return poly(mat, v, f)


# Thatch is built in nested tiers, each with a darker band along its eave, so big roofs read as layered
# straw instead of one flat colour. RIM = band width (horizontal), OUT = how far the band floats above.
RIM, OUT = 0.07, 0.008


def thatch_cone(mat, rim, cx, cy, z, r, h, segs=14, rot=0.0, tiers=3, lip=0.035):
    """Tiered cone (or pyramid: segs=4, rot=pi/4)."""
    for t in range(tiers):
        f = t / tiers
        rt, zt, ht = r * (1 - f) + lip * (t > 0), z + h * f, h * (1 - f) + lip * t
        frustum(mat, cx, cy, zt, rt, 0.0, ht, segs, rot)
        frustum(rim, cx, cy, zt, rt + OUT, rt + OUT - RIM, RIM * ht / rt, segs, rot)


def thatch_gable(mat, rim, cx, cy, z, sx, sy, h, along_x=True, tiers=3, lip=0.03):
    for t in range(tiers):
        f = t / tiers
        st, zt, ht = sy * (1 - f) + 2 * lip * (t > 0), z + h * f, h * (1 - f) + lip * t
        gable(mat, cx, cy, zt, sx + 0.004 * t, st, ht, along_x)
        b = st / 2 + OUT
        for s in (-1, 1):  # one eave strip per roof slope
            pts = [(-sx / 2, s * b, 0), (sx / 2, s * b, 0), (sx / 2, s * (b - RIM), RIM * ht * 2 / st),
                   (-sx / 2, s * (b - RIM), RIM * ht * 2 / st)]
            if not along_x:
                pts = [(y, x, zz) for x, y, zz in pts]
            poly(rim, [(cx + x, cy + y, zt + zz) for x, y, zz in pts], [(0, 1, 2, 3)])


def hut(mat, z):
    frustum(mat("daub"), 0, 0, z, 0.30, 0.30, 0.34, segs=14)
    thatch_cone(mat("thatch"), mat("thatch_2"), 0, 0, z + 0.3, 0.38, 0.52)
    box(mat("timber_3"), -0.02, -0.29, z, 0.12, 0.04, 0.24)                # door
    for i, (x, y) in enumerate([(0.32, -0.3), (0.38, -0.2), (0.35, -0.36)]):  # woodpile
        box(mat("timber"), x, y, z, 0.16, 0.06, 0.06 + 0.03 * (i % 2), rot=0.3 * i)
    frustum(mat("stone"), -0.3, 0.32, z, 0.08, 0.08, 0.04, segs=8)          # fire ring


def house(mat, z):
    box(mat("brick"), 0, 0.04, z, 0.62, 0.48, 0.34)
    thatch_gable(mat("thatch"), mat("thatch_2"), 0, 0.04, z + 0.32, 0.78, 0.66, 0.34, tiers=2)
    box(mat("timber_3"), -0.06, -0.21, z, 0.12, 0.03, 0.22)                # door
    box(mat("timber"), -0.06, -0.215, z + 0.22, 0.2, 0.04, 0.04)            # lintel
    box(mat("timber_3"), 0.18, -0.205, z + 0.16, 0.08, 0.02, 0.07)          # window
    box(mat("timber_3"), 0.32, 0.12, z + 0.12, 0.02, 0.1, 0.08)             # side window
    frustum(mat("brick"), 0.3, -0.33, z, 0.06, 0.05, 0.12, segs=8)           # storage jar


def shrine(mat, z):
    frustum(mat("earth_2"), 0, 0, z, 0.42, 0.40, 0.02, segs=12)            # trodden ground
    z -= 0.03  # the parts below were placed for a 5 cm platform
    for i in range(7):                                                      # low stone ring
        a = 2 * math.pi * i / 7
        box(mat("stone"), 0.33 * math.cos(a), 0.33 * math.sin(a), z + 0.05, 0.11, 0.08, 0.14 + 0.05 * (i % 2), rot=a)
    for x in (-0.17, 0.17):                                                 # trilithon
        box(mat("stone"), x, 0.08, z + 0.05, 0.11, 0.12, 0.42)
    box(mat("stone"), 0, 0.08, z + 0.47, 0.5, 0.14, 0.09)
    box(mat("stone"), 0, -0.1, z + 0.05, 0.22, 0.12, 0.08)                  # altar
    frustum(mat("ochre_red"), 0, -0.1, z + 0.13, 0.04, 0.04, 0.03, segs=8)  # offering
    frustum(mat("gold"), 0.06, -0.1, z + 0.13, 0.025, 0.025, 0.03, segs=6)


def granary(mat, z):
    for x in (-0.55, 0.0, 0.55):
        for y in (-0.55, 0.0, 0.55):
            box(mat("stone"), x, y, z, 0.16, 0.16, 0.06)                    # pad stones keep out rats
            box(mat("timber"), x, y, z + 0.06, 0.09, 0.09, 0.28)
    box(mat("timber"), 0, 0, z + 0.34, 1.4, 1.4, 0.06)                     # floor
    box(mat("daub"), 0, 0, z + 0.4, 1.12, 1.12, 0.5)
    thatch_cone(mat("thatch"), mat("thatch_2"), 0, 0, z + 0.86, 0.8 * math.sqrt(2), 0.72, segs=4, rot=math.pi / 4)
    box(mat("timber_3"), -0.15, -0.585, z + 0.48, 0.24, 0.03, 0.28)         # hatch
    for i in range(4):                                                      # steps up to the hatch
        box(mat("timber"), -0.15, -0.78 + 0.05 * i, z, 0.3, 0.1, 0.1 + 0.08 * i)
    for x, y in [(0.6, -0.82), (0.78, -0.72), (0.82, -0.5)]:                  # grain sacks
        frustum(mat("thatch"), x, y, z, 0.09, 0.06, 0.14, segs=8)


def hall(mat, z):
    box(mat("timber"), 0, 0.2, z, 1.56, 0.84, 0.4)
    thatch_gable(mat("thatch"), mat("thatch_2"), 0, 0.2, z + 0.36, 1.76, 1.12, 0.66)
    box(mat("timber_3"), 0, -0.235, z, 0.18, 0.04, 0.28)                   # doorway
    for x in (-0.6, -0.3, 0.3, 0.6):                                        # wall posts
        box(mat("timber_2"), x, -0.235, z, 0.05, 0.04, 0.4)
    frustum(mat("timber"), -0.6, -0.7, z, 0.05, 0.05, 0.6, segs=8)          # totem pole
    frustum(mat("ochre_red"), -0.6, -0.7, z + 0.6, 0.08, 0.0, 0.1, segs=8)
    frustum(mat("stone"), 0.45, -0.62, z, 0.14, 0.14, 0.05, segs=10)          # hearth
    frustum(mat("ochre_red"), 0.45, -0.62, z + 0.05, 0.06, 0.0, 0.06, segs=6)


def bank_x(mat, cx, cy, z, sx, sy0, sy1, h):
    """Trapezoid prism along x: bottom width sy0, top width sy1 (an earth bank)."""
    v = [(cx - sx / 2, cy - sy0 / 2, z), (cx + sx / 2, cy - sy0 / 2, z), (cx + sx / 2, cy + sy0 / 2, z),
         (cx - sx / 2, cy + sy0 / 2, z), (cx - sx / 2, cy - sy1 / 2, z + h), (cx + sx / 2, cy - sy1 / 2, z + h),
         (cx + sx / 2, cy + sy1 / 2, z + h), (cx - sx / 2, cy + sy1 / 2, z + h)]
    return poly(mat, v, [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)])


def disc_y(mat, cx, cy, cz, r, w, segs=16):
    """Upright disc facing -y (a wheel or a rose window on the lit wall)."""
    def ring(yy):
        return [(cx + r * math.cos(2 * math.pi * i / segs), yy, cz + r * math.sin(2 * math.pi * i / segs)) for i in range(segs)]
    v = ring(cy - w / 2) + ring(cy + w / 2)
    f = [tuple(range(segs)), tuple(range(segs, 2 * segs))]
    f += [(i, (i + 1) % segs, segs + (i + 1) % segs, segs + i) for i in range(segs)]
    return poly(mat, v, f)


def blade_y(mat, cx, cy, cz, angle, r0, r1, w0, w1):
    """Flat quad in the x-z plane at depth cy, from radius r0 to r1 along `angle` (windmill sail)."""
    d, p = (math.cos(angle), math.sin(angle)), (-math.sin(angle), math.cos(angle))
    pts = [(r0, -w0 / 2), (r1, -w1 / 2), (r1, w1 / 2), (r0, w0 / 2)]
    v = [(cx + r * d[0] + o * p[0], cy, cz + r * d[1] + o * p[1]) for r, o in pts]
    return poly(mat, v, [(0, 1, 2, 3)])


def merlons(mat, x0, y0, x1, y1, z, step=0.16, size=0.07, h=0.08):
    """Battlements along the top of a wall from (x0, y0) to (x1, y1)."""
    n = max(1, int(math.hypot(x1 - x0, y1 - y0) / step))
    for i in range(n + 1):
        t = i / n
        box(mat, x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, z, size, size, h)


def herbalist(mat, z):
    box(mat("daub"), 0.1, 0.12, z, 0.5, 0.42, 0.3)
    thatch_gable(mat("thatch"), mat("thatch_2"), 0.1, 0.12, z + 0.28, 0.64, 0.6, 0.3, tiers=2)
    box(mat("timber_3"), 0.02, -0.095, z, 0.1, 0.03, 0.2)                 # door
    box(mat("timber_3"), 0.24, -0.095, z + 0.13, 0.08, 0.02, 0.07)        # window
    for i, x in enumerate((-0.38, -0.23, -0.08)):                          # herb beds
        box(mat("earth_2"), x, -0.32, z, 0.12, 0.3, 0.03)
        for j, y in enumerate((-0.42, -0.32, -0.22)):
            frustum(mat("grass" if i == 1 else "leaf"), x, y, z + 0.03, 0.05, 0.015, 0.06 + 0.03 * ((i + j) % 2), segs=6)
    for x in (0.27, 0.45):                                                 # drying rack with bundles
        box(mat("timber"), x, -0.32, z, 0.03, 0.03, 0.28)
    box(mat("timber"), 0.36, -0.32, z + 0.26, 0.24, 0.025, 0.025)
    for x, c in ((0.3, "leaf"), (0.36, "ochre_red"), (0.42, "thatch")):
        box(mat(c), x, -0.32, z + 0.15, 0.04, 0.04, 0.11)


def levee(mat, z):
    bank_x(mat("earth"), 0, 0.06, z, 1.0, 0.84, 0.32, 0.22)
    bank_x(mat("grass"), 0, 0.06, z + 0.22, 1.0, 0.32, 0.26, 0.02)
    for i in range(6):                                                     # stone facing at the foot
        box(mat("stone"), -0.42 + 0.168 * i, -0.33, z, 0.15, 0.1, 0.06 + 0.03 * (i % 2))
    for x in (-0.36, -0.06, 0.24):                                         # stakes along the crest
        box(mat("timber"), x, -0.08, z + 0.2, 0.03, 0.03, 0.12)


def watermill(mat, z):
    box(mat("stone"), 0.05, 0.16, z, 0.62, 0.54, 0.18)
    box(mat("daub"), 0.05, 0.16, z + 0.18, 0.6, 0.52, 0.22)
    thatch_gable(mat("thatch"), mat("thatch_2"), 0.05, 0.16, z + 0.38, 0.72, 0.68, 0.3, tiers=2)
    box(mat("timber_3"), 0.28, -0.115, z, 0.1, 0.03, 0.2)                  # door
    box(mat("water"), 0.0, -0.37, z, 0.95, 0.22, 0.02)                     # mill race
    cx, cy, cz, r = -0.08, -0.37, z + 0.27, 0.25                           # the wheel, facing the viewer
    disc_y(mat("timber_2"), cx, cy, cz, r, 0.05)
    for i in range(10):                                                    # paddles
        a = 2 * math.pi * i / 10
        box(mat("timber"), cx + r * math.cos(a), cy, cz + r * math.sin(a) - 0.03, 0.06, 0.11, 0.06)
    disc_y(mat("timber_3"), cx, cy - 0.04, cz, 0.06, 0.05, segs=8)        # hub


def windmill(mat, z):
    frustum(mat("earth_2"), 0, 0, z, 0.44, 0.38, 0.05, segs=12)            # mound
    frustum(mat("daub"), 0, 0.04, z + 0.05, 0.27, 0.19, 0.78, segs=12)     # tower
    thatch_cone(mat("thatch"), mat("thatch_2"), 0, 0.04, z + 0.8, 0.25, 0.3, tiers=2)
    box(mat("timber_3"), 0.0, -0.23, z + 0.05, 0.1, 0.04, 0.2)             # door
    hub = (0.0, -0.24, z + 0.82)
    for k in range(4):                                                     # four sails, timber spar + cloth
        a = math.pi / 4 + k * math.pi / 2
        blade_y(mat("timber_2"), hub[0], hub[1], hub[2], a, 0.0, 0.6, 0.03, 0.03)
        blade_y(mat("bone_white"), hub[0], hub[1] - 0.005, hub[2], a + 0.11, 0.12, 0.6, 0.1, 0.13)
    disc_y(mat("timber_3"), hub[0], hub[1] - 0.01, hub[2], 0.045, 0.04, segs=8)


def monastery(mat, z):
    box(mat("stone"), -0.15, 0.45, z, 1.4, 0.56, 0.6)                      # church
    gable(mat("brick"), -0.15, 0.45, z + 0.58, 1.5, 0.72, 0.36)
    box(mat("timber_3"), -0.25, 0.155, z, 0.16, 0.03, 0.28)               # church door
    for x in (-0.65, 0.05, 0.35):
        box(mat("timber_3"), x, 0.16, z + 0.3, 0.06, 0.02, 0.16)            # windows
    box(mat("stone"), 0.72, 0.45, z, 0.36, 0.36, 1.1)                      # bell tower
    frustum(mat("brick"), 0.72, 0.45, z + 1.1, 0.27, 0.0, 0.36, segs=4, rot=math.pi / 4)
    box(mat("timber_3"), 0.72, 0.265, z + 0.82, 0.1, 0.02, 0.16)           # belfry
    box(mat("gold"), 0.72, 0.45, z + 1.44, 0.03, 0.03, 0.18)               # cross
    box(mat("gold"), 0.72, 0.45, z + 1.54, 0.12, 0.03, 0.03)
    box(mat("daub"), -0.7, -0.38, z, 0.5, 1.0, 0.4)                        # dormitory range
    gable(mat("brick"), -0.7, -0.38, z + 0.38, 0.58, 1.08, 0.26, along_x=False)
    box(mat("timber_3"), -0.445, -0.6, z, 0.03, 0.12, 0.2)
    box(mat("grass"), 0.2, -0.46, z, 0.9, 0.8, 0.02)                       # cloister garden
    box(mat("stone"), 0.2, -0.88, z, 0.94, 0.06, 0.14)                     # its low walls
    box(mat("stone"), 0.65, -0.46, z, 0.06, 0.86, 0.14)
    for x in (0.0, 0.2, 0.4):
        box(mat("leaf"), x, -0.46, z + 0.02, 0.1, 0.5, 0.05)               # beds
    frustum(mat("stone"), -0.1, -0.75, z, 0.07, 0.07, 0.1, segs=8)         # well


def university(mat, z):
    box(mat("stone"), -0.1, 0.5, z, 1.5, 0.6, 0.62)                        # the great hall
    gable(mat("brick"), -0.1, 0.5, z + 0.6, 1.6, 0.76, 0.4)
    for x in (-0.55, -0.25, 0.05, 0.35):
        box(mat("timber_3"), x, 0.19, z + 0.18, 0.08, 0.02, 0.32)          # tall windows
        box(mat("stone"), x + 0.15, 0.17, z, 0.07, 0.06, 0.5)              # buttresses
    box(mat("daub"), 0.7, -0.26, z, 0.5, 0.9, 0.45)                        # east range
    gable(mat("brick"), 0.7, -0.26, z + 0.43, 0.6, 0.98, 0.3, along_x=False)
    for y in (-0.55, -0.25, 0.05):
        box(mat("timber_3"), 0.445, y, z + 0.18, 0.02, 0.08, 0.12)
    box(mat("stone"), -0.62, -0.55, z, 0.42, 0.42, 1.05)                   # gate tower
    merlons(mat("stone"), -0.8, -0.73, -0.44, -0.73, z + 1.05)
    merlons(mat("stone"), -0.44, -0.73, -0.44, -0.37, z + 1.05)
    frustum(mat("brick"), -0.62, -0.55, z + 1.05, 0.2, 0.0, 0.45, segs=4, rot=math.pi / 4)
    box(mat("gold"), -0.62, -0.55, z + 1.5, 0.03, 0.03, 0.1)
    box(mat("timber_3"), -0.62, -0.775, z, 0.16, 0.03, 0.3)               # gate
    box(mat("timber_3"), -0.62, -0.775, z + 0.6, 0.08, 0.02, 0.12)
    box(mat("grass"), -0.02, -0.3, z, 0.75, 0.8, 0.02)                     # the court
    frustum(mat("timber"), 0.02, -0.32, z, 0.03, 0.03, 0.2, segs=6)        # a tree
    thatch_cone(mat("leaf"), mat("leaf_2"), 0.02, -0.32, z + 0.14, 0.2, 0.36, tiers=2)


def forum(mat, z):
    box(mat("stone"), 0, 0, z, 2.9, 2.9, 0.03)                             # paving
    z += 0.03
    box(mat("stone"), 0.55, 0.78, z, 1.0, 1.3, 0.18)                       # temple podium
    box(mat("bone_white"), 0.55, 0.98, z + 0.18, 0.72, 0.86, 0.55)         # cella
    gable(mat("brick"), 0.55, 0.85, z + 0.73, 0.98, 1.24, 0.3, along_x=False)
    for x in (0.15, 0.35, 0.55, 0.75, 0.95):                               # portico columns
        frustum(mat("bone_white"), x, 0.3, z + 0.18, 0.045, 0.045, 0.55, segs=8)
    for i in range(3):                                                     # temple steps
        box(mat("stone"), 0.55, 0.12 + 0.06 * i, z, 1.0, 0.08, 0.06 * (i + 1))
    box(mat("bone_white"), -0.62, 1.05, z, 1.5, 0.66, 0.5)                 # basilica
    gable(mat("brick"), -0.62, 1.05, z + 0.48, 1.6, 0.8, 0.3)
    for x in (-1.15, -0.85, -0.55, -0.25):
        box(mat("timber_3"), x, 0.715, z + 0.15, 0.08, 0.02, 0.2)
    box(mat("daub"), -1.38, -0.3, z, 0.1, 1.9, 0.5)                        # colonnade, west side
    box(mat("brick"), -1.2, -0.3, z + 0.5, 0.46, 2.0, 0.06)
    for k in range(7):
        frustum(mat("bone_white"), -1.0, -1.2 + 0.3 * k, z, 0.04, 0.04, 0.5, segs=8)
    box(mat("stone"), 0.0, -0.45, z, 0.22, 0.22, 0.22)                     # statue on a plinth
    frustum(mat("gold"), 0.0, -0.45, z + 0.22, 0.05, 0.03, 0.24, segs=8)
    for x, y in ((0.55, -1.05), (0.95, -0.7), (1.15, -1.15)):              # market stalls
        box(mat("timber"), x, y, z, 0.22, 0.16, 0.14)
        gable(mat("ochre_red"), x, y, z + 0.14, 0.28, 0.24, 0.08)


def castle(mat, z):
    e, t, h = 1.22, 0.14, 0.5
    for cx, cy, sx, sy in ((0, e, 2 * e, t), (-e, 0, t, 2 * e), (e, 0, t, 2 * e), (0, -e, 2 * e, t)):
        box(mat("stone"), cx, cy, z, sx, sy, h)                            # curtain walls
    merlons(mat("stone"), -e, -e - 0.04, e, -e - 0.04, z + h)
    merlons(mat("stone"), e + 0.04, -e, e + 0.04, e, z + h)
    merlons(mat("stone"), -e, e, e, e, z + h)
    merlons(mat("stone"), -e, -e, -e, e, z + h)
    for cx in (-e, e):                                                     # corner towers
        for cy in (-e, e):
            frustum(mat("stone"), cx, cy, z, 0.24, 0.24, 0.78, segs=12)
            frustum(mat("brick"), cx, cy, z + 0.78, 0.26, 0.0, 0.36, segs=12)
    for x in (-0.24, 0.24):                                                # gatehouse
        box(mat("stone"), x, -e, z, 0.28, 0.36, 0.72)
        merlons(mat("stone"), x - 0.1, -e - 0.16, x + 0.1, -e - 0.16, z + 0.72, step=0.1)
    box(mat("stone"), 0, -e, z + 0.4, 0.3, 0.3, 0.2)
    box(mat("timber_3"), 0, -e - 0.08, z, 0.2, 0.04, 0.32)                 # gate
    box(mat("stone"), 0.15, 0.28, z, 0.9, 0.9, 1.3)                        # keep
    merlons(mat("stone"), -0.27, -0.14, 0.57, -0.14, z + 1.3)
    merlons(mat("stone"), 0.57, -0.14, 0.57, 0.7, z + 1.3)
    merlons(mat("stone"), -0.27, 0.7, 0.57, 0.7, z + 1.3)
    merlons(mat("stone"), -0.27, -0.14, -0.27, 0.7, z + 1.3)
    for x in (-0.05, 0.35):
        box(mat("timber_3"), x, -0.175, z + 0.75, 0.07, 0.02, 0.14)        # windows
    box(mat("timber_3"), 0.15, -0.175, z, 0.14, 0.02, 0.24)               # keep door
    frustum(mat("timber_2"), 0.45, 0.55, z + 1.3, 0.02, 0.02, 0.4, segs=6)  # banner
    box(mat("ochre_red"), 0.54, 0.55, z + 1.55, 0.18, 0.02, 0.13)
    box(mat("timber"), -0.62, -0.5, z, 0.55, 0.38, 0.28)                    # stables in the bailey
    thatch_gable(mat("thatch"), mat("thatch_2"), -0.62, -0.5, z + 0.26, 0.66, 0.5, 0.22, tiers=2)


def cathedral(mat, z):
    box(mat("daub"), 0, 0.2, z, 0.8, 2.2, 0.95)                            # nave
    gable(mat("stone"), 0, 0.2, z + 0.93, 0.92, 2.24, 0.5, along_x=False)
    for x in (-0.55, 0.55):                                                # aisles and buttresses
        box(mat("daub"), x, 0.15, z, 0.3, 1.9, 0.5)
        gable(mat("stone"), x, 0.15, z + 0.48, 0.36, 1.94, 0.16, along_x=False)
        for k in range(5):
            box(mat("daub"), x * 1.35, -0.6 + 0.36 * k, z, 0.08, 0.1, 0.6)
    box(mat("daub"), 0, 0.85, z, 2.3, 0.6, 0.95)                           # transept
    gable(mat("stone"), 0, 0.85, z + 0.93, 2.36, 0.72, 0.5)
    for x in (-0.8, 0.8):
        box(mat("water_2"), x, 0.545, z + 0.4, 0.1, 0.02, 0.34)            # transept windows
    frustum(mat("daub"), 0, 1.3, z, 0.4, 0.4, 0.95, segs=12)               # apse
    frustum(mat("stone"), 0, 1.3, z + 0.95, 0.44, 0.0, 0.4, segs=12)
    frustum(mat("stone"), 0, 0.85, z + 1.38, 0.17, 0.0, 0.95, segs=8)      # crossing spire
    box(mat("gold"), 0, 0.85, z + 2.3, 0.03, 0.03, 0.16)
    box(mat("gold"), 0, 0.85, z + 2.39, 0.11, 0.03, 0.03)
    for x in (-0.4, 0.4):                                                  # west towers
        box(mat("daub"), x, -1.05, z, 0.42, 0.42, 1.55)
        frustum(mat("stone"), x, -1.05, z + 1.55, 0.29, 0.0, 0.8, segs=8, rot=math.pi / 8)
        for dx in (-0.17, 0.17):
            frustum(mat("daub"), x + dx, -1.22, z + 1.55, 0.04, 0.0, 0.18, segs=4)  # pinnacles
        box(mat("water_2"), x, -1.265, z + 0.95, 0.08, 0.02, 0.26)          # lancets
    box(mat("daub"), 0, -1.05, z, 0.4, 0.38, 1.1)                          # west front
    gable(mat("daub"), 0, -1.05, z + 1.1, 0.4, 0.38, 0.22, along_x=False)
    box(mat("timber_3"), 0, -1.245, z, 0.18, 0.02, 0.36)                   # portal
    box(mat("ochre_red_2"), 0, -1.25, z + 0.36, 0.22, 0.02, 0.05)
    disc_y(mat("water"), 0, -1.25, z + 0.75, 0.12, 0.02)                   # rose window
    disc_y(mat("gold"), 0, -1.265, z + 0.75, 0.04, 0.02, segs=8)


MODELS = {"hut": hut, "house": house, "shrine": shrine, "granary": granary, "hall": hall,
          "herbalist": herbalist, "levee": levee, "watermill": watermill, "windmill": windmill,
          "monastery": monastery, "university": university, "forum": forum, "castle": castle, "cathedral": cathedral}


def build(model_id, mat, z):
    if model_id not in MODELS:
        raise SystemExit(f"unknown placeholder '{model_id}', have: {', '.join(MODELS)}")
    MODELS[model_id](mat, z)
