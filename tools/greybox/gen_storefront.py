"""Writes assets/Shop/Storefront.model.json: the walkable shop (docs/BIBLE.md, greybox).

Local frame: origin on the floor's top surface at the shop's centre, +Y up, the front (street) faces +Z.
The shop spans X -20..20, Z -15..15. Sales floor Z -5..15, backroom Z -15..-5.
Code finds things only by name: Markers/*, Shelves/Shelf<n>/{Display,Front}, WrappingWall/<Kind>_<Material>.
"""

import math
import sys

from kit import IDENT, RZ90, folder, light, marker, model, part, rid, ry, sign, write

H, T = 12.0, 0.6


def rotate(point, deg):
    x, y, z = point
    c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    return [x * c + z * s, y, -x * s + z * c]


def at(origin, local, deg):
    p = rotate(local, deg)
    return [origin[0] + p[0], origin[1] + p[1], origin[2] + p[2]]


def wall(name, x0, x1, y0, y1, z, color="ivory", material="Plaster"):
    return part(name, [x1 - x0, y1 - y0, T], [(x0 + x1) / 2, (y0 + y1) / 2, z], color, material)


def side_wall(name, x, z0, z1, y0=0, y1=H, color="ivory"):
    return part(name, [T, y1 - y0, z1 - z0], [x, (y0 + y1) / 2, (z0 + z1) / 2], color, "Plaster")


children = []
floor = rid(part("Floor", [40, 1, 30], [0, -0.5, 0], "walnut", "WoodPlanks",
                 extra={"PivotOffset": [0, 0.5, 0] + IDENT}), "Storefront.Floor")
children.append(floor)
children.append(part("BackroomFloor", [40, 0.05, 10], [0, 0.03, -10], "stone", "Concrete", collide=False))

# Outer walls
walls = [
    # back wall with a loading door X 9..15
    wall("BackWallLeft", -20, 9, 0, H, -15 + T / 2),
    wall("BackWallRight", 15, 20, 0, H, -15 + T / 2),
    wall("BackDoorLintel", 9, 15, 9, H, -15 + T / 2),
    side_wall("LeftWall", -20 + T / 2, -15, 15),
    side_wall("RightWall", 20 - T / 2, -15, 15),
    # front wall: door X -3..3 (to 8.5), windows X -16..-6 and 6..16 (2.5 to 8.5)
    wall("FrontLeftEnd", -20, -16, 0, H, 15 - T / 2, "pine", "SmoothPlastic"),
    wall("FrontRightEnd", 16, 20, 0, H, 15 - T / 2, "pine", "SmoothPlastic"),
    wall("FrontLeftSill", -16, -6, 0, 2.5, 15 - T / 2, "pine", "SmoothPlastic"),
    wall("FrontRightSill", 6, 16, 0, 2.5, 15 - T / 2, "pine", "SmoothPlastic"),
    wall("FrontLeftHead", -16, -6, 8.5, H, 15 - T / 2, "pine", "SmoothPlastic"),
    wall("FrontRightHead", 6, 16, 8.5, H, 15 - T / 2, "pine", "SmoothPlastic"),
    wall("FrontLeftPier", -6, -3, 0, H, 15 - T / 2, "pine", "SmoothPlastic"),
    wall("FrontRightPier", 3, 6, 0, H, 15 - T / 2, "pine", "SmoothPlastic"),
    wall("DoorLintel", -3, 3, 8.5, H, 15 - T / 2, "pine", "SmoothPlastic"),
    part("WindowLeft", [10, 6, 0.2], [-11, 5.5, 15 - T / 2], "glass", "Glass", transparency=0.55),
    part("WindowRight", [10, 6, 0.2], [11, 5.5, 15 - T / 2], "glass", "Glass", transparency=0.55),
    # partition between sales floor and backroom, door X -4..4
    wall("PartitionLeft", -20, -4, 0, H, -5, "ivory"),
    wall("PartitionRight", 4, 20, 0, H, -5, "ivory"),
    wall("PartitionLintel", -4, 4, 9, H, -5, "ivory"),
    part("Ceiling", [40, 0.6, 30], [0, H + 0.3, 0], "ivory", "Plaster"),
    # wainscot trim along the inside of the front wall, split at the door (X -3..3) so the entrance stays open
    part("WainscotLeft", [16.5, 3, 0.2], [-11.25, 1.5, 15 - T - 0.1], "cranberry", "SmoothPlastic", collide=False),
    part("WainscotRight", [16.5, 3, 0.2], [11.25, 1.5, 15 - T - 0.1], "cranberry", "SmoothPlastic", collide=False),
]
signboard = part("SignBoard", [16, 2.4, 0.4], [0, 10.4, 15.3], "cranberry", "SmoothPlastic",
                 children=[sign("GIFT SHOP", face="Back", color="paper", bg="cranberry")])
