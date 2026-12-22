# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""A small software renderer for looking at the game's meshes without Godot.

It draws triangles with vertex colours and normals into an image: a depth buffer, the
game's soft "wrap" sun light with warm fill, sky ambient light, optional sun shadows,
see-through glass, and Godot's rule for which side of a triangle is its front (clockwise
when you look at it). Triangles seen from the back are left out, as in the game, or
painted magenta with show_back=True, which is how a wall that faces the wrong way is found.

It is slow next to a graphics card (seconds per picture) and it is only an approximation
of the game's lighting. It is meant for shapes, proportions, colours and missing faces.
"""
import math

import numpy as np
from PIL import Image


def translate(x, y, z):
    m = np.eye(4)
    m[:3, 3] = [x, y, z]
    return m


def scale(x, y, z):
    return np.diag([x, y, z, 1.0])


def rot_x(deg):
    a = math.radians(deg)
    m = np.eye(4)
    m[1, 1], m[1, 2], m[2, 1], m[2, 2] = math.cos(a), -math.sin(a), math.sin(a), math.cos(a)
    return m


def rot_y(deg):
    a = math.radians(deg)
    m = np.eye(4)
    m[0, 0], m[0, 2], m[2, 0], m[2, 2] = math.cos(a), math.sin(a), -math.sin(a), math.cos(a)
    return m


def rot_z(deg):
    a = math.radians(deg)
    m = np.eye(4)
    m[0, 0], m[0, 1], m[1, 0], m[1, 1] = math.cos(a), -math.sin(a), math.sin(a), math.cos(a)
    return m


def euler_yxz(deg_x, deg_y, deg_z):
    """Godot's default rotation order for Node3D.rotation_degrees: Y, then X, then Z."""
    return rot_y(deg_y) @ rot_x(deg_x) @ rot_z(deg_z)


class Scene:
    def __init__(self):
        self.parts = []     # dicts: v (n,3), n (n,3), c (n,4 linear), i (m,3), flags

    def add(self, verts, norms, cols, idx, xform=None, two_sided=False, alpha=1.0, unshaded=False, emission=0.0):
        v = np.asarray(verts, dtype=np.float64).reshape(-1, 3)
        n = np.asarray(norms, dtype=np.float64).reshape(-1, 3)
        c = np.asarray(cols, dtype=np.float64).reshape(-1, 4)
        i = np.asarray(idx, dtype=np.int64).reshape(-1, 3)
        if xform is not None:
            v = v @ xform[:3, :3].T + xform[:3, 3]
            nm = np.linalg.inv(xform[:3, :3]).T
            n = n @ nm.T
        ln = np.linalg.norm(n, axis=1, keepdims=True)
        n = n / np.maximum(ln, 1e-12)
        self.parts.append({"v": v, "n": n, "c": c, "i": i, "two_sided": two_sided, "alpha": alpha,
                           "unshaded": unshaded, "emission": emission})

    def add_geo(self, g, xform=None, **kw):
        """A mesh builder from scripts/world/geo.gd (run through gd2py)."""
        if len(g.verts) == 0:
            return
        v = [(p.x, p.y, p.z) for p in g.verts]
        n = [(p.x, p.y, p.z) for p in g.norms]
        c = [(q.r, q.g, q.b, q.a) for q in g.cols]
        self.add(v, n, c, list(g.idx), xform, **kw)

    def add_mesh(self, mesh, colour, xform=None, **kw):
        """An ArrayMesh stand-in (gd2py.ArrayMesh) with one colour (sRGB tuple or gd2py.Color)."""
        arr = mesh.surfaces[0]
        v = [(p.x, p.y, p.z) for p in arr[0]]
        n = [(p.x, p.y, p.z) for p in arr[1]]
        lin = colour.srgb_to_linear()
        c = [(lin.r, lin.g, lin.b, lin.a)] * len(v)
        self.add(v, n, c, list(arr[12]), xform, **kw)

    def triangle_count(self):
        return sum(len(p["i"]) for p in self.parts)

    def bounds(self):
        allv = np.concatenate([p["v"] for p in self.parts])
        return allv.min(axis=0), allv.max(axis=0)


def _look_at(eye, target, up=(0.0, 1.0, 0.0)):
    eye = np.asarray(eye, dtype=np.float64)
    f = np.asarray(target, dtype=np.float64) - eye
    f /= np.linalg.norm(f)
    r = np.cross(f, np.asarray(up, dtype=np.float64))
    r /= np.linalg.norm(r)
    u = np.cross(r, f)
    m = np.eye(4)
    m[0, :3], m[1, :3], m[2, :3] = r, u, -f
    m[:3, 3] = -m[:3, :3] @ eye
    return m


