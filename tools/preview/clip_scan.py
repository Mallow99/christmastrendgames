"""Find parts that clip into each other in a dump_world.luau JSON (oriented-box overlap test).

    lune run tools/preview/dump_world.luau world.json lobby
    py -3 tools/preview/clip_scan.py world.json "Midnight Dream Town" [--centre=-240,-191] [--radius=140] [--depth=0.35]

Prints each pair of part names that interpenetrate by more than --depth studs, with how often it happens, the worst
depth and where (relative to the lobby origin -240, 0, -180). Only block-shaped parts are tested (balls and
cylinders are skipped: treating them as boxes reports false hits). Touching or flush parts are not reported.
Expected overlaps (a character's own body parts, ribbons wrapped round a gift, rails through fence posts) still
show up; judge each pair. Needs numpy.
"""

import collections
import itertools
import json
import sys

import numpy as np

args = [a for a in sys.argv[1:] if not a.startswith("--")]
flags = dict(a[2:].split("=", 1) for a in sys.argv[1:] if a.startswith("--") and "=" in a)
path, model_name = args[0], args[1]
cx, cz = (float(v) for v in flags.get("centre", "-240,-191").split(","))
radius = float(flags.get("radius", "140"))
min_depth = float(flags.get("depth", "0.35"))

model = next(m for m in json.load(open(path, encoding="utf-8")) if m["name"] == model_name)
parts = []
for p in model["parts"]:
    if p.get("transparency", 0) >= 0.95 or p.get("shape", "Block") != "Block":
        continue
    cf = p["cf"]
    pos = np.array(cf[:3])
    if np.hypot(pos[0] - cx, pos[2] - cz) > radius:
        continue
    parts.append((p["name"], pos, np.array(cf[3:]).reshape(3, 3), np.array(p["size"]) / 2))


def depth(a, b):
    """Smallest overlap over the 15 separating axes of two oriented boxes (0 = apart or touching)."""
    _, pa, ra, ea = a
    _, pb, rb, eb = b
    axes = [ra[:, i] for i in range(3)] + [rb[:, i] for i in range(3)]
    for i in range(3):
        for j in range(3):
            c = np.cross(ra[:, i], rb[:, j])
            n = np.linalg.norm(c)
            if n > 1e-6:
                axes.append(c / n)
    d = pb - pa
    best = 1e9
    for ax in axes:
        reach = sum(ea[k] * abs(ax @ ra[:, k]) for k in range(3)) + sum(eb[k] * abs(ax @ rb[:, k]) for k in range(3))
        overlap = reach - abs(d @ ax)
        if overlap <= 0:
            return 0.0
        best = min(best, overlap)
    return best


hits = collections.Counter()
worst = {}
for a, b in itertools.combinations(parts, 2):
    if np.linalg.norm(a[1] - b[1]) > np.linalg.norm(a[3]) + np.linalg.norm(b[3]):
        continue
    o = depth(a, b)
    if o > min_depth:
        key = tuple(sorted((a[0], b[0])))
        hits[key] += 1
        where = (a[1] + b[1]) / 2 - np.array([-240, 0, -180])
        if key not in worst or o > worst[key][0]:
            worst[key] = (round(o, 2), [round(float(v), 1) for v in where])
print(f"{len(parts)} block parts scanned, {sum(hits.values())} clipping pairs")
for key, n in hits.most_common():
    print(f"{n:3d}  {key[0]}  <->  {key[1]}   depth {worst[key][0]}  at lobby-local {worst[key][1]}")
