"""Covered sled carriages that follow Santa's sleigh (Vehicle.Kind == "Sleigh"): passenger car + caboose.

    blender --background --python tools/blender/sled_cars.py -- <repo root>

Writes assets/Meshes/Sleigh_PassengerCar.fbx, assets/Meshes/Sleigh_Caboose.fbx and docs/preview/sled_cars_blender.png.
Same contract as locomotive.py / sleigh.py (1 unit = 1 stud, +Y front, origin = chassis centre, "Pivot" object).
Built to the stretched Part car (TrainBuilder.Scale): 14 wide, walls 7.6 tall above the floor, so the invisible
Part walls that still provide collision line up with the painted sides and canopy posts.
"""
import math
import os
import sys

import bmesh
import bpy

ROOT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.getcwd()

PALETTE = {
    "SleighRed": (0.62, 0.05, 0.07),
    "Gold": (0.95, 0.72, 0.22),
    "White": (0.95, 0.95, 0.95),
    "Wood": (0.33, 0.2, 0.11),
    "Black": (0.05, 0.05, 0.06),
    "Velvet": (0.1, 0.32, 0.16),
    "Lamp": (1.0, 0.78, 0.4),
    "Snow": (0.93, 0.95, 0.98),
    "Iron": (0.13, 0.14, 0.16),
}
GLOW = {"Lamp": 4.0}
METAL = {"Gold", "Iron"}
FLOOR, WALL_H, HALF_W, GROUND = 0.5, 7.6, 7.0, -3.4
SCALE_Z = 1.3
RUNNER_X = 4.0  # ExpressConfig.Track.RailGauge / 2


def setup():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    materials.clear()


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


def finish(obj, name, color, bevel=0.0):
    obj.name = name
    obj.data.materials.clear()
    obj.data.materials.append(material(color))
    if bevel > 0:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        mod.limit_method = "ANGLE"
    return obj


def box(name, color, size, loc, rot=(0, 0, 0), bevel=0.05):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return finish(obj, name, color, bevel)


def ball(name, color, radius, loc):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=radius, location=loc)
    return finish(bpy.context.active_object, name, color)


def profile(name, color, points, x, thickness):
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
    obj.modifiers.new("Triangulate", "TRIANGULATE")
    return finish(obj, name, color)


