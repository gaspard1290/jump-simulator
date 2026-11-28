"""
auras_fantasy.py : les 6 auras fantasy de Jump Simulator.

    blender --background --python blender/fantasy/auras_fantasy.py

Chaque aura est faite de 2 ou 3 couches (une MeshPart par couche dans
Roblox) qui tournent à des vitesses différentes :

    AuraInferno   flammes infernales      (anneau de flammes, coeur, braises)
    AuraGlacier   givre éternel           (éclats de glace, flocon, couronne)
    AuraTempest   tempête de foudre       (cage d'éclairs, anneau, orbes)
    AuraAbyss     ombres de l'abîme       (tentacules, ronces, yeux)
    AuraArcane    cercle arcanique        (cercle runique, orbite, sceau)
    AuraSeraph    ailes de séraphin       (aile gauche, aile droite, halo)

Sorties :
    blender/export/fantasy/<Aura>.fbx        une mesh par couche
    blender/blend/<Aura>.blend
    blender/previews/<Aura>.png
    src/ReplicatedStorage/Shared/Fantasy/AuraShapes.lua
        taille, centre et forme de secours de chaque couche (généré)

Repère : (0, 0, 0) = centre du corps (HumanoidRootPart) d'un perso x1,
pieds à z = -3, haut de la tête à z = +2.5, le perso regarde vers +Y.
"""

import math
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import fx_common as F  # noqa: E402
from fx_common import Mesh, Vector, rot  # noqa: E402

FEET = -3.0
HEAD = 2.5
TAU = math.tau


def polar(r, a, z=0.0):
    return Vector((math.cos(a) * r, math.sin(a) * r, z))


# ---------------------------------------------------------------------
# 1. INFERNO
# ---------------------------------------------------------------------

def flame(m, base, height, width, lean, phase, color, proxy=True):
    """Une langue de feu : cône aplati en S qui se tord."""
    base = Vector(base)
    out = Vector((base.x, base.y, 0)).normalized()
    side = Vector((-out.y, out.x, 0))
    p1 = base + Vector((0, 0, height * 0.35)) + out * lean * 0.9 + side * math.sin(phase) * width
    p2 = base + Vector((0, 0, height * 0.7)) - out * lean * 0.5 - side * math.sin(phase) * width * 0.8
    p3 = base + Vector((0, 0, height)) + out * lean * 0.2 + side * math.sin(phase + 1) * width * 0.5
    pts = F.catmull([base, p1, p2, p3], per=5)
    m.tube(pts, lambda t: width * (0.25 + 0.75 * math.sin(min(1, t * 1.25 + 0.12) * math.pi) ** 0.8) * (1 - t ** 3),
           color, sides=6, flat=0.4, proxy=proxy, proxy_step=5, twist=1.2, up=out)


def build_inferno():
    ring = Mesh("AuraInferno_Flames", "Neon", (255, 120, 25))
    for i in range(14):
        a = i / 14 * TAU
        h = 3.4 + 1.5 * math.sin(i * 2.4) + 0.6 * math.cos(i * 5.1)
        flame(ring, polar(2.7, a, FEET), h, 0.62, 0.45, i * 1.7, ring.color)
        a2 = a + TAU / 28
        flame(ring, polar(2.95, a2, FEET), h * 0.42, 0.4, 0.3, i * 2.9, ring.color, proxy=False)

    core = Mesh("AuraInferno_Core", "Neon", (255, 225, 110))
    for i in range(9):
        a = i / 9 * TAU + 0.2
        h = 5.2 + 1.3 * math.sin(i * 3.3)
        flame(core, polar(1.95, a, FEET + 0.1), h, 0.36, 0.3, i * 2.2, core.color)

    embers = Mesh("AuraInferno_Embers", "Neon", (255, 70, 20))
    embers.torus((0, 0, FEET + 0.12), 3.25, 0.13, wave=lambda th: 1 + 0.6 * math.sin(th * 14), flat=0.6)
    for i in range(18):
        a = i / 18 * TAU
        z = FEET + 0.8 + (i * 37 % 60) / 10
        r = 2.4 + (i * 13 % 9) / 10
        c = polar(r, a + z * 0.25, z)
        s = 0.11 + (i % 3) * 0.05
        embers.crystal(c - Vector((0, 0, s * 1.6)), c + Vector((0, 0, s * 1.6)), s, sides=4, proxy=i % 2 == 0)
    return [ring, core, embers]


