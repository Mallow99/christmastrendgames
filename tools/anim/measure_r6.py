"""Measure R6 KeyframeSequence XML (.rbxmx / XML .rbxm): world-space angles of every part, sampled at 60 fps
with linear interpolation, plus smoothness, overlap (leads) and arm/leg twinning stats.

    python3 tools/anim/measure_r6.py clip.rbxmx [more.rbxmx ...]   -> one JSON line per clip

Requires numpy and scipy. Adapted from a friend's R6 animation toolkit (shared with the owner, Dec 2026).
Targets to compare against are in docs/MODELING.md (Animation).
"""
import sys, math, json, xml.etree.ElementTree as ET
import numpy as np

def M(pos, R):
    m = np.eye(4); m[:3, :3] = R; m[:3, 3] = pos; return m
def cfm(x, y, z, *r): return M(np.array([x, y, z], float), np.array(r, float).reshape(3, 3))
R6 = [("Torso", "HumanoidRootPart", cfm(0,0,0,-1,0,0,0,0,1,0,1,0), cfm(0,0,0,-1,0,0,0,0,1,0,1,0)),
      ("Head", "Torso", cfm(0,1,0,-1,0,0,0,0,1,0,1,0), cfm(0,-0.5,0,-1,0,0,0,0,1,0,1,0)),
      ("Right Arm", "Torso", cfm(1,0.5,0,0,0,1,0,1,0,-1,0,0), cfm(-0.5,0.5,0,0,0,1,0,1,0,-1,0,0)),
      ("Left Arm", "Torso", cfm(-1,0.5,0,0,0,-1,0,1,0,1,0,0), cfm(0.5,0.5,0,0,0,-1,0,1,0,1,0,0)),
      ("Right Leg", "Torso", cfm(1,-1,0,0,0,1,0,1,0,-1,0,0), cfm(0.5,1,0,0,0,1,0,1,0,-1,0,0)),
      ("Left Leg", "Torso", cfm(-1,-1,0,0,0,-1,0,1,0,1,0,0), cfm(-0.5,1,0,0,0,-1,0,1,0,1,0,0))]
PARTS = [p[0] for p in R6]

def load(path):
    root = ET.parse(path).getroot()
    ks = root.find(".//Item[@class='KeyframeSequence']")
    loop = (ks.find("Properties/bool[@name='Loop']") is not None and ks.find("Properties/bool[@name='Loop']").text == "true")
    frames = []
    for kf in ks.findall("Item[@class='Keyframe']"):
        t = float(kf.find("Properties/float[@name='Time']").text)
        poses = {}
        for pose in kf.iter("Item"):
            if pose.get("class") != "Pose": continue
            n = pose.find("Properties/string[@name='Name']").text
            c = pose.find("Properties/CoordinateFrame[@name='CFrame']")
            g = lambda k: float(c.find(k).text)
            poses[n] = cfm(g("X"), g("Y"), g("Z"), *(g(k) for k in ("R00","R01","R02","R10","R11","R12","R20","R21","R22")))
        frames.append((t, poses))
    frames.sort(key=lambda f: f[0])
    return frames, loop

def slerpm(a, b, u):
    # interpolate transforms: lerp position, slerp rotation via quaternion
    from scipy.spatial.transform import Rotation as Rot, Slerp
    r = Slerp([0, 1], Rot.from_matrix([a[:3, :3], b[:3, :3]]))([u]).as_matrix()[0]
    return M(a[:3, 3] * (1 - u) + b[:3, 3] * u, r)

def track(frames, part, t):
    pts = [(ft, p[part]) for ft, p in frames if part in p]
    if not pts: return np.eye(4)
    if t <= pts[0][0]: return pts[0][1]
    for (t0, a), (t1, b) in zip(pts, pts[1:]):
        if t <= t1: return slerpm(a, b, (t - t0) / max(t1 - t0, 1e-9))
    return pts[-1][1]

def world(frames, t):
    W = {"HumanoidRootPart": M(np.array([0, 3.0, 0]), np.eye(3))}
    for part, parent, C0, C1 in R6:
        W[part] = W[parent] @ C0 @ track(frames, part, t) @ np.linalg.inv(C1)
    return W

