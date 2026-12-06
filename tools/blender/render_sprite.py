"""Render one isometric pixel-art building sprite.

    blender -b -P tools/blender/render_sprite.py -- <model.glb | placeholder:<id>> <out.png> <footprint N>

Contract (see art/README.md): RGBA PNG, width 64*N, footprint diamond (64x32 per tile) with its bottom
vertex at (width/2, height-1) and its side vertices on the left/right image edges. Height is cropped to content.

Pipeline: toon-shaded EEVEE render at SS x final size -> snap every pixel to art/palette.gpl ->
downscale by majority vote per SSxSS block (crisper than nearest-neighbour: thin parts don't flicker
with sub-pixel sampling phase) -> snap the lot to the exact tile diamond -> 1 px outline on the
silhouette's edge pixels (inside, so the footprint stays exactly 64N wide) -> crop top -> PNG.
"""
import math
import os
import sys
import tempfile

import bpy
import numpy as np
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import placeholder_models  # noqa: E402

ART = os.path.normpath(os.path.join(HERE, "..", "..", "art"))
PALETTE_GPL = os.path.join(ART, "palette.gpl")

TILE_W, TILE_H = 64, 32
SS = 4            # supersampling factor
INSET = 0.06      # tiles; an imported .glb is scaled to fit N - 2*INSET so it sits inside the lot
PLINTH_H = 0.03   # thin earth lot under every building (receives cast shadows)
HEADROOM = 128    # px of canvas above the footprint before cropping
LIGHT_DIR = Vector((-0.32, -0.56, 0.77)).normalized()  # towards the sun: screen top-left
# (N.L threshold, brightness). Brightness is linear, so 0.72**2.2 shows as ~0.72 of the sRGB colour,
# matching the _1/_2/_3 ramps in palette.gpl.
BANDS = [(0.0, 0.5 ** 2.2), (0.12, 0.72 ** 2.2), (0.62, 1.0)]


def read_palette(path):
    names, cols = [], []
    for line in open(path, encoding="utf-8"):
        parts = line.split()
        if len(parts) >= 4 and all(p.isdigit() for p in parts[:3]):
            cols.append([int(p) for p in parts[:3]])
            names.append(parts[3])
    assert len(cols) >= 2 and "outline" in names, "palette.gpl needs colours and an 'outline' entry"
    return names, np.array(cols, np.float32)


def srgb_to_linear(c):
    c = np.asarray(c, np.float64) / 255.0
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def make_toon(mat, base=None):
    """Replace mat's shading with banded sun lighting * base colour (kept from its Principled BSDF)."""
    if bpy.app.version < (5, 0, 0):  # always on (and deprecated) from 5.0
        mat.use_nodes = True
    nt = mat.node_tree
    src, value = None, (0.8, 0.8, 0.8, 1.0)
    bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf:
        inp = bsdf.inputs["Base Color"]
        src = inp.links[0].from_socket if inp.is_linked else None
        value = tuple(inp.default_value)
    if base is not None:
        value = tuple(base) + (1.0,)
    for n in [n for n in nt.nodes if n.type == "OUTPUT_MATERIAL"]:
        nt.nodes.remove(n)
    diff = nt.nodes.new("ShaderNodeBsdfDiffuse")
    diff.inputs["Color"].default_value = (1, 1, 1, 1)
    s2r = nt.nodes.new("ShaderNodeShaderToRGB")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    cr = ramp.color_ramp
    cr.interpolation = "CONSTANT"
    while len(cr.elements) < len(BANDS):
        cr.elements.new(0.5)
    for el, (pos, b) in zip(cr.elements, BANDS):
        el.position, el.color = pos, (b, b, b, 1.0)
    mul = nt.nodes.new("ShaderNodeVectorMath")
    mul.operation = "MULTIPLY"
    mul.inputs[1].default_value = value[:3]
    emit = nt.nodes.new("ShaderNodeEmission")
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(diff.outputs[0], s2r.inputs[0])
    nt.links.new(s2r.outputs["Color"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], mul.inputs[0])
    if src is not None:
        nt.links.new(src, mul.inputs[1])
    nt.links.new(mul.outputs[0], emit.inputs["Color"])
    nt.links.new(emit.outputs[0], out.inputs["Surface"])
    return mat


