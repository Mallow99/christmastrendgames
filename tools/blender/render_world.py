"""Render tools/preview/dump_world.luau output in Blender, headless (no window):

    blender -b -P tools/blender/render_world.py -- world.json outdir [model names, comma list] [--wide] [--cpu]

Each model is framed automatically from two angles (front three-quarter and rear high three-quarter); --wide
adds a far ground-level view for checking what surrounds a scene (the lobby). Roblox space (Y up, -Z front) is
converted to Blender (Z up). WedgePart uses Roblox's wedge: full-height face at local +Z (Back), slope down
toward -Z (Front). Output: outdir/<model>_<view>.png

--cpu renders with Cycles on the CPU instead of EEVEE, for machines with no GPU (cloud containers). There the
Blender module works without a Blender install: `python3 -m venv bpyenv && bpyenv/bin/pip install bpy==5.3.0`, then
`bpyenv/bin/python tools/blender/render_world.py -- ... --cpu` (about 25 s a view on 4 cores).
"""

import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1 :]
json_path, out_dir = argv[0], argv[1]
names = set(argv[2].split(",")) if len(argv) > 2 and not argv[2].startswith("--") else None
wide = "--wide" in argv
cycles = "--cpu" in argv  # not --cycles: the bpy module claims --cycles-* itself
# --cam=x,y,z:tx,ty,tz[:label] in Roblox coordinates, repeatable: eye-level shots from a given spot.
cams = []
for arg in argv:
    if arg.startswith("--cam="):
        spec = arg[len("--cam=") :].split(":")
        eye = [float(v) for v in spec[0].split(",")]
        target = [float(v) for v in spec[1].split(",")]
        cams.append((eye, target, spec[2] if len(spec) > 2 else f"cam{len(cams) + 1}"))
os.makedirs(out_dir, exist_ok=True)

# Roblox -> Blender axes: (x, y, z)_rbx -> (x, -z, y)_bl
P = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    if cycles:
        scene.render.engine = "CYCLES"
        scene.cycles.device = "CPU"
        scene.cycles.samples = 24
        scene.cycles.use_denoising = True
    else:
        scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [
            e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items
        ] else "BLENDER_EEVEE"
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    world = bpy.data.worlds.new("Sky")
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.12, 0.16, 0.26, 1)
    bg.inputs[1].default_value = 0.6
    scene.world = world
    sun_data = bpy.data.lights.new("Sun", "SUN")
    sun_data.energy = 3.2
    sun = bpy.data.objects.new("Sun", sun_data)
    sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(35))
    scene.collection.objects.link(sun)
    return scene


materials = {}


def material(color, kind, transparency):
    key = (round(color[0], 3), round(color[1], 3), round(color[2], 3), kind, round(transparency, 2))
    if key in materials:
        return materials[key]
    mat = bpy.data.materials.new(f"{kind}")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1)
    rough = {"Metal": 0.35, "Ice": 0.1, "Glass": 0.05, "Neon": 0.4}.get(kind, 0.8)
    bsdf.inputs["Roughness"].default_value = rough
    if kind == "Metal":
        bsdf.inputs["Metallic"].default_value = 0.7
    if kind == "Neon":
        bsdf.inputs["Emission Color"].default_value = (*color, 1)
        bsdf.inputs["Emission Strength"].default_value = 3.0
    if transparency > 0:
        bsdf.inputs["Alpha"].default_value = max(0.05, 1 - transparency)
        try:
            mat.surface_render_method = "BLENDED"
        except AttributeError:
            mat.blend_method = "BLEND"
    materials[key] = mat
    return mat


meshes = {}


