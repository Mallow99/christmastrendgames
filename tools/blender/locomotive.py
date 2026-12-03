"""North Pole Express locomotive, built procedurally in Blender (no hand modelling, fully re-runnable).

    blender --background --python tools/blender/locomotive.py -- <repo root>

Writes assets/Meshes/Locomotive.fbx (one object per colour, so Roblox's importer makes one MeshPart per piece
and each keeps its own Color) and docs/preview/locomotive_blender.png (a quick EEVEE render to judge the look).
Units: 1 Blender unit = 1 stud. Local +Y here is the front of the train (Roblox +Z after import), Z is up, and
the origin is the chassis centre at rail-top height + RootHeight, matching TrainBuilder's Locomotive (33.8 long,
14 wide after TrainBuilder.Scale). The mesh is a drop-in for the Part-built body; gameplay parts (FurnaceMouth,
controls, seats, gauges) stay Parts in TrainBuilder.
"""
import math
import os
import sys

import bpy

ROOT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.getcwd()

PALETTE = {
    "Black": (0.06, 0.06, 0.07),
    "Iron": (0.13, 0.14, 0.16),
    "Steel": (0.45, 0.47, 0.52),
    "Brass": (0.77, 0.6, 0.25),
    "Red": (0.62, 0.07, 0.09),
    "DeepRed": (0.38, 0.04, 0.06),
    "Gold": (0.94, 0.72, 0.2),
    "Wood": (0.36, 0.22, 0.12),
    "Snow": (0.93, 0.95, 0.98),
    "Glass": (1.0, 0.8, 0.45),
}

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
        bsdf.inputs["Roughness"].default_value = 0.35 if name in ("Brass", "Gold", "Steel") else 0.7
        bsdf.inputs["Metallic"].default_value = 0.8 if name in ("Brass", "Gold", "Steel", "Iron") else 0.0
        if name == "Glass":
            bsdf.inputs["Emission Color"].default_value = (r, g, b, 1)
            bsdf.inputs["Emission Strength"].default_value = 3.0
        materials[name] = mat
    return materials[name]


def finish(obj, name, color, bevel=0.0):
    obj.name = name
    obj.data.materials.append(material(color))
    if bevel > 0:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        mod.limit_method = "ANGLE"
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


def box(name, color, size, loc, rot=(0, 0, 0), bevel=0.06):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return finish(obj, name, color, bevel)


def cyl(name, color, radius, depth, loc, axis="Y", verts=32, bevel=0.04):
    rot = {"X": (0, math.pi / 2, 0), "Y": (math.pi / 2, 0, 0), "Z": (0, 0, 0)}[axis]
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc, rotation=rot)
    return finish(bpy.context.active_object, name, color, bevel)


def cone(name, color, r1, r2, depth, loc, verts=32):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=depth, location=loc)
    return finish(bpy.context.active_object, name, color, 0.03)


def dome(name, color, radius, loc):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=radius, location=loc)
    obj = bpy.context.active_object
    obj.scale = (1, 1, 0.8)
    bpy.ops.object.transform_apply(scale=True)
    return finish(obj, name, color)


# Design numbers (studs). Floor top is 0.5 above the chassis centre (TrainBuilder FLOOR).
L, W = 33.8, 14.0
FLOOR = 0.5
RAIL_Y = -3.4 + 1.3  # chassis centre is RootHeight (3.4) above ground; rail top at 1.3
GAUGE = 8.0  # ExpressConfig.Track.RailGauge

# Frame and running boards.
box("Frame", "Iron", (GAUGE - 1.6, L, 1.0), (0, 0, 0))
for s in (-1, 1):
    box("RunningBoard", "Black", (1.6, L * 0.62, 0.2), (s * W * 0.31, 3.5, FLOOR + 0.1))

# Boiler with brass bands, smokebox and door.
boiler_r = 3.6
boiler_z = FLOOR + boiler_r + 0.2
cyl("Boiler", "Black", boiler_r, 20.0, (0, 5.0, boiler_z), verts=48)
for y in (-2.5, 2.5, 7.5, 12.5):
    cyl("BoilerBand", "Brass", boiler_r + 0.08, 0.45, (0, y, boiler_z), verts=48, bevel=0.02)