def carriage(design_length, body_back_design, caboose):
    """Builds one carriage; returns its total length along Y."""
    half = design_length * SCALE_Z / 2
    back = body_back_design * SCALE_Z
    front = half - 0.5 * SCALE_Z
    # Curved sleigh sides up to the window line, with a swept-up nose at the front end.
    side = [
        (back, FLOOR - 0.6),
        (front, FLOOR - 0.6),
        (front + 0.8, FLOOR + 0.6),
        (front + 1.0, FLOOR + 2.4),
        (front + 0.5, FLOOR + 3.6),
        (front - 0.5, FLOOR + 3.2),
        (front - 2.0, FLOOR + 2.9),
        (back + 1.5, FLOOR + 2.9),
        (back, FLOOR + 3.4),
    ]
    for s in (-1, 1):
        x = s * (HALF_W - 0.25)
        profile("CarriageSide", "SleighRed", side, x, 0.5)
        box("SideTrim", "Gold", (0.62, front - back - 1.5, 0.22), (x, (front + back) / 2 - 0.5, FLOOR + 3.0))
        box("SideTrimLow", "Gold", (0.62, front - back, 0.18), (x, (front + back) / 2, FLOOR - 0.45))
        # Canopy posts (gold) at the corners and middle: where the Part pillars stand.
        for y in (back + 0.3, (front + back) / 2, front - 0.3):
            box("CanopyPost", "Gold", (0.35, 0.35, WALL_H - 2.9), (x, y, FLOOR + 2.9 + (WALL_H - 2.9) / 2), bevel=0.03)
        for y in (back + 1.5, front - 1.5):
            ball("Lantern", "Lamp", 0.35, (s * (HALF_W + 0.3), y, FLOOR + 4.2))
    # Striped canopy roof with a snow crown and gold scalloped valance.
    length = front - back
    stripes = 8
    for i in range(stripes):
        y = back + (i + 0.5) * length / stripes
        box(
            "Canopy",
            "SleighRed" if i % 2 == 0 else "White",
            (HALF_W * 2 + 1.0, length / stripes, 0.4),
            (0, y, FLOOR + WALL_H + 0.25),
            bevel=0.02,
        )
    box("CanopySnow", "Snow", (3.0, length - 1.0, 0.35), (0, (front + back) / 2, FLOOR + WALL_H + 0.6))
    for s in (-1, 1):
        for i in range(stripes):
            y = back + (i + 0.5) * length / stripes
            box("Valance", "Gold", (0.15, length / stripes - 0.3, 0.5), (s * (HALF_W + 0.5), y, FLOOR + WALL_H - 0.2))
    box("CarriageFloor", "Wood", (HALF_W * 2 - 0.5, length, 0.4), (0, (front + back) / 2, FLOOR - 0.2))
    # Runners with a curled front and gold struts.
    for s in (-1, 1):
        x = s * RUNNER_X
        tip = front + 1.0
        box("Runner", "Black", (0.5, tip - back + 1.0, 0.35), (x, (tip + back - 1.0) / 2, GROUND + 0.55))
        # Curl: a ramp rising off the runner's tip, a near-vertical piece hooking back, and a gold knob.
        box("RunnerCurl", "Black", (0.5, 1.6, 0.35), (x, tip + 0.55, GROUND + 1.05), rot=(math.radians(40), 0, 0))
        box("RunnerCurl", "Black", (0.5, 1.4, 0.35), (x, tip + 0.95, GROUND + 2.05), rot=(math.radians(100), 0, 0))
        ball("RunnerKnob", "Gold", 0.32, (x, tip + 0.7, GROUND + 2.8))
        for y in (back + 1.5, (front + back) / 2, front - 1.5):
            box("RunnerStrut", "Gold", (0.3, 0.3, (FLOOR - 0.5) - (GROUND + 0.55)), (x, y, ((FLOOR - 0.5) + (GROUND + 0.55)) / 2))
    if caboose:
        # Back platform rail and a little stove chimney poking through the canopy.
        box("PlatformRail", "Gold", (HALF_W * 2 - 0.5, 0.2, 0.2), (0, -half + 0.2, FLOOR + 2.8))
        for x in (-HALF_W + 0.5, HALF_W - 0.5):
            box("PlatformPost", "Gold", (0.25, 0.25, 2.8), (x, -half + 0.2, FLOOR + 1.4))
        box("StovePipe", "Iron", (0.8, 0.8, 3.0), (-3.9, back + 2.6, FLOOR + WALL_H + 1.2))
        box("StoveCap", "Iron", (1.3, 1.3, 0.3), (-3.9, back + 2.6, FLOOR + WALL_H + 2.8))
    box("Pivot", "Black", (0.2, 0.2, 0.2), (0, 0, 0), bevel=0.0)
    ys = [v[1] for o in bpy.data.objects if o.type == "MESH" for v in o.bound_box]
    return max(ys) - min(ys)


def export(name):
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.fbx(
        filepath=os.path.join(ROOT, "assets", "Meshes", name + ".fbx"),
        use_selection=True,
        apply_unit_scale=True,
        use_mesh_modifiers=True,
        axis_forward="-Z",
        axis_up="Y",
    )


os.makedirs(os.path.join(ROOT, "assets", "Meshes"), exist_ok=True)
os.makedirs(os.path.join(ROOT, "docs", "preview"), exist_ok=True)

# Caboose: body runs from -half + 2.5 (open rear platform) to the front, design length 16.
setup()
print("CABOOSE_LENGTH", round(carriage(16, -16 / 2 + 2.5, True), 2))
export("Sleigh_Caboose")

# Passenger car last, so the preview shows it: design length 22, body end to end.
setup()
print("PASSENGER_LENGTH", round(carriage(22, -22 / 2 + 0.5, False), 2))
export("Sleigh_PassengerCar")

scene = bpy.context.scene
bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, GROUND))
finish(bpy.context.active_object, "Ground", "Snow")
bpy.ops.object.light_add(type="SUN", location=(20, -20, 40))
sun = bpy.context.active_object
sun.data.energy = 4.0
sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(35))
bpy.ops.object.empty_add(location=(0, 0, 2))
target = bpy.context.active_object
bpy.ops.object.camera_add(location=(30, 26, 14))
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
scene.world = world
engines = bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items.keys()
scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in engines else "BLENDER_EEVEE"
scene.render.resolution_x = 1280
scene.render.resolution_y = 720
scene.render.filepath = os.path.join(ROOT, "docs", "preview", "sled_cars_blender.png")
bpy.ops.render.render(write_still=True)
print("SLED_CARS_OK")
