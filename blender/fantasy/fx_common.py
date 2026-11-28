"""
fx_common.py : boîte à outils des assets "fantasy" de Jump Simulator
(auras, boss, animations). Importé par les autres scripts du dossier.

Conventions
-----------
* 1 unité Blender = 1 stud Roblox. Z vers le haut.
* Les créatures regardent vers +Y dans Blender : après l'export FBX
  (-Z devant, Y en haut) elles regardent vers l'avant dans Roblox.
* Les couleurs sont peintes sur les sommets (attribut "Col"). Roblox lit
  les couleurs de sommet d'une MeshPart : pas besoin de texture.
* Un boss est découpé en pièces rigides, une par os et par matériau.
  Les os ont tous une orientation neutre : une rotation d'os s'écrit
  directement dans les axes du monde (X = droite, Y = avant, Z = haut).
* Chaque forme ajoutée enregistre aussi une forme simple ("proxy" :
  boule, cylindre ou bloc). Le jeu s'en sert pour construire le boss en
  Parts quand les .fbx ne sont pas encore importés dans Studio.

Les animations sont décrites par une fonction pose(t) et écrites à la
fois dans Blender (clés sur les os, visibles dans le .blend et le .fbx
animé) et dans un module Luau que le jeu rejoue tel quel.
"""

import math
import os
import random

import bpy  # en premier : bmesh dépend de bpy
import bmesh  # noqa: E402
from mathutils import Euler, Matrix, Quaternion, Vector, noise  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
EXPORT_DIR = os.path.join(REPO, "blender", "export", "fantasy")
BLEND_DIR = os.path.join(REPO, "blender", "blend")
PREVIEW_DIR = os.path.join(REPO, "blender", "previews")
LUAU_DIR = os.path.join(REPO, "src", "ReplicatedStorage", "Shared", "Fantasy")

FBX_SCALE = 0.01  # convention du projet pour Roblox
FPS = 30  # images par seconde dans Blender
SAMPLE_FPS = 10  # échantillons par seconde dans le module Luau

for _d in (EXPORT_DIR, BLEND_DIR, PREVIEW_DIR, LUAU_DIR):
    os.makedirs(_d, exist_ok=True)


# ---------------------------------------------------------------------
# Petits outils mathématiques
# ---------------------------------------------------------------------

def V(*a):
    return Vector(a[0]) if len(a) == 1 else Vector(a)


def clamp(x, a=0.0, b=1.0):
    return max(a, min(b, x))


def lerp(a, b, t):
    return a + (b - a) * t


def smooth(t):
    t = clamp(t)
    return t * t * (3 - 2 * t)


def mix(c1, c2, t):
    """Mélange deux couleurs (r, g, b) 0-255."""
    t = clamp(t)
    return (lerp(c1[0], c2[0], t), lerp(c1[1], c2[1], t), lerp(c1[2], c2[2], t))


def shade(c, k):
    return (clamp(c[0] * k, 0, 255), clamp(c[1] * k, 0, 255), clamp(c[2] * k, 0, 255))


def rot(rx=0, ry=0, rz=0):
    """Matrice de rotation à partir d'angles en degrés (ordre XYZ)."""
    return Euler((math.radians(rx), math.radians(ry), math.radians(rz)), "XYZ").to_matrix()


def look_rot(direction, up=(0, 0, 1)):
    """Matrice dont l'axe Z local pointe vers `direction`."""
    z = Vector(direction).normalized()
    u = Vector(up)
    if abs(z.dot(u)) > 0.98:
        u = Vector((1, 0, 0))
    x = u.cross(z).normalized()
    y = z.cross(x)
    return Matrix((x, y, z)).transposed()


def bezier(p0, p1, p2, n):
    """n+1 points sur une courbe de Bézier quadratique."""
    p0, p1, p2 = Vector(p0), Vector(p1), Vector(p2)
    pts = []
    for i in range(n + 1):
        t = i / n
        pts.append((1 - t) ** 2 * p0 + 2 * (1 - t) * t * p1 + t * t * p2)
    return pts


def catmull(points, per=6):
    """Courbe lisse (Catmull-Rom) passant par tous les points."""
    pts = [Vector(p) for p in points]
    if len(pts) < 3:
        return pts
    ext = [pts[0] * 2 - pts[1]] + pts + [pts[-1] * 2 - pts[-2]]
    out = []
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
        for j in range(per):
            t = j / per
            t2, t3 = t * t, t * t * t
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
    out.append(pts[-1])
    return out


def keys(t, table):
    """
    Interpolation douce entre des poses clés.
    table = [(temps, valeur), ...] ; valeur = nombre ou tuple.
    """
    if t <= table[0][0]:
        return table[0][1]
    if t >= table[-1][0]:
        return table[-1][1]
    for (t0, v0), (t1, v1) in zip(table, table[1:]):
        if t0 <= t <= t1:
            k = smooth((t - t0) / (t1 - t0)) if t1 > t0 else 1
            if isinstance(v0, (int, float)):
                return lerp(v0, v1, k)
            return tuple(lerp(a, b, k) for a, b in zip(v0, v1))
    return table[-1][1]


def add3(*vs):
    return tuple(sum(v[i] for v in vs) for i in range(3))


def mul3(v, k):
    return (v[0] * k, v[1] * k, v[2] * k)


# ---------------------------------------------------------------------
# Scène
# ---------------------------------------------------------------------

def clear_scene():
    if bpy.context.object and bpy.context.object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    for coll in (bpy.data.objects, bpy.data.meshes, bpy.data.armatures, bpy.data.materials,
                 bpy.data.actions, bpy.data.cameras, bpy.data.lights):
        for item in list(coll):
            coll.remove(item)
    _MATERIALS.clear()


# ---------------------------------------------------------------------
# Mesh : géométrie + couleurs de sommet + proxys
# ---------------------------------------------------------------------

