"""Render a tools/preview/compose.py scene as a PNG contact sheet with Blender, for machines without Node or
Playwright (tools/preview/render.mjs does the same with three.js). Two steps:

    blender -b -P tools/blender/render_sheet.py -- scene.json out.png [--cpu]   # renders every cell
    python3 tools/blender/render_sheet.py scene.json out.png                    # stitches + titles (Pillow)

The first step writes one image per cell to out.png.cells/; the second lays them out in the scene's columns and
draws each cell's title, like render.mjs. Lighting follows render.mjs: night-blue sky, a snow disc, one sun from
behind the camera's left. --cpu renders with Cycles on the CPU instead of EEVEE.
"""

import json
import math
import os
import sys

try:
    import bpy
    from mathutils import Matrix, Vector
except ImportError:
    bpy = None


def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def render_cells(scene_path, out_path, cpu):
    data = json.load(open(scene_path, encoding="utf-8"))
    cw, ch = data["cell"]
    cell_dir = out_path + ".cells"
    os.makedirs(cell_dir, exist_ok=True)
    # Roblox -> Blender axes: (x, y, z)_rbx -> (x, -z, y)_bl
    P = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))

    def to_bl(v):
        return (P @ Vector((v[0], v[1], v[2], 1))).to_3d()

    materials = {}

    def material(p):
        alpha = 1 - p["transparency"]
        if p["material"] in ("Ice", "Glass"):
            alpha = min(alpha, 0.75)
        color = tuple(srgb_to_linear(c) for c in p["color"])
        key = (tuple(round(c, 4) for c in color), p["material"], round(alpha, 2))
        if key in materials:
            return materials[key]
        mat = bpy.data.materials.new(p["material"])
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = (*color, 1)
        rough, metal = {
            "Metal": (0.35, 0.8),
            "CorrodedMetal": (0.6, 0.6),
            "Foil": (0.25, 0.9),
            "Ice": (0.08, 0),
            "Glass": (0.05, 0),
            "Neon": (0.4, 0),
            "Fabric": (0.95, 0),
            "Snow": (0.9, 0),
            "Slate": (0.85, 0),
        }.get(p["material"], (0.6, 0))
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
        if p["material"] == "Neon":
            bsdf.inputs["Emission Color"].default_value = (*color, 1)
            bsdf.inputs["Emission Strength"].default_value = 4.0
        if alpha < 1:
            bsdf.inputs["Alpha"].default_value = alpha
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
        if kind == "Ball":
            bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=0.5)
        elif kind == "Cylinder":  # Roblox cylinders run along local X
            bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.5, depth=1, rotation=(0, math.pi / 2, 0))
        else:
            bpy.ops.mesh.primitive_cube_add(size=1)
        obj = bpy.context.active_object
        obj.data.transform(obj.matrix_world)
        mesh = obj.data
        bpy.data.objects.remove(obj)
        meshes[kind] = mesh
        return mesh

    def add(mesh, matrix, mat):
        obj = bpy.data.objects.new("Prim", mesh)
        obj.matrix_world = matrix
        obj.data.materials.clear() if False else None
        if len(obj.data.materials) == 0:
            obj.data.materials.append(None)
        obj.material_slots[0].link = "OBJECT"
        obj.material_slots[0].material = mat
        bpy.context.scene.collection.objects.link(obj)

    for index, cell in enumerate(data["cells"]):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        materials.clear()
        meshes.clear()
        scene = bpy.context.scene
        if cpu:
            scene.render.engine = "CYCLES"
            scene.cycles.device = "CPU"
            scene.cycles.samples = 32
            scene.cycles.use_denoising = True
        else:
            engines = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
            scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in engines else "BLENDER_EEVEE"
        scene.render.resolution_x, scene.render.resolution_y = cw, ch
        scene.view_settings.view_transform = "Standard"
        world = bpy.data.worlds.new("Sky")
        world.use_nodes = True
        bg = world.node_tree.nodes["Background"]
        bg.inputs[0].default_value = (*(srgb_to_linear(c / 255) for c in (0x2A, 0x33, 0x46)), 1)
        bg.inputs[1].default_value = 1.0
        scene.world = world

        target = to_bl(cell["camera"]["target"])
        sun_data = bpy.data.lights.new("Sun", "SUN")
        sun_data.energy = 3.5
        sun_data.angle = math.radians(3)
        sun = bpy.data.objects.new("Sun", sun_data)
        t = cell["camera"]["target"]
        sun_from = to_bl((t[0] - 20, t[1] + 40, t[2] - 30))
        sun.rotation_euler = (target - sun_from).to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(sun)
        fill_data = bpy.data.lights.new("Fill", "SUN")
        fill_data.energy = 0.8
        fill = bpy.data.objects.new("Fill", fill_data)
        fill.rotation_euler = (math.radians(-40), 0, math.radians(200))
        scene.collection.objects.link(fill)

        bpy.ops.mesh.primitive_circle_add(vertices=48, radius=60, fill_type="NGON")
        ground = bpy.context.active_object
        snow = {"color": [0xDD / 255, 0xE6 / 255, 0xF0 / 255], "material": "Snow", "transparency": 0}
        ground.data.materials.append(material(snow))

        for p in cell["prims"]:
            m = Matrix([p["matrix"][c * 4 : c * 4 + 4] for c in range(4)]).transposed()  # column-major in
            x, y, z = p["size"]
            mat = material(p)
            if p.get("mesh") == "Head":  # the R6 head: a capsule, as render.mjs draws it
                r = min(x, z) * 0.62
                h = y * 1.25
                body = Matrix.Diagonal((2 * r, max(h - r, 0.01), 2 * r, 1))
                add(unit_mesh("Cylinder"), P @ m @ body @ Matrix.Rotation(math.pi / 2, 4, "Z") @ P.transposed(), mat)
                for end in (-1, 1):
                    cap = Matrix.Translation((0, end * max(h - r, 0.01) / 2, 0)) @ Matrix.Diagonal((2 * r, 2 * r, 2 * r, 1))
                    add(unit_mesh("Ball"), P @ m @ cap @ P.transposed(), mat)
                continue
            if p["shape"] == "Ball":
                d = min(x, y, z)
                size = Matrix.Diagonal((d, d, d, 1))
                kind = "Ball"
            elif p["shape"] == "Cylinder":
                d = min(y, z)
                size = Matrix.Diagonal((x, d, d, 1))
                kind = "Cylinder"
            else:
                size = Matrix.Diagonal((x, y, z, 1))
                kind = "Block"
            add(unit_mesh(kind), P @ m @ size @ P.transposed(), mat)

        cam_data = bpy.data.cameras.new("Cam")
        cam_data.sensor_fit = "VERTICAL"
        cam_data.angle_y = math.radians(cell["camera"]["fov"])
        cam_data.clip_end = 1000
        cam = bpy.data.objects.new("Cam", cam_data)
        cam.location = to_bl(cell["camera"]["position"])
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(cam)
        scene.camera = cam
        scene.render.filepath = os.path.join(cell_dir, f"cell_{index:03d}.png")
        bpy.ops.render.render(write_still=True)
        print(f"rendered cell {index + 1}/{len(data['cells'])}: {cell['title']}")
    json.dump(
        {"columns": data["columns"], "cell": data["cell"], "titles": [c["title"] for c in data["cells"]]},
        open(os.path.join(cell_dir, "sheet.json"), "w", encoding="utf-8"),
    )


