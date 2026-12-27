#!/root/bvenv/bin/python
"""Builds the PC Master props: GLB, previews, thumbnails, contact sheet and content/models.json.

    /root/bvenv/bin/python models/build.py                      every prop in catalog.py
    /root/bvenv/bin/python models/build.py hotair multimeter    only these
    options: --lab DIR      lab project to write into (default: ../lab next to this folder)
             --out DIR      where previews and the sheet go (default: models/renders)
             --no-render    only export GLB
             --samples N    Cycles samples (default 40)   --size N   render size (default 768)
             --turn         also render a 4-view turnaround of each prop (for checking silhouettes)
             --json         only rewrite content/models.json
"""
import argparse
import importlib
import json
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import blib  # noqa: E402  (bpy is imported inside, before anything else touches it)
import catalog  # noqa: E402
import compose  # noqa: E402
import render  # noqa: E402


def bpy_update():
    import bpy
    bpy.context.view_layer.update()


def build(mid):
    mod = importlib.import_module("items." + mid)
    k = blib.Kit(mid, seed=sum(map(ord, mid)))
    mod.build(k)
    k.finish()
    k.ground()
    return mod, k


def render_one(mod, k, mid, args, az=None, el=None, out=None, size=None, samples=None):
    scene = k.scene
    render.setup(scene, size or args.size, samples or args.samples)
    render.world(scene)
    render.lights(scene)
    objs = k.mesh_objects()
    view = dict(az=35.0, el=28.0, fill=0.84)
    view.update(getattr(mod, "VIEW", {}))
    if az is not None:
        view["az"] = az
    if el is not None:
        view["el"] = el
    points = render.world_points(objs)
    cam = render.frame(scene, points, view["az"], view["el"], view.get("lens", 75.0), view["fill"])
    bpy_update()
    render.render(scene, out)
    return render.ground_shadow(scene, cam, objs, size or args.size)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("ids", nargs="*")
    ap.add_argument("--lab", default=os.path.join(HERE, "..", "lab"))
    ap.add_argument("--out", default=os.path.join(HERE, "renders"))
    ap.add_argument("--no-render", action="store_true")
    ap.add_argument("--samples", type=int, default=40)
    ap.add_argument("--size", type=int, default=768)
    ap.add_argument("--turn", action="store_true")
    ap.add_argument("--json", action="store_true")
    args = ap.parse_args()
    args.lab = os.path.abspath(args.lab)
    args.out = os.path.abspath(args.out)

    if args.json:
        catalog.write_json(os.path.join(args.lab, "content", "models.json"), stats_path=os.path.join(args.out, "stats.json"))
        return

    ids = args.ids or [m["id"] for m in catalog.MODELS]
    stats_path = os.path.join(args.out, "stats.json")
    stats = {}
    if os.path.exists(stats_path):
        stats = json.load(open(stats_path, encoding="utf-8"))
    os.makedirs(os.path.join(args.out, "rgba"), exist_ok=True)

    for mid in ids:
        t0 = time.time()
        mod, k = build(mid)
        glb = os.path.join(args.lab, "models", mid + ".glb")
        k.export(glb)
        lo, hi = k.bounds()
        info = {"tris": k.tris(), "bytes": os.path.getsize(glb),
                "size_m": [round(float(v), 3) for v in (hi - lo)],
                "surfaces": sum(len(o.data.materials) for o in k.mesh_objects()),
                "nodes": len(k.mesh_objects())}
        view = dict(az=35.0, el=28.0)
        view.update(getattr(mod, "VIEW", {}))
        info["view"] = [view["az"], view["el"]]
        stats[mid] = info
        render.footprint_shadow(k.mesh_objects(), os.path.join(args.lab, "models", "shadows", mid + ".png"))
        print("BUILT %-16s tris=%-6d %6.0f KB  surfaces=%-2d size=%s  %.1fs" % (
            mid, info["tris"], info["bytes"] / 1024, info["surfaces"], info["size_m"], time.time() - t0))
        if not args.no_render:
            rgba = os.path.join(args.out, "rgba", mid + ".png")
            shadow = render_one(mod, k, mid, args, out=rgba)
            compose.preview(rgba, os.path.join(args.out, mid + ".png"), shadow=shadow)
            compose.thumb(rgba, os.path.join(args.lab, "models", "thumbs", mid + ".png"), shadow=shadow)
            print("      rendered in %.1fs" % (time.time() - t0))
        if args.turn:
            views = [(0, 8), (90, 8), (0, 88), (-140, 30)]
            tiles = []
            for i, (az, el) in enumerate(views):
                mod, k = build(mid)
                p = os.path.join(args.out, "turn", "%s_%d.png" % (mid, i))
                os.makedirs(os.path.dirname(p), exist_ok=True)
                sh = render_one(mod, k, mid, args, az=az, el=el, out=p, size=384, samples=12)
                compose.preview(p, p, size=384, shadow=sh)
                tiles.append((p, "%d / %d" % (az, el)))
            compose.contact_sheet(tiles, os.path.join(args.out, "turn", mid + ".png"), cols=4, tile=384)
        with open(stats_path, "w", encoding="utf-8") as f:
            json.dump(stats, f, indent=1, sort_keys=True)

    done = [(os.path.join(args.out, m["id"] + ".png"), m["name"][0]) for m in catalog.MODELS
            if os.path.exists(os.path.join(args.out, m["id"] + ".png"))]
    if done and not args.no_render:
        compose.contact_sheet(done, os.path.join(args.out, "contact_sheet.png"), cols=5, tile=384,
                              title="PC Master: 3D-модели мастерской (%d)" % len(done))
    catalog.write_json(os.path.join(args.lab, "content", "models.json"), stats_path=stats_path)


if __name__ == "__main__":
    main()