def _clip_near(P, A, near):
    """Clips triangles against the plane z = -near (view space). P: (m,3,3), A: (m,3,k) attributes."""
    out_p, out_a = [], []
    inside = P[:, :, 2] < -near
    count = inside.sum(axis=1)
    keep = count == 3
    out_p.append(P[keep])
    out_a.append(A[keep])
    for t in np.nonzero((count > 0) & (count < 3))[0]:
        pts = [(P[t, k], A[t, k], inside[t, k]) for k in range(3)]
        poly = []
        for k in range(3):
            p0, a0, in0 = pts[k]
            p1, a1, in1 = pts[(k + 1) % 3]
            if in0:
                poly.append((p0, a0))
            if in0 != in1:
                w = (-near - p0[2]) / (p1[2] - p0[2])
                poly.append((p0 + (p1 - p0) * w, a0 + (a1 - a0) * w))
        for k in range(1, len(poly) - 1):
            out_p.append(np.array([[poly[0][0], poly[k][0], poly[k + 1][0]]]))
            out_a.append(np.array([[poly[0][1], poly[k][1], poly[k + 1][1]]]))
    return np.concatenate(out_p), np.concatenate(out_a)


def _raster(S, Z, front, W, H, depth, on_pixels, ortho=False):
    """Draws triangles. S: (m,3,2) pixel coordinates, Z: (m,3) view depth (positive, in front).
    With ortho=True depth runs in a straight line across a triangle (a view with no perspective)."""
    inv = 1.0 / Z
    xmin = np.floor(S[:, :, 0].min(axis=1)).astype(int).clip(0, W - 1)
    xmax = np.ceil(S[:, :, 0].max(axis=1)).astype(int).clip(0, W - 1)
    ymin = np.floor(S[:, :, 1].min(axis=1)).astype(int).clip(0, H - 1)
    ymax = np.ceil(S[:, :, 1].max(axis=1)).astype(int).clip(0, H - 1)
    area = (S[:, 1, 0] - S[:, 0, 0]) * (S[:, 2, 1] - S[:, 0, 1]) - (S[:, 2, 0] - S[:, 0, 0]) * (S[:, 1, 1] - S[:, 0, 1])
    off = (S[:, :, 0].max(axis=1) < 0) | (S[:, :, 0].min(axis=1) > W) | (S[:, :, 1].max(axis=1) < 0) | (S[:, :, 1].min(axis=1) > H)
    for t in np.nonzero(front & (np.abs(area) > 1e-9) & ~off)[0]:
        x0, x1, y0, y1 = xmin[t], xmax[t] + 1, ymin[t], ymax[t] + 1
        px = np.arange(x0, x1) + 0.5
        py = (np.arange(y0, y1) + 0.5)[:, None]
        (ax, ay), (bx, by), (cx, cy) = S[t]
        w0 = ((bx - px) * (cy - py) - (cx - px) * (by - py)) / area[t]
        w1 = ((cx - px) * (ay - py) - (ax - px) * (cy - py)) / area[t]
        w2 = 1.0 - w0 - w1
        ok = (w0 >= 0) & (w1 >= 0) & (w2 >= 0)
        if not ok.any():
            continue
        if ortho:
            z = w0 * Z[t, 0] + w1 * Z[t, 1] + w2 * Z[t, 2]
            b0, b1 = w0, w1
        else:
            iz = w0 * inv[t, 0] + w1 * inv[t, 1] + w2 * inv[t, 2]
            z = 1.0 / np.maximum(iz, 1e-12)
            b0 = w0 * inv[t, 0] * z
            b1 = w1 * inv[t, 1] * z
        sub = depth[y0:y1, x0:x1]
        ok &= z < sub
        if not ok.any():
            continue
        sub[ok] = z[ok]
        on_pixels(t, slice(y0, y1), slice(x0, x1), ok, b0, b1)


def _gather(scene, pick):
    P, N, C, flags = [], [], [], []
    for k, part in enumerate(scene.parts):
        if not pick(part):
            continue
        i = part["i"]
        P.append(part["v"][i])
        N.append(part["n"][i])
        C.append(part["c"][i])
        flags.append(np.full(len(i), k))
    if not P:
        return None
    return np.concatenate(P), np.concatenate(N), np.concatenate(C), np.concatenate(flags)


