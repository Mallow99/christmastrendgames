"""Print a one-line-per-clip table of the key R6 measurements (see measure_r6.py).

    python3 tools/anim/measure_table.py clip.rbxmx [more.rbxmx ...]

Adapted from a friend's R6 animation toolkit (shared with the owner, Dec 2026).
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from measure_r6 import measure  # noqa: E402

COLS = [
	"torso_lean",
	"torso_yaw",
	"torso_roll",
	"head_nod",
	"head_yaw",
	"head_roll",
	"right_arm_swing",
	"left_arm_swing",
	"right_leg_swing",
]


def rng(v):
	return f"{v[0]:.0f}..{v[1]:.0f}"


def short(c):
	return c.replace("right_", "r").replace("left_", "l").replace("_swing", "")[:9]


if __name__ == "__main__":
	print(f"{'clip':16}{'len':>6}" + "".join(f"{short(c):>11}" for c in COLS) + f"{'bobY':>12}{'armC':>6}{'pkAcc':>7}")
	for p in sys.argv[1:]:
		r = measure(p)
		pk = max(a for _, a in r["peak_speed_accel"].values())
		print(
			f"{r['file'][:16]:16}{r['length']:6.2f}"
			+ "".join(f"{rng(r[c]):>11}" for c in COLS)
			+ f"{r['torso_y'][0]:6.2f},{r['torso_y'][1]:5.2f}{str(r['arm_corr']):>6}{pk:7d}"
		)