def stitch(out_path):
    from PIL import Image, ImageDraw, ImageFont

    cell_dir = out_path + ".cells"
    sheet = json.load(open(os.path.join(cell_dir, "sheet.json"), encoding="utf-8"))
    columns = sheet["columns"]
    cw, ch = sheet["cell"]
    titles = sheet["titles"]
    rows = math.ceil(len(titles) / columns)
    image = Image.new("RGB", (columns * cw, rows * ch), (0x1D, 0x23, 0x30))
    draw = ImageDraw.Draw(image)
    try:
        font = ImageFont.truetype("arialbd.ttf", 15)
    except OSError:
        try:
            font = ImageFont.truetype("DejaVuSans-Bold.ttf", 15)
        except OSError:
            font = ImageFont.load_default()
    for i, title in enumerate(titles):
        x, y = (i % columns) * cw, (i // columns) * ch
        image.paste(Image.open(os.path.join(cell_dir, f"cell_{i:03d}.png")).convert("RGB"), (x, y))
        draw.text((x + 11, y + 9), title, fill=(0, 0, 0), font=font)
        draw.text((x + 10, y + 8), title, fill=(255, 255, 255), font=font)
    image.save(out_path)
    print(f"stitched {len(titles)} cells -> {out_path}")


if bpy is not None:
    argv = sys.argv[sys.argv.index("--") + 1 :]
    render_cells(argv[0], argv[1], "--cpu" in argv)
elif __name__ == "__main__":
    stitch(sys.argv[2])
