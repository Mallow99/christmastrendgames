"""North Pole Express NPC clips: authored as named-angle poses on the stock R6 rig, baked, audited, and written to
src/shared/Anim/NpcClips.luau for the client NpcAnimator (no uploads: the client writes Motor6D.Transform).

    python3 tools/anim/express_clips.py            -> regenerates src/shared/Anim/NpcClips.luau and prints audits
    python3 tools/anim/express_clips.py --check    -> fails if the committed file is stale

Rules followed (docs/MODELING.md §4): the body throws the blow (hips and chest lead, head trails), arrive with
speed (snap into the cocked pose, settle out of the hit), nothing parks, enemies telegraph, legs hang from the
pelvis, upper-body clips leave the legs unkeyed, loops have no leads and close on themselves.
Loops bake at 30 fps (the client interpolates), one-shots at 60 fps. Requires numpy.
"""

import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import r6min as R  # noqa: E402
from r6min import leg, merge, pose  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "src", "shared", "Anim", "NpcClips.luau")

MOTOR = {
	"Torso": "RootJoint",
	"Head": "Neck",
	"Right Arm": "Right Shoulder",
	"Left Arm": "Left Shoulder",
	"Right Leg": "Right Hip",
	"Left Leg": "Left Hip",
}
LEGS = ("Left Leg", "Right Leg")


def _cubic_in_out(u):
	return 4 * u**3 if u < 0.5 else 1 - (-2 * u + 2) ** 3 / 2


R.EASE["recover"] = lambda u: _cubic_in_out(u) + 0.1 * math.sin(math.pi * max(0.0, 2 * u - 1))
R.EASE["quadOut"] = lambda u: 1 - (1 - u) ** 2
R.EASE["quadIn"] = lambda u: u * u


def P(**parts):
	"""Pose dict from keyword parts: Torso, Head, RArm, LArm, RLeg, LLeg."""
	names = {"RArm": "Right Arm", "LArm": "Left Arm", "RLeg": "Right Leg", "LLeg": "Left Leg"}
	return {names.get(k, k): v for k, v in parts.items()}


def ground(Tpose, legs=LEGS):
	"""Lift or drop the whole body so the lowest sole of the named legs touches the floor (y = -3)."""
	W = R.fk(Tpose)
	lowest = min(R.sole(W, part)[1] for part in legs if part in Tpose)
	return lowest + R.ROOT_H


def lifted(Ppose, legs=LEGS):
	"""Pose a dict whose legs are free (not grounded): the torso rises or sinks until a sole meets the floor."""
	T = pose(Ppose)
	delta = ground(T, legs)
	if abs(delta) > 1e-4:
		torso = dict(Ppose.get("Torso", {}))
		pos = dict(torso.get("pos", {}))
		pos["up"] = pos.get("up", 0) - delta
		torso["pos"] = pos
		Ppose = {**Ppose, "Torso": torso}
		T = pose(Ppose)
	return T


def lifted_pose(Ppose, legs=LEGS):
	"""Like lifted(), but returns the adjusted pose dict too (so later solves see the grounded torso)."""
	T = pose(Ppose)
	delta = ground(T, legs)
	torso = dict(Ppose.get("Torso", {}))
	pos = dict(torso.get("pos", {}))
	pos["up"] = pos.get("up", 0) - delta
	torso["pos"] = pos
	return {**Ppose, "Torso": torso}


def plant_arm(Ppose, arm, lift=0.0, reach=2.45):
	"""Solve the arm's raise so its knuckles (reach studs down the arm) touch the floor, plus `lift`.
	Knuckle-walkers' long arms are costume (the Snowman's fists sit 2.45 rig units down the arm)."""
	best, best_err = None, 1e9
	for raise_ in range(-40, 150):
		trial = {**Ppose, arm: {**Ppose[arm], "raise": raise_}}
		W = R.fk(pose(trial))
		tip = (W[arm] @ np.array([0, -reach, 0, 1.0]))[:3]
		err = abs(tip[1] - (-R.ROOT_H + lift))
		if tip[2] < W["Torso"][2, 3] + 0.5 and err < best_err:  # in front of the hips, not behind
			best, best_err = raise_, err
	return {**Ppose, arm: {**Ppose[arm], "raise": best if best is not None else 60}}


# ---- clip containers ----------------------------------------------------------------------------------------------
CLIPS = {}


def register(name, frames, fps, loop, priority, markers=None, stride=None, upper=False, notes=""):
	"""frames: list of {part: Transform}. stride: studs covered per cycle at scale 1 (locomotion)."""
	if upper:
		frames = [{k: v for k, v in f.items() if k not in LEGS} for f in frames]
	joints = {}
	for part in R.ORDER:
		if part in frames[0]:
			joints[MOTOR[part]] = [f[part] for f in frames]
	CLIPS[name] = {
		"name": name,
		"fps": fps,
		"loop": loop,
		"priority": priority,
		"markers": markers or {},
		"stride": stride,
		"joints": joints,
		"length": (len(frames) - 1) / fps,  # loops repeat their first frame at the end
		"notes": notes,
	}
	return CLIPS[name]


def action(name, keys, leads=None, markers=None, upper=False, priority=2, strike=None, notes=""):
	"""keys: [(frame@60, pose, ease)]. Full-body unless upper=True."""
	c = R.Clip(name, priority=priority)
	for frame, p, ease in keys:
		c.key(frame, p, ease)
	c.leads = leads or {}
	baked = c.bake()
	notes_out = R.audit(baked, strike=strike) if not upper else []
	frames = [T for _, T in baked][::2]  # audited at 60 fps, shipped at 30 (the client interpolates)
	if len(baked) % 2 == 0:
		frames.append(baked[-1][1])
	clip = register(
		name,
		frames,
		30,
		False,
		priority,
		{k: v / 60 for k, v in (markers or {}).items()},
		upper=upper,
		notes=notes,
	)
	clip["audit"] = notes_out
	return clip