def setup_scene(n, canvas_h):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    for engine in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):  # name differs between 4.x and 5.x
        try:
            sc.render.engine = engine
            break
        except TypeError:
            pass
    sc.eevee.taa_render_samples = 1   # no anti-aliasing: every pixel is one flat colour
    sc.render.filter_size = 0.0
    sc.render.resolution_x = TILE_W * n * SS
    sc.render.resolution_y = canvas_h * SS
    sc.render.resolution_percentage = 100
    sc.render.film_transparent = True
    sc.render.dither_intensity = 0.0
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "None"
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.render.image_settings.color_depth = "8"
    world = bpy.data.worlds.new("black")
    world.color = (0, 0, 0)
    sc.world = world

    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.sensor_fit = "HORIZONTAL"
    cam.data.ortho_scale = n * math.sqrt(2)           # footprint diagonal spans the image width
    cam.data.clip_end = 500
    cam.rotation_euler = (math.radians(60), 0, math.radians(45))  # 30 deg elevation -> exact 2:1 diamonds
    rot = cam.rotation_euler.to_matrix()
    up, fwd = rot @ Vector((0, 1, 0)), rot @ Vector((0, 0, -1))
    units_per_px = math.sqrt(2) / TILE_W
    # put the footprint centre TILE_H*n/2 px above the image bottom
    cam.location = up * ((canvas_h / 2 - TILE_H * n / 2) * units_per_px) - fwd * 100
    sc.camera = cam

    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sc.collection.objects.link(sun)
    sun.data.energy = math.pi  # makes Shader-to-RGB of a white diffuse surface read N.L
    sun.data.angle = 0.0  # hard shadows
    sun.rotation_euler = LIGHT_DIR.to_track_quat("Z", "Y").to_euler()
    return sc


def import_glb(path, n):
    bpy.ops.import_scene.gltf(filepath=path)
    for o in [o for o in bpy.context.scene.objects if o.type in {"CAMERA", "LIGHT"} and o.name not in {"cam", "sun"}]:
        bpy.data.objects.remove(o)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not meshes:
        raise SystemExit(f"{path}: no meshes")
    pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
    lo = Vector([min(p[i] for p in pts) for i in range(3)])
    hi = Vector([max(p[i] for p in pts) for i in range(3)])
    root = bpy.data.objects.new("glb_root", None)
    bpy.context.scene.collection.objects.link(root)
    for o in bpy.context.scene.objects:
        if o.parent is None and o.name not in {"cam", "sun", "glb_root"}:
            o.parent = root
    s = (n - 2 * INSET) / max(hi.x - lo.x, hi.y - lo.y)  # uniform scale: base fits the footprint
    root.scale = (s, s, s)
    root.location = (-(lo.x + hi.x) / 2 * s, -(lo.y + hi.y) / 2 * s, PLINTH_H - lo.z * s)
    for m in bpy.data.materials:
        make_toon(m)
    for o in meshes:  # glTF meshes without a material would render default grey
        if not o.data.materials:
            o.data.materials.append(make_toon(bpy.data.materials.new("default")))


def render_rgba(sc):
    tmp = os.path.join(tempfile.gettempdir(), f"civcity_sprite_{os.getpid()}.png")
    sc.render.filepath = tmp
    bpy.ops.render.render(write_still=True)
    img = bpy.data.images.load(tmp)
    w, h = img.size
    buf = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(buf)
    bpy.data.images.remove(img)
    os.remove(tmp)
    return buf.reshape(h, w, 4)[::-1]  # Blender stores bottom row first


def postprocess(rgba, pal):
    """Supersampled RGBA float -> final palette index image (0 = transparent, i+1 = pal[i])."""
    h4, w4 = rgba.shape[:2]
    rgb, opaque = rgba[..., :3] * 255.0, rgba[..., 3] > 0.5
    best = np.full((h4, w4), np.inf, np.float32)
    idx = np.zeros((h4, w4), np.int32)
    weights = np.array([2.0, 4.0, 3.0], np.float32)  # rough perceptual weighting
    for i, c in enumerate(pal):
        d = (((rgb - c) ** 2) * weights).sum(-1)
        closer = d < best
        best[closer], idx[closer] = d[closer], i + 1
    idx[~opaque] = 0
    h, w = h4 // SS, w4 // SS
    blocks = idx.reshape(h, SS, w, SS)
    counts = np.stack([(blocks == k).sum(axis=(1, 3)) for k in range(len(pal) + 1)])
    return counts.argmax(0)  # ties go to the lower index, i.e. transparent wins a 50/50 edge block


