"""r6min: a minimal, complete R6 clip pipeline (rig, named-angle poses, eases, leads, 60 fps bake, audit, .rbxmx).

    python3 tools/anim/r6min.py [out_dir]   -> writes Demo_Jab.rbxmx (one KeyframeSequence) and prints an audit

Requires numpy. Adapted from the appendix of a friend's "R6 Animation by Code" guide (shared with the owner,
Dec 2026); its posing grammar follows the open-source VuxSussy/ultimate-r6-animation-design R6Rig/R6Clip modules.
Read docs/MODELING.md (Animation) before extending it.

Conventions (character space): +X right, +Y up, -Z forward; root 3 studs above the floor.
  Torso/Head : lean|nod (forward +), twist|turn (left +), tilt (top to the right +), pos {forward, up, right}
  Arms       : raise (forward/up +), spread (out to the side +), swing (across the front +), twist (roll)
  Legs       : same as arms; leg(...) hangs them from the pelvis and keeps the sole on the floor

Stock R6 joint frames only. North Pole Express NPCs (src/server/Gameplay/NpcBuilder.luau) use axis-aligned
C0/C1 frames today, so these clips do not drop onto them unchanged: see docs/MODELING.md "Rig decision".
"""

import math
import os
import sys

import numpy as np

FPS, ROOT_H = 60, 3.0


def cf(x, y, z, *r):
	m = np.eye(4)
	m[:3, 3] = (x, y, z)
	if r:
		m[:3, :3] = np.array(r, float).reshape(3, 3)
	return m


# Stock R6 Motor6Ds: part -> (parent, C0, C1). Part1.CFrame = Part0.CFrame * C0 * Transform * C1:Inverse()
J = {
	"Torso": ("HumanoidRootPart", cf(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0), cf(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0)),
	"Head": ("Torso", cf(0, 1, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0), cf(0, -0.5, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0)),
	"Right Arm": ("Torso", cf(1, 0.5, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0), cf(-0.5, 0.5, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)),
	"Left Arm": ("Torso", cf(-1, 0.5, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0), cf(0.5, 0.5, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)),
	"Right Leg": ("Torso", cf(1, -1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0), cf(0.5, 1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)),
	"Left Leg": ("Torso", cf(-1, -1, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0), cf(-0.5, 1, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)),
}
ORDER = ["Torso", "Head", "Right Arm", "Left Arm", "Right Leg", "Left Leg"]
SIDE = {"Right Arm": 1, "Left Arm": -1, "Right Leg": 1, "Left Leg": -1}
inv = np.linalg.inv


def rx(a):
	c, s = math.cos(a), math.sin(a)
	return cf(0, 0, 0, 1, 0, 0, 0, c, -s, 0, s, c)


def ry(a):
	c, s = math.cos(a), math.sin(a)
	return cf(0, 0, 0, c, 0, s, 0, 1, 0, -s, 0, c)


def rz(a):
	c, s = math.cos(a), math.sin(a)
	return cf(0, 0, 0, c, -s, 0, s, c, 0, 0, 0, 1)


def tr(v):
	return cf(v[0], v[1], v[2])


def rot_only(m):
	r = m.copy()
	r[:3, 3] = 0
	return r


def rotation(part, a):
	d = {k: math.radians(v) for k, v in a.items() if not isinstance(v, (dict, bool))}
	if part in ("Torso", "Head"):
		return ry(d.get("twist", d.get("turn", 0))) @ rx(-d.get("lean", d.get("nod", 0))) @ rz(-d.get("tilt", 0))
	s = SIDE[part]
	return ry(d.get("swing", 0) * s) @ rx(d.get("raise", 0)) @ rz(d.get("spread", 0) * s) @ ry(d.get("twist", 0) * s)