def loop(name, n, fps, fn, priority=0, stride=None, free_legs=False, notes=""):
	"""fn(phi) -> pose dict for phase phi in [0, 1). free_legs: legs are posed freely, then the body is grounded.
	Slow loops (idles, priority 0) ship at half rate: their motion is gentle and the client interpolates."""
	if priority == 0 and n % 2 == 0:
		n, fps = n // 2, fps // 2
	frames = []
	for f in range(n):
		phi = f / n
		p = fn(phi)
		frames.append(lifted(p) if free_legs else pose(p))
	frames.append(frames[0])  # close the loop: last frame meets the first
	return register(name, frames, fps, True, priority, stride=stride, notes=notes)


# ---- locomotion ---------------------------------------------------------------------------------------------------
def gait(
	A,
	arm_amp,
	lean,
	twist,
	arm_base=6,
	arm_spread=6,
	bob=0.0,
	roll=0.0,
	limp=1.0,
	head_nod=0.0,
	arms=None,
	torso_extra=None,
):
	"""Phase-driven R6 gait (right foot contacts at 0.25, left at 0.75). Legs are rigid sticks, so the body is
	grounded on the lower sole every frame; bob adds lift at passing for runs."""

	def fn(phi):
		s = math.sin(2 * math.pi * phi)
		c2 = math.cos(4 * math.pi * phi)
		amp_r = A * (limp if s > 0 else 1)
		torso = {
			"lean": lean + 1.5 * (1 + c2) / 2,
			"twist": -twist * s,
			"tilt": roll * math.sin(2 * math.pi * phi),
			"pos": {"up": bob * (1 + c2) / 2},
		}
		if torso_extra:
			torso.update(torso_extra(phi))
		head = {"nod": head_nod - 0.55 * torso["lean"], "turn": 0.75 * twist * s, "tilt": -0.6 * torso["tilt"]}
		if arms:
			ra, la = arms(phi, s)
		else:
			ra = {"raise": arm_base - arm_amp * s, "spread": arm_spread}
			la = {"raise": arm_base + arm_amp * s, "spread": arm_spread}
		return P(
			Torso=torso,
			Head=head,
			RArm=ra,
			LArm=la,
			RLeg={"raise": amp_r * s, "spread": 3},
			LLeg={"raise": -A * s, "spread": 3},
		)

	return fn


def stride_for(A):
	# Two steps per cycle; a rigid 2-stud leg sweeping +-A covers 2 * 2 * sin(A) per step.
	return 8 * math.sin(math.radians(A))


def build_locomotion():
	loop("Walk", 28, 30, gait(28, 24, 5, 7), priority=1, stride=stride_for(28), free_legs=True)
	loop("Run", 18, 30, gait(46, 55, 16, 10, arm_base=12, bob=0.16), priority=1, stride=stride_for(46) * 1.25, free_legs=True)
	# Zombie shamble: arms reaching forward, a limp on the right leg, rolling shoulders, head lolling.
	loop(
		"Shamble",
		36,
		30,
		gait(
			26,
			0,
			16,
			5,
			roll=7,
			limp=0.6,
			head_nod=-4,
			arms=lambda phi, s: (
				{"raise": 82 + 6 * math.sin(2 * math.pi * phi + 1), "spread": 8, "swing": 4},
				{"raise": 74 - 6 * math.sin(2 * math.pi * phi), "spread": 12, "swing": -2},
			),
		),
		priority=1,
		stride=stride_for(26) * 0.8,
		free_legs=True,
	)
	# Heavy brutes: wide arms hanging forward, side-to-side roll.
	loop(
		"Lumber",
		34,
		30,
		gait(
			26,
			16,
			12,
			6,
			arm_base=18,
			arm_spread=14,
			roll=6,
			arms=lambda phi, s: (
				{"raise": 20 - 16 * s, "spread": 16, "swing": 6},
				{"raise": 20 + 16 * s, "spread": 16, "swing": 6},
			),
		),
		priority=1,
		stride=stride_for(26),
		free_legs=True,
	)
	# Toy soldiers: high stiff legs, straight back, arms swinging like pendulums; the musket arm stays put.
	loop(
		"March",
		26,
		30,
		gait(
			36,
			0,
			0,
			0,
			arms=lambda phi, s: ({"raise": 6, "spread": 4}, {"raise": 4 + 30 * s, "spread": 4}),
		),
		priority=1,
		stride=stride_for(36),
		free_legs=True,
	)
	loop(
		"DrumMarch",
		26,
		30,
		gait(
			36,
			0,
			0,
			0,
			arms=lambda phi, s: (
				{"raise": 38 + 18 * max(0.0, math.sin(4 * math.pi * phi)), "spread": 4, "swing": 18},
				{"raise": 38 + 18 * max(0.0, -math.sin(4 * math.pi * phi)), "spread": 4, "swing": 18},
			),
		),
		priority=1,
		stride=stride_for(36),
		free_legs=True,
	)
	# The Ice Witch glides: barely moving legs, a float bob, arms spread.
	loop(
		"Glide",
		40,
		30,
		lambda phi: P(
			Torso={"lean": 6, "pos": {"up": 0.08 * math.sin(2 * math.pi * phi)}},
			Head={"nod": -2, "tilt": 3 * math.sin(2 * math.pi * phi)},
			RArm={"raise": 24, "spread": 14},
			LArm={"raise": 22 + 6 * math.sin(2 * math.pi * phi), "spread": 28},
			RLeg=leg(rise=6 * math.sin(2 * math.pi * phi), spread=3),
			LLeg=leg(rise=-6 * math.sin(2 * math.pi * phi), spread=3),
		),
		priority=1,
		stride=stride_for(6) * 3,
	)
	# Krampus prowls: hunched, head up, claws forward, heavy stamping steps.
	loop(
		"Prowl",
		34,
		30,
		gait(
			30,
			0,
			30,
			9,
			roll=5,
			head_nod=-28,
			arms=lambda phi, s: (
				{"raise": 34 - 14 * s, "spread": 14, "swing": 8},
				{"raise": 40 + 14 * s, "spread": 18, "swing": 4},
			),
		),
		priority=1,
		stride=stride_for(30),
		free_legs=True,
	)
	# The Abominable Snowman walks on his knuckles: stubby legs, a deep lean, long arms planting in turn
	# (diagonal pairs, like a gorilla), the body rocking over whichever fist is down.
	def knuckle(phi):
		s_ = math.sin(2 * math.pi * phi)
		c2 = math.cos(4 * math.pi * phi)
		base = P(
			Torso={"lean": 46 + 2 * (1 + c2) / 2, "twist": -6 * s_, "tilt": 7 * s_},
			Head={"nod": -40, "turn": 4 * s_, "tilt": -4 * s_},
			RArm={"spread": 16, "swing": 4},
			LArm={"spread": 16, "swing": 4},
			RLeg={"raise": 22 * s_, "spread": 6},
			LLeg={"raise": -22 * s_, "spread": 6},
		)
		base = lifted_pose(base)
		# The left fist swings forward (lifted) while the right leg strides, and vice versa.
		base = plant_arm(base, "Left Arm", lift=0.55 * max(0.0, math.cos(2 * math.pi * phi)))
		base = plant_arm(base, "Right Arm", lift=0.55 * max(0.0, -math.cos(2 * math.pi * phi)))
		return base

	frames = [pose(knuckle(f / 40)) for f in range(40)]
	frames.append(frames[0])
	register("KnuckleWalk", frames, 30, True, 1, stride=stride_for(22) * 1.1)

	# Small fast things scurry: deep lean, arms swept back.
	loop(
		"Scurry",
		14,
		30,
		gait(
			40,
			0,
			26,
			6,
			bob=0.12,
			head_nod=-14,
			arms=lambda phi, s: (
				{"raise": -38 + 8 * s, "spread": 14},
				{"raise": -38 - 8 * s, "spread": 14},
			),
		),
		priority=1,
		stride=stride_for(40) * 1.2,
		free_legs=True,
	)


