"""Render a festive beta thumbnail and icon from the checked-in Rojo models (placeholder art).

The same scene as render_store_art.py (the teddy mid-wrap on the counter), dressed so it reads as Christmas at
phone size: the in-game window lights, fireplace and storefront holiday layer, a lit tree, string lights along
the back wall, and a dusk-blue sky. Works with Blender 4.3+ or the `bpy` module (5.x):

    blender -b --python-exit-code 1 --python tools/marketing/render_festive_art.py
    python tools/marketing/render_festive_art.py          (with `pip install bpy`)

GIFT_WRAP_ART_DIR, GIFT_WRAP_ART_PERCENT and GIFT_WRAP_ART_VARIANT (thumbnail-festive, icon-festive, thumbnail-festive-bow) work as in
render_store_art.py. Outputs go next to the provisional art; the owner picks which to upload.
"""

import importlib.util
import math
import os
from pathlib import Path

import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("store_art", HERE / "render_store_art.py")
store = importlib.util.module_from_spec(spec)
spec.loader.exec_module(store)

BASIS = store.BASIS
CRANBERRY = store.CRANBERRY
GOLD = store.GOLD
PINE = (0.09, 0.36, 0.2)
BULBS = ((0.95, 0.16, 0.16), (0.12, 0.75, 0.3), (1.0, 0.78, 0.25), (0.25, 0.5, 1.0))


def place(obj, position, scale):
    obj.location = BASIS @ Vector(position)
    obj.scale = scale


def primitive(kind, position, scale, color, material_kind="Plastic"):
    if kind == "cone":
        bpy.ops.mesh.primitive_cone_add(vertices=32, radius1=0.5, radius2=0, depth=1)
    elif kind == "ball":
        bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=16, radius=0.5)
    else:
        bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.5, depth=1)
    obj = bpy.context.object
    obj.data.materials.append(store.material(color, material_kind))
    # Primitives are made Z-up in Blender; positions come in Roblox space (Y up).
    obj.location = BASIS @ Vector(position)
    obj.scale = (scale[0], scale[2], scale[1])
    for face in obj.data.polygons:
        face.use_smooth = True
    return obj


def tree(base, height):
    x, y, z = base
    primitive("cylinder", (x, y + 0.4, z), (0.5, 0.8, 0.5), (0.4, 0.25, 0.14))
    for index, (radius, rise) in enumerate(((2.4, 0.8), (1.9, 2.1), (1.4, 3.3), (0.9, 4.4))):
        primitive("cone", (x, y + rise + 0.9, z), (radius * 2, 2.2, radius * 2), PINE, "Fabric")
        for bulb in range(7 + index):
            angle = bulb / (7 + index) * math.tau + index
            primitive(
                "ball",
                (x + math.cos(angle) * radius * 0.7, y + rise + 0.6, z + math.sin(angle) * radius * 0.7),
                (0.32, 0.32, 0.32),
                BULBS[(bulb + index) % len(BULBS)],
                "Neon",
            )
    primitive("ball", (x, y + height, z), (0.7, 0.7, 0.7), GOLD, "Neon")


def string_lights(start, end, sag, count):
    a, b = Vector(start), Vector(end)
    for index in range(count):
        t = index / (count - 1)
        point = a.lerp(b, t)
        point.y -= sag * math.sin(math.pi * t)
        primitive("ball", tuple(point), (0.34, 0.34, 0.34), BULBS[index % len(BULBS)], "Neon")


def main():
    store.OUTPUT.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    scene = bpy.context.scene
    engines = [item.identifier for item in scene.render.bl_rna.properties["engine"].enum_items]
    use_cycles = os.environ.get("GIFT_WRAP_ART_ENGINE") == "CYCLES" or not any(
        name in engines for name in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE")
    )
    if use_cycles:
        scene.render.engine = "CYCLES"
        scene.cycles.device = "CPU"
        scene.cycles.samples = int(os.environ.get("GIFT_WRAP_ART_SAMPLES", "96"))
        scene.cycles.use_denoising = True
    else:
        scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in engines else "BLENDER_EEVEE"
        scene.eevee.taa_render_samples = 32
    scene.render.resolution_percentage = int(os.environ.get("GIFT_WRAP_ART_PERCENT", "100"))
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Punchy"
    world = bpy.data.worlds.new("Dusk")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.05, 0.08, 0.22, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.25
    scene.world = world

    store.model("Shop/Storefront", skip=("Markers", "Shelves", "Backroom", "SignBoard", "Register", "BoxStack"))
    for key in ("Decor/StorefrontHoliday", "Decor/ShopWindowLights", "Decor/ShopFireplace"):
        store.model(key)
    for x, z in ((-12, -2), (7, -3), (13, -2)):
        store.model("Parcels/Cube", (x, 0, z), scale=1.25, roles={"Paper": CRANBERRY, "Ribbon": GOLD})
    teddy = store.model("Gifts/OversizedTeddy", store.TEDDY_AT, math.pi, store.TEDDY_SCALE)
    store.model("Parcels/Cube", (2.75, 3.7, 0.6), 0.25, 0.54, {"Paper": PINE, "Ribbon": GOLD})
    cloth = store.folded_paper()
    store.model("Props/RibbonSpool", (1.25, 3.71, 1.75), -0.2, 0.8, {"Ribbon": GOLD})
    store.model("Characters/Customer", (-7.2, 0, 5.2), math.pi * 1.15, 1.0)
    tree((8.0, 0, 0.2), 6.2)
    string_lights((-10, 9.2, -4.6), (10, 9.2, -4.6), 0.9, 23)

    store.light("Warm key", (-5, 8.1, 5.8), (-2, 5.25, 1), 900, (1, 0.72, 0.5), 4)
    store.light("Counter fill", (3.5, 7, 5), (-1.5, 5.6, 1), 220, (0.62, 0.78, 1), 5)
    store.light("Gold rim", (-2.7, 8.5, -0.5), (-2, 5.0, 1), 800, (1, 0.7, 0.45), 3)
    store.light("Tree glow", (5.5, 6, 4.0), (8.0, 3, 0.2), 500, (1, 0.6, 0.35), 4)

    store.render(scene, "thumbnail-festive", (1920, 1080), (0.9, 7.0, 11.4), (0.6, 5.0, 0.0), 24)
    for obj in teddy + [cloth]:
        obj.hide_render = True
    store.model("Parcels/Teddy", store.TEDDY_AT, math.pi, store.TEDDY_SCALE, {"Paper": CRANBERRY, "Ribbon": GOLD})
    store.render(scene, "icon-festive", (512, 512), (-0.6, 6.9, 6.4), (-2.2, 6.1, 1.0), 40)
    # The finished parcel in the same festive shot: a second thumbnail for Roblox's thumbnail personalization.
    store.render(scene, "thumbnail-festive-bow", (1920, 1080), (0.9, 7.0, 11.4), (0.6, 5.0, 0.0), 24)


if __name__ == "__main__":
    main()
