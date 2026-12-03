"""Santa's big sleigh + reindeer team: the lead "car" when ExpressConfig.Vehicle.Kind == "Sleigh".

    blender --background --python tools/blender/sleigh.py -- <repo root>

Writes assets/Meshes/SantaSleigh.fbx and docs/preview/sleigh_blender.png. Same contract as locomotive.py: 1 unit =
1 stud, Blender +Y = front of the line, origin = chassis centre (3.4 above the snow), one object per colour piece,
and a tiny "Pivot" object at the origin for MeshLoader. The sleigh body covers the cab footprint (y -17.5..0, where
the Part-built controls, furnace, gauges and driver seat stay), and the reindeer team pulls from y 2..18.
"""
import math
import os
import sys

import bmesh
import bpy

ROOT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.getcwd()

PALETTE = {
    "SleighRed": (0.66, 0.05, 0.07),
    "DeepRed": (0.34, 0.03, 0.05),
    "Gold": (0.95, 0.72, 0.22),
    "Velvet": (0.1, 0.32, 0.16),
    "Wood": (0.33, 0.2, 0.11),
    "Fur": (0.42, 0.27, 0.15),
    "Belly": (0.86, 0.76, 0.6),
    "Antler": (0.78, 0.66, 0.45),
    "Hoof": (0.08, 0.06, 0.05),
    "Black": (0.05, 0.05, 0.06),
    "Snow": (0.93, 0.95, 0.98),
    "Sack": (0.55, 0.38, 0.2),
    "NoseGlow": (1.0, 0.08, 0.05),
}
GLOW = {"NoseGlow": 6.0}
METAL = {"Gold"}

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
materials = {}


def material(name):
    if name not in materials:
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes["Principled BSDF"]
        r, g, b = PALETTE[name]
        bsdf.inputs["Base Color"].default_value = (r, g, b, 1)
        bsdf.inputs["Roughness"].default_value = 0.3 if name in METAL else 0.65
        bsdf.inputs["Metallic"].default_value = 0.85 if name in METAL else 0.0
        if name in GLOW:
            bsdf.inputs["Emission Color"].default_value = (r, g, b, 1)
            bsdf.inputs["Emission Strength"].default_value = GLOW[name]
        materials[name] = mat
    return materials[name]


def finish(obj, name, color, bevel=0.0, smooth=True):
    obj.name = name
    obj.data.materials.clear()
    obj.data.materials.append(material(color))
    if bevel > 0:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 3
        mod.limit_method = "ANGLE"
    if smooth:
        for poly in obj.data.polygons:
            poly.use_smooth = True
    return obj


def box(name, color, size, loc, rot=(0, 0, 0), bevel=0.06):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return finish(obj, name, color, bevel)


def cyl(name, color, radius, depth, loc, rot=(0, 0, 0), verts=16, bevel=0.0):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc, rotation=rot)
    return finish(bpy.context.active_object, name, color, bevel)


def ball(name, color, radius, loc, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=10, radius=radius, location=loc)
    obj = bpy.context.active_object
    obj.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    return finish(obj, name, color)


def rod(name, color, a, b, radius=0.15, verts=10):
    """A cylinder from point a to point b."""
    ax, ay, az = a
    bx, by, bz = b
    dx, dy, dz = bx - ax, by - ay, bz - az
    length = math.sqrt(dx * dx + dy * dy + dz * dz)
    mid = ((ax + bx) / 2, (ay + by) / 2, (az + bz) / 2)
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=length, location=mid)
    obj = bpy.context.active_object
    obj.rotation_mode = "QUATERNION"
    from mathutils import Vector

    obj.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(Vector((dx, dy, dz)).normalized())
    return finish(obj, name, color)


def profile(name, color, points, x, thickness):
    """A flat side panel from a 2D (y, z) outline, solidified across X."""
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    verts = [bm.verts.new((x, y, z)) for (y, z) in points]
    bm.faces.new(verts)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    solid = obj.modifiers.new("Solidify", "SOLIDIFY")
    solid.thickness = thickness
    solid.offset = 0
    tri = obj.modifiers.new("Triangulate", "TRIANGULATE")
    tri.quad_method = "BEAUTY"
    return finish(obj, name, color, smooth=False)