# ---- idles --------------------------------------------------------------------------------------------------------
def breath(phi):
	return math.sin(2 * math.pi * phi)


def build_idles():
	loop(
		"Idle",
		60,
		30,
		lambda phi: P(
			Torso={"lean": 3 + 1.5 * breath(phi), "pos": {"up": 0.03 * breath(phi)}},
			Head={"nod": 2 - 1.5 * breath(phi), "turn": 6 * math.sin(2 * math.pi * phi * 1 + 0.6)},
			RArm={"raise": 5 + 2 * breath(phi), "spread": 6},
			LArm={"raise": 5 + 2 * breath(phi), "spread": 6},
			RLeg=leg(spread=4),
			LLeg=leg(spread=4),
		),
	)
	loop(
		"ZombieIdle",
		72,
		30,
		lambda phi: P(
			Torso={"lean": 14 + 2 * breath(phi), "tilt": 5 * breath(phi), "pos": {"up": -0.1}},
			Head={"nod": -2, "tilt": 12 + 6 * breath(phi), "turn": 8 * math.sin(4 * math.pi * phi)},
			RArm={"raise": 78 + 5 * breath(phi), "spread": 8},
			LArm={"raise": 70 - 5 * breath(phi), "spread": 12},
			RLeg=leg(rise=6, spread=5),
			LLeg=leg(rise=-4, spread=6),
		),
	)
	loop(
		"BruteIdle",
		54,
		30,
		lambda phi: P(
			Torso={"lean": 12 + 3 * breath(phi), "pos": {"up": -0.15 + 0.06 * breath(phi)}},
			Head={"nod": -8 - 3 * breath(phi)},
			RArm={"raise": 16 + 4 * breath(phi), "spread": 18, "swing": 6},
			LArm={"raise": 16 + 4 * breath(phi), "spread": 18, "swing": 6},
			RLeg=leg(rise=4, spread=8),
			LLeg=leg(rise=-4, spread=8),
		),
	)
	def gorilla(phi):
		b = breath(phi)
		base = P(
			Torso={"lean": 44 + 2 * b, "tilt": 2 * math.sin(2 * math.pi * phi + 0.5), "pos": {"up": 0.04 * b}},
			Head={"nod": -38 - 2 * b, "turn": 16 * math.sin(2 * math.pi * phi), "tilt": 4 * b},
			RArm={"spread": 18, "swing": 4},
			LArm={"spread": 18, "swing": 4},
			RLeg={"raise": 8, "spread": 8},
			LLeg={"raise": -6, "spread": 8},
		)
		base = lifted_pose(base)
		base = plant_arm(base, "Left Arm")
		return plant_arm(base, "Right Arm")

	frames = [pose(gorilla(f / 36)) for f in range(36)]
	frames.append(frames[0])
	register("GorillaIdle", frames, 15, True, 0)

	# Lobby: the Elf Quartermaster bobs on its toes, reading the ledger and scribbling with the quill.
	loop(
		"ElfIdle",
		48,
		30,
		lambda phi: P(
			Torso={"lean": 2, "tilt": 4 * breath(phi), "pos": {"up": 0.07 * abs(math.sin(2 * math.pi * phi))}},
			Head={"nod": 10 + 3 * abs(math.sin(2 * math.pi * phi)), "tilt": -8 * breath(phi), "turn": -8},
			LArm={"raise": 62, "swing": 30, "spread": 4},
			RArm={"raise": 48 + 10 * math.sin(8 * math.pi * phi), "swing": 22 + 6 * math.sin(4 * math.pi * phi)},
			RLeg={"raise": 2, "spread": 4},
			LLeg={"raise": -2, "spread": 4},
		),
		free_legs=True,
	)

	# Lobby: the Chief Conductor sways his lantern and, now and then, checks his pocket watch.
	def watch(phi):
		return 0.5 - 0.5 * math.cos(2 * math.pi * min(1.0, max(0.0, (phi - 0.45) / 0.35)))

	loop(
		"ConductorIdle",
		120,
		30,
		lambda phi: P(
			Torso={"lean": -2 + 2 * watch(phi), "pos": {"up": 0.02 * breath(phi * 3)}},
			Head={"nod": -2 + 20 * watch(phi), "turn": 12 * math.sin(2 * math.pi * phi) * (1 - watch(phi))},
			LArm={"raise": 22 + 5 * math.sin(4 * math.pi * phi), "spread": 6},
			RArm={
				"raise": 12 + 62 * watch(phi),
				"spread": 26 * (1 - watch(phi)),
				"swing": -18 * (1 - watch(phi)) + 38 * watch(phi),
			},
			RLeg=leg(spread=4),
			LLeg=leg(spread=4),
		),
	)

	loop(
		"SoldierIdle",
		60,
		30,
		lambda phi: P(
			Torso={"lean": 0.5 * breath(phi), "pos": {"up": 0.02 * breath(phi)}},
			Head={"nod": -1, "turn": 0},
			RArm={"raise": 6, "spread": 3},
			LArm={"raise": 2 + breath(phi), "spread": 3},
			RLeg=leg(spread=2),
			LLeg=leg(spread=2),
		),
	)
	loop(
		"Drumming",
		24,
		30,
		lambda phi: P(
			Torso={"lean": 2},
			Head={"nod": 4 + 3 * max(0.0, math.sin(4 * math.pi * phi))},
			RArm={"raise": 40 + 20 * max(0.0, math.sin(4 * math.pi * phi)), "spread": 4, "swing": 18},
			LArm={"raise": 40 + 20 * max(0.0, -math.sin(4 * math.pi * phi)), "spread": 4, "swing": 18},
			RLeg=leg(spread=3),
			LLeg=leg(spread=3),
		),
	)
	loop(
		"WitchIdle",
		60,
		30,
		lambda phi: P(
			Torso={"lean": 4 + breath(phi), "pos": {"up": 0.05 * breath(phi)}},
			Head={"nod": 3, "tilt": 4 * breath(phi)},
			RArm={"raise": 22, "spread": 12},
			LArm={"raise": 40 + 8 * breath(phi), "spread": 30, "swing": 10},
			RLeg=leg(spread=3),
			LLeg=leg(spread=3),
		),
	)
	loop(
		"KrampusIdle",
		48,
		30,
		lambda phi: P(
			Torso={"lean": 30 + 3 * breath(phi), "twist": 4 * math.sin(2 * math.pi * phi + 1), "pos": {"up": -0.3 + 0.05 * breath(phi)}},
			Head={"nod": -28 - 4 * breath(phi), "turn": 10 * math.sin(2 * math.pi * phi), "tilt": 6 * breath(phi)},
			RArm={"raise": 30 + 10 * max(0.0, math.sin(4 * math.pi * phi)), "spread": 14, "swing": 8},
			LArm={"raise": 38 + 4 * breath(phi), "spread": 18},
			RLeg=leg(rise=8, spread=8),
			LLeg=leg(rise=-8, spread=8),
		),
	)
	loop(
		"Stunned",
		48,
		30,
		lambda phi: P(
			Torso={"lean": 34 + 3 * breath(phi), "tilt": 7 * breath(phi), "pos": {"up": -0.45}},
			Head={"nod": 30, "tilt": -12 * breath(phi), "turn": 10 * math.sin(4 * math.pi * phi)},
			RArm={"raise": 6 + 6 * breath(phi), "spread": 8},
			LArm={"raise": 6 - 6 * breath(phi), "spread": 8},
			RLeg=leg(rise=10, spread=10),
			LLeg=leg(rise=-10, spread=10),
		),
		priority=3,
	)
	loop(
		"Wave",
		36,
		30,
		lambda phi: P(
			Torso={"lean": 2, "tilt": 3 * breath(phi)},
			Head={"nod": -4, "tilt": -5 * breath(phi)},
			RArm={"raise": 155, "spread": 32 + 26 * breath(phi)},
			LArm={"raise": 5, "spread": 6},
			RLeg=leg(spread=4),
			LLeg=leg(spread=4),
		),
		priority=2,
	)
	loop(
		"Cheer",
		24,
		30,
		lambda phi: P(
			Torso={"lean": -4, "pos": {"up": 0.25 * max(0.0, math.sin(2 * math.pi * phi))}},
			Head={"nod": -14},
			RArm={"raise": 160 + 8 * breath(phi), "spread": 26},
			LArm={"raise": 160 - 8 * breath(phi), "spread": 26},
			RLeg={"raise": 0, "spread": 5},
			LLeg={"raise": 0, "spread": 5},
		),
		priority=2,
	)