def _shadow_map(scene, sun, size=1536):
    """Depth of the scene seen from the sun (orthographic)."""
    g = _gather(scene, lambda p: p["alpha"] >= 0.99)
    if g is None:
        return None
    P = g[0]
    lo, hi = scene.bounds()
    centre = (lo + hi) * 0.5
    radius = np.linalg.norm(hi - lo) * 0.5 + 1.0
    view = _look_at(centre + sun * radius * 2.0, centre, (0.0, 1.0, 0.0) if abs(sun[1]) < 0.99 else (1.0, 0.0, 0.0))
    V = P @ view[:3, :3].T + view[:3, 3]
    S = np.empty(V.shape[:2] + (2,))
    S[:, :, 0] = (V[:, :, 0] / radius * 0.5 + 0.5) * size
    S[:, :, 1] = (0.5 - V[:, :, 1] / radius * 0.5) * size
    depth = np.full((size, size), np.inf)
    _raster(S, -V[:, :, 2], np.ones(len(P), dtype=bool), size, size, depth, lambda *a: None, ortho=True)
    return {"view": view, "radius": radius, "size": size, "depth": depth}


def render(scene, eye, target, fov=60.0, width=960, height=600, sun=(0.45, 0.72, 0.52), shadows=True,
           show_back=False, sky=True, ss=2, sun_energy=1.25, ambient=0.95, near=0.2):
    """Returns a PIL image. `sun` points from the ground towards the sun."""
    W, H = width * ss, height * ss
    sun = np.asarray(sun, dtype=np.float64)
    sun /= np.linalg.norm(sun)
    view = _look_at(eye, target)
    eye = np.asarray(eye, dtype=np.float64)
    tan = math.tan(math.radians(fov) * 0.5)
    aspect = W / H

    def project(P):
        V = P @ view[:3, :3].T + view[:3, 3]
        return V

    def to_screen(V):
        S = np.empty(V.shape[:2] + (2,))
        S[:, :, 0] = (V[:, :, 0] / (-V[:, :, 2] * tan * aspect) * 0.5 + 0.5) * W
        S[:, :, 1] = (0.5 - V[:, :, 1] / (-V[:, :, 2] * tan) * 0.5) * H
        return S

    depth = np.full((H, W), np.inf)
    col = np.zeros((H, W, 3))
    nrm = np.zeros((H, W, 3))
    pos = np.zeros((H, W, 3))
    kind = np.zeros((H, W), dtype=np.int8)       # 0 sky, 1 lit surface, 2 unshaded, 3 back face
    emit = np.zeros((H, W))

    def draw(pick, transparent):
        g = _gather(scene, pick)
        if g is None:
            return None
        P, N, C, part_of = g
        V = project(P)
        A = np.concatenate([P, N, C, part_of[:, None, None].repeat(3, axis=1).astype(np.float64)], axis=2)
        V, A = _clip_near(V, A, near)
        if len(V) == 0:
            return None
        S = to_screen(V)
        Z = -V[:, :, 2]
        # Godot shows the side on which the corners run clockwise. In pixel coordinates (y down)
        # that is a positive signed area.
        area = (S[:, 1, 0] - S[:, 0, 0]) * (S[:, 2, 1] - S[:, 0, 1]) - (S[:, 2, 0] - S[:, 0, 0]) * (S[:, 1, 1] - S[:, 0, 1])
        part_idx = A[:, 0, 10].astype(int)
        two = np.array([scene.parts[k]["two_sided"] for k in range(len(scene.parts))])[part_idx]
        is_front = area > 0
        visible = is_front | two | show_back
        Z = np.where((is_front | two)[:, None], Z, Z * 1.004)   # a back face never hides the front of the same wall
        return S, Z, A, visible, is_front | two, part_idx

    opaque = draw(lambda p: p["alpha"] >= 0.99, False)
    if opaque is not None:
        S, Z, A, visible, good, part_idx = opaque
        unshaded = np.array([p["unshaded"] for p in scene.parts])
        emission = np.array([p["emission"] for p in scene.parts])

        def write(t, ys, xs, ok, b0, b1):
            b2 = 1.0 - b0 - b1
            a = A[t]
            for buf, lo in ((pos, 0), (nrm, 3), (col, 6)):
                val = b0[..., None] * a[0, lo:lo + 3] + b1[..., None] * a[1, lo:lo + 3] + b2[..., None] * a[2, lo:lo + 3]
                buf[ys, xs][ok] = val[ok]
            k = part_idx[t]
            kind[ys, xs][ok] = 3 if not good[t] else (2 if unshaded[k] else 1)
            emit[ys, xs][ok] = emission[k]

        _raster(S, Z, visible, W, H, depth, write)

    # Light
    n = nrm / np.maximum(np.linalg.norm(nrm, axis=2, keepdims=True), 1e-9)
    to_eye = eye - pos
    to_eye /= np.maximum(np.linalg.norm(to_eye, axis=2, keepdims=True), 1e-9)
    facing = (n * to_eye).sum(axis=2, keepdims=True)
    n = np.where(facing < 0, -n, n)             # two-sided surfaces are lit on the side you see
    ndl = (n * sun).sum(axis=2)
    wrap = np.clip((ndl + 0.4) / 1.4, 0.0, 1.0)
    lit = wrap * wrap * (3.0 - 2.0 * wrap)
    if shadows:
        sm = _shadow_map(scene, sun)
        if sm is not None:
            L = pos @ sm["view"][:3, :3].T + sm["view"][:3, 3]
            u = ((L[:, :, 0] / sm["radius"] * 0.5 + 0.5) * sm["size"]).astype(int).clip(0, sm["size"] - 1)
            v = ((0.5 - L[:, :, 1] / sm["radius"] * 0.5) * sm["size"]).astype(int).clip(0, sm["size"] - 1)
            occl = np.zeros((H, W))
            taps = ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1))
            for du, dv in taps:
                d = sm["depth"][(v + dv).clip(0, sm["size"] - 1), (u + du).clip(0, sm["size"] - 1)]
                occl += (d < -L[:, :, 2] - 0.2 - 0.6 * (1.0 - np.clip(ndl, 0.0, 1.0))).astype(float)
            lit = lit * (1.0 - occl / len(taps))
    sun_col = np.array([1.0, 0.86, 0.68]) * sun_energy          # #FFEFD6, linear
    sky_up = np.array([0.42, 0.58, 0.86])
    ground = np.array([0.42, 0.44, 0.36])
    amb = (ground + (sky_up - ground) * (n[:, :, 1:2] * 0.5 + 0.5)) * ambient
    fill = np.array([0.98, 0.9, 0.8]) * 0.2 * (1.0 - lit)[..., None]
    light = amb + (lit[..., None] + fill) * sun_col
    shaded = col * light
    out = np.where((kind == 1)[..., None], shaded, col)
    out = out + (col * emit[..., None])
    out = np.where((kind == 3)[..., None], np.array([1.0, 0.0, 1.0]), out)
    if sky:
        yy = np.linspace(1.0, 0.0, H)[:, None]
        top = np.array([0.2, 0.48, 0.81])
        hor = np.array([0.85, 0.9, 0.84])
        sky_img = hor + (top - hor) * (yy ** 0.9)[..., None] * np.ones((1, W, 1))
    else:
        sky_img = np.full((H, W, 3), 0.75)
    out = np.where((kind == 0)[..., None], sky_img, out)

    # Glass and other see-through parts: the nearest one at each pixel, blended over the picture
    glass = draw(lambda p: p["alpha"] < 0.99, True)
    if glass is not None:
        S, Z, A, visible, good, part_idx = glass
        gdepth = depth.copy()
        gcol = np.zeros((H, W, 3))
        galpha = np.zeros((H, W))
        alphas = np.array([p["alpha"] for p in scene.parts])

        def write_glass(t, ys, xs, ok, b0, b1):
            b2 = 1.0 - b0 - b1
            a = A[t]
            val = b0[..., None] * a[0, 6:9] + b1[..., None] * a[1, 6:9] + b2[..., None] * a[2, 6:9]
            gcol[ys, xs][ok] = val[ok]
            galpha[ys, xs][ok] = alphas[part_idx[t]]

        _raster(S, Z, visible, W, H, gdepth, write_glass)
        tint = gcol * (amb.mean() + 0.6) + np.array([0.5, 0.62, 0.8]) * 0.35     # glass picks up the sky
        out = out * (1.0 - galpha[..., None]) + tint * galpha[..., None]

    # Filmic-like tone curve, then sRGB
    x = np.maximum(out * 0.62, 0.0)
    mapped = (x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14)
    mapped = np.clip(mapped, 0.0, 1.0)
    srgb = np.where(mapped <= 0.0031308, mapped * 12.92, 1.055 * np.power(mapped, 1.0 / 2.4) - 0.055)
    img = Image.fromarray((np.clip(srgb, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8), "RGB")
    if ss > 1:
        img = img.resize((width, height), Image.LANCZOS)
    return img
