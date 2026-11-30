"""Generate walkable holiday dressing for the storefront and Holly Lane town square."""

from pathlib import Path

from kit import marker, model, part, rid, write


def decoration(name, size, position, color, material="SmoothPlastic", shape=None):
    return part(name, size, position, color, material, shape=shape, collide=False,
                shadow=False, extra={"CanQuery": False})


def save(key, parts):
    pivot_id = f"{key}.Pivot"
    pivot = rid(marker("Pivot", [0.2, 0.2, 0.2], [0, 0, 0]), pivot_id)
    target = Path(__file__).resolve().parents[2] / "assets" / "Decor" / f"{key}.model.json"
    write(target, model(key, pivot_id, [pivot, *parts]))


# Frame the storefront windows on the inside and leave the entrance and its prompts clear.
storefront = []
for side, x in (("Left", -11), ("Right", 11)):
    storefront.append(decoration(f"Garland{side}", [10.5, 0.48, 0.55], [x, 8.68, 14.2], "pine"))
    for i, offset in enumerate((-4.2, -2.1, 0, 2.1, 4.2)):
        color = "cranberry" if i % 2 == 0 else "amber"
        storefront.append(decoration(f"Bulb{side}{i + 1}", [0.32] * 3,
                                    [x + offset, 8.56, 13.89], color, "Neon", "Ball"))
save("StorefrontHoliday", storefront)

# Keep the sleigh on the square, outside the sidewalk, tree and benches.
street = [
    decoration("Seat", [4, 0.4, 5.5], [11, 1.25, 58], "cranberry"),
    decoration("Backrest", [4, 1.5, 0.45], [11, 2, 60.5], "cranberry"),
    decoration("Trim", [4.2, 0.25, 0.55], [11, 2.75, 60.5], "gold"),
    decoration("LeftRunner", [0.35, 0.45, 6.4], [9.4, 0.3, 58], "gold", "Metal"),
    decoration("RightRunner", [0.35, 0.45, 6.4], [12.6, 0.3, 58], "gold", "Metal"),
    decoration("Gift", [1.8, 1.45, 1.8], [11, 2.15, 57.6], "pine"),
    decoration("GiftRibbon", [1.85, 0.1, 0.38], [11, 2.9, 57.6], "gold"),
]
save("HollyLaneHoliday", street)