# ---- actions (60 fps) ---------------------------------------------------------------------------------------------
GUARD = P(
	Torso={"lean": 6},
	Head={"nod": 2},
	RArm={"raise": 24, "spread": 10},
	LArm={"raise": 24, "spread": 10},
	RLeg=leg(rise=10, spread=6, twist=-4),
	LLeg=leg(rise=-12, spread=6, twist=-8),
)
STRIKE_LEADS = {"Torso": 1, "Left Leg": 2, "Right Leg": 1, "Left Arm": -1, "Head": -2}


def build_actions():
	# Claw: a fast overhand rake with the right hand. Player-fair: the hit lands a third of the way in.
	ch = merge(
		GUARD,
		P(
			Torso={"twist": -26, "lean": 2, "pos": {"forward": -0.15}},
			RArm={"raise": 150, "spread": 40, "swing": -10},
			LArm={"raise": 46, "swing": 30},
		),
	)
	hit = merge(
		GUARD,
		P(
			Torso={"twist": 32, "lean": 18, "tilt": -4, "pos": {"forward": 0.45, "up": -0.25}},
			Head={"nod": 8, "turn": -18},
			RArm={"raise": 70, "swing": 50, "spread": 0},
			LArm={"raise": 18, "spread": 26, "swing": -20},
		),
	)
	action(
		"Claw",
		[
			(0, GUARD, "sineInOut"),
			(5, ch, "linear"),
			(7, merge(ch, P(Torso={"twist": -30}, RArm={"raise": 160})), "snap"),
			(10, hit, "settle"),
			(17, merge(hit, P(Torso={"twist": 36, "lean": 20}, RArm={"raise": 42, "swing": 62})), "recover"),
			(28, GUARD, "linear"),
		],
		leads={"Torso": 1, "Left Arm": -1, "Head": -2},
		markers={"hit": 10},
		upper=True,
	)

	# Chop: weapon overhead and down (Krampus' switches, the King's sabre, the gingerbread cane). The weapon is
	# held pointing forward from the fist, so raising the arm sweeps its tip from behind the head over the top.
	up = merge(
		GUARD,
		P(
			Torso={"twist": -20, "lean": -10, "pos": {"forward": -0.2}},
			Head={"nod": -10},
			RArm={"raise": 172, "spread": 18},
			LArm={"raise": 50, "spread": 20, "swing": 20},
		),
	)
	down = merge(
		GUARD,
		P(
			Torso={"twist": 24, "lean": 26, "pos": {"forward": 0.55, "up": -0.35}},
			Head={"nod": 10, "turn": -12},
			RArm={"raise": 38, "swing": 18},
			LArm={"raise": 14, "spread": 30, "swing": -16},
			RLeg=leg(rise=28, spread=6, twist=-6, pos={"forward": 0.12}),
			LLeg=leg(rise=-30, spread=6, twist=-20, pos={"forward": -0.2}),
		),
	)
	action(
		"Chop",
		[
			(0, GUARD, "sineInOut"),
			(9, up, "linear"),
			(13, merge(up, P(Torso={"lean": -14}, RArm={"raise": 178})), "snap"),
			(17, down, "settle"),
			(27, merge(down, P(Torso={"lean": 28, "twist": 28}, RArm={"raise": 20})), "recover"),
			(42, GUARD, "linear"),
		],
		leads=STRIKE_LEADS,
		markers={"hit": 17},
		strike=(13, 17),
	)

	# Smash: two fists up, then down onto the target (brutes).
	lift = merge(
		GUARD,
		P(
			Torso={"lean": -14, "pos": {"up": 0.1, "forward": -0.15}},
			Head={"nod": -14},
			RArm={"raise": 168, "spread": 14},
			LArm={"raise": 168, "spread": 14},
		),
	)
	pound = merge(
		GUARD,
		P(
			Torso={"lean": 36, "pos": {"up": -0.6, "forward": 0.6}},
			Head={"nod": 16},
			RArm={"raise": 44, "spread": 6, "swing": 8},
			LArm={"raise": 44, "spread": 6, "swing": 8},
			RLeg=leg(rise=30, spread=8, twist=-4, pos={"forward": 0.1}),
			LLeg=leg(rise=-26, spread=8, twist=-10),
		),
	)
	action(
		"Smash",
		[
			(0, GUARD, "sineInOut"),
			(12, lift, "linear"),
			(17, merge(lift, P(Torso={"lean": -18}, RArm={"raise": 176}, LArm={"raise": 176})), "snap"),
			(22, pound, "settle"),
			(32, merge(pound, P(Torso={"lean": 38})), "recover"),
			(48, GUARD, "linear"),
		],
		leads={"Torso": 1, "Head": -2, "Left Arm": -1},
		markers={"hit": 22},
		strike=(17, 22),
	)

	# Slam: the Abominable Snowman's ground pound. Long, readable wind-up (it is a telegraph); the client stretches
	# the wind-up so the hit marker lands when the server's shockwave does.
	rear = merge(
		GUARD,
		P(
			Torso={"lean": -22, "pos": {"up": 0.15, "forward": -0.25}},
			Head={"nod": -24},
			RArm={"raise": 172, "spread": 24},
			LArm={"raise": 172, "spread": 24},
			RLeg=leg(rise=14, spread=10),
			LLeg=leg(rise=-14, spread=10),
		),
	)
	quake = merge(
		GUARD,
		P(
			Torso={"lean": 40, "pos": {"up": -0.55, "forward": 0.6}},
			Head={"nod": 4},
			RArm={"raise": 26, "spread": 12, "swing": 8},
			LArm={"raise": 26, "spread": 12, "swing": 8},
			RLeg=leg(rise=34, spread=12),
			LLeg=leg(rise=-30, spread=12),
		),
	)
	action(
		"Slam",
		[
			(0, GUARD, "sineInOut"),
			(22, rear, "linear"),
			(44, merge(rear, P(Torso={"lean": -26}, Head={"nod": -30})), "snap"),
			(50, quake, "settle"),
			(64, merge(quake, P(Torso={"lean": 43})), "recover"),
			(84, GUARD, "linear"),
		],
		leads={"Torso": 1, "Head": -2},
		markers={"hit": 50},
		strike=(44, 50),
	)

	# Throw: a two-handed overhead lob (Yeti snowball, Snowman boulder).
	load = merge(
		GUARD,
		P(
			Torso={"lean": -18, "twist": -10, "pos": {"forward": -0.25}},
			Head={"nod": -16},
			RArm={"raise": 176, "spread": 8},
			LArm={"raise": 176, "spread": 8},
		),
	)
	release = merge(
		GUARD,
		P(
			Torso={"lean": 22, "twist": 8, "pos": {"forward": 0.45, "up": -0.2}},
			Head={"nod": -2},
			RArm={"raise": 112, "spread": 10},
			LArm={"raise": 112, "spread": 10},
			RLeg=leg(rise=26, spread=6),
			LLeg=leg(rise=-28, spread=6),
		),
	)
	action(
		"Throw",
		[
			(0, GUARD, "sineInOut"),
			(10, load, "linear"),
			(14, merge(load, P(Torso={"lean": -22})), "snap"),
			(18, release, "settle"),
			(28, merge(release, P(RArm={"raise": 80}, LArm={"raise": 80})), "recover"),
			(44, GUARD, "linear"),
		],
		leads=STRIKE_LEADS,
		markers={"hit": 18},
		strike=(14, 18),
	)

	# Cast: staff up, then thrust forward with the free palm (Ice Witch).
	raise_ = P(
		Torso={"lean": -8, "twist": 10},
		Head={"nod": -12},
		RArm={"raise": 150, "spread": 12},
		LArm={"raise": 60, "spread": 32},
	)
	thrust = P(
		Torso={"lean": 14, "twist": -10, "pos": {"forward": 0.3}},
		Head={"nod": 4},
		RArm={"raise": 100, "swing": 10},
		LArm={"raise": 92, "swing": 26},
	)
	rest = P(Torso={"lean": 4}, Head={"nod": 2}, RArm={"raise": 22, "spread": 12}, LArm={"raise": 30, "spread": 26})
	action(
		"Cast",
		[
			(0, rest, "sineInOut"),
			(9, raise_, "linear"),
			(13, merge(raise_, P(RArm={"raise": 160})), "snap"),
			(18, thrust, "settle"),
			(30, merge(thrust, P(LArm={"raise": 80})), "recover"),
			(46, rest, "linear"),
		],
		leads={"Torso": 1, "Head": -2, "Left Arm": 1},
		markers={"hit": 18},
		upper=True,
	)

	# Shoot: hip-fire the musket. The aim holds (creeping) for the server's 0.55 s telegraph, then recoils.
	aim = P(
		Torso={"lean": 4, "twist": 16},
		Head={"nod": 3, "turn": -12},
		RArm={"raise": 10, "swing": 12},
		LArm={"raise": 42, "swing": 54},
	)
	kick = P(
		Torso={"lean": -7, "twist": 20, "pos": {"forward": -0.2}},
		Head={"nod": -6, "turn": -14},
		RArm={"raise": -10, "swing": 10},
		LArm={"raise": 56, "swing": 50},
	)
	stand = P(Torso={"lean": 1}, Head={"nod": 0}, RArm={"raise": 6, "spread": 3}, LArm={"raise": 4, "spread": 3})
	action(
		"Shoot",
		[
			(0, stand, "sineInOut"),
			(12, aim, "snap"),
			(31, merge(aim, P(Torso={"twist": 18, "lean": 5})), "snap"),
			(33, kick, "settle"),
			(46, aim, "sineInOut"),
			(66, stand, "linear"),
		],
		leads={"Head": -2},
		markers={"hit": 33},
		upper=True,
	)

	# Command: the Nutcracker King raises his sabre and brings it down to order the volley.
	action(
		"Command",
		[
			(0, GUARD, "sineInOut"),
			(16, merge(up, P(Head={"nod": -20})), "linear"),
			(24, merge(up, P(RArm={"raise": 180}, Head={"nod": -24})), "snap"),
			(30, merge(down, P(Head={"nod": -6})), "settle"),
			(44, merge(down, P(Torso={"lean": 22})), "recover"),
			(62, GUARD, "linear"),
		],
		leads=STRIKE_LEADS,
		markers={"hit": 30},
		strike=(24, 30),
	)

	# Ring: Krampus shakes his bells overhead to call his minions.
	ring = []
	for i, f in enumerate(range(14, 62, 6)):
		ring.append(
			(
				f,
				merge(
					GUARD,
					P(
						Torso={"lean": -10, "tilt": 4 * (1 if i % 2 else -1)},
						Head={"nod": -22, "tilt": 6 * (1 if i % 2 else -1)},
						LArm={"raise": 165, "spread": 12 + (14 if i % 2 else -6)},
						RArm={"raise": 40, "spread": 26},
						RLeg=leg(rise=12, spread=10),
						LLeg=leg(rise=-12, spread=10),
					),
				),
				"sineInOut",
			)
		)
	action("Ring", [(0, GUARD, "sineInOut")] + ring + [(80, GUARD, "linear")], markers={"hit": 26})

	# Sweep: Krampus whirls his chains in a full circle (keys <= 120 degrees apart so nothing takes the short way).
	wide = {"RArm": {"raise": 90, "spread": 80}, "LArm": {"raise": 90, "spread": 80}}
	stance = {"RLeg": {"raise": 14, "spread": 10}, "LLeg": {"raise": -14, "spread": 10}}  # spin with the body
	spin = [
		(0, merge(GUARD, P(**stance)), "sineInOut"),
		(14, P(Torso={"twist": -60, "lean": 10}, Head={"turn": 20}, **wide, **stance), "linear"),
		(20, P(Torso={"twist": -72, "lean": 12}, Head={"turn": 24}, **wide, **stance), "snap"),
		(28, P(Torso={"twist": 40, "lean": 16}, Head={"turn": -10}, **wide, **stance), "linear"),
		(36, P(Torso={"twist": 150, "lean": 16}, Head={"turn": -10}, **wide, **stance), "linear"),
		(44, P(Torso={"twist": 260, "lean": 14}, Head={"turn": -8}, **wide, **stance), "quadOut"),
		(54, P(Torso={"twist": 360, "lean": 10}, Head={"turn": 0}, **wide, **stance), "recover"),
		(72, merge(GUARD, P(Torso={"twist": 360}, **stance)), "linear"),
	]
	action("Sweep", spin, markers={"hit": 36}, strike=(14, 54))

	# Roar: crouch, then rear up with arms flung wide (boss entrances, phase changes, enrage).
	crouch = merge(
		GUARD,
		P(
			Torso={"lean": 18, "pos": {"up": -0.35}},
			Head={"nod": 18},
			RArm={"raise": 30, "spread": 22},
			LArm={"raise": 30, "spread": 22},
			RLeg=leg(rise=18, spread=10),
			LLeg=leg(rise=-18, spread=10),
		),
	)
	roar = merge(
		GUARD,
		P(
			Torso={"lean": -18, "pos": {"up": 0.1}},
			Head={"nod": -32},
			RArm={"raise": 70, "spread": 82},
			LArm={"raise": 70, "spread": 82},
			RLeg=leg(rise=14, spread=12),
			LLeg=leg(rise=-14, spread=12),
		),
	)
	shake = [
		(42 + i * 5, merge(roar, P(Torso={"tilt": 3 if i % 2 else -3}, Head={"nod": -32 + (3 if i % 2 else -3)})), "sineInOut")
		for i in range(6)
	]
	action(
		"Roar",
		[(0, GUARD, "sineInOut"), (18, crouch, "linear"), (28, merge(crouch, P(Torso={"lean": 22})), "snap"), (34, roar, "settle")]
		+ shake
		+ [(92, GUARD, "linear")],
		leads={"Torso": 1, "Head": -2},
		markers={"hit": 34},
		strike=(28, 34),
	)

	# Land: arriving from a leap (the server places the enemy; the clip sells the landing).
	air = P(
		Torso={"lean": 10, "pos": {"up": 0.4}},
		Head={"nod": -10},
		RArm={"raise": 130, "spread": 40},
		LArm={"raise": 130, "spread": 40},
		RLeg={"raise": 30, "spread": 8},
		LLeg={"raise": -20, "spread": 8},
	)
	squat = P(
		Torso={"lean": 30, "pos": {"up": -0.7, "forward": 0.2}},
		Head={"nod": -12},
		RArm={"raise": 40, "spread": 30},
		LArm={"raise": 40, "spread": 30},
		RLeg=leg(rise=34, spread=10),
		LLeg=leg(rise=-30, spread=10),
	)
	action(
		"Land",
		[(0, air, "quadIn"), (6, squat, "settle"), (16, merge(squat, P(Torso={"lean": 26})), "recover"), (34, GUARD, "linear")],
		markers={"hit": 6},
		strike=(0, 6),
	)

	# Flinch: a hit reaction for the upper body (legs keep walking).
	calm = P(Torso={"lean": 4}, Head={"nod": 2}, RArm={"raise": 20, "spread": 10}, LArm={"raise": 20, "spread": 10})
	jolt = P(
		Torso={"lean": -12, "twist": 9, "pos": {"forward": -0.15}},
		Head={"nod": -16, "tilt": 6},
		RArm={"raise": 34, "spread": 28},
		LArm={"raise": 30, "spread": 26},
	)
	action("Flinch", [(0, calm, "snap"), (4, jolt, "settle"), (18, calm, "linear")], markers={"hit": 4}, upper=True, priority=3)

	# Death: knocked back, knees give out, slump forward (the body then fades out).
	# Free (ungrounded) legs throughout: the torso drops so the hips sit half a stud above the floor and the
	# legs fold back along the ground (hip height = up - cos(lean); sole = hip - 2 cos(lean + leg raise)).
	stood = P(Torso={"lean": 6}, Head={"nod": 2}, RArm={"raise": 24, "spread": 10}, LArm={"raise": 24, "spread": 10}, RLeg={"raise": 8, "spread": 5}, LLeg={"raise": -8, "spread": 5})
	knocked = P(
		Torso={"lean": -16, "pos": {"up": -0.05}},
		Head={"nod": -26},
		RArm={"raise": 42, "spread": 32},
		LArm={"raise": 40, "spread": 30},
		RLeg={"raise": 22, "spread": 6},
		LLeg={"raise": 10, "spread": 6},
	)
	kneel = P(
		Torso={"lean": 18, "pos": {"up": -1.55}},
		Head={"nod": 18},
		RArm={"raise": 24, "spread": 18},
		LArm={"raise": 20, "spread": 16},
		RLeg={"raise": -95, "spread": 6},
		LLeg={"raise": -93, "spread": 8},
	)
	slump = P(
		Torso={"lean": 58, "tilt": 6, "pos": {"up": -1.95}},
		Head={"nod": 30, "tilt": 8},
		RArm={"raise": 8, "spread": 10},
		LArm={"raise": 6, "spread": 8},
		RLeg={"raise": -146, "spread": 6},
		LLeg={"raise": -144, "spread": 8},
	)
	action(
		"Death",
		[(0, stood, "snap"), (8, knocked, "quadIn"), (24, kneel, "settle"), (40, slump, "quadOut"), (56, merge(slump, P(Torso={"lean": 60})), "linear")],
		leads={"Head": -2},
		markers={"hit": 24},
		priority=4,
	)