def scale_rot(m, f):
	"""The rotation m scaled to f of its angle about the same axis (slerp from identity)."""
	R = m[:3, :3]
	ang = math.acos(max(-1.0, min(1.0, (np.trace(R) - 1) / 2)))
	if ang < 1e-9:
		return np.eye(4)
	ax = np.array([R[2, 1] - R[1, 2], R[0, 2] - R[2, 0], R[1, 0] - R[0, 1]]) / (2 * math.sin(ang))
	K = np.array([[0, -ax[2], ax[1]], [ax[2], 0, -ax[0]], [-ax[1], ax[0], 0]])
	out = np.eye(4)
	out[:3, :3] = np.eye(3) + math.sin(ang * f) * K + (1 - math.cos(ang * f)) * K @ K
	return out


def offset(a):
	p = a.get("pos", {})
	return np.array([p.get("right", 0), p.get("up", 0), -p.get("forward", 0)], float)


def transform(part, rotm, off=np.zeros(3)):
	"""Character-space rotation + socket slide -> Motor6D.Transform (= Pose.CFrame)."""
	r0 = rot_only(J[part][2])
	return inv(r0) @ tr(off) @ rotm @ r0


def fk(T):
	W = {"HumanoidRootPart": np.eye(4)}
	for p in ORDER:
		par, c0, c1 = J[p]
		W[p] = W[par] @ c0 @ T.get(p, np.eye(4)) @ inv(c1)
	return W


def sole(W, leg_name):
	return (W[leg_name] @ np.array([0, -1, 0, 1.0]))[:3]


def leg(**a):
	"""A grounded leg hung from the pelvis (twist share 0.35, lean share 0.1). Use rise= for raise."""
	if "rise" in a:
		a["raise"] = a.pop("rise")
	a.update(_root=True)
	return a


def pose(P):
	"""Pose dict {part: named angles} -> {part: Transform}. Legs hang from a pelvis that follows 35% of the
	torso's twist but only 10% of its lean (R6's torso is chest + pelvis in one block), then slide to the floor."""
	T = {"Torso": transform("Torso", rotation("Torso", P.get("Torso", {})), offset(P.get("Torso", {})))}
	tw = fk(T)["Torso"]
	fwd = -tw[:3, 2]
	yaw = math.atan2(-fwd[0], -fwd[2])
	bend = ry(yaw).T @ rot_only(tw)
	pelvis = ry(yaw * 0.35) @ scale_rot(bend, 0.1)
	torso_rot = rot_only(tw)
	for part in ORDER[1:]:
		a = P.get(part)
		if a is None:
			continue
		if not a.get("_root"):
			T[part] = transform(part, rotation(part, a), offset(a))
			continue
		hip = J[part][1][:3, 3]
		slide = (tr(tw[:3, 3]) @ pelvis @ np.append(hip, 1))[:3] - (tw @ np.append(hip, 1))[:3]
		ti = inv(torso_rot)
		t = transform(part, ti @ pelvis @ rotation(part, a), ti[:3, :3] @ (offset(a) + slide))
		W = fk({"Torso": T["Torso"], part: t})
		lift = -(sole(W, part)[1] + ROOT_H)  # slide the leg straight to the floor
		r0 = rot_only(J[part][2])
		T[part] = inv(r0) @ tr(ti[:3, :3] @ np.array([0, lift, 0])) @ r0 @ t
	return T


# ---- easing (u in 0..1 over a segment; the ease of the key a segment STARTS from) ---------------------------------
def settle(o=0.12):
	"""Arrives with speed, overshoots ~o, damps back: use on the contact key."""
	d, w = -math.log(o) / 0.4, 2 * math.pi * 1.25
	return lambda u: 1.0 if u >= 1 else 1 - math.exp(-d * u) * math.cos(w * u)


EASE = {
	"linear": lambda u: u,
	"snap": lambda u: 1 - (1 - u) ** 3,
	"sineInOut": lambda u: 0.5 - 0.5 * math.cos(math.pi * u),
	"settle": settle(0.12),
}


