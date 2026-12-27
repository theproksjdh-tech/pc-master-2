"""Studio lighting, camera framing and Cycles CPU rendering for the PC Master props."""
import math
import os

import bpy
from mathutils import Vector

from blib import rad


def setup(scene, size=768, samples=40):
    scene.render.engine = "CYCLES"
    c = scene.cycles
    c.device = "CPU"
    c.samples = samples
    c.use_adaptive_sampling = True
    c.adaptive_threshold = 0.02
    c.use_denoising = True
    try:
        c.denoiser = "OPENIMAGEDENOISE"
    except TypeError:
        pass
    c.max_bounces = 6
    c.transparent_max_bounces = 8
    r = scene.render
    r.resolution_x = r.resolution_y = size
    r.film_transparent = True
    r.image_settings.file_format = "PNG"
    r.image_settings.color_mode = "RGBA"
    # "Standard" matches Godot's linear tonemapper far better than AgX (which washes the colours out)
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0.0
    r.threads_mode = "AUTO"
    r.use_persistent_data = True


def world(scene):
    """Soft studio sky: bright above, darker below, so metals have something to reflect."""
    w = bpy.data.worlds.new("studio")
    scene.world = w
    w.use_nodes = True
    nt = w.node_tree
    nt.nodes.clear()
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs["From Min"].default_value = -1.0
    mr.inputs["From Max"].default_value = 1.0
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    els = ramp.color_ramp.elements
    els[0].position = 0.0
    els[0].color = (0.16, 0.19, 0.26, 1)
    els[1].position = 1.0
    els[1].color = (1.0, 1.0, 1.0, 1)
    mid = ramp.color_ramp.elements.new(0.52)
    mid.color = (0.55, 0.62, 0.78, 1)
    hi = ramp.color_ramp.elements.new(0.72)
    hi.color = (0.82, 0.86, 0.95, 1)
    bg = nt.nodes.new("ShaderNodeBackground")
    bg.inputs["Strength"].default_value = 0.72
    out = nt.nodes.new("ShaderNodeOutputWorld")
    nt.links.new(tc.outputs["Generated"], sep.inputs[0])
    nt.links.new(sep.outputs["Z"], mr.inputs["Value"])
    nt.links.new(mr.outputs["Result"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bg.inputs["Color"])
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])


def sun(scene, name, direction, energy, angle=20.0, color=(1, 1, 1)):
    """A sun shining from `direction` (towards the origin)."""
    d = bpy.data.lights.new(name, "SUN")
    d.energy = energy
    d.angle = rad(angle)
    d.color = color
    o = bpy.data.objects.new(name, d)
    scene.collection.objects.link(o)
    o.rotation_euler = Vector(direction).normalized().to_track_quat("Z", "Y").to_euler()
    return o


def lights(scene):
    sun(scene, "key", (-0.55, -0.75, 0.95), 2.4, 28, (1.0, 0.95, 0.88))
    sun(scene, "fill", (0.95, -0.35, 0.35), 0.55, 40, (0.85, 0.9, 1.0))
    sun(scene, "rim", (0.35, 0.85, 0.6), 2.0, 16, (0.82, 0.88, 1.0))


def view_dir(az, el):
    """Unit vector from the target towards the camera. az: from the front (-Y) towards +X."""
    a, e = rad(az), rad(el)
    return Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e)))


def frame(scene, points, az=35.0, el=28.0, lens=75.0, fill=0.86):
    """Creates a camera looking at the points from (az, el) with the points filling `fill` of the frame."""
    cam = bpy.data.cameras.new("cam")
    cam.lens = lens
    cam.sensor_width = 36.0
    cam.clip_start = 0.005
    cam.clip_end = 100.0
    ob = bpy.data.objects.new("cam", cam)
    scene.collection.objects.link(ob)
    scene.camera = ob
    d = view_dir(az, el)
    f = -d
    right = f.cross(Vector((0, 0, 1))).normalized()
    up = right.cross(f).normalized()
    lo = Vector(map(min, *points))
    hi = Vector(map(max, *points))
    target = (lo + hi) * 0.5
    t = (cam.sensor_width * 0.5) / cam.lens  # tan of half the field of view
    dist = 1.0
    for _ in range(4):
        dist = 0.0
        for p in points:
            q = p - target
            depth = q.dot(f)
            dist = max(dist, abs(q.dot(right)) / (t * fill) - depth, abs(q.dot(up)) / (t * fill) - depth)
        xs, ys = [], []
        for p in points:
            q = p - target
            z = dist + q.dot(f)
            xs.append(q.dot(right) / z / t)
            ys.append(q.dot(up) / z / t)
        # recentre the projected bounding box
        cx = (min(xs) + max(xs)) * 0.5
        cy = (min(ys) + max(ys)) * 0.5
        target = target + right * (cx * t * dist) + up * (cy * t * dist)
    ob.location = target + d * dist
    ob.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    return ob


