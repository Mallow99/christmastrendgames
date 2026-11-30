"""Generate the permanent-for-this-business storefront upgrades."""

from pathlib import Path

from kit import RZ90, light, marker, model, part, rid, write


def detail(name, size, pos, color, material="SmoothPlastic", **props):
    return part(name, size, pos, color, material, collide=False, shadow=False,
                extra={"CanQuery": False}, **props)


def save(key, parts):
    target = Path(__file__).resolve().parents[2] / "assets" / "Decor" / f"{key}.model.json"
    pivot_id = f"{key}.Pivot"
    pivot = rid(marker("Pivot", [0.2, 0.2, 0.2], [0, 0, 0]), pivot_id)
    write(target, model(key, pivot_id, [pivot, *parts]))


# Under the left window, away from the front door and outer side shelves.
save("ShopFireplace", [
    detail("Hearth", [5.6, 0.25, 1.05], [-10, 0.14, 13.45], "stone", "Slate"),
    detail("LeftPier", [0.9, 2.7, 0.7], [-12.2, 1.5, 13.65], "brick", "Brick"),
    detail("RightPier", [0.9, 2.7, 0.7], [-7.8, 1.5, 13.65], "brick", "Brick"),
    detail("Mantel", [5.6, 0.3, 0.95], [-10, 2.94, 13.65], "walnut", "Wood"),
    detail("Firebox", [3.55, 2.4, 0.35], [-10, 1.5, 13.95], "ink", "Slate"),
    detail("Log", [2.8, 0.36, 0.46], [-10, 0.56, 13.55], "bark", "Wood"),
    detail("Embers", [2.15, 0.68, 0.47], [-10, 1.06, 13.55], "amber", "Neon",
           children=[light("PointLight", 1.2, 11)]),
])

# Display track along the opposite windowsill; the rail and train are display-only.
train = [
    detail("DisplayLedge", [6.2, 0.24, 1.6], [10.4, 3.25, 13.55], "walnut", "Wood"),
    detail("Track", [5.8, 0.07, 0.9], [10.4, 3.41, 13.55], "slate", "Metal"),
    detail("Engine", [1.65, 0.7, 0.72], [9.2, 3.96, 13.55], "pine", "Wood"),
    detail("Cab", [0.65, 0.62, 0.72], [9.6, 4.48, 13.55], "cranberry", "Wood"),
    detail("Chimney", [0.22, 0.36, 0.24], [8.7, 4.48, 13.55], "ink"),
    detail("GiftCar", [1.4, 0.52, 0.75], [11.2, 3.84, 13.55], "cranberry", "Wood"),
    detail("Cargo", [0.65, 0.46, 0.63], [11.2, 4.3, 13.55], "gold"),
]
for x in (8.7, 9.69, 10.75, 11.65):
    train.append(detail("Wheel", [0.31, 0.31, 0.31], [x, 3.61, 13.2], "ink", shape="Ball"))
save("ShopToyTrain", train)

# Light strips run up the inside windowsides, below the seasonal garlands.
bulbs = []
for window in (-11, 11):
    for x in (window - 4.6, window + 4.6):
        bulbs.append(detail("Wire", [0.06, 4, 0.08], [x, 5.75, 13.99], "pine"))
        for i in range(5):
            bulbs.append(detail("Bulb", [0.22] * 3, [x, 4.1 + 0.8 * i, 13.93],
                                "paper", "Neon", shape="Ball"))
    bulbs.append(detail("WindowGlow", [0.3, 0.3, 0.3], [window, 7.9, 13.98], "amber", "Neon",
                        children=[light("PointLight", 0.85, 11)]))
save("ShopWindowLights", bulbs)

# Keep the earned display on the front pier, above the floor and beside the entrance.
save("ShopSleighReward", [
    detail("Ledge", [2.3, 0.19, 0.85], [-4.6, 4.95, 14.03], "walnut", "Wood"),
    detail("Sleigh", [1.33, 0.38, 0.56], [-4.92, 5.28, 13.95], "cranberry", "Wood"),
    detail("SleighBack", [0.22, 0.62, 0.56], [-5.48, 5.51, 13.95], "cranberry", "Wood"),
    detail("FrontRunner", [1.43, 0.08, 0.1], [-4.92, 5.08, 13.72], "gold", "Metal"),
    detail("BackRunner", [1.43, 0.08, 0.1], [-4.92, 5.08, 14.18], "gold", "Metal"),
    detail("BellFoot", [0.14, 0.46, 0.46], [-3.83, 5.12, 13.94], "gold", "Metal",
           rot=RZ90, shape="Cylinder"),
    detail("BellBody", [0.39, 0.44, 0.38], [-3.83, 5.29, 13.94], "gold", "Metal", shape="Ball"),
    detail("BellHandle", [0.1, 0.13, 0.1], [-3.83, 5.52, 13.94], "walnut", "Wood"),
])
