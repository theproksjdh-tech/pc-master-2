#!/root/bvenv/bin/python
"""Fit check: imports a build's GLBs and reports every place where two nodes intersect.

    /root/bvenv/bin/python check_fit.py <parts dir> name1 name2 ...
Prints, per pair of nodes from different parts, the number of intersecting triangle pairs and the
bounding box (second node's faces) in case coordinates (x rear, y up, z camera)."""
import os
import sys

import bpy
import bmesh
from mathutils.bvhtree import BVHTree

parts_dir, names = sys.argv[1], sys.argv[2:]
bpy.ops.wm.read_factory_settings(use_empty=True)
groups = []
for n in names:
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(parts_dir, n + ".glb"))
    objs = [o for o in set(bpy.data.objects) - before if o.type == "MESH"]
    bpy.context.view_layer.update()
    for o in objs:
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bm.transform(o.matrix_world)
        bmesh.ops.triangulate(bm, faces=list(bm.faces))
        bm.faces.ensure_lookup_table()
        tree = BVHTree.FromBMesh(bm, epsilon=0.0)
        cent = [f.calc_center_median() for f in bm.faces]
        groups.append((n, o.name.split(".")[0], tree, cent))
        bm.free()
for i, (pa, na, ta, ca) in enumerate(groups):
    for pb, nb, tb, cb in groups[i + 1:]:
        if pa == pb and (na == nb or {na, nb} == {"body", "SEAL"}):
            continue
        hits = ta.overlap(tb)
        if not hits:
            continue
        # centroids of the second part's faces (big faces of boards/panels would mislead)
        pts = [cb[h[1]] for h in hits]
        xs = [p.x for p in pts]
        ys = [p.z for p in pts]
        zs = [-p.y for p in pts]
        print("OVERLAP %-22s %-8s x %-22s %-8s n=%-5d x[%.3f %.3f] y[%.3f %.3f] z[%.3f %.3f]" % (
            pa, na, pb, nb, len(hits), min(xs), max(xs), min(ys), max(ys), min(zs), max(zs)))