def finish(idx, n, fill, outline):
    """Snap the base to the standard tile diamond (rows 4, 8 .. 64N .. 8, 4 px wide), then outline the
    silhouette on its own edge pixels."""
    h, w = idx.shape
    y, x = np.mgrid[0:h, 0:w] + 0.5
    cy = h - TILE_H * n / 2
    inside = np.abs(x - w / 2) + 2 * np.abs(y - cy) <= TILE_W * n / 2 + 1
    idx[~inside & (y > cy)] = 0     # nothing may spill onto the tiles in front
    idx[inside & (idx == 0)] = fill
    pad = np.pad(idx > 0, 1)
    edge = pad[1:-1, 1:-1] & ~(pad[:-2, 1:-1] & pad[2:, 1:-1] & pad[1:-1, :-2] & pad[1:-1, 2:])
    idx[edge] = outline
    return idx


def write_png(path, rgba8):
    h, w = rgba8.shape[:2]
    img = bpy.data.images.new(os.path.basename(path), w, h, alpha=True)
    img.pixels.foreach_set((rgba8[::-1].astype(np.float32) / 255.0).ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def write_palette_png(pal):
    cols = 8
    swatch = 8
    rows = math.ceil(len(pal) / cols)
    out = np.zeros((rows * swatch, cols * swatch, 4), np.uint8)
    for i, c in enumerate(pal):
        r, q = divmod(i, cols)
        out[r * swatch:(r + 1) * swatch, q * swatch:(q + 1) * swatch] = [*c, 255]
    write_png(os.path.join(ART, "palette.png"), out)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if len(args) != 3:
        raise SystemExit("usage: blender -b -P render_sprite.py -- <model.glb|placeholder:<id>> <out.png> <N>")
    model, out_path, n = args[0], os.path.abspath(args[1]), int(args[2])
    names, pal = read_palette(PALETTE_GPL)
    by_name = dict(zip(names, pal))

    canvas_h = TILE_H * n + HEADROOM
    sc = setup_scene(n, canvas_h)
    placeholder_models.box(make_toon(bpy.data.materials.new("lot"), srgb_to_linear(by_name["earth_1"])),
                           0, 0, 0, n, n, PLINTH_H)
    if model.startswith("placeholder:"):
        mats = {}

        def mat(name):
            key = name if name in by_name else name + "_1"
            if key not in mats:
                mats[key] = make_toon(bpy.data.materials.new(key), srgb_to_linear(by_name[key]))
            return mats[key]

        placeholder_models.build(model.split(":", 1)[1], mat, PLINTH_H)
    else:
        import_glb(os.path.abspath(model), n)

    idx = postprocess(render_rgba(sc), pal)
    idx = finish(idx, n, names.index("earth_1") + 1, names.index("outline") + 1)
    rows = np.nonzero((idx > 0).any(1))[0]
    assert rows[0] > 0, f"model is taller than HEADROOM={HEADROOM} px and got clipped"
    idx = idx[rows[0]:]
    h, w = idx.shape
    # self-check of the sprite contract
    assert w == TILE_W * n, w
    assert idx[-1, w // 2 - 2:w // 2 + 2].any(), "footprint bottom vertex not at bottom-centre"
    assert idx[h - 1 - TILE_H * n // 2, :3].any() and idx[h - 1 - TILE_H * n // 2, -3:].any(), \
        "footprint side vertices not at the image edges"

    rgba8 = np.zeros((h, w, 4), np.uint8)
    solid = idx > 0
    rgba8[solid, :3] = pal[idx[solid] - 1].astype(np.uint8)
    rgba8[solid, 3] = 255
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    write_png(out_path, rgba8)
    write_palette_png(pal)
    print(f"render_sprite: wrote {out_path} {w}x{h}")


main()