def lerp(a, b, u):
	out = {}
	for k in set(a) | set(b):
		if k == "pos":
			pa, pb = a.get("pos", {}), b.get("pos", {})
			out["pos"] = {x: pa.get(x, 0) + (pb.get(x, 0) - pa.get(x, 0)) * u for x in ("forward", "up", "right")}
		elif k == "_root":
			out[k] = True
		else:
			out[k] = a.get(k, 0) + (b.get(k, 0) - a.get(k, 0)) * u
	return out


class Clip:
	def __init__(self, name, priority=2, loop=False):
		self.name, self.priority, self.loop = name, priority, loop
		self.keys, self.leads, self.markers = [], {}, []

	def key(self, frame, P, ease="linear"):
		self.keys.append((frame, P, ease))
		self.keys.sort(key=lambda k: k[0])

	def sample_named(self, part, f):
		f = min(max(f + self.leads.get(part, 0), 0), self.keys[-1][0])  # lead > 0: this part moves early
		for (f0, P0, e), (f1, P1, _) in zip(self.keys, self.keys[1:]):
			if f0 <= f <= f1:
				return lerp(P0.get(part, {}), P1.get(part, {}), EASE[e]((f - f0) / max(f1 - f0, 1e-9)))
		return self.keys[-1][1].get(part, {})

	def bake(self):
		"""Interpolate the NUMBERS (named angles), then pose: limb ends sweep arcs, never straight lines."""
		return [(f / FPS, pose({p: self.sample_named(p, f) for p in ORDER})) for f in range(self.keys[-1][0] + 1)]


# ---- audit (subset of the full audit in docs/MODELING.md) ----------------------------------------------------------
def audit(baked, strike=None):
	notes, W = [], [fk(T) for _, T in baked]

	def ang(a, b):
		c = (np.trace(rot_only(a)[:3, :3].T @ rot_only(b)[:3, :3]) - 1) / 2
		return math.degrees(math.acos(max(-1, min(1, c))))

	steps = [None] + [{p: ang(W[i - 1][p], W[i][p]) for p in ORDER} for i in range(1, len(W))]
	win = set(range(strike[0], strike[1] + 3)) if strike else set()
	for i in range(1, len(W)):
		for p in ORDER:
			s = steps[i][p]
			nb = max(steps[i - 1][p] if i > 1 else 0, steps[i + 1][p] if i + 1 < len(W) else 0, 1)
			if ((s > 20 and s > 2.2 * nb) or s > 90) and i not in win:
				notes.append(f"pop: {p} {s:.0f} deg at frame {i}")
	for i, w in enumerate(W):
		ys = [sole(w, side)[1] + ROOT_H for side in ("Left Leg", "Right Leg")]
		if min(ys) < -0.04:
			notes.append(f"foot sinks {-min(ys):.2f} at frame {i}")
		if min(ys) > 0.04:
			notes.append(f"both feet off the floor {min(ys):.2f} at frame {i}")
	return notes


# ---- export: KeyframeSequence .rbxmx -------------------------------------------------------------------------------
def _cf_xml(name, m):
	v = [m[0, 3], m[1, 3], m[2, 3]] + list(m[:3, :3].reshape(-1))
	tags = ["X", "Y", "Z", "R00", "R01", "R02", "R10", "R11", "R12", "R20", "R21", "R22"]
	return f'<CoordinateFrame name="{name}">' + "".join(f"<{t}>{x:.6f}</{t}>" for t, x in zip(tags, v)) + "</CoordinateFrame>"


