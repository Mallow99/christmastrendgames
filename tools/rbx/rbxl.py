"""Minimal Roblox binary place/model (.rbxl/.rbxm) reader, for studying files offline (Lune cannot read binary
models). Reads INST/PROP/PRNT/SSTR chunks (lz4 or zstd), decodes common property types, and builds a tree:
dict ref -> {class, props, parent, children}.

    from rbxl import load, path
    inst, roots = load("Pack.rbxm")
    python3 tools/rbx/rbxl.py Pack.rbxm        -> prints a class count and the instance tree

Requires lz4 and zstandard (pip install lz4 zstandard). Adapted from a friend's toolkit (shared with the owner,
Dec 2026). Reference files you study are someone else's work: learn from them, do not ship their assets.
"""
import struct
import lz4.block
import zstandard

def _u32(b, o):
    return struct.unpack_from("<I", b, o)[0]

def _deinterleave(b, o, n, width=4):
    out = []
    for i in range(n):
        v = 0
        for k in range(width):
            v = (v << 8) | b[o + k * n + i]
        out.append(v)
    return out, o + n * width

def _zig(v):
    return (v >> 1) ^ -(v & 1)

def _rfloat(v):
    v = ((v >> 1) | ((v & 1) << 31)) & 0xFFFFFFFF
    return struct.unpack("<f", struct.pack("<I", v))[0]

