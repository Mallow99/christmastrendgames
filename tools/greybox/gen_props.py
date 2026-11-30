"""Writes the walkable shop's props to assets/Props (docs/BIBLE.md, greybox): Crate, PaperRoll, RibbonSpool.

Prop contract (docs/ASSETS.md): pivot at the bottom centre, every part anchored and non-colliding (code
unanchors and welds them when a prop is carried or held as a tool). Rolls and spools mark the parts that
show the chosen colour with WrapRole = "Paper" or "Ribbon"; code recolours them from Config/Materials.

    python3 tools/greybox/gen_props.py assets/Props
"""

import os
import sys

from kit import IDENT, model, part, rid, write

out = sys.argv[1]


def pivot_at_bottom(height):
    return {"PivotOffset": [0, -height / 2, 0] + IDENT}


# Crate: a slatted wooden box with a paper label on the front (+Z faces out when placed)
crate = [
    rid(part("Box", [2.6, 1.8, 2.6], [0, 0.9, 0], "amber", "Cardboard", collide=False,
             extra=pivot_at_bottom(1.8)), "Crate.Box"),
    part("Rim", [2.8, 0.25, 2.8], [0, 1.72, 0], "walnut", "Wood", collide=False),
    part("SlatFront", [2.7, 0.3, 0.1], [0, 0.6, 1.33], "walnut", "Wood", collide=False),
    part("SlatBack", [2.7, 0.3, 0.1], [0, 0.6, -1.33], "walnut", "Wood", collide=False),
    part("Label", [1.4, 0.7, 0.05], [0, 1.15, 1.32], "paper", collide=False, shadow=False),
]
write(os.path.join(out, "Crate.model.json"), model("Crate", "Crate.Box", crate))

# Paper roll: a long cylinder along X with cardboard core ends
roll = [
    rid(part("Roll", [3, 0.7, 0.7], [0, 0.35, 0], "cranberry", "Fabric", shape="Cylinder", collide=False,
             attrs={"WrapRole": "Paper"}, extra=pivot_at_bottom(0.7)), "PaperRoll.Roll"),
    part("CoreLeft", [0.08, 0.32, 0.32], [-1.53, 0.35, 0], "amber", "Cardboard", shape="Cylinder",
         collide=False, attrs={"RollTrim": True}),
    part("CoreRight", [0.08, 0.32, 0.32], [1.53, 0.35, 0], "amber", "Cardboard", shape="Cylinder",
         collide=False, attrs={"RollTrim": True}),
]
write(os.path.join(out, "PaperRoll.model.json"), model("PaperRoll", "PaperRoll.Roll", roll))

# Ribbon spool: a short wide cylinder along X with a core
spool = [
    rid(part("Spool", [0.6, 1.2, 1.2], [0, 0.6, 0], "gold", "Fabric", shape="Cylinder", collide=False,
             attrs={"WrapRole": "Ribbon"}, extra=pivot_at_bottom(1.2)), "RibbonSpool.Spool"),
    part("Core", [0.7, 0.4, 0.4], [0, 0.6, 0], "amber", "Cardboard", shape="Cylinder", collide=False,
         attrs={"RollTrim": True}),
]
write(os.path.join(out, "RibbonSpool.model.json"), model("RibbonSpool", "RibbonSpool.Spool", spool))
