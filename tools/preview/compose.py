"""Turn dumped NPC models (dump_models.luau) into renderable scenes, optionally posed by animation clips.

    python3 tools/preview/compose.py models.json scene.json [--kinds Krampus,Yeti] [--clip Claw --frames 8]

Scene format (read by render.mjs): {"columns": n, "cell": [w, h], "cells": [{"title", "prims", "camera"}]}.
Posing follows Roblox exactly: Part1 = Part0 * C0 * Transform * C1:Inverse(); welded parts keep their rest
offset from Part0. Clip transforms come from tools/anim/express_clips.py (stock R6, translation in rig units,
scaled by the model's RigScale here, as the client NpcAnimator does).
"""

import argparse
import json
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "anim"))


def mat(c):
	m = np.eye(4)
	m[:3, 3] = c[0:3]
	m[:3, :3] = np.array(c[3:12], float).reshape(3, 3)
	return m


def posed(model, transforms=None, root=None):
	"""World matrix per part index. transforms: {motor name: 4x4 Transform in rig units}."""
	transforms = transforms or {}
	scale = model.get("scale", 1)
	parts = model["parts"]
	rest = [mat(p["cf"]) for p in parts]
	world = {}
	hrp = next((i for i, p in enumerate(parts) if p["name"] == "HumanoidRootPart"), None)
	if hrp is None:  # props, tools, cars, scenery: rest positions as built, set down on the ground plane (y = 0)
		world = {i: rest[i] for i in range(len(parts))}
		lo, _ = bounds(model, world)
		lift = np.eye(4)
		lift[1, 3] = -lo[1]
		return {i: lift @ m for i, m in world.items()}
	world[hrp] = rest[hrp] if root is None else root
	motors = {m["p1"]: m for m in model["motors"]}
	welds = {}
	for p0, p1 in model["welds"]:
		welds.setdefault(p1, p0)
	pending = set(range(len(parts))) - {hrp}
	while pending:
		progressed = False
		for i in list(pending):
			if i in motors:
				m = motors[i]
				if m["p0"] in world:
					t = np.array(transforms.get(m["name"], np.eye(4)), float).copy()
					t[:3, 3] *= scale
					world[i] = world[m["p0"]] @ mat(m["c0"]) @ t @ np.linalg.inv(mat(m["c1"]))
					pending.discard(i)
					progressed = True
			elif i in welds:
				p0 = welds[i]
				if p0 in world:
					world[i] = world[p0] @ np.linalg.inv(rest[p0]) @ rest[i]
					pending.discard(i)
					progressed = True
			else:
				world[i] = rest[i]
				pending.discard(i)
				progressed = True
		if not progressed:
			for i in pending:
				world[i] = rest[i]
			break
	return world


def prims(model, world):
	out = []
	for i, p in enumerate(model["parts"]):
		if p["transparency"] >= 0.99:
			continue
		out.append(
			{
				"shape": p["shape"],
				"mesh": p.get("mesh"),
				"size": p["size"],
				"matrix": world[i].T.reshape(-1).tolist(),  # column-major for three.js
				"color": p["color"],
				"material": p["material"],
				"transparency": p["transparency"],
			}
		)
	return out


def bounds(model, world):
	pts = []
	for i, p in enumerate(model["parts"]):
		if p["transparency"] >= 0.99:
			continue
		h = np.array(p["size"]) / 2
		for corner in [(-1, -1, -1), (1, 1, 1), (-1, 1, -1), (1, -1, 1)]:
			pts.append((world[i] @ np.append(h * np.array(corner), 1))[:3])
	pts = np.array(pts)
	return pts.min(0), pts.max(0)


def camera_for(lo, hi, yaw_deg=35, pitch_deg=12, fov=30):
	center = (lo + hi) / 2
	radius = np.linalg.norm(hi - lo) / 2
	dist = radius / math.tan(math.radians(fov / 2)) * 1.05
	yaw, pitch = math.radians(yaw_deg), math.radians(pitch_deg)
	# Roblox characters face -Z, so the camera sits on the -Z side to see their front.
	offset = np.array([math.sin(yaw) * math.cos(pitch), math.sin(pitch), -math.cos(yaw) * math.cos(pitch)]) * dist
	return {"position": (center + offset).tolist(), "target": center.tolist(), "fov": fov}


def model_cells(models, kinds=None, views=((35, 12),)):
	cells = []
	for model in models:
		if kinds and model["name"] not in kinds:
			continue
		world = posed(model)
		lo, hi = bounds(model, world)
		for yaw, pitch in views:
			cells.append({"title": f"{model['name']} ({len(model['parts'])})", "prims": prims(model, world), "camera": camera_for(lo, hi, yaw, pitch)})
	return cells


def clip_cells(model, clip, frames, yaw=60, pitch=10):
	"""Evenly spaced frames of a baked clip (dict with fps and per-joint transform lists)."""
	n = len(next(iter(clip["joints"].values())))
	picks = sorted({round(i * (n - 1) / max(frames - 1, 1)) for i in range(frames)})
	poses = []
	for f in picks:
		poses.append((f, {name: track[f] for name, track in clip["joints"].items()}))
	# One camera for the whole strip, framed on the union of all poses.
	los, his, worlds = [], [], []
	for _, t in poses:
		w = posed(model, t)
		lo, hi = bounds(model, w)
		los.append(lo)
		his.append(hi)
		worlds.append(w)
	cam = camera_for(np.min(los, 0), np.max(his, 0), yaw, pitch)
	return [
		{"title": f"{clip['name']} f{f}", "prims": prims(model, w), "camera": cam}
		for (f, _), w in zip(poses, worlds)
	]


def main():
	ap = argparse.ArgumentParser()
	ap.add_argument("models")
	ap.add_argument("out")
	ap.add_argument("--kinds", default="")
	ap.add_argument("--views", default="35:12", help="yaw:pitch list, e.g. 35:12,180:12")
	ap.add_argument("--clip", default="")
	ap.add_argument("--frames", type=int, default=8)
	ap.add_argument("--columns", type=int, default=0)
	ap.add_argument("--cell", default="420x520")
	ap.add_argument("--group", default="", help="only models whose group matches (dump_world.luau)")
	ap.add_argument("--camera", default="", help="fixed camera 'x,y,z:tx,ty,tz[:fov]' for every cell")
	a = ap.parse_args()
	models = json.load(open(a.models))
	if a.group:
		models = [m for m in models if m.get("group") == a.group]
	kinds = [k for k in a.kinds.split(",") if k]
	if a.clip:
		import express_clips

		model = next(m for m in models if m["name"] == (kinds[0] if kinds else "ElfZombie"))
		clip = express_clips.bake_by_name(a.clip)
		cells = clip_cells(model, clip, a.frames)
	else:
		views = [tuple(float(x) for x in v.split(":")) for v in a.views.split(",")]
		cells = model_cells(models, kinds, views)
	if a.camera:
		pos, tgt, *fov = a.camera.split(":")
		cam = {"position": [float(x) for x in pos.split(",")], "target": [float(x) for x in tgt.split(",")], "fov": float(fov[0]) if fov else 45}
		for cell in cells:
			cell["camera"] = cam
	w, h = (int(x) for x in a.cell.split("x"))
	columns = a.columns or min(len(cells), 5)
	json.dump({"columns": columns, "cell": [w, h], "cells": cells}, open(a.out, "w"))
	print(f"{len(cells)} cells -> {a.out}")


if __name__ == "__main__":
	main()