FLOOR = 0.5
GROUND = -3.4  # chassis centre sits RootHeight (3.4) above the snow
HALF_W = 6.3

# ---------------------------------------------------------------- the sleigh
# Side panel: flat back, low middle where the crew climbs in, and Santa's classic scroll curling up at the front.
SIDE = [
    (-17.5, FLOOR - 0.6),
    (0.2, FLOOR - 0.6),
    (1.3, 0.6),
    (1.8, 2.6),
    (1.5, 4.8),
    (0.6, 6.4),
    (-0.6, 7.3),
    (-1.7, 7.2),
    (-2.2, 6.5),
    (-1.8, 5.9),
    (-1.0, 5.9),
    (-4.0, 4.1),
    (-7.5, 3.9),
    (-12.0, 5.4),
    (-15.4, 7.3),
    (-17.5, 7.0),
]
for s in (-1, 1):
    profile("SleighSide", "SleighRed", SIDE, s * HALF_W, 0.7)
    # Gold trim along the top edge of each side (follows the outline from the back to the scroll).
    top = [(-17.5, 7.0), (-15.4, 7.3), (-12.0, 5.4), (-7.5, 3.9), (-4.0, 4.1), (-1.0, 5.9)]
    for (y0, z0), (y1, z1) in zip(top, top[1:]):
        rod("SideTrim", "Gold", (s * HALF_W, y0, z0 + 0.1), (s * HALF_W, y1, z1 + 0.1), radius=0.22)
    # Gold filigree swirl painted on the panel: a ring and a star.
    bpy.ops.mesh.primitive_torus_add(
        major_radius=1.3, minor_radius=0.12, location=(s * (HALF_W + 0.38), -11.5, 2.6), rotation=(0, math.pi / 2, 0)
    )
    finish(bpy.context.active_object, "Filigree", "Gold")
    ball("FiligreeStud", "Gold", 0.35, (s * (HALF_W + 0.4), -11.5, 2.6))

box("SleighFloor", "Wood", (HALF_W * 2 - 0.4, 17.6, 0.5), (0, -8.6, FLOOR - 0.25), bevel=0.04)
box("SleighFront", "SleighRed", (HALF_W * 2 - 0.4, 0.6, 3.6), (0, 0.0, FLOOR + 1.4))
box("FrontTrim", "Gold", (HALF_W * 2, 0.3, 0.3), (0, 0.15, FLOOR + 3.3), bevel=0.05)
# Velvet bench across the back (Santa's seat) with a gold-studded backrest.
box("Bench", "Velvet", (HALF_W * 2 - 1.6, 2.6, 1.2), (0, -15.6, FLOOR + 0.6), bevel=0.25)
box("BenchBack", "Velvet", (HALF_W * 2 - 1.6, 0.8, 3.0), (0, -17.0, FLOOR + 2.4), bevel=0.25)
for x in (-4.5, -1.5, 1.5, 4.5):
    ball("BenchStud", "Gold", 0.22, (x, -16.55, FLOOR + 3.2))
# Santa's bulging sack of presents in the back corner, with a few boxes peeking out.
ball("SantaSack", "Sack", 2.0, (4.0, -14.4, FLOOR + 2.4), scale=(1, 1, 1.15))
cyl("SackTie", "DeepRed", 0.7, 0.5, (4.0, -14.4, FLOOR + 4.6))
for i, (dx, dz, c) in enumerate([(-0.6, 4.9, "SleighRed"), (0.5, 5.1, "Velvet"), (0.0, 5.5, "Gold")]):
    box(f"SackGift{i}", c, (0.8, 0.8, 0.8), (4.0 + dx, -14.4, FLOOR + dz), rot=(0, 0, 0.4 * i), bevel=0.05)

