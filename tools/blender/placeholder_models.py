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


MODELS = {"hut": hut, "house": house, "shrine": shrine, "granary": granary, "hall": hall}


def build(model_id, mat, z):
    if model_id not in MODELS:
        raise SystemExit(f"unknown placeholder '{model_id}', have: {', '.join(MODELS)}")
    MODELS[model_id](mat, z)
