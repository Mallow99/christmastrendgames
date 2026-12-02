"""Bulk-upload art to Roblox through the Open Cloud Assets API: animations, sounds, images, meshes/models.
OWNER STEP: the owner runs this on their own computer with their own key. Agents never run it (AGENTS.md:
agents don't touch the owner's Roblox account), and it never creates game passes or developer products.

    python -m pip install requests
    set ROBLOX_API_KEY=xxxxx                         (cmd)   |   $env:ROBLOX_API_KEY="xxxxx"   (PowerShell)
    python tools/upload/upload_assets.py <file or folder> [more...] --group <groupId>   (or --user <userId>)

Upload under the SAME owner as the experience (user vs group), or animations and sounds won't play live.

Examples:
    python tools/upload/upload_assets.py Express_Anims.rbxmx --group <groupId>
    python tools/upload/upload_assets.py textures sounds Locomotive.fbx --group <groupId>
    python tools/upload/upload_assets.py . --group <groupId> --dry-run     (list what it would upload, upload nothing)

What it does with each file (folders are searched recursively):
    .rbxm / .rbxmx with KeyframeSequences  -> Animation (a combined file is split, one asset per clip)
    other .rbxm / .rbxmx                   -> Model (uploaded as a package)
    .mp3 .ogg .wav .flac                   -> Audio    (counts against the monthly audio upload quota)
    .png .jpg .jpeg .bmp .tga              -> Decal    (textures, posters, UI images)
    .fbx .glb .gltf                        -> Model    (meshes come back as MeshParts inside a model package)
    .mp4 .mov                              -> Video    (only with --video: video uploads cost Robux)

Results go to asset_ids.json in the folder you run it from: {"name": {"type": ..., "id": ..., "file": ...}}.
Reruns skip anything already in it, so a crash or rate limit mid-way is safe. Hand the json to an agent and it
wires the ids into config (never commit the API key; the ids themselves are fine to commit).

API key (create.roblox.com > Open Cloud > API Keys; or the group's Open Cloud page for group assets):
    API system "assets" -> read + write only. Accepted IP: yours. Set an expiry; delete it when done.

Adapted from a friend's upload script (shared with the owner, Dec 2026).
"""
import argparse
import json
import os
import pathlib
import sys
import time
import xml.etree.ElementTree as ET

import requests

API = "https://apis.roblox.com/assets/v1"
KINDS = {
    ".mp3": ("Audio", "audio/mpeg"), ".ogg": ("Audio", "audio/ogg"), ".wav": ("Audio", "audio/wav"),
    ".flac": ("Audio", "audio/flac"),
    ".png": ("Decal", "image/png"), ".jpg": ("Decal", "image/jpeg"), ".jpeg": ("Decal", "image/jpeg"),
    ".bmp": ("Decal", "image/bmp"), ".tga": ("Decal", "image/tga"),
    ".fbx": ("Model", "model/fbx"), ".glb": ("Model", "model/gltf-binary"), ".gltf": ("Model", "model/gltf+json"),
    ".rbxm": ("Model", "model/x-rbxm"), ".rbxmx": ("Model", "model/x-rbxm"),
    ".mp4": ("Video", "video/mp4"), ".mov": ("Video", "video/mov"),
}
SKIP_DIRS = {"split_clips", "__pycache__", ".git"}


def keyframe_sequences(path):
    try:
        root = ET.parse(path).getroot()
    except ET.ParseError:
        return []           # binary .rbxm: treated as a model
    return [i for i in root.iter("Item") if i.get("class") == "KeyframeSequence"]


def split_animations(path, seqs):
    """A .rbxmx holding KeyframeSequences -> split_clips/<Name>.rbxmx (one clip each)."""
    if len(seqs) == 1:
        return [(path.stem, path)]
    out = path.parent / "split_clips"
    out.mkdir(exist_ok=True)
    clips = []
    for n, item in enumerate(seqs):
        name = next((p.text for p in item.find("Properties") if p.get("name") == "Name"), f"Clip_{n}")
        doc = ET.Element("roblox", {"version": "4"})
        doc.append(item)
        f = out / f"{name}.rbxmx"
        ET.ElementTree(doc).write(f, encoding="utf-8", xml_declaration=False)
        clips.append((name, f))
    print(f"split {path.name} into {len(clips)} clips in {out}")
    return clips


