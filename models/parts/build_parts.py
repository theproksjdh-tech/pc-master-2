#!/root/bvenv/bin/python
"""Builds the PC part models: GLB (game/models/parts), thumbnails (game/art/thumbs), contact sheets.

    /root/bvenv/bin/python build_parts.py                      everything
    /root/bvenv/bin/python build_parts.py cpu_ gpu_2_nv        names or name prefixes
    options: --game DIR   game project to write into (default: ../../game)
             --thumbs     also render thumbnails          --sheet   only rebuild the contact sheet
             --samples N  Cycles samples (default 24)     --size N  render size (default 384)
"""
import argparse
import json
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.dirname(HERE))

import pk  # noqa: E402  (imports bpy first)
import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import case  # noqa: E402
import compose  # noqa: E402
import cooler  # noqa: E402
import cpu  # noqa: E402
import drive  # noqa: E402
import gfx  # noqa: E402  (not "gpu": that is a Blender module)
import mb  # noqa: E402
import psu  # noqa: E402
import ram  # noqa: E402
import render  # noqa: E402

MODULES = (case, mb, cpu, cooler, ram, gfx, drive, psu)


def registry():
    out = {}
    for m in MODULES:
        for name, params in m.VARIANTS.items():
            out[name] = (m, params)
    return out


def stats_of(k, path):
    objs = k.mesh_objects()
    lo, hi = k.bounds()
    return {"tris": k.tris(), "bytes": os.path.getsize(path), "nodes": sorted(o.name for o in objs),
            "surfaces": sum(len(o.data.materials) for o in objs),
            "lo": [round(float(lo.x), 4), round(float(lo.z), 4), round(float(-hi.y), 4)],
            "hi": [round(float(hi.x), 4), round(float(hi.z), 4), round(float(-lo.y), 4)]}


def wrapper(game, name):
    """A scene around a case GLB with the side panel open: the game closes it through
    PartModels.apply_state (a GLB cannot carry a hidden node)."""
    text = ("[gd_scene load_steps=2 format=3]\n\n"
            "[ext_resource type=\"PackedScene\" path=\"res://models/parts/%s.glb\" id=\"1_glb\"]\n\n"
            "[node name=\"%s\" instance=ExtResource(\"1_glb\")]\n\n"
            "[node name=\"panel\" parent=\".\"]\nvisible = false\n") % (name, name)
    with open(os.path.join(game, "models", "parts", name + ".tscn"), "w") as f:
        f.write(text)


def display_pose(name):
    """(rotation in Blender space, camera azimuth, elevation) of the product shot."""
    rx = lambda a: Matrix.Rotation(pk.rad(a), 4, "X")
    if name.startswith("cpu_"):
        return rx(-90), 22, 42
    if name.startswith("cool_aio"):
        return Matrix.Identity(4), 24, -36
    if name.startswith("cool_"):
        return rx(-90), 32, 30
    if name.startswith("ram_"):
        return Matrix(((0, 0, 1, 0), (-1, 0, 0, 0), (0, -1, 0, 0), (0, 0, 0, 1))), 24, 22
    if name.startswith("gpu_"):
        return rx(-90), 20, 20
    if name.startswith("psu_"):
        return rx(-90), -30, 42
    if name.startswith("sto_nvme"):
        return rx(-90), 16, 46
    if name.startswith("sto_ssd"):
        return Matrix.Identity(4), 24, 52
    if name.startswith("sto_"):
        return Matrix.Identity(4), 28, 40
    if name.startswith("mb_"):
        return Matrix.Identity(4), 20, 12
    return Matrix.Identity(4), -34, 14


def thumbnail(k, name, path, size, samples):
    """Product shot of the built model (called after export; moves the objects)."""
    scene = k.scene
    rot, az, el = display_pose(name)
    bpy.context.view_layer.update()
    tops = [o for o in scene.objects if o.parent is None and o.type == "MESH"]
    for o in tops:
        o.matrix_world = rot @ o.matrix_world
    bpy.context.view_layer.update()
    objs = k.mesh_objects()
    lo, _ = k.bounds()
    for o in tops:
        o.matrix_world = Matrix.Translation((0, 0, -lo.z)) @ o.matrix_world
    bpy.context.view_layer.update()
    render.setup(scene, size, samples)
    render.world(scene)
    render.lights(scene)
    pts = render.world_points(objs)
    cam = render.frame(scene, pts, az, el, 85.0, 0.9)
    bpy.context.view_layer.update()
    tmp = os.path.join(HERE, "renders", "rgba", name + ".png")
    render.render(scene, tmp)
    shadow = render.ground_shadow(scene, cam, [o for o in objs], size) if el > 0 else None
    compose.thumb(tmp, path, size=256, margin=0.03, shadow=shadow)


def sheet(game, names, out, title, cols=6, tile=256):
    items = []
    for n in names:
        p = os.path.join(game, "art", "thumbs", n + ".png")
        if not os.path.exists(p):
            continue
        prev = os.path.join(HERE, "renders", "prev", n + ".png")
        compose.preview(p, prev, size=tile)
        items.append((prev, n))
    if items:
        compose.contact_sheet(items, out, cols=cols, tile=tile, title=title)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("ids", nargs="*")
    ap.add_argument("--game", default=os.path.join(HERE, "..", "..", "game"))
    ap.add_argument("--thumbs", action="store_true")
    ap.add_argument("--sheet", action="store_true")
    ap.add_argument("--samples", type=int, default=24)
    ap.add_argument("--size", type=int, default=384)
    args = ap.parse_args()
    game = os.path.abspath(args.game)
    reg = registry()
    if args.ids:
        names = [n for n in reg if any(n == i or (i.endswith("_") and n.startswith(i)) for i in args.ids)]
    else:
        names = list(reg)
    os.makedirs(os.path.join(HERE, "renders", "rgba"), exist_ok=True)
    stats_path = os.path.join(HERE, "renders", "stats.json")
    stats = json.load(open(stats_path)) if os.path.exists(stats_path) else {}
    if not args.sheet:
        for name in names:
            t0 = time.time()
            mod, params = reg[name]
            k = pk.PK(name, seed=sum(map(ord, name)))
            mod.build(k, params)
            k.finish()
            glb = os.path.join(game, "models", "parts", name + ".glb")
            k.export(glb)
            if mod is case:
                wrapper(game, name)
            st = stats_of(k, glb)
            stats[name] = st
            if args.thumbs:
                thumbnail(k, name, os.path.join(game, "art", "thumbs", name + ".png"), args.size,
                          args.samples)
            print("BUILT %-24s tris=%-6d %5.0f KB surf=%-3d %.1fs" % (
                name, st["tris"], st["bytes"] / 1024, st["surfaces"], time.time() - t0), flush=True)
            with open(stats_path, "w") as f:
                json.dump(stats, f, indent=1, sort_keys=True)
    if args.sheet:
        sheet(game, list(reg), os.path.join(HERE, "renders", "contact_sheet.png"),
              "PC Master 2: комплектующие (%d)" % len(reg))


if __name__ == "__main__":
    main()