walls.append(signboard)
children.append(folder("Structure", walls))

# Ceiling lights
lamps = []
for i, (x, z) in enumerate([(-10, 8), (10, 8), (-10, -0.5), (10, -0.5), (0, -10)]):
    lamps.append(part(f"Lamp{i + 1}", [2.4, 0.4, 2.4], [x, H - 0.25, z], "amber", "Neon", collide=False,
                      shadow=False, children=[light("PointLight", 1.4, 26, "paper", {"Shadows": True})]))
children.append(folder("Lights", lamps))

# Shelves: (slot, centre on the floor, facing angle; 0 = faces +Z)
SHELVES = [
    (1, [-18.6, 0, 9.5], 90),
    (2, [-18.6, 0, 1.5], 90),
    (3, [18.6, 0, 9.5], -90),
    (4, [18.6, 0, 1.5], -90),
    (5, [-8, 0, 7], 0),
    (6, [8, 0, 7], 0),
]
shelves = []
for slot, origin, deg in SHELVES:
    L, D = 7.0, 2.0
    parts = []
    base = rid(part("Base", [L, 0.6, D], at(origin, [0, 0.3, 0], deg), "walnut", "Wood", rot=ry(deg)),
               f"Storefront.Shelf{slot}.Base")
    parts.append(base)
    parts.append(part("Back", [L, 6, 0.3], at(origin, [0, 3, -D / 2 + 0.15], deg), "pine", "Wood", rot=ry(deg)))
    for side in (-1, 1):
        parts.append(part("Side", [0.3, 6, D], at(origin, [side * (L / 2 - 0.15), 3, 0], deg), "pine", "Wood",
                          rot=ry(deg)))
    for k, y in enumerate([1.9, 3.5, 5.1]):
        parts.append(part(f"Board{k + 1}", [L - 0.6, 0.2, D - 0.3], at(origin, [0, y, 0.1], deg), "walnut", "Wood",
                          rot=ry(deg)))
    parts.append(part("Label", [3, 0.8, 0.1], at(origin, [0, 0.85, D / 2 + 0.06], deg), "paper", rot=ry(deg),
                      collide=False))
    # Display: the volume items fill (three boards); Front: where a customer stands and the Stock prompt sits
    # The grid's rows start on Board1's top (2.0) and are one board gap (1.6) tall, so items rest on boards.
    parts.append(marker("Display", [L - 0.8, 4.8, D - 0.6], at(origin, [0, 4.4, 0.1], deg), ry(deg),
                        {"Rows": 3, "Columns": 2}))
    parts.append(marker("Front", [2, 5, 2], at(origin, [0, 2.5, D / 2 + 2.2], deg), ry(deg)))
    shelves.append({"name": f"Shelf{slot}", "className": "Model",
                    "attributes": {"Rojo_Target_PrimaryPart": f"Storefront.Shelf{slot}.Base", "Slot": slot},
                    "children": parts})
children.append(folder("Shelves", shelves))

# Wrap counter, facing the shop (+Z); 12 studs wide for two wrap stations with 4.2 studs clear to the partition.
counter = [
    part("WrapCounter", [12, 3.4, 3], [0, 1.7, 1.2], "walnut", "Wood"),
    part("WrapCounterTop", [12.4, 0.3, 3.4], [0, 3.55, 1.2], "paper", "SmoothPlastic"),
    part("Register", [1.8, 1.4, 1.4], [5.1, 4.4, 0.8], "ink", "SmoothPlastic"),
    part("BoxStack", [1.6, 1.2, 1.6], [-5.1, 4.3, 0.6], "amber", "Cardboard"),
]
children.append(folder("Counter", counter))