def deg(a): return math.degrees(a)
def metrics(W):
    o = {}
    R = W["Torso"][:3, :3]; u = R @ [0, 1, 0]; f = R @ [0, 0, -1]
    o["torso_lean"] = deg(math.atan2(-u[2], u[1])); o["torso_roll"] = deg(math.atan2(-u[0], u[1]))
    o["torso_yaw"] = deg(math.atan2(-f[0], -f[2])); o["torso_y"] = W["Torso"][1, 3] - 3.0
    o["torso_z"] = W["Torso"][2, 3]
    Rh = W["Head"][:3, :3]; fh = Rh @ [0, 0, -1]; uh = Rh @ [0, 1, 0]
    o["head_nod"] = deg(math.atan2(-fh[1], math.hypot(fh[0], fh[2]))) ; o["head_yaw"] = deg(math.atan2(-fh[0], -fh[2]))
    o["head_roll"] = deg(math.atan2(-uh[0], uh[1]))
    for limb in ("Right Arm", "Left Arm", "Right Leg", "Left Leg"):
        d = W[limb][:3, :3] @ [0, -1, 0]; s = 1 if limb.startswith("Right") else -1
        k = limb.lower().replace(" ", "_")
        o[k + "_swing"] = deg(math.atan2(-d[2], -d[1]))
        o[k + "_spread"] = deg(math.atan2(s * d[0], math.hypot(d[1], d[2])))
        tip = W[limb][:3, 3] + d * 1.0
        o[k + "_tip_y"] = tip[1]; o[k + "_tip_z"] = tip[2]
    return o

def measure(path, fps=60):
    frames, loop = load(path)
    L = frames[-1][0]
    n = max(2, int(round(L * fps)) + 1)
    ts = np.linspace(0, L, n)
    rows = [metrics(world(frames, t)) for t in ts]
    keys = rows[0].keys()
    S = {k: np.array([r[k] for r in rows]) for k in keys}
    out = {"file": path.split("/")[-1], "length": round(L, 3), "loop": loop, "keyframes": len(frames)}
    for k, v in S.items():
        out[k] = [round(float(v.min()), 2), round(float(v.max()), 2)]
    # smoothness: peak angular speed and peak accel (deg/s, deg/s^2) over swing/lean channels
    jerk = {}
    for k in [k for k in keys if k.endswith(("swing", "lean", "yaw", "roll", "nod"))]:
        v = np.gradient(S[k], 1 / fps); a = np.gradient(v, 1 / fps)
        jerk[k] = (round(float(np.abs(v).max())), round(float(np.abs(a).max())))
    out["peak_speed_accel"] = jerk
    # twinning: correlation of the two arms' swing (walk wants ~ -1, a symmetric pose wants +1)
    def corr(a, b):
        if a.std() < 1e-3 or b.std() < 1e-3: return None
        return round(float(np.corrcoef(a, b)[0, 1]), 2)
    out["arm_corr"] = corr(S["right_arm_swing"], S["left_arm_swing"])
    out["leg_corr"] = corr(S["right_leg_swing"], S["left_leg_swing"])
    # overlap: lag (frames) of arm swing behind torso yaw / of head behind torso
    def lag(a, b):
        if a.std() < 1e-3 or b.std() < 1e-3: return None
        a = a - a.mean(); b = b - b.mean(); best = (0, -9)
        for s in range(-12, 13):
            c = np.dot(a, np.roll(b, -s)) / (np.linalg.norm(a) * np.linalg.norm(b))
            if abs(c) > abs(best[1]): best = (s, c)
        return best[0]
    out["lag_rarm_vs_torso_yaw"] = lag(S["torso_yaw"], S["right_arm_swing"])
    out["lag_head_vs_torso_lean"] = lag(S["torso_lean"], S["head_nod"])
    out["_series"] = {k: [round(float(x), 2) for x in v] for k, v in S.items()}
    return out

if __name__ == "__main__":
    res = [measure(p) for p in sys.argv[1:]]
    for r in res:
        s = dict(r); s.pop("_series")
        print(json.dumps(s))