def unit_mesh(kind):
    if kind in meshes:
        return meshes[kind]
    mesh = bpy.data.meshes.new(kind)
    if kind == "Wedge":
        # Roblox local space, converted below: tall face at +Z, slope toward -Z.
        rv = [(-0.5, -0.5, -0.5), (0.5, -0.5, -0.5), (-0.5, -0.5, 0.5), (0.5, -0.5, 0.5), (-0.5, 0.5, 0.5), (0.5, 0.5, 0.5)]
        verts = [tuple(P @ Vector(v)) for v in rv]
        faces = [(0, 1, 3, 2), (2, 3, 5, 4), (0, 2, 4), (1, 5, 3), (0, 4, 5, 1)]
        mesh.from_pydata(verts, [], faces)
    elif kind == "Ball":
        bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=0.5)
        obj = bpy.context.active_object
        mesh = obj.data
        bpy.data.objects.remove(obj)
    elif kind == "Cylinder":
        # Roblox cylinders run along local X.
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.5, depth=1, rotation=(0, math.pi / 2, 0))
        obj = bpy.context.active_object
        obj.data.transform(obj.matrix_world)
        mesh = obj.data
        bpy.data.objects.remove(obj)
    else:
        bpy.ops.mesh.primitive_cube_add(size=1)
        obj = bpy.context.active_object
        mesh = obj.data
        bpy.data.objects.remove(obj)
    mesh.name = kind
    meshes[kind] = mesh
    return mesh


def build(model):
    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    for p in model["parts"]:
        if p.get("transparency", 0) >= 0.99:
            continue
        cf = p["cf"]
        pos = Vector((cf[0], cf[1], cf[2]))
        rot = Matrix(((cf[3], cf[4], cf[5]), (cf[6], cf[7], cf[8]), (cf[9], cf[10], cf[11])))
        kind = "Wedge" if p["class"] == "WedgePart" else p.get("shape", "Block")
        if kind not in ("Wedge", "Ball", "Cylinder"):
            kind = "Block"
        obj = bpy.data.objects.new(p["name"], unit_mesh(kind))
        # Blender basis = P * R * P^T, scale by Roblox size (in Roblox local axes, then mapped).
        size = Vector(p["size"])
        rbx_scale = Matrix.Diagonal(size)
        world = (P @ rot @ rbx_scale @ P.transposed()).to_4x4()
        world.translation = P @ pos
        obj.matrix_world = world
        obj.data.materials.clear() if False else None
        obj.active_material = None
        mat = material(p["color"], p.get("material", "SmoothPlastic"), p.get("transparency", 0))
        obj.material_slots  # noqa
        if len(obj.data.materials) == 0:
            obj.data.materials.append(None)
        obj.material_slots[0].link = "OBJECT"
        obj.material_slots[0].material = mat
        bpy.context.scene.collection.objects.link(obj)
        c = P @ pos
        r = max(size) / 2
        lo = Vector((min(lo.x, c.x - r), min(lo.y, c.y - r), min(lo.z, c.z - r)))
        hi = Vector((max(hi.x, c.x + r), max(hi.y, c.y + r), max(hi.z, c.z + r)))
    return lo, hi


def shoot(scene, name, view, lo, hi):
    center = (lo + hi) / 2
    radius = (hi - lo).length / 2
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.lens = 35
    cam_data.clip_end = 5000
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    # Roblox front is -Z, which is +Y in Blender.
    if view == "front":
        offset = Vector((0.9, 1.6, 0.8)).normalized() * radius * 2.0
    elif view == "back":
        offset = Vector((-1.2, -1.2, 1.4)).normalized() * radius * 2.0
    else:  # wide: low and far, to see the horizon around the scene
        offset = Vector((0.6, 2.4, 0.35)).normalized() * radius * 3.2
    cam.location = center + offset
    direction = center - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    scene.render.filepath = os.path.join(out_dir, f"{name}_{view}.png")
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)


def shoot_at(scene, name, label, eye, target):
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.lens = 24
    cam_data.clip_end = 5000
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    cam.location = P @ Vector(eye)
    direction = P @ Vector(target) - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    # A little haze, like the lobby's Atmosphere, so distance reads.
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.35, 0.45, 0.62, 1)
    scene.render.filepath = os.path.join(out_dir, f"{name}_{label}.png")
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)


with open(json_path, "r", encoding="utf-8") as handle:
    models = json.load(handle)

for model in models:
    if names and model["name"] not in names:
        continue
    scene = reset()
    materials.clear()
    meshes.clear()
    lo, hi = build(model)
    safe = "".join(ch if ch.isalnum() else "_" for ch in model["name"])
    if cams:
        for eye, target, label in cams:
            shoot_at(scene, safe, label, eye, target)
    else:
        for view in ("front", "back") + (("wide",) if wide else ()):
            shoot(scene, safe, view, lo, hi)
    print(f"rendered {model['name']} ({len(model['parts'])} parts)")