def collect(paths, video):
    """-> [(name, file, assetType, contentType)]"""
    files = []
    for p in map(pathlib.Path, paths):
        if p.is_dir():
            files += [f for f in sorted(p.rglob("*")) if f.is_file() and not (SKIP_DIRS & set(f.parts))]
        elif p.is_file():
            files.append(p)
        else:
            print(f"  not found: {p}")
    jobs = []
    for f in files:
        ext = f.suffix.lower()
        if ext not in KINDS or f.name == "asset_ids.json":
            continue
        atype, ctype = KINDS[ext]
        if atype == "Video" and not video:
            print(f"  skip {f.name}: video uploads cost Robux (add --video to include)")
            continue
        if ext in (".rbxm", ".rbxmx"):
            seqs = keyframe_sequences(f) if ext == ".rbxmx" else []
            if seqs:
                jobs += [(name, cf, "Animation", "model/x-rbxm") for name, cf in split_animations(f, seqs)]
                continue
        jobs.append((f.stem, f, atype, ctype))
    return jobs


def upload(key, name, path, atype, ctype, creator, description):
    req = {"assetType": atype, "displayName": name[:50], "description": description,
           "creationContext": {"creator": creator}}
    with open(path, "rb") as fh:
        r = requests.post(f"{API}/assets", headers={"x-api-key": key},
                          files={"request": (None, json.dumps(req)), "fileContent": (path.name, fh, ctype)},
                          timeout=120)
    if r.status_code == 429:
        return "retry", None
    if not r.ok:
        return "error", f"{r.status_code} {r.text[:300]}"
    op = r.json()["path"]                       # operations/{id}: poll until Roblox has processed it
    for _ in range(80):
        time.sleep(1.5)
        g = requests.get(f"{API}/{op}", headers={"x-api-key": key}, timeout=30)
        if g.status_code == 429:
            time.sleep(5)
            continue
        if g.ok and g.json().get("done"):
            body = g.json()
            if "response" in body:
                return "ok", int(body["response"]["assetId"])
            return "error", json.dumps(body.get("error", body))[:300]
    return "error", "timed out waiting for processing (rerun later; it may still appear in your inventory)"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("paths", nargs="+", help="files and/or folders")
    who = ap.add_mutually_exclusive_group(required=True)
    who.add_argument("--group", type=int)
    who.add_argument("--user", type=int)
    ap.add_argument("--video", action="store_true", help="also upload .mp4/.mov (costs Robux)")
    ap.add_argument("--description", default="North Pole Express", help="asset description on Roblox")
    ap.add_argument("--dry-run", action="store_true", help="list what would be uploaded, upload nothing")
    a = ap.parse_args()
    key = os.environ.get("ROBLOX_API_KEY")
    if not key and not a.dry_run:
        sys.exit("set ROBLOX_API_KEY first")
    creator = {"groupId": str(a.group)} if a.group else {"userId": str(a.user)}
    out = pathlib.Path("asset_ids.json")
    ids = json.loads(out.read_text()) if out.exists() else {}
    jobs = collect(a.paths, a.video)
    todo = [j for j in jobs if j[0] not in ids]
    by_type = {}
    for j in todo:
        by_type[j[2]] = by_type.get(j[2], 0) + 1
    print(f"{len(jobs)} assets found, {len(jobs) - len(todo)} already uploaded, to do: {by_type or 'nothing'}")
    if a.dry_run:
        for name, f, atype, _ in todo:
            print(f"  {atype:9} {name}  ({f})")
        return
    fails = 0
    for name, f, atype, ctype in todo:
        for attempt in range(6):
            status, val = upload(key, name, f, atype, ctype, creator, a.description)
            if status != "retry":
                break
            time.sleep(10 * (attempt + 1))      # rate limited: back off
        if status == "ok":
            ids[name] = {"type": atype, "id": val, "file": f.name}
            out.write_text(json.dumps(ids, indent=1))
            print(f"  ok   {atype:9} {name} -> {val}")
        else:
            fails += 1
            print(f"  FAIL {atype:9} {name}: {val}")
        time.sleep(1.0)
    print(f"done: {len(ids)} in {out.resolve()}" + (f" · {fails} failed (rerun to retry)" if fails else ""))


if __name__ == "__main__":
    main()
