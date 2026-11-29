"""Greybox helpers: write Rojo .model.json parts, markers and models in a readable, stable layout.

The committed JSON is what the game uses; these scripts regenerate it. Art is placeholder by design
(docs/ASSETS.md): every model carries Placeholder = true and code relies only on named markers.
"""

import json
import math

PALETTE = {
    "ivory": [244, 231, 212],
    "ink": [48, 39, 33],
    "walnut": [107, 67, 56],
    "pine": [40, 83, 76],
    "cranberry": [172, 59, 71],
    "amber": [232, 173, 84],
    "paper": [255, 248, 236],
    "snow": [242, 244, 248],
    "asphalt": [58, 60, 68],
    "stone": [160, 160, 166],
    "brick": [132, 72, 58],
    "slate": [74, 82, 96],
    "gold": [232, 190, 84],
    "glass": [170, 205, 225],
    "white": [255, 255, 255],
    "bark": [92, 64, 51],
}

IDENT = [1, 0, 0, 0, 1, 0, 0, 0, 1]


def ry(deg):
    c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    return [c, 0, s, 0, 1, 0, -s, 0, c]


RZ90 = [0, -1, 0, 1, 0, 0, 0, 0, 1]  # a cylinder's axis (local X) points up


def r(v):
    v = round(float(v), 4) + 0.0
    return int(v) if v.is_integer() else v


def cf(pos, rot=IDENT):
    return [r(x) for x in pos] + [r(x) for x in rot]


def part(name, size, pos, color, material="SmoothPlastic", rot=IDENT, shape=None, collide=True,
         shadow=True, transparency=None, attrs=None, children=None, extra=None):
    props = {
        "Anchored": True,
        "Size": [r(s) for s in size],
        "CFrame": cf(pos, rot),
        "Color": {"Color3uint8": PALETTE[color]},
        "Material": material,
        "TopSurface": "Smooth",
        "BottomSurface": "Smooth",
    }
    if shape:
        props["Shape"] = shape
    if not collide:
        props["CanCollide"] = False
        props["CanTouch"] = False
    if not shadow:
        props["CastShadow"] = False
    if transparency is not None:
        props["Transparency"] = transparency
    if extra:
        props.update(extra)
    node = {"name": name, "className": "Part", "properties": props}
    if attrs:
        node["attributes"] = attrs
    if children:
        node["children"] = children
    return node


def marker(name, size, pos, rot=IDENT, attrs=None):
    """An invisible, non-colliding part that code finds by name (a spot, a path point, a prompt anchor)."""
    node = {
        "name": name,
        "className": "Part",
        "properties": {
            "Anchored": True,
            "Size": [r(s) for s in size],
            "CFrame": cf(pos, rot),
            "Transparency": 1,
            "CanCollide": False,
            "CanTouch": False,
            "CanQuery": False,
            "CastShadow": False,
            "Color": {"Color3uint8": PALETTE["cranberry"]},
            "Material": "SmoothPlastic",
        },
    }
    if attrs:
        node["attributes"] = attrs
    return node


def folder(name, children):
    return {"name": name, "className": "Folder", "children": children}


def color3(name):
    """Float Color3 for non-part properties (lights, GUI text and backgrounds)."""
    return {"Color3": [round(c / 255, 4) for c in PALETTE[name]]}


def light(kind, brightness, rng, color="amber", extra=None):
    props = {"Brightness": brightness, "Range": rng, "Color": color3(color)}
    if extra:
        props.update(extra)
    return {"name": kind, "className": kind, "properties": props}


def sign(text, face="Front", color="ivory", bg="pine", size=60):
    return {
        "name": "Sign",
        "className": "SurfaceGui",
        "properties": {"Face": face, "SizingMode": "PixelsPerStud", "PixelsPerStud": 40, "LightInfluence": 0},
        "children": [{
            "name": "Text",
            "className": "TextLabel",
            "properties": {
                "Size": {"UDim2": [[1, 0], [1, 0]]},
                "BackgroundColor3": color3(bg),
                "TextColor3": color3(color),
                "Text": text,
                "TextScaled": True,
                "Font": "GothamBold",
            },
        }],
    }


def model(name, primary_id, children, attrs=None):
    a = {"Rojo_Target_PrimaryPart": primary_id, "Placeholder": True}
    if attrs:
        a.update(attrs)
    node = {"className": "Model", "attributes": a, "children": children}
    if name:
        node["__name"] = name  # not written: Rojo names a model file after the file
    return node


def rid(node, ident):
    node.setdefault("attributes", {})["Rojo_Id"] = ident
    return node


def dump(value, indent=0):
    pad = "  " * indent
    if isinstance(value, dict):
        items = [f'{pad}  {json.dumps(k)}: {dump(v, indent + 1)}' for k, v in value.items()]
        return "{\n" + ",\n".join(items) + "\n" + pad + "}"
    if isinstance(value, list):
        if all(not isinstance(v, (dict, list)) for v in value):
            return json.dumps(value, separators=(", ", ": "))
        return "[\n" + ",\n".join(pad + "  " + dump(v, indent + 1) for v in value) + "\n" + pad + "]"
    return json.dumps(value, ensure_ascii=False)


def write(path, node):
    node.pop("__name", None)
    with open(path, "w") as f:
        f.write(dump(node) + "\n")
