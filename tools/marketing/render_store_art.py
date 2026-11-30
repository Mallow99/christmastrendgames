"""Render the beta store art from the checked-in Rojo models with Blender 4.3+.

From the repo root:
    blender -b -t 3 --python-exit-code 1 --python tools/marketing/render_store_art.py

Use GIFT_WRAP_ART_DIR and GIFT_WRAP_ART_PERCENT for proofs. Set GIFT_WRAP_ART_VARIANT
to thumbnail, icon or icon-bow to render only that image.
"""

import json
import math
import os
from functools import lru_cache
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[2]
OUTPUT = Path(os.environ.get("GIFT_WRAP_ART_DIR", ROOT / "assets/marketing"))
BASIS = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))  # Roblox up (+Y) to Blender up (+Z)
TEDDY_AT = (-2.2, 3.7, 1.2)
TEDDY_SCALE = 0.73
CRANBERRY = (0.68, 0.12, 0.2)
GOLD = (0.98, 0.72, 0.23)


def srgb_to_linear(value):
    return value / 12.92 if value < 0.04045 else ((value + 0.055) / 1.055) ** 2.4


@lru_cache(maxsize=None)
def material(color, kind):
    mat = bpy.data.materials.new(kind)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    linear = tuple(srgb_to_linear(value) for value in color)
    shader.inputs["Base Color"].default_value = (*linear, 1)
    shader.inputs["Roughness"].default_value = 0.77 if kind == "Fabric" else 0.53
    if kind == "Metal":
        shader.inputs["Metallic"].default_value = 0.5
    elif kind == "Neon":
        shader.inputs["Emission Color"].default_value = (*linear, 1)
        shader.inputs["Emission Strength"].default_value = 0.65
    elif kind == "Fabric":
        shader.inputs["Sheen Weight"].default_value = 0.23
    return mat


@lru_cache(maxsize=None)
def mesh_for(shape, mat):
    if shape == "Ball":
        bpy.ops.mesh.primitive_uv_sphere_add(segments=40, ring_count=24, radius=0.5)
    elif shape == "Cylinder":
        bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=0.5, depth=1)
        bpy.context.object.data.transform(Matrix.Rotation(math.pi / 2, 4, "Y"))
    else:
        bpy.ops.mesh.primitive_cube_add(size=1)
    obj = bpy.context.object
    mesh = obj.data
    if shape in ("Ball", "Cylinder"):
        for face in mesh.polygons:
            face.use_smooth = shape == "Ball" or len(face.vertices) == 4
    mesh.materials.append(mat)
    bpy.data.objects.remove(obj, do_unlink=True)
    return mesh


def parts(node, skip):
    if node.get("name") in skip:
        return
    if node["className"] == "Part":
        yield node
    for child in node.get("children", []):
        yield from parts(child, skip)


def model(key, at=(0, 0, 0), yaw=0.0, scale=1.0, roles=None, skip=()):
    tree = json.loads((ROOT / "assets" / f"{key}.model.json").read_text())
    transform = Matrix.Rotation(yaw, 3, "Y")
    objects = []
    for node in parts(tree, skip):
        props = node["properties"]
        if props.get("Transparency", 0) > 0:
            continue
        cf = props["CFrame"]
        rotation = Matrix((cf[3:6], cf[6:9], cf[9:12]))
        color = tuple(value / 255 for value in props["Color"]["Color3uint8"])
        role = node.get("attributes", {}).get("WrapRole")
        if roles and role in roles:
            color = roles[role]
        mat = material(color, props["Material"])
        mesh = mesh_for(props.get("Shape", "Block"), mat)
        obj = bpy.data.objects.new(node["name"], mesh)
        bpy.context.collection.objects.link(obj)
        obj.location = BASIS @ (Vector(at) + transform @ (Vector(cf[:3]) * scale))
        obj.rotation_euler = (BASIS @ transform @ rotation).to_euler()
        obj.scale = tuple(scale * length for length in props["Size"])
        bevel = obj.modifiers.new("Edge highlights", "BEVEL")
        bevel.width = 0.016
        bevel.segments = 2
        if props.get("Shape", "Block") != "Block":
            obj.modifiers.remove(bevel)
        objects.append(obj)
    return objects