def world_points(objs, limit=6000):
    pts = []
    for o in objs:
        vs = o.data.vertices
        step = max(1, len(vs) // limit)
        mw = o.matrix_world
        pts += [mw @ vs[i].co for i in range(0, len(vs), step)]
    return pts


def render(scene, path):
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def ground_shadow(scene, cam, objs, size):
    """A soft contact shadow as an L mask in image pixels, built from the mesh projected onto the floor.

    Cycles' shadow catcher also catches the whole sky's occlusion and spreads a huge grey wash, so the
    shadow is made here instead: a tight contact part plus a wide faint part, both fading with height.
    """
    from bpy_extras.object_utils import world_to_camera_view
    from PIL import Image, ImageChops, ImageDraw, ImageFilter

    tris = []
    top = 1e-6
    for o in objs:
        me = o.data
        me.calc_loop_triangles()
        mw = o.matrix_world
        co = [mw @ v.co for v in me.vertices]
        for t in me.loop_triangles:
            a, b, c = (co[i] for i in t.vertices)
            tris.append((a, b, c))
            top = max(top, a.z, b.z, c.z)
    lo = [1e9, 1e9]
    hi = [-1e9, -1e9]
    for tri in tris:
        for p in tri:
            for i in (0, 1):
                lo[i] = min(lo[i], p[i])
                hi[i] = max(hi[i], p[i])
    reach = max(hi[0] - lo[0], hi[1] - lo[1]) * 0.55 + 0.001
    wide = Image.new("L", (size, size), 0)
    tight = Image.new("L", (size, size), 0)
    dw = ImageDraw.Draw(wide)
    dt = ImageDraw.Draw(tight)
    tris.sort(key=lambda t: -(t[0].z + t[1].z + t[2].z))
    for tri in tris:
        z = (tri[0].z + tri[1].z + tri[2].z) / 3.0
        s = max(0.0, 1.0 - z / reach)
        if s <= 0.0:
            continue
        pts = []
        for p in tri:
            q = world_to_camera_view(scene, cam, Vector((p.x, p.y, 0.0)))
            pts.append((q.x * size, (1.0 - q.y) * size))
        dw.polygon(pts, fill=int(255 * s ** 1.2))
        if z < reach * 0.16:
            dt.polygon(pts, fill=int(255 * (1.0 - z / (reach * 0.16))))
    tight = tight.filter(ImageFilter.GaussianBlur(size * 0.006))
    wide = wide.filter(ImageFilter.GaussianBlur(size * 0.028))
    return ImageChops.add(tight.point(lambda v: int(v * 0.30)), wide.point(lambda v: int(v * 0.30)))


def footprint_shadow(objs, path, res=160, pad=1.25):
    """Top-down contact shadow texture for the Godot viewer: white RGB, shadow in the alpha.

    The image covers a square of side 2 * pad * r centred on the model's axis, where r is the largest
    horizontal distance of a vertex from the axis (the viewer computes the same r from the GLB).
    Image columns follow +X, rows follow Godot's +Z (Blender -Y).
    """
    from PIL import Image, ImageChops, ImageDraw, ImageFilter

    tris = []
    r = 1e-6
    top = 1e-6
    for o in objs:
        me = o.data
        me.calc_loop_triangles()
        mw = o.matrix_world
        co = [mw @ v.co for v in me.vertices]
        for v in co:
            r = max(r, math.hypot(v.x, v.y))
            top = max(top, v.z)
        for t in me.loop_triangles:
            tris.append(tuple(co[i] for i in t.vertices))
    side = 2.0 * pad * r
    ss = res * 2
    wide = Image.new("L", (ss, ss), 0)
    tight = Image.new("L", (ss, ss), 0)
    dw = ImageDraw.Draw(wide)
    dt = ImageDraw.Draw(tight)
    reach = r * 0.9
    tris.sort(key=lambda t: -(t[0].z + t[1].z + t[2].z))
    for tri in tris:
        z = (tri[0].z + tri[1].z + tri[2].z) / 3.0
        s = max(0.0, 1.0 - z / reach)
        if s <= 0.0:
            continue
        pts = [((p.x / side + 0.5) * ss, (0.5 - p.y / side) * ss) for p in tri]
        dw.polygon(pts, fill=int(255 * s ** 1.2))
        if z < reach * 0.14:
            dt.polygon(pts, fill=int(255 * (1.0 - z / (reach * 0.14))))
    tight = tight.filter(ImageFilter.GaussianBlur(ss * 0.012))
    wide = wide.filter(ImageFilter.GaussianBlur(ss * 0.045))
    mask = ImageChops.add(tight.point(lambda v: int(v * 0.42)), wide.point(lambda v: int(v * 0.42)))
    mask = mask.resize((res, res), Image.LANCZOS)
    out = Image.new("RGBA", (res, res), (255, 255, 255, 0))
    out.putalpha(mask)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    out.save(path, optimize=True)