def to_rbxmx(clip, baked, path):
	ref = iter(range(1, 10**9))

	def item(cls, name, props, kids=""):
		return (
			f'<Item class="{cls}" referent="RBX{next(ref)}"><Properties><string name="Name">{name}</string>'
			f"{props}</Properties>{kids}</Item>"
		)

	ease = '<token name="EasingStyle">0</token><token name="EasingDirection">0</token>'

	def p(name, T, weight=1):
		return item("Pose", name, _cf_xml("CFrame", T) + f'<float name="Weight">{weight}</float>' + ease, "")

	kfs = ""
	for t, T in baked:
		limbs = "".join(p(n, T[n]) for n in ORDER[1:])
		torso = item("Pose", "Torso", _cf_xml("CFrame", T["Torso"]) + '<float name="Weight">1</float>' + ease, limbs)
		hrp = item("Pose", "HumanoidRootPart", _cf_xml("CFrame", np.eye(4)) + '<float name="Weight">0</float>', torso)
		marks = "".join(
			item("KeyframeMarker", n, '<string name="Value"></string>')
			for f, n in clip.markers
			if abs(f / FPS - t) < 0.5 / FPS
		)
		kfs += item("Keyframe", "Keyframe", f'<float name="Time">{t:.4f}</float>', hrp + marks)
	seq = item(
		"KeyframeSequence",
		clip.name,
		f'<bool name="Loop">{str(clip.loop).lower()}</bool>'
		f'<token name="Priority">{clip.priority}</token><float name="AuthoredHipHeight">2</float>',
		kfs,
	)
	with open(path, "w") as f:
		f.write('<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" version="4">' + seq + "</roblox>")


def merge(base, over):
	out = {k: dict(v) for k, v in base.items()}
	for k, v in over.items():
		out[k] = {**out.get(k, {}), **v}
	return out


if __name__ == "__main__":
	# A lead jab in the house shape: guard -> chamber (linear, keeps loading) -> cocked (snap) -> hit (settle)
	# -> follow-through -> guard. Hips lead the chest by a frame; the rear arm and head trail.
	G = {
		"Torso": {"twist": -22, "lean": 9, "pos": {"up": -0.3}},
		"Head": {"nod": -1, "turn": 10},
		"Left Arm": {"raise": 136, "swing": 30, "pos": {"forward": 0.2}},
		"Right Arm": {"raise": 148, "swing": 58, "pos": {"forward": 0.14, "right": -0.08}},
		"Left Leg": leg(rise=24, spread=4, twist=-8),
		"Right Leg": leg(rise=-30, spread=6, twist=-22),
	}
	ch = merge(
		G,
		{
			"Torso": {"twist": -12, "lean": 5, "pos": {"up": -0.36, "forward": -0.18}},
			"Left Arm": {"raise": 122, "swing": 38, "pos": {"forward": -0.12}},
		},
	)
	hit = merge(
		G,
		{
			"Torso": {"twist": -48, "lean": 21, "tilt": -4, "pos": {"up": -0.38, "forward": 0.5}},
			"Head": {"nod": -9, "turn": 27},
			"Left Arm": {"raise": 133, "swing": -30, "pos": {"forward": 0.74}},
			"Left Leg": leg(rise=30, spread=4, twist=-12, pos={"forward": 0.12}),
			"Right Leg": leg(rise=-30, spread=6, twist=-38, pos={"forward": -0.2}),
		},
	)
	c = Clip("Demo_Jab", priority=2)
	c.key(0, G, "sineInOut")
	c.key(4, ch, "linear")
	c.key(7, merge(ch, {"Torso": {"twist": -9}}), "snap")
	c.key(10, hit, "settle")
	c.key(18, merge(hit, {"Torso": {"twist": -51, "lean": 23}}), "sineInOut")
	c.key(30, G)
	c.leads = {"Torso": 1, "Left Leg": 2, "Right Leg": 1, "Right Arm": -1, "Head": -2}
	c.markers = [(10, "hit"), (7, "swing")]
	baked = c.bake()
	print("\n".join(audit(baked, strike=(7, 10))) or "audit: clean")
	out_dir = sys.argv[1] if len(sys.argv) > 1 else "."
	out = os.path.join(out_dir, "Demo_Jab.rbxmx")
	to_rbxmx(c, baked, out)
	print(f"wrote {out}, {len(baked)} keyframes")