# Wrapping wall on the partition's sales-floor face: paper rolls on the left, ribbon spools on the right,
# separated horizontally (>= 3.8 studs apart) so mobile ProximityPrompts never compete vertically.
wall_parts = [
    part("WrapRack", [12, 4.8, 0.4], [-11.4, 4.2, -4.5], "walnut", "Wood"),
    part("RibbonRack", [12, 4.8, 0.4], [11.4, 4.2, -4.5], "walnut", "Wood"),
]
PAPERS = [("Cranberry", "cranberry"), ("CreamSnow", "ivory"), ("PinePlaid", "pine")]
RIBBONS = [("GoldStar", "gold"), ("RedBow", "cranberry"), ("WhiteLoop", "white")]
for i, (key, color) in enumerate(PAPERS):
    wall_parts.append(part(f"Paper_{key}", [2.6, 1.1, 1.1], [-15.2 + i * 3.8, 4.2, -3.9], color, "Fabric",
                           rot=IDENT, shape="Cylinder", attrs={"Kind": "Paper", "Material": key}))
for i, (key, color) in enumerate(RIBBONS):
    wall_parts.append(part(f"Ribbon_{key}", [0.8, 1.6, 1.6], [7.6 + i * 3.8, 4.2, -3.9], color, "Fabric",
                           rot=IDENT, shape="Cylinder", attrs={"Kind": "Ribbon", "Material": key}))
wall_parts.append(part("WallLabel", [9, 0.9, 0.1], [-11.4, 7.1, -4.25], "paper", collide=False,
                       children=[sign("WRAPPING PAPER", face="Back", color="ink", bg="paper")]))
wall_parts.append(part("RibbonLabel", [9, 0.9, 0.1], [11.4, 7.1, -4.25], "paper", collide=False,
                       children=[sign("RIBBONS", face="Back", color="ink", bg="paper")]))
children.append(folder("WrappingWall", wall_parts))

# Backroom: crate pile, order computer, loading dock
back = [
    part("Desk", [5, 2.8, 2.4], [12, 1.4, -8], "walnut", "Wood"),
    part("Monitor", [2.6, 1.8, 0.3], [12, 3.8, -8.6], "ink", "SmoothPlastic",
         children=[sign("ORDERS", face="Back", color="paper", bg="slate")]),
    part("CratePad", [10, 0.1, 6], [-11, 0.08, -10], "amber", "SmoothPlastic", collide=False),
    part("DockMat", [6, 0.1, 3], [12, 0.08, -13], "slate", "SmoothPlastic", collide=False),
    part("BackShelf", [8, 7, 1.6], [0, 3.5, -14], "pine", "Wood"),
]
children.append(folder("Backroom", back))

markers = [
    marker("WrapSpot", [3.6, 5, 2.6], [-2.2, 3.7 + 2.5, 1.2]),
    marker("WrapSpot2", [3.6, 5, 2.6], [2.2, 3.7 + 2.5, 1.2]),
    marker("CustomerSpot", [2, 5, 2], [-2.2, 2.5, 3.8], ry(180)),
    marker("CustomerSpot2", [2, 5, 2], [2.2, 2.5, 3.8], ry(180)),
    marker("ClerkSpot", [2, 5, 2], [-2.2, 2.5, -2.5]),
    marker("Queue1", [2, 5, 2], [0, 2.5, 6.1], ry(180)),
    marker("Queue2", [2, 5, 2], [0, 2.5, 8.4], ry(180)),
    marker("Queue3", [2, 5, 2], [0, 2.5, 10.7], ry(180)),
    marker("Register", [2, 2, 2], [5.1, 4.4, 0.8]),
    marker("CratePile", [10, 4, 6], [-11, 2, -10]),
    marker("Computer", [3, 3, 2], [12, 3.8, -8.2]),
    marker("LoadingDock", [6, 4, 3], [12, 2, -13]),
    marker("Entrance", [4, 5, 2], [0, 2.5, 12.8], ry(180)),
    marker("Outside", [4, 5, 2], [0, 2.5, 19], ry(180)),
    marker("PlayerSpawn", [2, 1, 2], [7, 0.5, 19.5], ry(180)),
    # hired staff stand here: the stocker by the crate pile, the wrapper behind station 2
    marker("StockerSpot", [2, 5, 2], [-4.5, 2.5, -10], ry(-90)),
    marker("WrapperSpot", [2, 5, 2], [2.2, 2.5, -2.5]),
]
children.append(folder("Markers", markers))

write(sys.argv[1], model("Storefront", "Storefront.Floor", children))
print("storefront written")