# ---- the Frost Wolf: a quadruped on the R6 rig ----------------------------------------------------------------------
# The torso lies flat (lean 90), arms and legs swing down as front and hind legs (raise 90), the head tips back up
# (nod -90). EnemyModels' FrostWolf costume is authored for exactly this pose.
def wolf_pose(lean=90.0, up=0.0, forward=0.0, nod=-90.0, front=90.0, hind=90.0, tilt=0.0, spread=0.0):
	return P(
		Torso={"lean": lean, "tilt": tilt, "pos": {"up": up, "forward": forward}},
		Head={"nod": nod},
		RArm={"raise": front, "spread": spread},
		LArm={"raise": front, "spread": spread},
		RLeg={"raise": hind, "spread": spread},
		LLeg={"raise": hind, "spread": spread},
	)


def wolf_ground(p):
	"""Torso height that puts the hind paws on the floor (front paws are lengthened to match in the costume)."""
	return lifted_pose(p)


def build_wolf():
	loop(
		"WolfIdle",
		60,
		30,
		lambda phi: wolf_ground(
			wolf_pose(lean=88 + 1.5 * breath(phi), nod=-88 + 5 * math.sin(2 * math.pi * phi + 1), tilt=2 * breath(phi))
		),
	)

	def run(phi):
		s_ = math.sin(2 * math.pi * phi)
		c2 = math.cos(4 * math.pi * phi)
		p = wolf_pose(lean=90 + 7 * s_, nod=-90 - 7 * s_, front=90 + 32 * s_, hind=90 - 30 * s_)
		p = wolf_ground(p)
		torso = dict(p["Torso"])
		pos = dict(torso["pos"])
		pos["up"] += 0.18 * (1 + c2) / 2  # flight between pushes
		torso["pos"] = pos
		return {**p, "Torso": torso}

	frames = [pose(run(f / 16)) for f in range(16)]
	frames.append(frames[0])
	register("WolfRun", frames, 30, True, 1, stride=stride_for(32) * 1.7)

	base = wolf_ground(wolf_pose())
	up = base["Torso"]["pos"]["up"]
	crouch = wolf_pose(lean=96, up=up - 0.15, forward=-0.35, nod=-98, front=78, hind=100)
	lunge = wolf_pose(lean=84, up=up + 0.1, forward=0.9, nod=-72, front=128, hind=70)
	action(
		"WolfBite",
		[(0, base, "sineInOut"), (8, crouch, "linear"), (11, crouch, "snap"), (14, lunge, "settle"), (24, lunge, "recover"), (38, base, "linear")],
		leads={"Torso": 1, "Head": -1},
		markers={"hit": 14},
		strike=(8, 16),
	)
	action(
		"WolfFlinch",
		[(0, base, "snap"), (4, wolf_pose(lean=82, up=up, forward=-0.25, nod=-78), "settle"), (18, base, "linear")],
		markers={"hit": 4},
		priority=3,
	)
	slump = wolf_pose(lean=90, up=up - 0.55, tilt=82, nod=-60, front=60, hind=118, spread=20)
	action(
		"WolfDeath",
		[(0, base, "snap"), (8, wolf_pose(lean=80, up=up + 0.1, nod=-70), "quadIn"), (26, slump, "settle"), (50, slump, "linear")],
		markers={"hit": 26},
		priority=4,
	)