cyl("SmokeBox", "Iron", boiler_r + 0.15, 2.4, (0, 16.2, boiler_z), verts=48)
cyl("SmokeBoxDoor", "Black", boiler_r * 0.78, 0.4, (0, 17.55, boiler_z), verts=48)
cyl("DoorHinge", "Brass", 0.35, 0.3, (0, 17.8, boiler_z), verts=16)

# Flared smokestack, domes, bell, whistle.
stack_y = 15.6
cyl("StackBase", "Iron", 1.3, 1.4, (0, stack_y, boiler_z + boiler_r + 0.5), axis="Z")
cone("Smokestack", "Black", 1.0, 2.0, 3.4, (0, stack_y, boiler_z + boiler_r + 2.9))
cyl("StackCrown", "Brass", 2.1, 0.35, (0, stack_y, boiler_z + boiler_r + 4.7), axis="Z")
dome("SteamDome", "Brass", 1.6, (0, 8.0, boiler_z + boiler_r + 0.4))
dome("SandDome", "Red", 1.3, (0, 2.5, boiler_z + boiler_r + 0.3))
cyl("BellYoke", "Brass", 0.15, 1.2, (0, 11.5, boiler_z + boiler_r + 0.6), axis="Z", verts=12)
cone("Bell", "Gold", 0.75, 0.35, 1.0, (0, 11.5, boiler_z + boiler_r + 1.5))
cyl("Whistle", "Brass", 0.25, 1.3, (0, -2.0, boiler_z + boiler_r + 0.7), axis="Z", verts=12)

# Headlight lamp housing with glowing lens.
box("HeadlightBox", "Black", (1.9, 1.9, 1.9), (0, 16.4, boiler_z + boiler_r + 1.6))
cyl("HeadlightLens", "Glass", 0.7, 0.2, (0, 17.4, boiler_z + boiler_r + 1.6), verts=24)

# Slatted cowcatcher (pilot): angled slats fanning out ahead of the frame.
for i in range(-4, 5):
    x = i * 0.85
    box(
        "CowcatcherSlat",
        "Red",
        (0.35, 3.6, 0.35),
        (x, L / 2 + 1.2, -1.2),
        rot=(math.radians(-32), 0, math.radians(-x * 3)),
        bevel=0.03,
    )
box("PilotBeam", "Red", (W * 0.66, 0.8, 1.1), (0, L / 2 + 0.2, 0))
for s in (-1, 1):
    cyl("Buffer", "Steel", 0.45, 0.8, (s * 3.4, L / 2 + 0.9, 0), verts=16)

# Wheels on the rails: two big spoked drivers each side and a leading pony truck.
def wheel(name, radius, y, s):
    z = RAIL_Y + radius
    x = s * GAUGE / 2
    # Thin red disc (the spokes show against it) inside a steel tyre ring.
    cyl(name, "Red", radius * 0.92, 0.3, (x, y, z), axis="X", verts=40, bevel=0.02)
    bpy.ops.mesh.primitive_torus_add(
        major_radius=radius - 0.1, minor_radius=0.22, major_segments=40, minor_segments=8, location=(x, y, z)
    )
    tire = bpy.context.active_object
    tire.rotation_euler = (0, math.pi / 2, 0)
    finish(tire, name + "Tire", "Steel")
    cyl(name + "Hub", "Brass", radius * 0.25, 0.9, (x, y, z), axis="X", verts=16)
    for k in range(8):
        a = k * math.pi / 4
        box(name + "Spoke", "Red", (0.25, 0.25, radius * 1.7), (x + s * 0.1, y, z), rot=(a, 0, 0), bevel=0.0)


for s in (-1, 1):
    for y in (-3.0, 3.6):
        wheel("Driver", 2.4, y, s)
    for y in (10.5, 13.5):
        wheel("PonyWheel", 1.2, y, s)
    box("CouplingRod", "Steel", (0.25, 7.4, 0.4), (s * (GAUGE / 2 + 0.55), 0.3, RAIL_Y + 2.4 - 0.9))
    cyl("Cylinder", "Black", 1.0, 3.2, (s * (GAUGE / 2 + 1.4), 12.0, RAIL_Y + 2.0), verts=24)