# Runners: long gold-capped blades on the snow, curling up at the front, held by struts.
RUNNER_X = HALF_W - 1.0
for s in (-1, 1):
    x = s * RUNNER_X
    box("Runner", "Black", (0.5, 20.0, 0.35), (x, -8.0, GROUND + 0.18), bevel=0.05)
    curl = [(2.0, GROUND + 0.18), (3.2, GROUND + 0.5), (4.0, GROUND + 1.4), (4.2, GROUND + 2.5), (3.6, GROUND + 3.2)]
    prev = (x, curl[0][0], curl[0][1])
    for (y, z) in curl[1:]:
        rod("RunnerCurl", "Black", prev, (x, y, z), radius=0.22)
        prev = (x, y, z)
    ball("RunnerKnob", "Gold", 0.35, prev)
    for y in (-15.5, -10.5, -5.5, -0.5):
        rod("RunnerStrut", "Gold", (x, y, GROUND + 0.3), (s * (HALF_W - 0.4), y, FLOOR - 0.5), radius=0.18)

# ---------------------------------------------------------------- the reindeer team



def reindeer(name, x, y, rudolph=False):
    hip = GROUND + 2.3  # legs reach the snow
    body_z = hip + 0.7
    # Legs (front pair slightly forward), hooves.
    for lx in (-0.45, 0.45):
        for ly, lean in ((1.3, 0.25), (-1.3, -0.25)):
            rod(name + "Leg", "Fur", (x + lx, y + ly, hip + 0.3), (x + lx, y + ly + lean, GROUND + 0.35), radius=0.22)
            box(name + "Hoof", "Hoof", (0.42, 0.5, 0.35), (x + lx, y + ly + lean, GROUND + 0.18), bevel=0.05)
    # Body: rounded barrel with a cream belly.
    ball(name + "Body", "Fur", 1.0, (x, y, body_z), scale=(0.85, 2.0, 0.85))
    ball(name + "Belly", "Belly", 0.9, (x, y - 0.1, body_z - 0.25), scale=(0.75, 1.7, 0.6))
    ball(name + "Tail", "Belly", 0.3, (x, y - 2.0, body_z + 0.3))
    # Neck up to the head, head with snout, ears, nose.
    neck_top = (x, y + 2.3, body_z + 1.7)
    rod(name + "Neck", "Fur", (x, y + 1.4, body_z + 0.4), neck_top, radius=0.42)
    head = (x, y + 2.7, body_z + 2.0)
    ball(name + "Head", "Fur", 0.55, head, scale=(0.9, 1.1, 0.9))
    ball(name + "Snout", "Belly", 0.38, (x, y + 3.25, body_z + 1.8), scale=(0.85, 1.2, 0.8))
    nose_color = "NoseGlow" if rudolph else "Hoof"
    ball(name + "Nose", nose_color, 0.26 if rudolph else 0.16, (x, y + 3.7, body_z + 1.85))
    for ex in (-0.5, 0.5):
        ball(name + "Ear", "Fur", 0.22, (x + ex, y + 2.5, body_z + 2.45), scale=(1.4, 0.5, 0.7))
        ball(name + "Eye", "Black", 0.09, (x + ex * 0.6, y + 3.05, body_z + 2.2))
    # Antlers: a main beam per side with three tines.
    for s in (-1, 1):
        base = (x + s * 0.3, y + 2.5, body_z + 2.5)
        tip = (x + s * 1.3, y + 2.1, body_z + 4.0)
        rod(name + "Antler", "Antler", base, tip, radius=0.1, verts=8)
        for t in (0.35, 0.65, 0.9):
            px = base[0] + (tip[0] - base[0]) * t
            py = base[1] + (tip[1] - base[1]) * t
            pz = base[2] + (tip[2] - base[2]) * t
            rod(name + "Tine", "Antler", (px, py, pz), (px + s * 0.15, py + 0.35, pz + 0.6), radius=0.07, verts=6)
    # Harness: red collar with gold bells, a saddle band, and the trace back toward the sleigh.
    bpy.ops.mesh.primitive_torus_add(
        major_radius=0.55, minor_radius=0.14, location=(x, y + 1.7, body_z + 0.9), rotation=(math.radians(60), 0, 0)
    )
    finish(bpy.context.active_object, name + "Collar", "SleighRed")
    for bx in (-0.35, 0.0, 0.35):
        ball(name + "Bell", "Gold", 0.14, (x + bx, y + 2.0, body_z + 0.55))
    box(name + "Saddle", "SleighRed", (1.8, 0.7, 0.25), (x, y - 0.2, body_z + 0.8), bevel=0.08)
    return (x, y - 0.2, body_z + 0.6)


