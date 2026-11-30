"""Writes Holly Lane and its warehouse lot templates (docs/BIBLE.md, greybox).

Local frame: origin on the north sidewalk's top at the street's centre, +Y up. Shops sit north of the
sidewalk (their fronts face +Z toward the road); the road runs along X; the south side has the town
square, the bank, the supply company and the warehouse lots. Code finds: Plots/Plot<n> (a shop's pivot),
Lots/Plot<n>/Warehouse<n>, Markers/CustomerSpawnWest|East, Markers/SidewalkWest|East.
"""

import sys
from pathlib import Path

from kit import IDENT, RZ90, folder, light, marker, model, part, rid, ry, sign, write

LENGTH = 380
children = []
ground = rid(part("Ground", [LENGTH, 1, 260], [0, -0.75, 20], "snow", "Snow",
                  extra={"PivotOffset": [0, 0.75, 0] + IDENT}), "HollyLane.Ground")
children.append(ground)
road = [
    part("NorthSidewalk", [LENGTH, 0.5, 8], [0, -0.25, 4], "stone", "Concrete"),
    part("Road", [LENGTH, 0.5, 24], [0, -0.45, 20], "asphalt", "Asphalt"),
    part("SouthSidewalk", [LENGTH, 0.5, 8], [0, -0.25, 36], "stone", "Concrete"),
]
for i in range(-9, 10):  # centre line dashes
    road.append(part(f"Dash{i + 10}", [8, 0.05, 0.5], [i * 20, -0.18, 20], "paper", "SmoothPlastic", collide=False))
children.append(folder("Road", road))

# Shop plots: a shop's origin is its floor centre; its front wall sits on the sidewalk's north edge (Z 0)
PLOT_X = [-125, -75, -25, 25, 75, 125]
plots = [marker(f"Plot{i + 1}", [40, 1, 30], [x, 0, -15], IDENT, {"Slot": i + 1}) for i, x in enumerate(PLOT_X)]
children.append(folder("Plots", plots))
# Alleys between plots: snowbanks so the gaps read as alleys
alleys = []
for i in range(len(PLOT_X) - 1):
    x = (PLOT_X[i] + PLOT_X[i + 1]) / 2
    alleys.append(part(f"AlleyBank{i + 1}", [6, 1.5, 26], [x, 0.4, -17], "snow", "Snow"))
children.append(folder("Alleys", alleys))

# Street lamps on both sidewalks
lamps = []
for i, x in enumerate(range(-175, 176, 25)):
    for side, z in (("N", 7.2), ("S", 32.8)):
        lamps.append(part(f"Post{side}{i}", [11, 0.5, 0.5], [x, 5.5, z], "ink", "Metal", rot=RZ90, shape="Cylinder"))
        lamps.append(part(f"Head{side}{i}", [1.4, 1.4, 1.4], [x, 11.2, z], "amber", "Neon", collide=False,
                          shadow=False, children=[light("PointLight", 2, 34, "amber", {"Shadows": False})]))
children.append(folder("Lamps", lamps))

south = []
# Town square with the big tree
south.append(part("Plaza", [56, 0.4, 44], [0, -0.3, 62], "stone", "Cobblestone"))
south.append(part("TreeTrunk", [6, 2.4, 2.4], [0, 3, 62], "bark", "Wood", rot=RZ90, shape="Cylinder"))
for k in range(6):
    d = 16 - k * 2.5
    south.append(part(f"TreeTier{k + 1}", [3.2, d, d], [0, 5.5 + k * 3.1, 62], "pine", "Grass", rot=RZ90,
                      shape="Cylinder"))
south.append(part("TreeStar", [2.2, 2.2, 2.2], [0, 25.2, 62], "gold", "Neon", shape="Ball", collide=False,
                  children=[light("PointLight", 3, 40, "gold")]))