# ---------------------------------------------------------------------
# 2. GLACIER
# ---------------------------------------------------------------------

def build_glacier():
    ice = (150, 225, 255)
    shards = Mesh("AuraGlacier_Shards", "Glass", ice, transparency=0.15)
    for i in range(8):
        a = i / 8 * TAU
        z = -0.6 + 1.1 * math.sin(i * 2.1)
        c = polar(3.1, a, z)
        length = 1.9 + 0.9 * math.cos(i * 1.3)
        tilt = (polar(1, a) * 0.35 + Vector((0, 0, 1))).normalized()
        shards.crystal(c - tilt * length * 0.45, c + tilt * length * 0.55, 0.36 + 0.1 * (i % 3))
        # Pointe vers le bas : l'éclat est un vrai fuseau.
        shards.crystal(c - tilt * length * 0.4, c - tilt * length * 0.95, 0.3 + 0.08 * (i % 3), proxy=False)
        # Petits éclats satellites
        for k in range(2):
            a2 = a + (0.22 + 0.14 * k) * (1 if k == 0 else -1)
            c2 = polar(3.35 - 0.3 * k, a2, z + 1.2 - 2.1 * k)
            shards.crystal(c2 - tilt * 0.35, c2 + tilt * 0.45, 0.13, proxy=False)
            shards.crystal(c2 - tilt * 0.3, c2 - tilt * 0.6, 0.11, proxy=False)

    flake = Mesh("AuraGlacier_Snowflake", "Neon", (215, 245, 255), transparency=0.1)
    zf = FEET + 0.1
    flake.torus((0, 0, zf), 1.0, 0.07, flat=0.5, seg=24, sides=6, proxy=False)
    flake.torus((0, 0, zf), 3.6, 0.06, flat=0.5, seg=48, sides=6)
    for i in range(6):
        a = i / 6 * TAU
        d = polar(1, a)
        s = Vector((-d.y, d.x, 0))
        R = F.Matrix((d, s, Vector((0, 0, 1)))).transposed()
        # Branche principale + 3 paires de barbes + pointe en losange
        flake.box(d * 2.2 + Vector((0, 0, zf)), (3.3, 0.16, 0.1), rotation=R, proxy=True)
        for k, (dist, ln) in enumerate(((1.5, 1.0), (2.4, 0.8), (3.2, 0.5))):
            for sgn in (1, -1):
                bd = (d + s * sgn * 1.1).normalized()
                bs = Vector((-bd.y, bd.x, 0))
                Rb = F.Matrix((bd, bs, Vector((0, 0, 1)))).transposed()
                flake.box(d * dist + bd * ln / 2 + Vector((0, 0, zf)), (ln, 0.12, 0.1), rotation=Rb, proxy=False)
        tip = d * 3.95 + Vector((0, 0, zf))
        flake.crystal(tip - d * 0.35, tip + d * 0.4, 0.2, sides=4, proxy=False)

    crown = Mesh("AuraGlacier_Crown", "Glass", (190, 240, 255), transparency=0.1)
    zc = HEAD + 0.9
    crown.torus((0, 0, zc), 1.25, 0.09, seg=24, sides=6, proxy=False)
    for i in range(10):
        a = i / 10 * TAU
        tall = 1.25 if i % 2 == 0 else 0.7
        base = polar(1.25, a, zc)
        tip = base + Vector((0, 0, tall)) + polar(0.3, a)
        crown.crystal(base - Vector((0, 0, 0.15)), tip, 0.2 if i % 2 == 0 else 0.14, tip_color=(255, 255, 255))
    return [shards, flake, crown]


# ---------------------------------------------------------------------
# 3. TEMPEST
# ---------------------------------------------------------------------