class Mesh:
    def __init__(self, name, material="SmoothPlastic", color=(200, 200, 200), transparency=0.0,
                 bone=None, smooth=True, seed=0):
        self.name = name
        self.material = material
        self.color = color
        self.transparency = transparency
        self.bone = bone
        self.smooth = smooth
        self.bm = bmesh.new()
        self.vc = {}  # sommet -> (r, g, b)
        self.proxies = []  # (forme, Matrix 4x4, taille, couleur)
        self.rng = random.Random(seed or hash(name) % 100000)
        self.obj = None

    # -- interne ------------------------------------------------------

    def _color(self, verts, color):
        for v in verts:
            c = color(v.co) if callable(color) else color
            self.vc[v] = c

    def _faces(self, verts, smooth=None):
        faces = set()
        for v in verts:
            faces.update(v.link_faces)
        s = self.smooth if smooth is None else smooth
        for f in faces:
            f.smooth = s
        return faces

    def _proxy(self, shape, matrix, size, color):
        c = color(matrix.to_translation()) if callable(color) else color
        self.proxies.append((shape, matrix.copy(), tuple(size), c))

    # -- formes -------------------------------------------------------

    def ellipsoid(self, center, radii, color=None, rotation=None, u=16, v=10, bump=0.0, bump_scale=1.0,
                  proxy=True, smooth=None):
        """Sphère déformée. bump = relief (bruit) en fraction du rayon."""
        color = color or self.color
        center = Vector(center)
        if isinstance(radii, (int, float)):
            radii = (radii, radii, radii)
        res = bmesh.ops.create_uvsphere(self.bm, u_segments=u, v_segments=v, radius=1.0)
        verts = res["verts"]
        R = rotation or Matrix.Identity(3)
        seed = Vector((self.rng.uniform(0, 50), self.rng.uniform(0, 50), self.rng.uniform(0, 50)))
        for vert in verts:
            d = vert.co.copy()
            k = 1.0
            if bump:
                k += bump * noise.noise(d * bump_scale + seed)
            p = Vector((d.x * radii[0] * k, d.y * radii[1] * k, d.z * radii[2] * k))
            vert.co = center + R @ p
        self._color(verts, color)
        self._faces(verts, smooth)
        if proxy:
            m = Matrix.Translation(center) @ R.to_4x4()
            self._proxy("B", m, (radii[0] * 2, radii[1] * 2, radii[2] * 2), color)
        return verts

    def tube(self, points, radius, color=None, sides=10, cap=True, flat=1.0, proxy=True, proxy_step=None,
             smooth=None, twist=0.0, up=None):
        """
        Tube le long d'une liste de points.
        radius : nombre ou fonction t -> rayon (t de 0 à 1).
        flat   : aplatissement vertical de la section (nombre ou fonction t).
        color  : couleur ou fonction (t, angle, position) -> couleur.
                 angle = 0 sur le dessus, pi sur le dessous (ventre).
        up     : direction du "dessus" de la section (par défaut +Z). C'est
                 l'axe qui est aplati par `flat`.
        """
        color = color or self.color
        pts = [Vector(p) for p in points]
        n = len(pts)
        rf = radius if callable(radius) else (lambda t: radius)
        ff = flat if callable(flat) else (lambda t: flat)
        # Repères par transport parallèle (pas de torsion brutale).
        tangents = []
        for i in range(n):
            a, b = pts[max(0, i - 1)], pts[min(n - 1, i + 1)]
            tangents.append((b - a).normalized())
        up = Vector(up) if up is not None else Vector((0, 0, 1))
        if abs(tangents[0].dot(up.normalized())) > 0.9:
            up = Vector((0, -1, 0))
        normal = (up - tangents[0] * up.dot(tangents[0])).normalized()
        rings = []
        all_verts = []
        for i in range(n):
            t = i / (n - 1)
            tan = tangents[i]
            if i > 0:
                normal = (normal - tan * normal.dot(tan))
                if normal.length < 1e-6:
                    normal = tan.orthogonal()
                normal.normalize()
            binormal = tan.cross(normal).normalized()
            r, fl = rf(t), ff(t)
            ring = []
            for s in range(sides):
                ang = s / sides * math.tau + twist * t
                off = normal * (math.cos(ang) * r * fl) + binormal * (math.sin(ang) * r)
                vert = self.bm.verts.new(pts[i] + off)
                a = (s / sides * math.tau)
                a = a if a <= math.pi else math.tau - a
                self.vc[vert] = color(t, a, vert.co) if callable(color) else color
                ring.append(vert)
            rings.append(ring)
            all_verts.extend(ring)
        s_flag = self.smooth if smooth is None else smooth
        for i in range(n - 1):
            r0, r1 = rings[i], rings[i + 1]
            for s in range(sides):
                f = self.bm.faces.new((r0[s], r1[s], r1[(s + 1) % sides], r0[(s + 1) % sides]))
                f.smooth = s_flag
        if cap:
            for ring, rev in ((rings[0], False), (rings[-1], True)):
                c = sum((v.co for v in ring), Vector()) / sides
                cv = self.bm.verts.new(c)
                self.vc[cv] = self.vc[ring[0]]
                all_verts.append(cv)
                for s in range(sides):
                    a, b = ring[s], ring[(s + 1) % sides]
                    f = self.bm.faces.new((cv, b, a) if not rev else (cv, a, b))
                    f.smooth = s_flag
        if proxy:
            step = proxy_step or max(1, (n - 1) // 4)
            i = 0
            while i < n - 1:
                j = min(n - 1, i + step)
                a, b = pts[i], pts[j]
                d = b - a
                if d.length > 1e-5:
                    tm = (i + j) / 2 / (n - 1)
                    r = rf(tm) * (1 + ff(tm)) / 2
                    # Cylindre Roblox : l'axe est X.
                    z = look_rot(d)
                    R = Matrix((z.col[2], z.col[0], z.col[1])).transposed()
                    m = Matrix.Translation((a + b) / 2) @ R.to_4x4()
                    c = color(tm, math.pi / 2, (a + b) / 2) if callable(color) else color
                    self.proxies.append(("C", m, (d.length * 1.12, r * 2, r * 2), c))
                i = j
        return all_verts

    def cone(self, base, tip, radius, color=None, tip_color=None, bend=None, sides=8, segments=5,
             proxy=True, flat=1.0, power=1.0, smooth=None, up=None):
        """Corne / griffe / pique : tube qui s'affine, courbé vers `bend` (point de contrôle)."""
        color = color or self.color
        base, tip = Vector(base), Vector(tip)
        ctrl = Vector(bend) if bend is not None else (base + tip) / 2
        pts = bezier(base, ctrl, tip, segments)

        def col(t, a, co):
            c = color(t, a, co) if callable(color) else color
            return mix(c, tip_color, t ** 1.5) if tip_color else c

        return self.tube(pts, lambda t: radius * max(0.03, (1 - t) ** power), col, sides=sides, cap=True,
                         flat=flat, proxy=proxy, proxy_step=max(1, segments // 2), smooth=smooth, up=up)

    def box(self, center, size, color=None, rotation=None, bevel=0.0, proxy=True, smooth=False):
        color = color or self.color
        res = bmesh.ops.create_cube(self.bm, size=1.0)
        verts = res["verts"]
        R = rotation or Matrix.Identity(3)
        center = Vector(center)
        for vert in verts:
            vert.co = center + R @ Vector((vert.co.x * size[0], vert.co.y * size[1], vert.co.z * size[2]))
        if bevel > 0:
            edges = set()
            for vert in verts:
                edges.update(vert.link_edges)
            out = bmesh.ops.bevel(self.bm, geom=list(edges), offset=bevel, segments=1, affect="EDGES", profile=0.5)
            verts = [g for g in out["verts"]] + [v for v in verts if v.is_valid]
            verts = list({v for v in verts if v.is_valid})
        self._color(verts, color)
        self._faces(verts, smooth)
        if proxy:
            m = Matrix.Translation(center) @ R.to_4x4()
            self._proxy("K", m, size, color)
        return verts

    def rock(self, center, radii, color=None, rotation=None, subdiv=2, rough=0.22, scale=1.3, proxy=True,
             smooth=False, squash=0.0):
        """Rocher à facettes : icosphère bosselée. squash aplatit les bosses (bloc taillé)."""
        color = color or self.color
        center = Vector(center)
        if isinstance(radii, (int, float)):
            radii = (radii, radii, radii)
        res = bmesh.ops.create_icosphere(self.bm, subdivisions=subdiv, radius=1.0)
        verts = res["verts"]
        R = rotation or Matrix.Identity(3)
        seed = Vector((self.rng.uniform(0, 90), self.rng.uniform(0, 90), self.rng.uniform(0, 90)))
        for vert in verts:
            d = vert.co.normalized()
            k = 1 + rough * (noise.noise(d * scale + seed) + 0.5 * noise.noise(d * scale * 2.3 + seed))
            if squash:
                # Rapproche la forme d'un cube : silhouette de bloc de pierre.
                m = max(abs(d.x), abs(d.y), abs(d.z))
                k *= lerp(1.0, 1.0 / m * 0.82, squash)
            p = Vector((d.x * radii[0] * k, d.y * radii[1] * k, d.z * radii[2] * k))
            vert.co = center + R @ p
        self._color(verts, color)
        self._faces(verts, smooth)
        if proxy:
            m = Matrix.Translation(center) @ R.to_4x4()
            self._proxy("K", m, (radii[0] * 1.6, radii[1] * 1.6, radii[2] * 1.6), color)
        return verts

    def crystal(self, base, tip, radius, color=None, tip_color=None, sides=6, proxy=True):
        """Cristal : prisme à 6 faces terminé en pointe."""
        color = color or self.color
        base, tip = Vector(base), Vector(tip)
        axis = tip - base
        R = look_rot(axis)
        length = axis.length
        profile = [(0.0, 0.55), (0.12, 1.0), (0.72, 0.9), (1.0, 0.0)]
        rings = []
        verts = []
        for h, k in profile:
            ring = []
            if k == 0.0:
                vert = self.bm.verts.new(tip)
                self.vc[vert] = tip_color or color
                ring = [vert] * sides
                verts.append(vert)
            else:
                for s in range(sides):
                    a = s / sides * math.tau
                    p = base + R @ Vector((math.cos(a) * radius * k, math.sin(a) * radius * k, h * length))
                    vert = self.bm.verts.new(p)
                    c = color
                    if tip_color:
                        c = mix(color, tip_color, h)
                    self.vc[vert] = c
                    ring.append(vert)
                    verts.append(vert)
            rings.append(ring)
        for i in range(len(rings) - 1):
            r0, r1 = rings[i], rings[i + 1]
            for s in range(sides):
                a, b, c, d = r0[s], r0[(s + 1) % sides], r1[(s + 1) % sides], r1[s]
                f = self.bm.faces.new((a, b, c) if c is d else (a, b, c, d))
                f.smooth = False
        f = self.bm.faces.new(list(reversed(rings[0])))
        f.smooth = False
        if proxy:
            z = R
            Rx = Matrix((z.col[2], z.col[0], z.col[1])).transposed()
            m = Matrix.Translation((base + tip) / 2) @ Rx.to_4x4()
            self.proxies.append(("K", m, (length * 0.9, radius * 1.3, radius * 1.3), color))
        return verts

    def scale_plate(self, center, normal, along, width, length, color=None, lift=0.25):
        """Écaille : losange bombé posé sur une surface."""
        color = color or self.color
        n = Vector(normal).normalized()
        a = Vector(along)
        a = (a - n * a.dot(n)).normalized()
        b = n.cross(a)
        c = Vector(center)
        tipv = self.bm.verts.new(c + a * length * 0.6 + n * length * lift * 0.5)
        left = self.bm.verts.new(c + b * width * 0.5)
        right = self.bm.verts.new(c - b * width * 0.5)
        back = self.bm.verts.new(c - a * length * 0.45 - n * length * 0.1)
        top = self.bm.verts.new(c + n * length * lift + a * length * 0.05)
        for vert in (left, right, back):
            self.vc[vert] = shade(color, 0.72)
        self.vc[tipv] = shade(color, 1.1)
        self.vc[top] = shade(color, 1.25)
        for tri in ((top, left, tipv), (top, tipv, right), (top, right, back), (top, back, left)):
            f = self.bm.faces.new(tri)
            f.smooth = False
        return [tipv, left, right, back, top]

    def sheet(self, edge_a, edge_b, color=None, across=6, sag=0.0, sag_dir=(0, 0, -1), thickness=0.06,
              scallop=0.0, proxy=True):
        """
        Membrane tendue entre deux lignes de points (aile, cape).
        Les deux faces sont créées : visible des deux côtés dans Roblox.
        scallop : creuse le bord libre (dernier point de chaque ligne).
        """
        color = color or self.color
        A = [Vector(p) for p in edge_a]
        B = [Vector(p) for p in edge_b]
        n = min(len(A), len(B))
        sd = Vector(sag_dir)
        grid = []
        for i in range(n):
            t = i / (n - 1)
            row = []
            for j in range(across + 1):
                u = j / across
                p = A[i].lerp(B[i], u)
                bow = math.sin(u * math.pi)
                p += sd * sag * bow * (0.4 + 0.6 * t)
                if scallop and i == n - 1:
                    p += (A[0].lerp(B[0], u) - p) * scallop * bow
                row.append(p)
            grid.append(row)
        verts = []
        for side in (1, -1):
            vgrid = []
            for i in range(n):
                row = []
                for j in range(across + 1):
                    # Normale approximative de la membrane.
                    pi_, pj = grid[min(n - 1, i + 1)][j] - grid[max(0, i - 1)][j], \
                        grid[i][min(across, j + 1)] - grid[i][max(0, j - 1)]
                    nrm = pi_.cross(pj)
                    nrm = nrm.normalized() if nrm.length > 1e-8 else Vector((0, 0, 1))
                    vert = self.bm.verts.new(grid[i][j] + nrm * thickness * 0.5 * side)
                    u = j / across
                    t = i / (n - 1)
                    c = color(t, u, vert.co) if callable(color) else color
                    self.vc[vert] = c if side == 1 else shade(c, 0.8)
                    row.append(vert)
                    verts.append(vert)
                vgrid.append(row)
            for i in range(n - 1):
                for j in range(across):
                    quad = (vgrid[i][j], vgrid[i + 1][j], vgrid[i + 1][j + 1], vgrid[i][j + 1])
                    f = self.bm.faces.new(quad if side == 1 else tuple(reversed(quad)))
                    f.smooth = True
        if proxy:
            for i in range(0, n - 1, max(1, (n - 1) // 2)):
                j = min(n - 1, i + max(1, (n - 1) // 2))
                c0 = (A[i] + B[i] + A[j] + B[j]) / 4
                xa = ((B[i] + B[j]) / 2 - (A[i] + A[j]) / 2)
                ya = ((A[j] + B[j]) / 2 - (A[i] + B[i]) / 2)
                if xa.length < 1e-4 or ya.length < 1e-4:
                    continue
                x = xa.normalized()
                z = x.cross(ya).normalized()
                y = z.cross(x)
                m = Matrix.Translation(c0) @ Matrix((x, y, z)).transposed().to_4x4()
                cc = color(0.5, 0.5, c0) if callable(color) else color
                self.proxies.append(("K", m, (xa.length, ya.length, max(thickness, 0.15)), cc))
        return verts

    def torus(self, center, major, minor, color=None, rotation=None, seg=32, sides=8, wave=None, flat=1.0,
              proxy=True, arc=1.0):
        """Anneau (axe Z local). wave(theta) module l'épaisseur. arc < 1 = anneau ouvert."""
        color = color or self.color
        R = rotation or Matrix.Identity(3)
        center = Vector(center)
        closed = arc >= 0.999
        count = seg if closed else seg + 1
        pts = []
        for i in range(count):
            th = i / seg * math.tau * arc
            pts.append(center + R @ Vector((math.cos(th) * major, math.sin(th) * major, 0)))
        rings, verts = [], []
        for i, p in enumerate(pts):
            th = i / seg * math.tau * arc
            radial = (R @ Vector((math.cos(th), math.sin(th), 0)))
            upv = R @ Vector((0, 0, 1))
            r = minor * (wave(th) if wave else 1)
            ring = []
            for s in range(sides):
                a = s / sides * math.tau
                vert = self.bm.verts.new(p + radial * math.cos(a) * r + upv * math.sin(a) * r * flat)
                self.vc[vert] = color(th, a, vert.co) if callable(color) else color
                ring.append(vert)
                verts.append(vert)
            rings.append(ring)
        last = count if closed else count - 1
        for i in range(last):
            r0, r1 = rings[i], rings[(i + 1) % count]
            for s in range(sides):
                f = self.bm.faces.new((r0[s], r1[s], r1[(s + 1) % sides], r0[(s + 1) % sides]))
                f.smooth = True
        if not closed:
            self.bm.faces.new(list(reversed(rings[0])))
            self.bm.faces.new(rings[-1])
        if proxy:
            nseg = 12
            for i in range(nseg):
                if not closed and i / nseg > arc:
                    break
                th = (i + 0.5) / nseg * math.tau * arc
                pos = center + R @ Vector((math.cos(th) * major, math.sin(th) * major, 0))
                tang = R @ Vector((-math.sin(th), math.cos(th), 0))
                z = look_rot(tang, R @ Vector((0, 0, 1)))
                Rx = Matrix((z.col[2], z.col[0], z.col[1])).transposed()
                m = Matrix.Translation(pos) @ Rx.to_4x4()
                c = color(th, 0, pos) if callable(color) else color
                self.proxies.append(("C", m, (math.tau * arc * major / nseg * 1.15, minor * 2, minor * 2), c))
        return verts

    def prism(self, outline, depth, color=None, origin=(0, 0, 0), rotation=None, proxy=False):
        """Extrude un contour 2D (liste de (x, y)) sur `depth` : runes, lames, étoiles."""
        color = color or self.color
        R = rotation or Matrix.Identity(3)
        o = Vector(origin)
        top, bot = [], []
        for x, y in outline:
            top.append(self.bm.verts.new(o + R @ Vector((x, y, depth / 2))))
            bot.append(self.bm.verts.new(o + R @ Vector((x, y, -depth / 2))))
        verts = top + bot
        self._color(verts, color)
        n = len(outline)
        try:
            f = self.bm.faces.new(top)
            f.smooth = False
            f = self.bm.faces.new(list(reversed(bot)))
            f.smooth = False
        except ValueError:
            pass
        for i in range(n):
            j = (i + 1) % n
            f = self.bm.faces.new((top[i], bot[i], bot[j], top[j]))
            f.smooth = False
        if proxy:
            xs = [p[0] for p in outline]
            ys = [p[1] for p in outline]
            c = o + R @ Vector(((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2, 0))
            m = Matrix.Translation(c) @ R.to_4x4()
            self._proxy("K", m, (max(xs) - min(xs), max(ys) - min(ys), depth), color)
        return verts

    # -- finitions ----------------------------------------------------

    def tint_noise(self, amount=0.12, scale=0.6):
        """Variation de couleur aléatoire mais continue (taches, usure)."""
        seed = Vector((self.rng.uniform(0, 70), self.rng.uniform(0, 70), self.rng.uniform(0, 70)))
        for v, c in list(self.vc.items()):
            if not v.is_valid:
                continue
            k = 1 + amount * (noise.noise(v.co * scale + seed) + 0.5 * noise.noise(v.co * scale * 3.1 + seed))
            self.vc[v] = shade(c, k)

    def dirt(self, strength=0.9):
        """Assombrit les creux et éclaircit les arêtes (faux éclairage d'ambiance)."""
        self.bm.normal_update()
        for v in self.bm.verts:
            if v not in self.vc or not v.link_edges:
                continue
            avg = Vector()
            total = 0.0
            for e in v.link_edges:
                o = e.other_vert(v)
                avg += o.co
                total += (o.co - v.co).length
            cnt = len(v.link_edges)
            avg /= cnt
            mean_len = total / cnt or 1
            conc = (avg - v.co).dot(v.normal) / mean_len
            k = clamp(1 - conc * strength * 1.6, 0.55, 1.22)
            self.vc[v] = shade(self.vc[v], k)

    def gradient_z(self, low_k=0.75, high_k=1.1):
        """Dégradé vertical : plus sombre en bas."""
        zs = [v.co.z for v in self.bm.verts]
        if not zs:
            return
        z0, z1 = min(zs), max(zs)
        for v in self.bm.verts:
            if v in self.vc:
                t = (v.co.z - z0) / (z1 - z0) if z1 > z0 else 0
                self.vc[v] = shade(self.vc[v], lerp(low_k, high_k, t))

    # -- sortie -------------------------------------------------------

    def triangles(self):
        return sum(len(f.verts) - 2 for f in self.bm.faces)

    def bounds(self):
        xs = [v.co.x for v in self.bm.verts]
        ys = [v.co.y for v in self.bm.verts]
        zs = [v.co.z for v in self.bm.verts]
        lo = Vector((min(xs), min(ys), min(zs)))
        hi = Vector((max(xs), max(ys), max(zs)))
        return lo, hi

    def to_object(self):
        """Crée l'objet Blender (une seule fois)."""
        if self.obj:
            return self.obj
        bm = self.bm
        bm.normal_update()
        layer = bm.loops.layers.color.new("Col")
        default = self.color
        for f in bm.faces:
            for loop in f.loops:
                c = self.vc.get(loop.vert, default)
                loop[layer] = (clamp(c[0] / 255), clamp(c[1] / 255), clamp(c[2] / 255), 1.0)
        mesh = bpy.data.meshes.new(self.name)
        bm.to_mesh(mesh)
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.data.materials.append(preview_material(self.material, self.color, self.transparency))
        self.obj = obj
        return obj


_MATERIALS = {}


def preview_material(kind, color, transparency=0.0):
    """Matériau d'aperçu Blender. Roblox n'en garde que les couleurs de sommet."""
    key = (kind, transparency)
    if key in _MATERIALS and _MATERIALS[key].name in bpy.data.materials:
        return _MATERIALS[key]
    mat = bpy.data.materials.new("JS_" + kind + ("_T" if transparency else ""))
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    attr = nt.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    nt.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
    rough = {"Metal": 0.3, "Glass": 0.08, "Neon": 0.4, "Slate": 0.9, "Ice": 0.12}.get(kind, 0.6)
    bsdf.inputs["Roughness"].default_value = rough
    if kind == "Metal":
        bsdf.inputs["Metallic"].default_value = 0.85
    if kind == "Neon":
        nt.links.new(attr.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 3.0
    if kind in ("Glass", "Ice"):
        nt.links.new(attr.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 0.6
    _MATERIALS[key] = mat
    return mat


# ---------------------------------------------------------------------
# Export FBX
# ---------------------------------------------------------------------

def export_fbx(objects, path, animated=False):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.export_scene.fbx(
        filepath=path,
        use_selection=True,
        object_types={"MESH", "ARMATURE"} if animated else {"MESH"},
        global_scale=FBX_SCALE,  # Scale 0.01 (convention du projet)
        apply_unit_scale=True,
        apply_scale_options="FBX_SCALE_ALL",
        bake_space_transform=not animated,  # "Apply Transform"
        axis_forward="-Z",
        axis_up="Y",
        use_mesh_modifiers=not animated,
        mesh_smooth_type="FACE",
        colors_type="SRGB",
        add_leaf_bones=False,
        bake_anim=animated,
        bake_anim_use_all_actions=animated,
        bake_anim_use_nla_strips=False,
        bake_anim_simplify_factor=0.0 if animated else 1.0,
    )
    return path


# ---------------------------------------------------------------------
# Luau
# ---------------------------------------------------------------------

def num(x, digits=3):
    s = f"{x:.{digits}f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def to_roblox(v):
    """Blender (x, y, z) -> Roblox (x, z, -y)."""
    return (v[0], v[2], -v[1])


def quat_to_roblox(q):
    """Quaternion Blender -> (x, y, z, w) dans les axes Roblox."""
    return (q.x, q.z, -q.y, q.w)


def vec3(v, digits=3):
    r = to_roblox(v)
    return f"Vector3.new({num(r[0], digits)}, {num(r[1], digits)}, {num(r[2], digits)})"


def size3(lo, hi):
    d = hi - lo
    return f"Vector3.new({num(d.x)}, {num(d.z)}, {num(d.y)})"


def color3(c):
    return f"Color3.fromRGB({int(round(c[0]))}, {int(round(c[1]))}, {int(round(c[2]))})"


def write_luau(path, text):
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)
    print(f"[Luau] {os.path.relpath(path, REPO)} ({len(text) // 1000} k caractères)")


# ---------------------------------------------------------------------
# Animations : pose(t) -> { os: (rotation en degrés) ou (rotation, position) }
# ---------------------------------------------------------------------

class Anim:
    def __init__(self, name, length, loop, pose, events=None):
        self.name = name
        self.length = length
        self.loop = loop
        self.pose = pose
        self.events = events or {}  # nom -> temps (s), ex. Impact = 0.9

    def sample(self, bone_names, fps=SAMPLE_FPS):
        """Renvoie {os: ([quaternions], [positions] ou None)} ; les os immobiles sont retirés."""
        count = int(round(self.length * fps)) + 1
        rots = {b: [] for b in bone_names}
        locs = {b: [] for b in bone_names}
        for i in range(count):
            t = min(self.length, i / fps)
            if self.loop and i == count - 1:
                t = 0.0  # la dernière image d'une boucle = la première
            pose = self.pose(t)
            for b in bone_names:
                r, l = split_pose(pose.get(b))
                rots[b].append(Euler([math.radians(a) for a in r], "XYZ").to_quaternion())
                locs[b].append(Vector(l))
        out = {}
        for b in bone_names:
            moving_r = any(abs(q.w) < 0.99999 for q in rots[b])
            moving_l = any(l.length > 1e-4 for l in locs[b])
            if moving_r or moving_l:
                out[b] = (rots[b] if moving_r else None, locs[b] if moving_l else None)
        return count, out


def split_pose(value):
    if value is None:
        return (0, 0, 0), (0, 0, 0)
    if len(value) == 2 and isinstance(value[0], (tuple, list)):
        return value[0], value[1]
    return value, (0, 0, 0)


def anims_to_luau(anims, bone_index, header):
    """Module Luau des animations : pistes par index d'os, tableaux plats."""
    names = list(bone_index.keys())
    lines = [header, "return {"]
    for anim in anims:
        count, tracks = anim.sample(names)
        lines.append(f"\t{anim.name} = {{")
        lines.append(f"\t\tLength = {num(anim.length)}, Fps = {SAMPLE_FPS}, Count = {count}, Loop = {'true' if anim.loop else 'false'},")
        if anim.events:
            ev = ", ".join(f"{k} = {num(v)}" for k, v in anim.events.items())
            lines.append(f"\t\tEvents = {{ {ev} }},")
        lines.append("\t\tTracks = {")
        for b, (rs, ls) in tracks.items():
            parts = []
            if rs:
                flat = []
                prev = None
                for q in rs:
                    # Même hémisphère que le précédent : interpolation propre.
                    if prev is not None and q.dot(prev) < 0:
                        q = -q
                    prev = q
                    flat.extend(num(c, 4) for c in quat_to_roblox(q))
                parts.append("R = {" + ",".join(flat) + "}")
            if ls:
                flat = []
                for l in ls:
                    flat.extend(num(c) for c in to_roblox(l))
                parts.append("P = {" + ",".join(flat) + "}")
            lines.append(f"\t\t\t[{bone_index[b]}] = {{ {', '.join(parts)} }}, -- {b}")
        lines.append("\t\t},")
        lines.append("\t},")
    lines.append("}")
    return "\n".join(lines) + "\n"


# ---------------------------------------------------------------------
# Rig : os + pièces + animations
# ---------------------------------------------------------------------

class Rig:
    def __init__(self, name):
        self.name = name
        self.bones = {}  # nom -> (pivot Vector, parent ou None), dans l'ordre parents d'abord
        self.meshes = []
        self.anims = []
        self.points = {}  # points utiles au jeu (point faible, gueule...)
        self.armature = None

    def bone(self, name, pivot, parent=None):
        assert parent is None or parent in self.bones, parent
        self.bones[name] = (Vector(pivot), parent)
        return name

    def mesh(self, name, bone, material="SmoothPlastic", color=(200, 200, 200), transparency=0.0, smooth=True):
        assert bone in self.bones, bone
        m = Mesh(f"{self.name}_{name}", material, color, transparency, bone, smooth)
        self.meshes.append(m)
        return m

    def anim(self, name, length, loop, pose, events=None):
        self.anims.append(Anim(name, length, loop, pose, events))

    # -- Blender ------------------------------------------------------

    def build_objects(self):
        self.meshes = [m for m in self.meshes if len(m.bm.faces) > 0]
        return [m.to_object() for m in self.meshes]

    def build_armature(self):
        """Armature + liaison rigide de chaque pièce à son os (groupes de sommets)."""
        arm_data = bpy.data.armatures.new(self.name + "_Rig")
        arm = bpy.data.objects.new(self.name + "_Rig", arm_data)
        bpy.context.scene.collection.objects.link(arm)
        bpy.context.view_layer.objects.active = arm
        bpy.ops.object.mode_set(mode="EDIT")
        lo, hi = self.bounds()
        length = (hi - lo).length * 0.03
        for name, (pivot, parent) in self.bones.items():
            eb = arm_data.edit_bones.new(name)
            eb.head = pivot
            eb.tail = pivot + Vector((0, length, 0))  # orientation neutre
            eb.roll = 0
            if parent:
                eb.parent = arm_data.edit_bones[parent]
                eb.use_connect = False
        bpy.ops.object.mode_set(mode="OBJECT")
        for m in self.meshes:
            obj = m.obj
            vg = obj.vertex_groups.new(name=m.bone)
            vg.add(range(len(obj.data.vertices)), 1.0, "REPLACE")
            mod = obj.modifiers.new("Armature", "ARMATURE")
            mod.object = arm
            obj.parent = arm
        for pb in arm.pose.bones:
            pb.rotation_mode = "XYZ"
        self.armature = arm
        return arm

    def bake_actions(self, step=2):
        """Écrit chaque animation comme une Action Blender (clés toutes les `step` images)."""
        arm = self.armature
        arm.animation_data_create()
        scene = bpy.context.scene
        scene.render.fps = FPS
        for anim in self.anims:
            action = bpy.data.actions.new(f"{self.name}_{anim.name}")
            action.use_fake_user = True
            arm.animation_data.action = action
            frames = int(round(anim.length * FPS))
            for f in range(0, frames + 1, step):
                t = f / FPS
                if anim.loop and f >= frames:
                    t = 0.0
                pose = anim.pose(t)
                for name in self.bones:
                    r, l = split_pose(pose.get(name))
                    pb = arm.pose.bones[name]
                    pb.rotation_euler = [math.radians(a) for a in r]
                    pb.location = l
                    pb.keyframe_insert("rotation_euler", frame=f + 1)
                    pb.keyframe_insert("location", frame=f + 1)
            action.frame_range = (1, frames + 1)
        # Laisse l'animation Idle (ou la première) active dans le .blend.
        idle = bpy.data.actions.get(f"{self.name}_Idle") or bpy.data.actions.get(f"{self.name}_{self.anims[0].name}")
        arm.animation_data.action = idle
        scene.frame_start = 1
        scene.frame_end = int(idle.frame_range[1])
        scene.frame_set(1)

    def set_pose(self, anim_name, t):
        """Met l'armature dans la pose d'une animation à l'instant t (pour un rendu)."""
        anim = next(a for a in self.anims if a.name == anim_name)
        pose = anim.pose(t)
        self.armature.animation_data.action = None
        for name in self.bones:
            r, l = split_pose(pose.get(name))
            pb = self.armature.pose.bones[name]
            pb.rotation_euler = [math.radians(a) for a in r]
            pb.location = l
        bpy.context.view_layer.update()

    def bounds(self):
        lo = Vector((1e9, 1e9, 1e9))
        hi = -lo
        for m in self.meshes:
            a, b = m.bounds()
            lo = Vector((min(lo.x, a.x), min(lo.y, a.y), min(lo.z, a.z)))
            hi = Vector((max(hi.x, b.x), max(hi.y, b.y), max(hi.z, b.z)))
        return lo, hi

    # -- Luau ---------------------------------------------------------

    def rig_to_luau(self, extra=""):
        names = list(self.bones.keys())
        index = {n: i + 1 for i, n in enumerate(names)}
        lo, hi = self.bounds()
        tris = sum(m.triangles() for m in self.meshes)
        L = []
        L.append(f"-- GÉNÉRÉ par blender/fantasy/ : ne pas modifier à la main.")
        L.append(f"-- {self.name} : {len(self.bones)} os, {len(self.meshes)} pièces, {tris} triangles.")
        L.append("-- Positions en studs, dans le repère du boss (origine au sol, -Z = devant).")
        L.append("return {")
        L.append(f'\tName = "{self.name}",')
        L.append(f"\tSize = {size3(lo, hi)},")
        L.append(f"\tCenter = {vec3((lo + hi) / 2)},")
        for k, v in self.points.items():
            L.append(f"\t{k} = {vec3(v)},")
        if extra:
            L.append(extra)
        L.append("\tBones = {")
        for n, (pivot, parent) in self.bones.items():
            L.append(f'\t\t{{ Name = "{n}", Parent = {index[parent] if parent else 0}, Pivot = {vec3(pivot)} }},')
        L.append("\t},")
        L.append("\t-- Pièces du .fbx (une MeshPart par ligne, retrouvée par son nom).")
        L.append("\tParts = {")
        for m in self.meshes:
            a, b = m.bounds()
            L.append(
                f'\t\t{{ Name = "{m.name}", Bone = {index[m.bone]}, Material = "{m.material}", '
                f"Color = {color3(m.color)}, Transparency = {num(m.transparency)}, "
                f"Center = {vec3((a + b) / 2)}, Size = {size3(a, b)} }},"
            )
        L.append("\t},")
        mats = []
        rows = []
        for m in self.meshes:
            if m.material not in mats:
                mats.append(m.material)
            for shape, mat, size, c in m.proxies:
                q = mat.to_quaternion()
                p = to_roblox(mat.to_translation())
                qr = quat_to_roblox(q)
                # Taille : axes locaux Blender (x, y, z) -> Roblox (x, z, y).
                sz = (size[0], size[2], size[1])
                code = {"B": 1, "C": 2, "K": 3}[shape]
                vals = [code, index[m.bone], mats.index(m.material) + 1] + \
                    [num(x, 2) for x in p] + [num(x, 3) for x in qr] + [num(max(0.05, x), 2) for x in sz] + \
                    [int(round(clamp(x, 0, 255))) for x in c] + [num(m.transparency, 2)]
                rows.append("{" + ",".join(str(x) for x in vals) + "}")
        L.append("\t-- Formes de secours (sans .fbx) : forme (1 boule, 2 cylindre, 3 bloc), os, matériau,")
        L.append("\t-- position (3), rotation quaternion (4), taille (3), couleur (3), transparence.")
        L.append("\tProxyMaterials = { " + ", ".join(f'"{m}"' for m in mats) + " },")
        L.append("\tProxies = {")
        for i in range(0, len(rows), 3):
            L.append("\t\t" + ",".join(rows[i:i + 3]) + ",")
        L.append("\t},")
        L.append("}")
        return "\n".join(L) + "\n", index

    def export_all(self, luau_subdir="Bosses", extra="", camera=None, pose_shots=()):
        """FBX statique + .blend + FBX animé + modules Luau + rendus."""
        objects = self.build_objects()
        tris = sum(m.triangles() for m in self.meshes)
        worst = max(self.meshes, key=lambda m: m.triangles())
        print(f"[{self.name}] {len(objects)} pièces, {tris} triangles (max {worst.triangles()} : {worst.name}), "
              f"{sum(len(m.proxies) for m in self.meshes)} proxys")
        export_fbx(objects, os.path.join(EXPORT_DIR, f"{self.name}.fbx"))
        self.build_armature()
        self.bake_actions()
        text, index = self.rig_to_luau(extra)
        out = os.path.join(LUAU_DIR, luau_subdir)
        os.makedirs(out, exist_ok=True)
        write_luau(os.path.join(out, f"{self.name}Rig.lua"), text)
        header = f"-- GÉNÉRÉ par blender/fantasy/ : animations de {self.name} (quaternions x, y, z, w à {SAMPLE_FPS} images/s)."
        write_luau(os.path.join(out, f"{self.name}Anims.lua"), anims_to_luau(self.anims, index, header))
        if camera:
            setup_render(**camera)
            render(os.path.join(PREVIEW_DIR, f"{self.name}.png"))
            for anim_name, t in pose_shots:
                self.set_pose(anim_name, t)
                render(os.path.join(PREVIEW_DIR, f"{self.name}_{anim_name}.png"))
            self.bake_reset()
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BLEND_DIR, f"{self.name}.blend"))
        export_fbx(objects + [self.armature], os.path.join(EXPORT_DIR, f"{self.name}_Animated.fbx"), animated=True)

    def bake_reset(self):
        arm = self.armature
        idle = bpy.data.actions.get(f"{self.name}_Idle") or bpy.data.actions.get(f"{self.name}_{self.anims[0].name}")
        arm.animation_data.action = idle
        bpy.context.scene.frame_set(1)


# ---------------------------------------------------------------------
# Rendu d'aperçu (Cycles, processeur)
# ---------------------------------------------------------------------

def setup_render(target=(0, 0, 5), distance=30, azimuth=35, elevation=15, width=1280, height=960,
                 samples=48, ground=True, ground_z=0.0, emission=3.0, sky=((0.05, 0.06, 0.1), (0.35, 0.4, 0.55)), sun=3.0, lens=50):
    import addon_utils
    addon_utils.enable("cycles")
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    try:
        scene.cycles.use_denoising = True
    except Exception:
        pass
    quick = float(os.environ.get("JS_PREVIEW_SCALE", "1"))  # 0.5 = rendus rapides pendant le travail
    scene.render.resolution_x = int(width * quick)
    scene.render.resolution_y = int(height * quick)
    scene.cycles.samples = max(8, int(samples * quick))
    scene.render.film_transparent = False
    scene.view_settings.view_transform = "Standard"
    for o in list(bpy.data.objects):
        if o.name.startswith("JSPreview"):
            bpy.data.objects.remove(o, do_unlink=True)
    tgt = Vector(target)
    az, el = math.radians(azimuth), math.radians(elevation)
    pos = tgt + Vector((math.sin(az) * math.cos(el), math.cos(az) * math.cos(el), math.sin(el))) * distance
    cam_data = bpy.data.cameras.new("JSPreviewCam")
    cam_data.lens = lens
    cam_data.clip_end = 5000
    cam = bpy.data.objects.new("JSPreviewCam", cam_data)
    scene.collection.objects.link(cam)
    cam.location = pos
    cam.rotation_euler = (tgt - pos).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    for name, energy, ang, color in (("JSPreviewSun", sun, (50, 0, azimuth + 140), (1, 0.95, 0.85)),
                                     ("JSPreviewFill", sun * 0.35, (60, 0, azimuth - 60), (0.6, 0.7, 1))):
        ld = bpy.data.lights.new(name, "SUN")
        ld.energy = energy
        ld.color = color
        lo = bpy.data.objects.new(name, ld)
        lo.rotation_euler = [math.radians(a) for a in ang]
        scene.collection.objects.link(lo)
    world = scene.world or bpy.data.worlds.new("World")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (*sky[1], 1)
        bg.inputs["Strength"].default_value = 0.6
    for mat in bpy.data.materials:
        if mat.name.startswith("JS_Neon") and mat.node_tree:
            b = mat.node_tree.nodes.get("Principled BSDF")
            if b:
                b.inputs["Emission Strength"].default_value = emission
    if ground:
        gm = bpy.data.meshes.new("JSPreviewGround")
        bm = bmesh.new()
        bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=600)
        bm.to_mesh(gm)
        bm.free()
        go = bpy.data.objects.new("JSPreviewGround", gm)
        go.location = (0, 0, ground_z)
        scene.collection.objects.link(go)
        mat = bpy.data.materials.new("JSPreviewGroundMat")
        mat.use_nodes = True
        b = mat.node_tree.nodes.get("Principled BSDF")
        b.inputs["Base Color"].default_value = (*sky[0], 1)
        b.inputs["Roughness"].default_value = 0.8
        gm.materials.append(mat)


def render(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("[Rendu]", os.path.relpath(path, REPO))


def remove_preview_objects():
    for o in list(bpy.data.objects):
        if o.name.startswith("JSPreview"):
            bpy.data.objects.remove(o, do_unlink=True)