# ---- export --------------------------------------------------------------------------------------------------------
def quat(m):
	"""3x3 rotation -> (x, y, z, w)."""
	r = m[:3, :3]
	t = np.trace(r)
	if t > 0:
		s = math.sqrt(t + 1.0) * 2
		w, x, y, z = 0.25 * s, (r[2, 1] - r[1, 2]) / s, (r[0, 2] - r[2, 0]) / s, (r[1, 0] - r[0, 1]) / s
	elif r[0, 0] > r[1, 1] and r[0, 0] > r[2, 2]:
		s = math.sqrt(1.0 + r[0, 0] - r[1, 1] - r[2, 2]) * 2
		w, x, y, z = (r[2, 1] - r[1, 2]) / s, 0.25 * s, (r[0, 1] + r[1, 0]) / s, (r[0, 2] + r[2, 0]) / s
	elif r[1, 1] > r[2, 2]:
		s = math.sqrt(1.0 + r[1, 1] - r[0, 0] - r[2, 2]) * 2
		w, x, y, z = (r[0, 2] - r[2, 0]) / s, (r[0, 1] + r[1, 0]) / s, 0.25 * s, (r[1, 2] + r[2, 1]) / s
	else:
		s = math.sqrt(1.0 + r[2, 2] - r[0, 0] - r[1, 1]) * 2
		w, x, y, z = (r[1, 0] - r[0, 1]) / s, (r[0, 2] + r[2, 0]) / s, (r[1, 2] + r[2, 1]) / s, 0.25 * s
	if w < 0:
		x, y, z, w = -x, -y, -z, -w
	return x, y, z, w