REINDEER_SCALE = 1.4


def big_reindeer(name, x, y, rudolph=False):
    """Builds a reindeer, then scales it up about its hooves so the team matches the giant sleigh."""
    before = set(bpy.data.objects)
    anchor = reindeer(name, x, y, rudolph)
    s = REINDEER_SCALE
    for obj in set(bpy.data.objects) - before:
        obj.location = (
            x + (obj.location.x - x) * s,
            y + (obj.location.y - y) * s,
            GROUND + (obj.location.z - GROUND) * s,
        )
        obj.scale = (obj.scale.x * s, obj.scale.y * s, obj.scale.z * s)
    return (x + (anchor[0] - x) * s, y + (anchor[1] - y) * s, GROUND + (anchor[2] - GROUND) * s)


TEAM_Y = [(6.0, -3.0), (6.0, 3.0), (13.0, -3.0), (13.0, 3.0)]
anchors = []
for i, (y, x) in enumerate(TEAM_Y):
    anchors.append(big_reindeer(f"Reindeer{i}", x, y))
anchors.append(big_reindeer("Rudolph", 0.0, 20.0, rudolph=True))
# Traces: red straps from each reindeer's saddle back to the sleigh front, with a gold bar per pair.
front_left, front_right = (-2.3, 0.4, FLOOR + 1.6), (2.3, 0.4, FLOOR + 1.6)
for (ax, ay, az) in anchors:
    rod("Trace", "SleighRed", front_left if ax < 0 else front_right, (ax, ay, az), radius=0.09)
for y in (4.0, 11.0):
    rod("SingleTree", "Gold", (-4.4, y, GROUND + 4.0), (4.4, y, GROUND + 4.0), radius=0.14)
rod("LeadTrace", "SleighRed", (0.0, 11.0, GROUND + 4.0), anchors[-1], radius=0.1)

box("Pivot", "Black", (0.2, 0.2, 0.2), (0, 0, 0), bevel=0.0)

# ---------------------------------------------------------------- export + preview
os.makedirs(os.path.join(ROOT, "assets", "Meshes"), exist_ok=True)
os.makedirs(os.path.join(ROOT, "docs", "preview"), exist_ok=True)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.fbx(
    filepath=os.path.join(ROOT, "assets", "Meshes", "SantaSleigh.fbx"),
    use_selection=True,
    apply_unit_scale=True,
    use_mesh_modifiers=True,
    axis_forward="-Z",
    axis_up="Y",
)
ys = [v[1] for o in bpy.data.objects if o.type == "MESH" for v in o.bound_box]
print("SLEIGH_LENGTH", round(max(ys) - min(ys), 2))

bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, GROUND))
finish(bpy.context.active_object, "Ground", "Snow")
bpy.ops.object.light_add(type="SUN", location=(20, -20, 40))
sun = bpy.context.active_object
sun.data.energy = 4.0
sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(35))
bpy.ops.object.empty_add(location=(0, 0.5, 0.5))
target = bpy.context.active_object
bpy.ops.object.camera_add(location=(34, 30, 14))
cam = bpy.context.active_object
track = cam.constraints.new("TRACK_TO")
track.target = target
track.track_axis = "TRACK_NEGATIVE_Z"
track.up_axis = "UP_Y"
cam.data.lens = 34
scene.camera = cam
world = bpy.data.worlds.new("Sky")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.5, 0.58, 0.78, 1)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.8
scene.world = world
engines = bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items.keys()
scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in engines else "BLENDER_EEVEE"
scene.render.resolution_x = 1280
scene.render.resolution_y = 720
scene.render.filepath = os.path.join(ROOT, "docs", "preview", "sleigh_blender.png")
bpy.ops.render.render(write_still=True)
print("SLEIGH_OK", len([o for o in bpy.data.objects if o.type == "MESH"]))