# Cab: walls with window openings (frame pieces), overhanging roof with snow, brass trim.
cab_front, cab_back = -5.2, -16.4
cab_mid = (cab_front + cab_back) / 2
cab_len = cab_front - cab_back
wall_h = 7.6
for s in (-1, 1):
    x = s * (W / 2 - 0.3)
    box("CabWallLower", "DeepRed", (0.6, cab_len, 2.6), (x, cab_mid, FLOOR + 1.3))
    box("CabWallUpper", "DeepRed", (0.6, cab_len, 1.0), (x, cab_mid, FLOOR + wall_h - 0.5))
    for y in (cab_back + 0.4, cab_mid, cab_front - 0.4):
        box("CabPillar", "DeepRed", (0.6, 0.8, 4.0), (x, y, FLOOR + 4.6))
    box("CabBeltRail", "Brass", (0.7, cab_len, 0.2), (x, cab_mid, FLOOR + 2.7))
box("CabFront", "DeepRed", (W - 0.6, 0.6, wall_h), (0, cab_front, FLOOR + wall_h / 2))
for s in (-1, 1):
    box("CabFrontWindow", "Glass", (2.2, 0.2, 1.8), (s * 3.2, cab_front + 0.35, FLOOR + 5.4), bevel=0.0)
box("CabRoof", "Black", (W + 1.2, cab_len + 1.4, 0.45), (0, cab_mid, FLOOR + wall_h + 0.2))
box("CabRoofSnow", "Snow", (W - 0.2, cab_len, 0.35), (0, cab_mid, FLOOR + wall_h + 0.6))

# Nameplate band and a festive wreath on the smokebox door.
for s in (-1, 1):
    box("Nameplate", "Gold", (0.15, 6.0, 1.0), (s * (W / 2 + 0.05), cab_mid, FLOOR + 1.6))
bpy.ops.mesh.primitive_torus_add(major_radius=1.4, minor_radius=0.35, location=(0, 17.8, boiler_z))
wreath = bpy.context.active_object
wreath.rotation_euler = (math.pi / 2, 0, 0)
finish(wreath, "Wreath", "Wood")
wreath.data.materials[0] = material("Red")

# The design origin (chassis centre). MeshLoader pivots the uploaded model on this part and hides it.
box("Pivot", "Black", (0.2, 0.2, 0.2), (0, 0, 0), bevel=0.0)

# ---------------------------------------------------------------- export + preview
os.makedirs(os.path.join(ROOT, "assets", "Meshes"), exist_ok=True)
os.makedirs(os.path.join(ROOT, "docs", "preview"), exist_ok=True)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.fbx(
    filepath=os.path.join(ROOT, "assets", "Meshes", "Locomotive.fbx"),
    use_selection=True,
    apply_unit_scale=True,
    use_mesh_modifiers=True,
    axis_forward="-Z",
    axis_up="Y",
)

# Ground, light and camera for a 3/4 preview.
bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, -3.4))
finish(bpy.context.active_object, "Ground", "Snow")
bpy.ops.object.light_add(type="SUN", location=(20, -20, 40))
sun = bpy.context.active_object
sun.data.energy = 4.0
sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(35))
bpy.ops.object.empty_add(location=(0, 1.5, 2.0))
target = bpy.context.active_object
bpy.ops.object.camera_add(location=(36, 34, 13))
cam = bpy.context.active_object
track = cam.constraints.new("TRACK_TO")
track.target = target
track.track_axis = "TRACK_NEGATIVE_Z"
track.up_axis = "UP_Y"
cam.data.lens = 40
scene.camera = cam
world = bpy.data.worlds.new("Sky")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.62, 0.78, 1)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.8
scene.world = world
scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items.keys() else "BLENDER_EEVEE"
scene.render.resolution_x = 1280
scene.render.resolution_y = 720
scene.render.filepath = os.path.join(ROOT, "docs", "preview", "locomotive_blender.png")
bpy.ops.render.render(write_still=True)
print("LOCOMOTIVE_OK", len([o for o in bpy.data.objects if o.type == "MESH"]))