ROT_IDS = {}
def _init_rot():
    # Special rotation ids: axis-aligned rotations (from Roblox binary spec).
    import itertools
    vecs = {0: (1, 0, 0), 1: (0, 1, 0), 2: (0, 0, 1), 3: (-1, 0, 0), 4: (0, -1, 0), 5: (0, 0, -1)}
    for rid in [0x02, 0x03, 0x05, 0x06, 0x07, 0x09, 0x0a, 0x0c, 0x0d, 0x0e, 0x10, 0x11, 0x14, 0x15, 0x17, 0x18,
                0x19, 0x1b, 0x1c, 0x1e, 0x1f, 0x20, 0x22, 0x23]:
        x = vecs[(rid - 1) // 6]
        y = vecs[(rid - 1) % 6]
        z = (x[1] * y[2] - x[2] * y[1], x[2] * y[0] - x[0] * y[2], x[0] * y[1] - x[1] * y[0])
        ROT_IDS[rid] = (x[0], y[0], z[0], x[1], y[1], z[1], x[2], y[2], z[2])
_init_rot()

def _read_string(b, o):
    n = _u32(b, o)
    return b[o + 4:o + 4 + n], o + 4 + n

def load(path):
    data = open(path, "rb").read()
    assert data[:8] == b"<roblox!", "not a binary roblox file"
    o = 32
    classes = {}  # classID -> (name, refs)
    inst = {}
    sstr = []
    while o < len(data):
        name = data[o:o + 4].decode("latin1")
        clen, ulen = struct.unpack_from("<II", data, o + 4)
        o += 16
        if clen == 0:
            chunk = data[o:o + ulen]
            o += ulen
        else:
            raw = data[o:o + clen]
            o += clen
            if raw[:4] == b"\x28\xb5\x2f\xfd":
                chunk = zstandard.ZstdDecompressor().decompress(raw, max_output_size=ulen)
            else:
                chunk = lz4.block.decompress(raw, uncompressed_size=ulen)
        if name == "END\x00":
            break
        if name == "SSTR":
            p = 4
            count = _u32(chunk, p); p += 4
            for _ in range(count):
                p += 16
                s, p = _read_string(chunk, p)
                sstr.append(s)
        elif name == "INST":
            cid = _u32(chunk, 0)
            cname, p = _read_string(chunk, 4)
            p += 1
            n = _u32(chunk, p); p += 4
            refs, p = _deinterleave(chunk, p, n)
            acc, out = 0, []
            for r in refs:
                acc += _zig(r); out.append(acc)
            classes[cid] = (cname.decode(), out)
            for r in out:
                inst[r] = {"class": cname.decode(), "props": {}, "parent": None, "children": []}
        elif name == "PROP":
            cid = _u32(chunk, 0)
            pname, p = _read_string(chunk, 4)
            pname = pname.decode()
            t = chunk[p]; p += 1
            cname, refs = classes[cid]
            n = len(refs)
            vals = None
            try:
                if t == 0x01:
                    vals = []
                    for _ in range(n):
                        s, p = _read_string(chunk, p); vals.append(s)
                elif t == 0x02:
                    vals = [bool(x) for x in chunk[p:p + n]]
                elif t == 0x03:
                    v, p = _deinterleave(chunk, p, n); vals = [_zig(x) for x in v]
                elif t == 0x04:
                    v, p = _deinterleave(chunk, p, n); vals = [_rfloat(x) for x in v]
                elif t == 0x05:
                    vals = list(struct.unpack_from("<%dd" % n, chunk, p))
                elif t in (0x0B, 0x12):
                    vals, p = _deinterleave(chunk, p, n)
                elif t == 0x0C:
                    r, p = _deinterleave(chunk, p, n); g, p = _deinterleave(chunk, p, n); bb, p = _deinterleave(chunk, p, n)
                    vals = [(_rfloat(r[i]), _rfloat(g[i]), _rfloat(bb[i])) for i in range(n)]
                elif t == 0x1A:
                    vals = [(chunk[p + i], chunk[p + n + i], chunk[p + 2 * n + i]) for i in range(n)]
                elif t == 0x0E:
                    x, p = _deinterleave(chunk, p, n); y, p = _deinterleave(chunk, p, n); z, p = _deinterleave(chunk, p, n)
                    vals = [(_rfloat(x[i]), _rfloat(y[i]), _rfloat(z[i])) for i in range(n)]
                elif t == 0x0D:
                    x, p = _deinterleave(chunk, p, n); y, p = _deinterleave(chunk, p, n)
                    vals = [(_rfloat(x[i]), _rfloat(y[i])) for i in range(n)]
                elif t == 0x10:
                    rots = []
                    for _ in range(n):
                        rid = chunk[p]; p += 1
                        if rid == 0:
                            rots.append(struct.unpack_from("<9f", chunk, p)); p += 36
                        else:
                            rots.append(ROT_IDS.get(rid, (1, 0, 0, 0, 1, 0, 0, 0, 1)))
                    x, p = _deinterleave(chunk, p, n); y, p = _deinterleave(chunk, p, n); z, p = _deinterleave(chunk, p, n)
                    vals = [((_rfloat(x[i]), _rfloat(y[i]), _rfloat(z[i])), rots[i]) for i in range(n)]
                elif t == 0x13:
                    v, p = _deinterleave(chunk, p, n)
                    acc, vals = 0, []
                    for r in v:
                        acc += _zig(r); vals.append(acc)
                elif t == 0x1C:
                    v, p = _deinterleave(chunk, p, n)
                    vals = [sstr[i] if i < len(sstr) else b"" for i in v]
                elif t == 0x1B:
                    v, p = _deinterleave(chunk, p, n, 8); vals = [_zig(x) for x in v]
            except Exception as e:  # malformed/unknown layout; skip property
                vals = None
            if vals is not None:
                for r, v in zip(refs, vals):
                    inst[r]["props"][pname] = (t, v)
            else:
                for r in refs:
                    inst[r]["props"].setdefault("_unparsed", []).append((pname, t))
        elif name == "PRNT":
            n = _u32(chunk, 1)
            p = 5
            c, p = _deinterleave(chunk, p, n); pr, p = _deinterleave(chunk, p, n)
            acc, kids = 0, []
            for r in c:
                acc += _zig(r); kids.append(acc)
            acc, pars = 0, []
            for r in pr:
                acc += _zig(r); pars.append(acc)
            for k, par in zip(kids, pars):
                if k in inst:
                    inst[k]["parent"] = par if par != -1 else None
                    if par in inst:
                        inst[par]["children"].append(k)
    roots = [r for r, v in inst.items() if v["parent"] is None]
    return inst, roots

def name(node):
    v = node["props"].get("Name")
    return v[1].decode("utf-8", "replace") if v else "?"

def path(inst, r):
    parts = []
    while r is not None and r in inst:
        parts.append(name(inst[r])); r = inst[r]["parent"]
    return ".".join(reversed(parts))


if __name__ == "__main__":
	import collections
	import sys

	for file in sys.argv[1:]:
		inst, roots = load(file)
		counts = collections.Counter(v["class"] for v in inst.values())
		print(f"{file}: {len(inst)} instances")
		print("  " + ", ".join(f"{c} {n}" for c, n in counts.most_common(12)))
		for r in sorted(inst, key=lambda r: path(inst, r))[:60]:
			print(f"  {path(inst, r)} ({inst[r]['class']})")
