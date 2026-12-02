"""Streaming reader for Roblox XML places/models (.rbxlx/.rbxmx). Builds a light tree:
nodes[ref] = {class, name, parent, children, props{name: (type, value)}}. Skips big binary blobs (MeshData etc.)
to save memory.

    from rbxlx import load, path
    nodes = load("Place.rbxlx")

Adapted from a friend's toolkit (shared with the owner, Dec 2026).
"""
import xml.etree.ElementTree as ET

SKIP_PROPS = {"PhysicsData", "MeshData", "ChildData", "PhysicalConfigData", "InitialSize", "AttributesSerialize",
              "Tags", "ModelMeshData", "SerializedDefaultAttributes", "Source", "LinkedSource", "HistoryId"}

def _value(el):
    t = el.tag
    if t in ("CoordinateFrame", "CFrame", "OptionalCoordinateFrame"):
        cf = el.find("CFrame") if t == "OptionalCoordinateFrame" else el
        if cf is None:
            return None
        g = {c.tag: float(c.text) for c in cf}
        return (g.get("X", 0), g.get("Y", 0), g.get("Z", 0),
                g.get("R00", 1), g.get("R01", 0), g.get("R02", 0), g.get("R10", 0), g.get("R11", 1),
                g.get("R12", 0), g.get("R20", 0), g.get("R21", 0), g.get("R22", 1))
    if t in ("Vector3",):
        return tuple(float(c.text) for c in el)
    if t == "Color3":
        return tuple(float(c.text) for c in el)
    if t == "Color3uint8":
        v = int(el.text)
        return ((v >> 16) & 255, (v >> 8) & 255, v & 255)
    if t in ("float", "double", "int", "int64", "token", "BrickColor"):
        try:
            return float(el.text)
        except (TypeError, ValueError):
            return None
    if t == "bool":
        return el.text == "true"
    if t in ("string", "Content", "ProtectedString"):
        u = el.find("url")
        if u is not None:
            return u.text
        return el.text
    if t == "ColorSequence" or t == "NumberSequence" or t == "NumberRange":
        return el.text
    return None

def load(path, wanted_classes=None):
    nodes = {}
    stack = []
    for ev, el in ET.iterparse(path, events=("start", "end")):
        if ev == "start" and el.tag == "Item":
            ref = el.get("referent")
            parent = stack[-1] if stack else None
            nodes[ref] = {"class": el.get("class"), "name": "", "parent": parent, "children": [], "props": {}}
            if parent:
                nodes[parent]["children"].append(ref)
            stack.append(ref)
        elif ev == "end":
            if el.tag == "Properties" and stack:
                node = nodes[stack[-1]]
                for p in el:
                    pn = p.get("name")
                    if pn in SKIP_PROPS:
                        continue
                    if pn == "Name":
                        node["name"] = p.text or ""
                        continue
                    v = _value(p)
                    if v is not None:
                        node["props"][pn] = (p.tag, v)
                el.clear()
            elif el.tag == "Item":
                stack.pop()
                el.clear()
    return nodes

def path(nodes, ref):
    parts = []
    while ref:
        parts.append(nodes[ref]["name"]); ref = nodes[ref]["parent"]
    return ".".join(reversed(parts))
