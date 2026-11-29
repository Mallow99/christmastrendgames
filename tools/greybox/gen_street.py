"""Writes assets/Street/HollyLane.model.json: the shared street (docs/BIBLE.md, greybox).

Local frame: origin on the north sidewalk's top at the street's centre, +Y up. Shops sit north of the
sidewalk (their fronts face +Z toward the road); the road runs along X; the south side has the town
square, the bank, the supply company and the warehouse lots. Code finds: Plots/Plot<n> (a shop's pivot),
Lots/WarehouseLot<n>, Markers/CustomerSpawnWest|East, Markers/SidewalkWest|East.
"""

import sys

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

# Warehouse lots for sale (tycoon growth: warehouses become real buildings here)
lots = []
for i, x in enumerate([-100, -55, 100]):
    lots.append(marker(f"WarehouseLot{i + 1}", [36, 1, 30], [x, 0, 55], IDENT, {"Slot": i + 1}))
    lots.append(part(f"LotSign{i + 1}", [6, 3, 0.4], [x, 3.5, 41], "paper", "SmoothPlastic",
                     children=[sign("FOR SALE", face="Front", color="cranberry", bg="paper")]))
    lots.append(part(f"LotPost{i + 1}", [4, 0.4, 0.4], [x, 1, 41], "walnut", "Wood", rot=RZ90, shape="Cylinder"))
children.append(folder("Lots", lots))

# Street name and customer spawn points at both ends of the north sidewalk
children.append(part("StreetSign", [10, 2.2, 0.3], [-182, 9, 9], "pine", "SmoothPlastic",
                     children=[sign("HOLLY LANE", face="Front", color="paper", bg="pine")]))
children.append(folder("Markers", [
    marker("CustomerSpawnWest", [2, 5, 2], [-185, 2.5, 4], ry(-90)),
    marker("CustomerSpawnEast", [2, 5, 2], [185, 2.5, 4], ry(90)),
    marker("SidewalkWest", [2, 5, 2], [-185, 2.5, 4]),
    marker("SidewalkEast", [2, 5, 2], [185, 2.5, 4]),
]))

write(sys.argv[1], model("HollyLane", "HollyLane.Ground", children))
print("street written")