def fmt(v):
	s = f"{v:.3f}".rstrip("0").rstrip(".")
	return "0" if s in ("-0", "") else s


def build():
	CLIPS.clear()
	build_locomotion()
	build_idles()
	build_actions()
	build_wolf()
	return CLIPS


def bake_by_name(name):
	"""For tools/preview/compose.py: {"name", "joints": {motor: [4x4 Transform]}}."""
	clips = build()
	return clips[name]


def luau():
	clips = build()
	lines = [
		"--!strict",
		"-- GENERATED by tools/anim/express_clips.py. Do not edit by hand: change the poses there and regenerate.",
		"-- NPC animation clips for the stock R6 rig (NpcBuilder). Each joint track is a flat list of frames:",
		"-- [x, y, z] (translation in rig units, scaled by RigScale; present when S = 7), qx, qy, qz, qw (rotation).",
		"-- Played by the client NpcAnimator into Motor6D.Transform; no uploaded animation assets are needed.",
		"",
		"export type Clip = {",
		"\tFps: number,",
		"\tLoop: boolean,",
		"\tPriority: number,",
		"\tLength: number,",
		"\tStride: number?, -- studs per cycle at RigScale 1 (locomotion)",
		"\tMarkers: { [string]: number },",
		"\tJoints: { [string]: { S: number, F: { number } } }, -- S = 7 (x, y, z, quaternion) or 4 (quaternion); one frame = still",
		"}",
		"",
		"local Clips: { [string]: Clip } = {}",
		"",
	]
	for name in sorted(clips):
		c = clips[name]
		lines.append(f"Clips.{name} = {{")
		lines.append(f"\tFps = {c['fps']},")
		lines.append(f"\tLoop = {str(c['loop']).lower()},")
		lines.append(f"\tPriority = {c['priority']},")
		lines.append(f"\tLength = {fmt(c['length'])},")
		if c["stride"]:
			lines.append(f"\tStride = {fmt(c['stride'])},")
		markers = ", ".join(f"{k} = {fmt(v)}" for k, v in sorted(c["markers"].items()))
		lines.append(f"\tMarkers = {{ {markers} }},")
		lines.append("\tJoints = {")
		for joint in sorted(c["joints"]):
			values = []
			track = c["joints"][joint]
			if all(np.allclose(m, track[0], atol=5e-4) for m in track):
				track = track[:1]  # a joint that never moves is stored once
			moves = any(abs(m[i, 3]) >= 5e-4 for m in track for i in range(3))
			for m in track:
				if moves:
					values += [fmt(m[0, 3]), fmt(m[1, 3]), fmt(m[2, 3])]
				values += [fmt(q) for q in quat(m)]
			stride = 7 if moves else 4
			lines.append(f'\t\t["{joint}"] = {{ S = {stride}, F = {{ {", ".join(values)} }} }},')
		lines.append("\t},")
		lines.append("}")
		lines.append("")
	lines.append("return table.freeze(Clips)")
	return "\n".join(lines) + "\n"


def main():
	text = luau()
	if "--check" in sys.argv:
		current = open(OUT).read() if os.path.exists(OUT) else ""
		if current != text:
			sys.exit("NpcClips.luau is stale: run python3 tools/anim/express_clips.py")
		print("NpcClips.luau is up to date")
		return
	os.makedirs(os.path.dirname(OUT), exist_ok=True)
	with open(OUT, "w") as f:
		f.write(text)
	for name, c in sorted(CLIPS.items()):
		audit = c.get("audit") or []
		frames = len(next(iter(c["joints"].values())))
		print(f"{name:12} {frames:3} frames @{c['fps']}  joints {len(c['joints'])}  {'audit: clean' if not audit else '; '.join(audit[:4])}")
	print(f"wrote {OUT} ({len(text) // 1024} KB)")


if __name__ == "__main__":
	main()