def point_at(obj, position, focus):
    obj.location = BASIS @ Vector(position)
    obj.rotation_euler = (BASIS @ Vector(focus) - obj.location).to_track_quat("-Z", "Y").to_euler()


def light(name, position, focus, power, color, size):
    data = bpy.data.lights.new(name, "AREA")
    data.energy, data.color, data.shape, data.size = power, color, "DISK", size
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    point_at(obj, position, focus)


def folded_paper():
    # A posed sheet illustrates the wrapping action in the key art.
    vertices = []
    for index in range(21):
        t = index / 20
        x = -3.75 + 3.15 * t
        z = 2.64 - 0.19 * math.cos(math.pi * (t - 0.5))
        top = 4.48 + 0.65 * t + 0.18 * math.sin(math.pi * t)
        vertices.extend((BASIS @ Vector((x, 3.73, z)), BASIS @ Vector((x, top, z + 0.22))))
    mesh = bpy.data.meshes.new("Paper in mid-fold")
    mesh.from_pydata(vertices, [], [(i, i + 2, i + 3, i + 1) for i in range(0, 40, 2)])
    mesh.materials.append(material(CRANBERRY, "Fabric"))
    obj = bpy.data.objects.new("Paper in mid-fold", mesh)
    bpy.context.collection.objects.link(obj)
    for face in mesh.polygons:
        face.use_smooth = True
    obj.modifiers.new("Paper thickness", "SOLIDIFY").thickness = 0.024
    return obj


def render(scene, name, size, position, focus, focal_length):
    if os.environ.get("GIFT_WRAP_ART_VARIANT", name) != name:
        return
    cam = bpy.data.objects.new(name, bpy.data.cameras.new(name))
    bpy.context.collection.objects.link(cam)
    point_at(cam, position, focus)
    cam.data.lens = focal_length
    cam.data.dof.use_dof = True
    cam.data.dof.focus_distance = (Vector(position) - Vector(focus)).length
    cam.data.dof.aperture_fstop = 3.2
    scene.camera = cam
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.filepath = str(OUTPUT / f"{name}.png")
    bpy.ops.render.render(write_still=True)


def main():
    OUTPUT.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.eevee.taa_render_samples = 24
    scene.render.resolution_percentage = int(os.environ.get("GIFT_WRAP_ART_PERCENT", "100"))
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"

    model("Shop/Storefront", skip=("Markers", "Shelves", "Backroom", "SignBoard", "Register", "BoxStack"))
    for x, z in ((-12, -2), (7, -3), (13, -2)):
        model("Parcels/Cube", (x, 0, z), scale=1.25, roles={"Paper": CRANBERRY, "Ribbon": GOLD})
    teddy = model("Gifts/OversizedTeddy", TEDDY_AT, math.pi, TEDDY_SCALE)
    model("Parcels/Cube", (2.75, 3.7, 0.6), 0.25, 0.54, {"Paper": (0.13, 0.34, 0.29), "Ribbon": GOLD})
    cloth = folded_paper()
    model("Props/RibbonSpool", (1.25, 3.71, 1.75), -0.2, 0.8, {"Ribbon": GOLD})

    light("Warm key", (-5, 8.1, 5.8), (-2, 5.25, 1), 1030, (1, 0.78, 0.6), 5)
    light("Counter fill", (3.5, 7, 5), (-1.5, 5.6, 1), 530, (0.58, 0.78, 1), 5)
    light("Gold rim", (-2.7, 8.5, -0.5), (-2, 5.0, 1), 690, (1, 0.73, 0.49), 3)
    light("Wrap wall", (4.6, 7.5, 1), (4.6, 4.3, -4), 1200, (0.51, 0.66, 1), 9)

    render(scene, "thumbnail", (1920, 1080), (1.65, 6.8, 10.3), (-1.05, 5.15, 1.5), 32)
    icon_camera = (-1.0, 6.56, 5.85)
    icon_focus = (-2.2, 5.98, 1.38)
    render(scene, "icon", (512, 512), icon_camera, icon_focus, 50)

    for obj in teddy + [cloth]:
        obj.hide_render = True
    model("Parcels/Teddy", TEDDY_AT, math.pi, TEDDY_SCALE, {"Paper": CRANBERRY, "Ribbon": GOLD})
    render(scene, "icon-bow", (512, 512), icon_camera, (-2.2, 6.26, 1.38), 46)


if __name__ == "__main__":
    main()