def bolt(m, a, b, amp, steps, seed, width, proxy=True, branches=True):
    """Éclair : ligne brisée entre a et b (section carrée, arêtes vives)."""
    import random
    rng = random.Random(seed)
    a, b = Vector(a), Vector(b)
    axis = (b - a)
    side1 = axis.orthogonal().normalized()
    side2 = axis.cross(side1).normalized()
    pts = [a]
    for i in range(1, steps):
        t = i / steps
        k = amp * (1 if i % 2 else -1) * rng.uniform(0.5, 1.0)
        pts.append(a + axis * (t + rng.uniform(-0.03, 0.03)) + side1 * k + side2 * rng.uniform(-amp, amp) * 0.6)
    pts.append(b)
    m.tube(pts, lambda t: width * (0.35 + 0.65 * math.sin(t * math.pi) ** 0.5), m.color, sides=4, proxy=proxy,
           proxy_step=1, smooth=False)
    if branches:
        for j in (steps // 3, 2 * steps // 3):
            p = pts[j]
            d = (side1 * rng.uniform(-1, 1) + side2 * rng.uniform(-1, 1) + axis.normalized() * 0.4).normalized()
            q1 = p + d * amp * 1.6 + side2 * amp * 0.5
            q2 = q1 + d * amp * 1.2 - side2 * amp * 0.7
            m.tube([p, q1, q2], lambda t: width * 0.55 * (1 - t * 0.85), m.color, sides=4, proxy=False, smooth=False)


def build_tempest():
    cage = Mesh("AuraTempest_Cage", "Neon", (150, 215, 255))
    for i in range(6):
        a = i / 6 * TAU
        lo = polar(2.5, a, FEET + 0.1)
        hi = polar(1.5, a + 0.9, HEAD + 1.6)
        bolt(cage, lo, hi, 0.5, 9, 10 + i, 0.14)

    ring = Mesh("AuraTempest_Ring", "Neon", (255, 250, 170))
    n = 40
    import random
    rng = random.Random(7)
    pts = []
    for i in range(n):
        a = i / n * TAU
        r = 3.2 + (0.32 if i % 2 else -0.32) * rng.uniform(0.6, 1.0)
        pts.append(polar(r, a, -0.4 + rng.uniform(-0.28, 0.28)))
    pts.append(pts[0])
    ring.tube(pts, 0.11, ring.color, sides=4, cap=False, proxy_step=2, smooth=False)
    for i in range(0, n, 5):
        p = pts[i]
        out = Vector((p.x, p.y, 0)).normalized()
        ring.tube([p, p + out * 0.6 + Vector((0, 0, 0.35)), p + out * 1.0 - Vector((0, 0, 0.15))],
                  lambda t: 0.08 * (1 - t * 0.8), ring.color, sides=4, proxy=False, smooth=False)

    orbs = Mesh("AuraTempest_Orbs", "Neon", (235, 245, 255))
    for i in range(3):
        a = i / 3 * TAU + 0.5
        c = polar(2.9, a, 1.0 + 0.6 * math.sin(i * 2.0))
        orbs.ellipsoid(c, 0.34, u=10, v=6)
        for k in range(8):
            d = Vector((math.cos(k * 2.4) * math.sin(k * 1.1 + 1), math.sin(k * 2.4) * math.sin(k * 1.1 + 1),
                        math.cos(k * 1.1 + 1))).normalized()
            orbs.cone(c + d * 0.25, c + d * (0.75 + 0.2 * (k % 2)), 0.09, sides=4, segments=2, proxy=False, smooth=False)
    return [cage, ring, orbs]


# ---------------------------------------------------------------------
# 4. ABYSS
# ---------------------------------------------------------------------

def build_abyss():
    dark = (38, 22, 58)
    tendrils = Mesh("AuraAbyss_Tendrils", "SmoothPlastic", dark)
    for i in range(9):
        a = i / 9 * TAU
        h = 4.6 + 1.6 * math.sin(i * 2.7)
        base = polar(3.0, a, FEET)
        p1 = polar(3.5, a + 0.25, FEET + h * 0.4)
        p2 = polar(2.6, a + 0.6, FEET + h * 0.8)
        p3 = polar(1.5, a + 0.75, FEET + h)
        p4 = polar(1.2, a + 0.6, FEET + h - 0.6)
        pts = F.catmull([base, p1, p2, p3, p4], per=6)

        def col(t, ang, co):
            return F.mix(dark, (130, 60, 200), t ** 2.2)

        tendrils.tube(pts, lambda t: 0.38 * (1 - t) ** 0.8 + 0.03, col, sides=7, proxy_step=6)
        # Épines le long du tentacule
        for k in range(3, len(pts) - 6, 4):
            p = pts[k]
            out = Vector((p.x, p.y, 0)).normalized()
            t = k / len(pts)
            tendrils.cone(p, p + out * 0.55 * (1 - t) + Vector((0, 0, 0.35)), 0.11 * (1 - t) + 0.03,
                          color=(70, 40, 110), sides=4, segments=2, proxy=False)
        # Flaque d'ombre au pied
        tendrils.ellipsoid(base + Vector((0, 0, 0.05)), (0.75, 0.75, 0.12), dark, u=10, v=4, proxy=False)

    thorns = Mesh("AuraAbyss_Thorns", "SmoothPlastic", (20, 12, 30))
    thorns.torus((0, 0, 0.4), 2.35, 0.13, seg=40, sides=6, wave=lambda th: 1 + 0.35 * math.sin(th * 9))
    thorns.torus((0, 0, 0.4), 2.45, 0.09, seg=40, sides=5, rotation=rot(0, 0, 20),
                 wave=lambda th: 1 + 0.5 * math.sin(th * 7 + 1), proxy=False)
    for i in range(20):
        a = i / 20 * TAU
        b = polar(2.4, a, 0.4)
        d = (polar(1, a + 0.5) + Vector((0, 0, 0.5 if i % 2 else -0.5))).normalized()
        thorns.cone(b, b + d * (0.75 if i % 2 else 0.5), 0.1, tip_color=(120, 50, 190), sides=4, segments=2,
                    proxy=False)

    eyes = Mesh("AuraAbyss_Eyes", "Neon", (190, 70, 255))
    for i in range(7):
        a = i / 7 * TAU + 0.3
        c = polar(2.75 + 0.3 * math.sin(i * 1.9), a, -1.6 + (i * 53 % 45) / 10)
        Rm = F.look_rot(polar(1, a))
        # Oeil : amande lumineuse + pupille fendue (creux sombre impossible en néon : on la met en relief)
        eyes.ellipsoid(c, (0.42, 0.2, 0.09), rotation=Rm, u=10, v=6, proxy=True)
        eyes.ellipsoid(c + polar(0.08, a), (0.07, 0.2, 0.05), rotation=Rm, u=6, v=4, proxy=False)
        for sgn in (1, -1):
            tail_dir = Rm @ Vector((sgn, 0.25, 0))
            eyes.cone(c + Rm @ Vector((0.34 * sgn, 0, 0)), c + tail_dir * 0.85, 0.07, sides=4, segments=2,
                      proxy=False)
    return [tendrils, thorns, eyes]


# ---------------------------------------------------------------------
# 5. ARCANE
# ---------------------------------------------------------------------

GLYPHS = [
    [((0, 0), (0, 1)), ((0, 1), (0.5, 0.6)), ((0.5, 0.6), (0, 0.4))],
    [((0, 0), (0.5, 1)), ((0.5, 1), (1, 0)), ((0.2, 0.4), (0.8, 0.4))],
    [((0, 1), (0.6, 0.5)), ((0.6, 0.5), (0, 0)), ((0.6, 1), (0.6, 0))],
    [((0.3, 0), (0.3, 1)), ((0, 0.7), (0.6, 0.7)), ((0, 0.3), (0.6, 0.3))],
    [((0, 0), (0.6, 1)), ((0.6, 0), (0, 1))],
    [((0, 0), (0, 1)), ((0, 1), (0.6, 1)), ((0.6, 1), (0.6, 0.5)), ((0.6, 0.5), (0, 0.5))],
    [((0.3, 0), (0.3, 1)), ((0.3, 1), (0, 0.6)), ((0.3, 1), (0.6, 0.6))],
    [((0, 0), (0.3, 1)), ((0.3, 1), (0.6, 0)), ((0.6, 0), (0, 0.6)), ((0, 0.6), (0.6, 0.6))],
]


def bar(m, a, b, width, thick, proxy=False):
    a, b = Vector(a), Vector(b)
    d = b - a
    x = d.normalized()
    z = Vector((0, 0, 1))
    if abs(x.dot(z)) > 0.95:
        z = Vector((0, 1, 0))
    y = z.cross(x).normalized()
    z = x.cross(y)
    R = F.Matrix((x, y, z)).transposed()
    m.box((a + b) / 2, (d.length + width * 0.6, width, thick), rotation=R, proxy=proxy)


def glyph(m, index, center, radial, size, thick, z):
    """Dessine une rune (suite de traits) orientée vers l'extérieur du cercle."""
    radial = Vector(radial).normalized()
    tang = Vector((-radial.y, radial.x, 0))
    for (x0, y0), (x1, y1) in GLYPHS[index % len(GLYPHS)]:
        a = Vector(center) + tang * (x0 - 0.3) * size + radial * (y0 - 0.5) * size
        b = Vector(center) + tang * (x1 - 0.3) * size + radial * (y1 - 0.5) * size
        a.z = b.z = z
        bar(m, a, b, size * 0.13, thick)


def star(m, radius, points, skip, z, width, thick, phase=0.0, proxy=True):
    for i in range(points):
        a = polar(radius, phase + i / points * TAU, z)
        b = polar(radius, phase + (i + skip) / points * TAU, z)
        bar(m, a, b, width, thick, proxy=proxy)


def build_arcane():
    circle = Mesh("AuraArcane_Circle", "Neon", (190, 120, 255))
    z = FEET + 0.12
    circle.torus((0, 0, z), 4.1, 0.09, flat=0.5, seg=64, sides=6)
    circle.torus((0, 0, z), 3.25, 0.06, flat=0.5, seg=56, sides=6, proxy=False)
    circle.torus((0, 0, z), 1.45, 0.06, flat=0.5, seg=32, sides=6, proxy=False)
    star(circle, 3.25, 6, 2, z, 0.11, 0.09)  # hexagramme
    star(circle, 1.45, 3, 1, z, 0.08, 0.09, phase=0.5, proxy=False)
    for i in range(12):
        a = i / 12 * TAU + TAU / 24
        glyph(circle, i, polar(3.68, a), polar(1, a), 0.62, 0.09, z)
    for i in range(6):
        a = i / 6 * TAU
        c = polar(3.25, a, z)
        circle.torus(c, 0.3, 0.05, flat=0.6, seg=14, sides=5, proxy=False)
        circle.crystal(c, c + Vector((0, 0, 0.75)), 0.13, sides=4, proxy=False)

    orbit = Mesh("AuraArcane_Orbit", "Neon", (120, 200, 255))
    orbit.torus((0, 0, 0), 2.9, 0.05, seg=56, sides=5)
    orbit.torus((0, 0, 0), 3.15, 0.035, seg=56, sides=5, proxy=False)
    for i in range(8):
        a = i / 8 * TAU
        c = polar(3.02, a)
        d = polar(1, a)
        t = Vector((-d.y, d.x, 0))
        R = F.Matrix((t, Vector((0, 0, 1)), d)).transposed()
        # Pierre runique : plaque + glyphe en relief sur la face extérieure
        orbit.box(c, (0.62, 0.86, 0.14), rotation=R, bevel=0.05, proxy=True)
        for (x0, y0), (x1, y1) in GLYPHS[(i + 3) % len(GLYPHS)]:
            a0 = c + t * (x0 - 0.3) * 0.5 + Vector((0, 0, (y0 - 0.5) * 0.6)) + d * 0.09
            b0 = c + t * (x1 - 0.3) * 0.5 + Vector((0, 0, (y1 - 0.5) * 0.6)) + d * 0.09
            orbit.tube([a0, b0], 0.035, sides=4, proxy=False, smooth=False)

    sigil = Mesh("AuraArcane_Sigil", "Neon", (255, 215, 130))
    zs = HEAD + 1.3
    sigil.torus((0, 0, zs), 1.35, 0.05, flat=0.6, seg=36, sides=5)
    sigil.torus((0, 0, zs), 0.6, 0.04, flat=0.6, seg=20, sides=5, proxy=False)
    star(sigil, 1.35, 5, 2, zs, 0.07, 0.07)  # pentagramme
    for i in range(5):
        a = i / 5 * TAU
        c = polar(1.35, a, zs)
        sigil.crystal(c - Vector((0, 0, 0.28)), c + Vector((0, 0, 0.42)), 0.11, sides=4, proxy=False)
    return [circle, orbit, sigil]


# ---------------------------------------------------------------------
# 6. SERAPH
# ---------------------------------------------------------------------

def build_wing(name, side):
    """Aile de lumière : bras + 2 rangées de plumes. side = +1 (droite) ou -1 (gauche)."""
    m = Mesh(name, "Neon", (255, 240, 190), transparency=0.08)
    root = Vector((0.35 * side, -0.75, 0.9))
    elbow = Vector((2.3 * side, -1.15, 2.7))
    wrist = Vector((4.6 * side, -1.3, 2.2))
    arm = F.catmull([root, elbow, wrist], per=8)
    m.tube(arm, lambda t: 0.2 * (1 - t * 0.6), sides=6, proxy_step=4)
    n = 14
    for i in range(n):
        t = i / (n - 1)
        p = arm[min(len(arm) - 1, int(t * (len(arm) - 1)))]
        # Les plumes s'ouvrent en éventail : vers le bas près du corps, vers l'extérieur au bout.
        ang = math.radians(lerp_deg(-96, -18, t ** 0.85))
        d = Vector((math.cos(ang) * side, -0.12, math.sin(ang)))
        length = 2.3 + 2.3 * math.sin(t * math.pi * 0.85 + 0.25)
        tip = p + d * length
        ctrl = p + d * length * 0.5 + Vector((0.5 * side * (1 - t), -0.25, -0.2))
        m.cone(p, tip, 0.5, bend=ctrl, tip_color=(255, 255, 255), sides=6, segments=6, flat=0.16, power=0.5,
               proxy=i % 2 == 0, up=(0, 1, 0))
        # Rachis de la plume (nervure centrale en relief)
        m.tube([p + Vector((0, -0.07, 0)), ctrl + Vector((0, -0.07, 0)), tip], lambda t: 0.05 * (1 - t), sides=4,
               proxy=False)
        # Rangée de couverture, plus courte, par-dessus
        tip2 = p + d * length * 0.48 + Vector((0, 0.16, 0))
        m.cone(p + Vector((0, 0.1, 0)), tip2, 0.46, tip_color=(255, 215, 120), sides=6, segments=4, flat=0.2,
               power=0.5, proxy=False, up=(0, 1, 0))
    m.ellipsoid(root, 0.3, u=8, v=6, proxy=False)
    return m, root


def lerp_deg(a, b, t):
    return a + (b - a) * t


def build_seraph():
    right, hinge_r = build_wing("AuraSeraph_WingR", 1)
    left, hinge_l = build_wing("AuraSeraph_WingL", -1)
    right.hinge, left.hinge = hinge_r, hinge_l

    halo = Mesh("AuraSeraph_Halo", "Neon", (255, 225, 120))
    zh = HEAD + 1.0
    halo.torus((0, 0, zh), 1.3, 0.1, flat=0.7, seg=40, sides=7)
    halo.torus((0, 0, zh), 1.02, 0.04, flat=0.7, seg=32, sides=5, proxy=False)
    for i in range(16):
        a = i / 16 * TAU
        b = polar(1.36, a, zh)
        ln = 0.95 if i % 2 == 0 else 0.5
        halo.cone(b, b + polar(ln, a), 0.1, sides=4, segments=2, flat=0.5, proxy=i % 4 == 0)
    return [left, right, halo]


# ---------------------------------------------------------------------
# Export
# ---------------------------------------------------------------------

AURAS = [
    ("AuraInferno", build_inferno),
    ("AuraGlacier", build_glacier),
    ("AuraTempest", build_tempest),
    ("AuraAbyss", build_abyss),
    ("AuraArcane", build_arcane),
    ("AuraSeraph", build_seraph),
]


def dummy():
    """Silhouette grise du personnage, seulement pour l'aperçu."""
    m = Mesh("Apercu_Personnage", "SmoothPlastic", (120, 125, 140))
    m.box((0, 0, 0.0), (2, 1, 2), bevel=0.12)
    m.box((0, 0, 1.75), (1.2, 1.2, 1.2), bevel=0.25)
    for s in (-1, 1):
        m.box((1.5 * s, 0, 0.0), (1, 1, 2), bevel=0.12)
        m.box((0.5 * s, 0, -2.0), (1, 1, 2), bevel=0.12)
    return m.to_object()


def shapes_luau(all_layers):
    L = ["-- GÉNÉRÉ par blender/fantasy/auras_fantasy.py : ne pas modifier à la main.",
         "-- Géométrie des couches des auras fantasy, pour un personnage de taille x1.",
         "--   Size / Center : boîte englobante de la mesh (centre = position par rapport au corps)",
         "--   Hinge         : charnière des ailes (par rapport au centre de la couche)",
         "--   Proxies       : forme de secours en Parts, tant que le .fbx n'est pas importé",
         "--                   forme (1 boule, 2 cylindre, 3 bloc), position (3), quaternion (4), taille (3)",
         "return {"]
    for m in all_layers:
        lo, hi = m.bounds()
        c = (lo + hi) / 2
        L.append(f"\t{m.name} = {{")
        L.append(f"\t\tSize = {F.size3(lo, hi)},")
        L.append(f"\t\tCenter = {F.vec3(c)},")
        L.append(f"\t\tTriangles = {m.triangles()},")
        if getattr(m, "hinge", None) is not None:
            L.append(f"\t\tHinge = {F.vec3(m.hinge - c)},")
        rows = []
        for shape, mat, size, _c in m.proxies:
            p = F.to_roblox(mat.to_translation() - c)
            q = F.quat_to_roblox(mat.to_quaternion())
            sz = (size[0], size[2], size[1])
            code = {"B": 1, "C": 2, "K": 3}[shape]
            vals = [str(code)] + [F.num(x, 2) for x in p] + [F.num(x, 3) for x in q] + [F.num(max(0.05, x), 2) for x in sz]
            rows.append("{" + ",".join(vals) + "}")
        L.append("\t\tProxies = {")
        for i in range(0, len(rows), 4):
            L.append("\t\t\t" + ",".join(rows[i:i + 4]) + ",")
        L.append("\t\t},")
        L.append("\t},")
    L.append("}")
    return "\n".join(L) + "\n"


def main(render=True):
    all_layers = []
    out_dir = F.EXPORT_DIR
    for name, builder in AURAS:
        F.clear_scene()
        layers = builder()
        objects = [m.to_object() for m in layers]
        for m in layers:
            print(f"[Aura] {m.name}: {m.triangles()} triangles, {len(m.proxies)} proxys")
        F.export_fbx(objects, os.path.join(out_dir, name + ".fbx"))
        all_layers.extend(layers)
        if render:
            dummy()
            F.setup_render(target=(0, 0, 0.2), distance=17, azimuth=205, elevation=20, width=900, height=900,
                           samples=40, sky=((0.02, 0.02, 0.035), (0.03, 0.035, 0.06)), sun=1.6, ground_z=FEET,
                           emission=1.1)
            F.render(os.path.join(F.PREVIEW_DIR, name + ".png"))
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(F.BLEND_DIR, name + ".blend"))
    F.write_luau(os.path.join(F.LUAU_DIR, "AuraShapes.lua"), shapes_luau(all_layers))


if __name__ == "__main__":
    main(render="--no-render" not in sys.argv)