import math as _m
for k in range(28):
    a = k * 2.4
    rad = 7 - (k % 7)
    y = 6 + (k // 7) * 4.5 + (k % 3)
    color = ["cranberry", "gold", "white", "amber"][k % 4]
    south.append(part(f"Ornament{k + 1}", [0.9, 0.9, 0.9], [_m.cos(a) * rad, y, 62 + _m.sin(a) * rad], color,
                      "Neon", shape="Ball", collide=False, shadow=False))
for i, x in enumerate([-16, 16]):
    south.append(part(f"Bench{i + 1}", [7, 1, 2], [x, 1.2, 50], "walnut", "Wood"))

# Buildings across the street (façades; doors open later): supply company, bank, bakery
def building(name, x, width, color, label, label_color="paper", label_bg="pine"):
    z = 40 + 14
    return [
        part(f"{name}Body", [width, 16, 28], [x, 8, z], color, "Brick"),
        part(f"{name}Roof", [width + 2, 1, 30], [x, 16.5, z], "slate", "Slate"),
        part(f"{name}Door", [5, 8, 0.4], [x, 4, 40 - 0.1], "walnut", "Wood", collide=False),
        part(f"{name}SignBoard", [width * 0.6, 3, 0.4], [x, 12, 39.7], label_bg, "SmoothPlastic",
             children=[sign(label, face="Front", color=label_color, bg=label_bg)]),
    ]
south += building("Supply", -150, 40, "brick", "KRINGLE SUPPLY CO.", "paper", "cranberry")
south += building("Bank", 55, 34, "stone", "HOLLY LANE BANK", "paper", "slate")
south += building("Bakery", 150, 30, "brick", "BAKERY", "ink", "amber")
children.append(folder("SouthSide", south))

# Each shop plot has a column of three pads in the industrial yard, with a path alongside.
lots = []
yard = [part("YardPath", [280, 0.2, 5], [0, -0.1, 84], "stone", "Concrete")]
for plot, x in enumerate(PLOT_X, 1):
    pads = []
    yard.append(part(f"Lane{plot}", [6, 0.2, 63], [x + 17, -0.1, 115], "stone", "Concrete"))
    for tier, z in enumerate((94, 116, 138), 1):
        pads.append(marker(f"Warehouse{tier}", [24, 1, 18], [x, 0, z]))
        yard.append(part(f"Pad{plot}_{tier}", [24, 0.2, 18], [x, -0.1, z], "slate", "Concrete"))
    lots.append(folder(f"Plot{plot}", pads))
children.append(folder("Lots", lots))
children.append(folder("WarehouseYard", yard))

# Street name and customer spawn points at both ends of the north sidewalk
children.append(part("StreetSign", [10, 2.2, 0.3], [-182, 9, 9], "pine", "SmoothPlastic",
                     children=[sign("HOLLY LANE", face="Front", color="paper", bg="pine")]))
children.append(folder("Markers", [
    marker("CustomerSpawnWest", [2, 5, 2], [-185, 2.5, 4], ry(-90)),
    marker("CustomerSpawnEast", [2, 5, 2], [185, 2.5, 4], ry(90)),
    marker("SidewalkWest", [2, 5, 2], [-185, 2.5, 4]),
    marker("SidewalkEast", [2, 5, 2], [185, 2.5, 4]),
]))

output = Path(sys.argv[1])
write(output, model("HollyLane", "HollyLane.Ground", children))

# Both lot states share the pad's ground-centre pivot and face the road (-Z).
sale_id = "WarehouseForSale.Pivot"
sale = [
    rid(marker("Pivot", [0.2, 0.2, 0.2], [0, 0, 0]), sale_id),
    part("Post", [0.45, 4, 0.45], [0, 2, -6], "walnut", "Wood", collide=False),
    part("Sign", [6, 2.4, 0.4], [0, 3.7, -6], "paper", collide=False,
         children=[sign("FOR SALE", color="cranberry", bg="paper")]),
]
write(output.with_name("WarehouseForSale.model.json"), model("WarehouseForSale", sale_id, sale))

warehouse_id = "Warehouse.Pivot"
warehouse = [
    rid(marker("Pivot", [0.2, 0.2, 0.2], [0, 0, 0]), warehouse_id),
    part("Body", [21, 10, 14], [0, 5, 0], "brick", "Brick"),
    part("Roof", [22, 1.25, 15], [0, 10.5, 0], "slate", "Metal"),
    part("RoofSnow", [21.8, 0.25, 14.9], [0, 11.22, 0], "snow", "Snow", collide=False),
    part("DeliveryDoor", [8, 6.2, 0.35], [-2, 3.2, -7.15], "slate", "Metal", collide=False),
    part("OfficeDoor", [2.35, 4.5, 0.3], [7.5, 2.25, -7.15], "pine", "Wood", collide=False),
    part("Awning", [12, 0.35, 1.6], [-2, 6.8, -7.7], "pine", "Metal", collide=False),
    part("WarehouseSign", [9, 1.4, 0.25], [0, 8.6, -7.2], "pine", collide=False,
         children=[sign("WAREHOUSE", color="paper")]),
    part("DoorLamp", [0.8, 0.5, 0.5], [7.5, 5.1, -7.3], "amber", "Neon", collide=False,
         children=[light("PointLight", 0.8, 13)]),
    folder("Markers", [marker("OwnerSign", [0.2, 0.2, 0.2], [0, 8.4, -8.15])]),
]
for i in range(5):
    warehouse.append(part(f"DoorSlat{i + 1}", [7.8, 0.1, 0.08], [-2, 1.1 + i, -7.35], "stone",
                          "Metal", collide=False))
write(output.with_name("Warehouse.model.json"), model("Warehouse", warehouse_id, warehouse))
print("street and warehouse templates written")
