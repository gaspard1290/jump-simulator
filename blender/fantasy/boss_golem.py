"""
boss_golem.py : RUNARK, le golem des arcanes.

    blender --background --python blender/fantasy/boss_golem.py

Colosse de pierre tenu par la magie : les blocs flottent sans se
toucher autour d'un coeur de cristal. Tablettes runiques, bandes d'or,
mousse, cristaux sur le dos et les épaules, anneau de pierres runiques
en orbite. 16 os : comme les blocs flottent, les animations déplacent
aussi les os (le golem s'assemble à l'apparition et se disloque à la mort).

Repère : pieds au sol (z = 0), le golem regarde vers +Y, 1 unité = 1 stud.
"""

import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import fx_common as F  # noqa: E402
import creature as C  # noqa: E402
from fx_common import Vector, keys, lerp, mix, rot, shade  # noqa: E402
from auras_fantasy import GLYPHS  # noqa: E402

TAU = math.tau

STONE = (104, 110, 130)
STONE_DARK = (62, 66, 84)
STONE_LIGHT = (150, 156, 172)
MOSS = (74, 122, 70)
GOLD = (210, 164, 70)
CRYSTAL = (70, 225, 255)
CRYSTAL_HOT = (215, 250, 255)
RUNE = (120, 240, 255)
VIOLET = (170, 110, 255)

SIDES = (("R", 1), ("L", -1))


def clamp01(x):
    return max(0.0, min(1.0, x))


def stone(co):
    """Pierre : plus claire sur le dessus, veinée par le bruit (ajouté ensuite)."""
    return STONE


def boulder(m, center, radii, rotation=None, squash=0.45, subdiv=3, rough=0.2, color=None, proxy=True):
    c = Vector(center)
    rz = radii[2] if not isinstance(radii, (int, float)) else radii

    def col(co):
        k = clamp01((co.z - c.z) / rz * 0.5 + 0.5)
        return mix(STONE_DARK, color or STONE, 0.25 + 0.75 * k)

    m.rock(center, radii, col, rotation=rotation, subdiv=subdiv, rough=rough, squash=squash, proxy=proxy)


def moss(m, center, radii, rotation=None):
    m.ellipsoid(center, radii, lambda co: shade(MOSS, 0.8 + 0.4 * F.noise.noise(co * 1.3)), rotation=rotation, u=12, v=6, bump=0.35,
                bump_scale=2.2, proxy=False, smooth=False)


def tablet(m, g, center, normal, size, glyph, up=(0, 0, 1)):
    """Tablette runique : dalle taillée (pierre) + glyphe lumineux (néon)."""
    n = Vector(normal).normalized()
    u = Vector(up)
    u = (u - n * u.dot(n)).normalized()
    s = u.cross(n).normalized()
    R = F.Matrix((s, n, u)).transposed()  # local x = côté, y = normale, z = haut
    c = Vector(center)
    m.box(c, (size, size * 0.22, size * 1.3), STONE_LIGHT, rotation=R, bevel=size * 0.07, proxy=False)
    for (x0, y0), (x1, y1) in GLYPHS[glyph % len(GLYPHS)]:
        a = c + s * (x0 - 0.3) * size * 0.8 + u * (y0 - 0.5) * size * 0.95 + n * size * 0.13
        b = c + s * (x1 - 0.3) * size * 0.8 + u * (y1 - 0.5) * size * 0.95 + n * size * 0.13
        g.tube([a, b], size * 0.06, RUNE, sides=4, proxy=False, smooth=False)


def crystals(g, base, direction, count, length, radius, seed=0, proxy=True):
    """Bouquet de cristaux qui pousse dans une direction."""
    import random
    rng = random.Random(seed)
    d = Vector(direction).normalized()
    side = d.orthogonal().normalized()
    side2 = d.cross(side)
    for i in range(count):
        a = i / count * TAU + rng.uniform(-0.3, 0.3)
        k = 0.0 if i == 0 else rng.uniform(0.45, 0.8)
        off = (side * math.cos(a) + side2 * math.sin(a)) * k
        b = Vector(base) + off * radius * 1.6
        ln = length * (1.0 if i == 0 else rng.uniform(0.45, 0.75))
        tip = b + (d + off * 0.7).normalized() * ln
        g.crystal(b - d * radius, tip, radius * (1.0 if i == 0 else 0.62), CRYSTAL, tip_color=CRYSTAL_HOT, proxy=proxy and i < 2)


def cracks(g, center, radii, count, seed, color=RUNE):
    """Fissures lumineuses à la surface d'un bloc (lignes brisées)."""
    import random
    rng = random.Random(seed)
    c = Vector(center)
    for _ in range(count):
        th = rng.uniform(0, TAU)
        ph = rng.uniform(0.5, 2.4)
        pts = []
        for j in range(5):
            d = Vector((math.sin(ph) * math.cos(th), math.sin(ph) * math.sin(th), math.cos(ph)))
            pts.append(c + Vector((d.x * radii[0], d.y * radii[1], d.z * radii[2])) * 0.93)
            th += rng.uniform(-0.3, 0.3)
            ph += rng.uniform(0.12, 0.3)
        g.tube(pts, lambda t: 0.16 * math.sin(t * math.pi) + 0.05, color, sides=4, proxy=False, smooth=False)


def build():
    F.clear_scene()
    rig = F.Rig("Golem")

    rig.bone("Root", (0, 0, 11.0))
    rig.bone("Torso", (0, 0, 16.0), "Root")
    rig.bone("Core", (0, 2.6, 17.6), "Torso")
    rig.bone("Head", (0, 0.6, 25.2), "Torso")
    rig.bone("Orbit", (0, 0, 18.0), "Root")

    # ------------------------------------------------------------------
    # Bassin
    # ------------------------------------------------------------------
    m = rig.mesh("Pelvis", "Root", "Slate", STONE, smooth=False)
    g = rig.mesh("PelvisGlow", "Root", "Neon", RUNE)
    boulder(m, (0, 0, 10.6), (4.0, 3.0, 2.3), squash=0.5)
    boulder(m, (0, 0, 8.4), (2.2, 1.9, 1.5), rotation=rot(0, 0, 20), squash=0.3, subdiv=2)
    m.torus((0, 0, 11.3), 4.05, 0.36, GOLD, seg=6, sides=4, flat=1.6, rotation=rot(0, 0, 30), proxy=False)
    tablet(m, g, (0, 3.15, 10.6), (0, 1, 0), 1.7, 3)
    cracks(g, (0, 0, 10.6), (4.0, 3.0, 2.3), 4, 11)
    m.tint_noise(0.14, 0.45)
    m.dirt(0.5)

    # ------------------------------------------------------------------
    # Torse : deux blocs d'épaules, cage ouverte autour du coeur
    # ------------------------------------------------------------------
    m = rig.mesh("Torso", "Torso", "Slate", STONE, smooth=False)
    g = rig.mesh("TorsoGlow", "Torso", "Neon", RUNE)
    boulder(m, (0, -1.2, 18.6), (6.4, 3.4, 5.0), squash=0.5)  # dos
    boulder(m, (0, 0.6, 22.2), (7.4, 3.9, 2.6), squash=0.55)  # épaules
    boulder(m, (0, 0.4, 14.4), (4.6, 3.3, 2.0), squash=0.5)  # ventre
    for sx in (-1, 1):
        boulder(m, (3.9 * sx, 1.9, 19.0), (2.2, 2.3, 3.6), rotation=rot(0, 8 * sx, -12 * sx), squash=0.5)  # côtes
        boulder(m, (5.3 * sx, -1.9, 22.6), (2.5, 2.3, 2.3), rotation=rot(0, 20 * sx, 0), squash=0.3, subdiv=2)
        moss(m, (4.6 * sx, 0.3, 24.3), (2.6, 2.3, 0.7))
        tablet(m, g, (4.2 * sx, 4.05, 21.0), (0.25 * sx, 1, 0.1), 1.5, 1 + (sx > 0))
        # Cristaux du dos
        crystals(g, (3.4 * sx, -3.9, 21.4), (0.45 * sx, -0.8, 0.7), 5, 6.5, 0.85, seed=3 + sx)
    crystals(g, (0, -4.3, 19.5), (0, -1, 0.45), 6, 5.0, 0.8, seed=9)
    # Anneau d'or brisé autour du coeur
    m.torus((0, 3.1, 17.6), 2.75, 0.34, GOLD, rotation=rot(90, 0, 0), seg=8, sides=4, flat=1.5, proxy=False)
    for i in range(8):
        a = i / 8 * TAU
        m.cone((math.cos(a) * 2.75, 3.3, 17.6 + math.sin(a) * 2.75), (math.cos(a) * 3.9, 3.7, 17.6 + math.sin(a) * 3.9), 0.36, GOLD,
               sides=4, segments=2, proxy=False, smooth=False)
    cracks(g, (0, -1.2, 18.6), (6.4, 3.4, 5.0), 6, 21)
    cracks(g, (0, 0.6, 22.2), (7.4, 3.9, 2.6), 5, 22, color=VIOLET)
    m.tint_noise(0.14, 0.4)
    m.dirt(0.5)

    # Coeur : cristal suspendu, il tourne sur lui-même
    core = Vector((0, 2.6, 17.6))
    g = rig.mesh("Core", "Core", "Neon", CRYSTAL)
    g.crystal(core - Vector((0, 0, 0.2)), core + Vector((0, 0, 2.4)), 1.15, CRYSTAL, tip_color=CRYSTAL_HOT)
    g.crystal(core + Vector((0, 0, 0.2)), core - Vector((0, 0, 2.4)), 1.15, CRYSTAL, tip_color=CRYSTAL_HOT, proxy=False)
    for i in range(4):
        a = i / 4 * TAU + 0.4
        d = Vector((math.cos(a), math.sin(a), 0))
        g.crystal(core + d * 0.9, core + d * 2.1 + Vector((0, 0, 0.3 if i % 2 else -0.3)), 0.34, VIOLET, tip_color=CRYSTAL_HOT, proxy=False)
    rig.points["Core"] = core

    # ------------------------------------------------------------------
    # Tête
    # ------------------------------------------------------------------
    hc = Vector((0, 0.9, 27.0))
    m = rig.mesh("Head", "Head", "Slate", STONE, smooth=False)
    g = rig.mesh("HeadGlow", "Head", "Neon", RUNE)
    boulder(m, hc, (2.6, 2.5, 2.3), squash=0.6)
    boulder(m, hc + Vector((0, 1.3, -1.9)), (1.9, 1.5, 1.0), squash=0.5, subdiv=2)  # mâchoire
    boulder(m, hc + Vector((0, 1.9, 1.0)), (2.5, 0.9, 0.7), squash=0.6, subdiv=2, color=STONE_LIGHT)  # arcade
    for sx in (-1, 1):
        g.box(hc + Vector((1.05 * sx, 2.3, 0.15)), (1.0, 0.5, 0.5), RUNE, rotation=rot(0, 14 * sx, 0), proxy=True)  # yeux
        g.cone(hc + Vector((1.6 * sx, 2.2, 0.25)), hc + Vector((2.9 * sx, 1.6, 1.3)), 0.16, RUNE, sides=4, segments=2, proxy=False)
        boulder(m, hc + Vector((2.5 * sx, 0.2, 0.2)), (0.9, 1.3, 1.5), rotation=rot(0, 16 * sx, 0), squash=0.4, subdiv=2, proxy=False)
        for j in range(3):  # dents de pierre
            m.cone(hc + Vector(((0.4 + 0.5 * j) * sx, 2.5, -1.5)), hc + Vector(((0.4 + 0.5 * j) * sx, 2.7, -0.75)), 0.26, STONE_LIGHT,
                   sides=4, segments=2, proxy=False, smooth=False)
    moss(m, hc + Vector((-0.6, -0.4, 2.2)), (1.7, 1.6, 0.5))
    # Couronne de cristaux = point faible
    for i in range(7):
        a = i / 7 * TAU + 0.2
        r = 1.5
        b = hc + Vector((math.cos(a) * r, -0.3 + math.sin(a) * r, 1.9))
        g.crystal(b, b + Vector((math.cos(a) * 0.9, math.sin(a) * 0.9, 2.3 + 0.9 * (i % 2))), 0.48, CRYSTAL, tip_color=CRYSTAL_HOT, proxy=i % 2 == 0)
    g.crystal(hc + Vector((0, -0.3, 1.8)), hc + Vector((0, -0.3, 5.6)), 0.8, VIOLET, tip_color=CRYSTAL_HOT)
    tablet(m, g, hc + Vector((0, 2.55, 1.05)), (0, 1, 0.15), 0.8, 6)
    m.tint_noise(0.14, 0.5)
    m.dirt(0.5)
    rig.points["WeakSpot"] = hc + Vector((0, -0.3, 5.8))
    rig.points["HeadTop"] = hc + Vector((0, -0.3, 5.6))
    rig.points["Mouth"] = hc + Vector((0, 3.0, -1.0))

    # ------------------------------------------------------------------
    # Bras : épaule, avant-bras, poing (blocs séparés, flottants)
    # ------------------------------------------------------------------
    for name, sx in SIDES:
        sh = Vector((10.3 * sx, 0.2, 22.4))
        el = Vector((11.6 * sx, 0.4, 15.6))
        fs = Vector((12.0 * sx, 1.4, 8.2))
        rig.bone(f"Shoulder{name}", sh, "Torso")
        rig.bone(f"Forearm{name}", el, f"Shoulder{name}")
        rig.bone(f"Fist{name}", fs, f"Forearm{name}")

        m = rig.mesh(f"Shoulder{name}", f"Shoulder{name}", "Slate", STONE, smooth=False)
        g = rig.mesh(f"Shoulder{name}Glow", f"Shoulder{name}", "Neon", RUNE)
        boulder(m, sh + Vector((0, 0, 0.3)), (3.5, 3.4, 3.2), rotation=rot(0, 12 * sx, 10), squash=0.45)
        boulder(m, sh + Vector((0.5 * sx, 0.2, -3.7)), (2.1, 2.2, 1.7), squash=0.4, subdiv=2)
        moss(m, sh + Vector((0.3 * sx, -0.4, 3.0)), (2.6, 2.4, 0.6))
        crystals(g, sh + Vector((1.2 * sx, -0.6, 2.4)), (0.75 * sx, -0.2, 1), 5, 6.0, 0.8, seed=30 + sx)
        tablet(m, g, sh + Vector((0.4 * sx, 3.2, 0.3)), (0.1 * sx, 1, 0.05), 1.7, 4 + (sx > 0))
        cracks(g, sh, (3.5, 3.4, 3.2), 4, 40 + sx)
        m.tint_noise(0.14, 0.4)
        m.dirt(0.5)

        m = rig.mesh(f"Forearm{name}", f"Forearm{name}", "Slate", STONE, smooth=False)
        g = rig.mesh(f"Forearm{name}Glow", f"Forearm{name}", "Neon", RUNE)
        mid = el.lerp(fs, 0.42)
        boulder(m, mid, (2.5, 2.5, 3.6), rotation=rot(-6, 4 * sx, 0), squash=0.55)
        for k in (0.2, 0.68):
            m.torus(el.lerp(fs, k), 2.75, 0.34, GOLD, rotation=F.look_rot(fs - el), seg=6, sides=4, flat=1.7, proxy=k < 0.5)
        for j in range(3):
            b0 = mid + Vector((2.2 * sx, -0.5, 1.6 - j * 1.6))
            m.cone(b0, b0 + Vector((2.0 * sx, -0.6, 0.6)), 0.6, STONE_LIGHT, tip_color=STONE_DARK, sides=4, segments=2, proxy=False,
                   smooth=False)
        cracks(g, mid, (2.5, 2.5, 3.6), 4, 50 + sx, color=VIOLET)
        m.tint_noise(0.14, 0.4)
        m.dirt(0.5)

        m = rig.mesh(f"Fist{name}", f"Fist{name}", "Slate", STONE, smooth=False)
        g = rig.mesh(f"Fist{name}Glow", f"Fist{name}", "Neon", RUNE)
        fc = fs + Vector((0, 0.3, -2.0))
        boulder(m, fc, (3.3, 3.2, 3.0), squash=0.6)
        for j in range(4):  # phalanges
            boulder(m, fc + Vector(((-1.9 + j * 1.27), 2.6, -0.9)), (0.8, 1.2, 1.5), squash=0.5, subdiv=2, color=STONE_LIGHT, proxy=False)
        boulder(m, fc + Vector((2.9 * sx * -1, 1.2, 0.2)), (0.9, 1.4, 1.2), squash=0.5, subdiv=2, color=STONE_LIGHT, proxy=False)  # pouce
        tablet(m, g, fc + Vector((2.95 * sx, 0, 0.2)), (sx, 0, 0), 1.6, 7 - (sx > 0))
        cracks(g, fc, (3.3, 3.2, 3.0), 3, 60 + sx)
        m.tint_noise(0.14, 0.4)
        m.dirt(0.5)

    # ------------------------------------------------------------------
    # Jambes : cuisse + pied massif
    # ------------------------------------------------------------------
    for name, sx in SIDES:
        hp = Vector((3.6 * sx, 0, 9.4))
        ft = Vector((4.0 * sx, 0.2, 4.2))
        rig.bone(f"Thigh{name}", hp, "Root")
        rig.bone(f"Foot{name}", ft, f"Thigh{name}")
        m = rig.mesh(f"Thigh{name}", f"Thigh{name}", "Slate", STONE, smooth=False)
        g = rig.mesh(f"Thigh{name}Glow", f"Thigh{name}", "Neon", RUNE)
        boulder(m, hp + Vector((0.2 * sx, 0.1, -2.0)), (2.2, 2.3, 2.6), squash=0.5)
        m.torus(hp + Vector((0.2 * sx, 0.1, -2.0)), 2.4, 0.3, GOLD, seg=6, sides=4, flat=1.6, proxy=False)
        cracks(g, hp + Vector((0.2 * sx, 0.1, -2.0)), (2.2, 2.3, 2.6), 3, 70 + sx)
        m.tint_noise(0.14, 0.4)
        m.dirt(0.5)
        m = rig.mesh(f"Foot{name}", f"Foot{name}", "Slate", STONE, smooth=False)
        g = rig.mesh(f"Foot{name}Glow", f"Foot{name}", "Neon", RUNE)
        boulder(m, ft + Vector((0, 0.2, -1.7)), (2.7, 2.9, 2.5), squash=0.6)
        boulder(m, ft + Vector((0, 2.9, -3.0)), (2.4, 2.0, 1.25), squash=0.6, subdiv=2, color=STONE_LIGHT)
        for j in range(3):
            m.cone(ft + Vector(((-1.3 + j * 1.3), 4.2, -3.4)), ft + Vector(((-1.5 + j * 1.5), 5.6, -4.0)), 0.6, STONE_LIGHT,
                   tip_color=STONE_DARK, sides=4, segments=2, proxy=False, smooth=False)
        tablet(m, g, ft + Vector((0, 3.05, -1.2)), (0, 1, 0.25), 1.3, name == "R" and 2 or 5)
        moss(m, ft + Vector((0.5 * sx, -0.6, 0.7)), (1.9, 1.9, 0.5))
        m.tint_noise(0.14, 0.4)
        m.dirt(0.5)

    # ------------------------------------------------------------------
    # Orbite : pierres runiques qui tournent autour du torse
    # ------------------------------------------------------------------
    m = rig.mesh("Orbit", "Orbit", "Slate", STONE_LIGHT, smooth=False)
    g = rig.mesh("OrbitGlow", "Orbit", "Neon", RUNE)
    Rt = rot(14, 8, 0)
    oc = Vector((0, 0, 18.0))
    g.torus(oc, 13.6, 0.1, RUNE, rotation=Rt, seg=72, sides=4)
    for i in range(8):
        a = i / 8 * TAU
        p = oc + Rt @ Vector((math.cos(a) * 13.6, math.sin(a) * 13.6, 0))
        d = (Rt @ Vector((math.cos(a), math.sin(a), 0))).normalized()
        if i % 2 == 0:
            m.rock(p, (1.2, 1.2, 1.6), lambda co: mix(STONE_DARK, STONE_LIGHT, clamp01((co.z - p.z) / 3 + 0.5)), rotation=rot(i * 20, i * 35, 0),
                   subdiv=2, squash=0.5)
            tablet(m, g, p + d * 0.95, d, 0.95, i)
        else:
            g.crystal(p - Vector((0, 0, 1.3)), p + Vector((0, 0, 1.6)), 0.55, VIOLET, tip_color=CRYSTAL_HOT)
            g.crystal(p + Vector((0, 0, -1.0)), p - Vector((0, 0, 2.0)), 0.45, VIOLET, tip_color=CRYSTAL_HOT, proxy=False)
    m.tint_noise(0.14, 0.5)
    m.dirt(0.5)

    animations(rig)
    return rig


# ---------------------------------------------------------------------
# Animations
# ---------------------------------------------------------------------

FLOATERS = ["Torso", "Head", "ShoulderR", "ShoulderL", "ForearmR", "ForearmL", "FistR", "FistL", "ThighR", "ThighL", "FootR", "FootL"]


def hover(t, period=4.0, k=1.0):
    """Chaque bloc flotte à son rythme."""
    pose = {}
    for i, b in enumerate(FLOATERS):
        ph = i * 1.7
        amp = 0.0 if b.startswith(("Foot", "Thigh")) else 0.28
        pose[b] = ((1.2 * math.sin(TAU * t / period + ph) * k, 0, 1.0 * math.cos(TAU * t / period + ph * 0.7) * k),
                   (0, 0, amp * math.sin(TAU * t / period + ph) * k))
    pose["Head"] = ((2.0 * math.sin(TAU * t / period) * k, 0, 6.0 * math.sin(TAU * t / (period * 2)) * k), (0, 0, 0.45 * math.sin(TAU * t / period + 1) * k))
    return pose


def spin(t, period_orbit=8.0, period_core=2.0):
    return {"Orbit": (0, 0, -360.0 * t / period_orbit), "Core": (0, 0, 360.0 * t / period_core)}


def arms(forward_r=0.0, forward_l=0.0, out=0.0, elbow=0.0):
    return {"ShoulderR": (forward_r, -out, 0), "ShoulderL": (forward_l, out, 0), "ForearmR": (elbow, 0, 0), "ForearmL": (elbow, 0, 0)}


def scatter(k, seed=0, spread=1.0):
    """Écarte les blocs du corps (k = 0 : assemblé, 1 : dispersé)."""
    import random
    rng = random.Random(seed)
    pose = {}
    for b in FLOATERS + ["Core"]:
        d = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(0.1, 1))).normalized()
        dist = rng.uniform(16, 34) * spread
        r = (rng.uniform(-220, 220), rng.uniform(-220, 220), rng.uniform(-220, 220))
        pose[b] = (tuple(a * k for a in r), tuple(c * dist * k for c in d))
    return pose


def animations(rig):
    def idle(t):
        return C.combine(hover(t, 4.0), spin(t, 8.0, 2.0), arms(out=3 + 2 * math.sin(TAU * t / 4.0), elbow=4))

    def spawn(t):
        # Les blocs tombent du ciel et s'assemblent autour du coeur.
        pose = {}
        order = ["FootR", "FootL", "ThighR", "ThighL", "Torso", "ShoulderR", "ShoulderL", "ForearmR", "ForearmL", "FistR", "FistL", "Head", "Core"]
        sc = scatter(1.0, seed=5, spread=1.4)
        for i, b in enumerate(order):
            t0 = 0.12 * i
            k = 1 - F.smooth(clamp01((t - t0) / 1.5))
            bounce = -0.9 * C.env(t, t0 + 1.4, t0 + 1.9, 0.2)
            r, l = sc[b]
            pose[b] = (tuple(a * k for a in r), (l[0] * k, l[1] * k, abs(l[2]) * k * 1.6 + 30 * k + bounce))
        roar = C.env(t, 3.0, 4.0, 0.3)
        return C.combine(pose, spin(t, 2.0 + 6.0 * clamp01(t / 3.2), 0.8), arms(out=40 * roar, elbow=22 * roar, forward_r=-10 * roar, forward_l=-10 * roar),
                         {"Head": (14 * roar, 0, 0), "Root": ((0, 0, 0), (0, 0, -0.8 * C.env(t, 2.9, 3.3, 0.15)))})

    def attack1(t):
        # Lève les deux poings puis frappe le sol : onde de choc (Impact).
        up = keys(t, [(0, 0), (0.8, 170), (1.0, 176), (1.2, 62), (1.55, 60), (2.2, 0)])
        return C.combine(
            arms(forward_r=up, forward_l=up, out=keys(t, [(0, 0), (0.8, 16), (1.2, -6), (2.2, 0)]), elbow=keys(t, [(0, 0), (0.8, 34), (1.2, -6), (2.2, 0)])),
            {"Torso": ((keys(t, [(0, 0), (0.8, 14), (1.0, 16), (1.2, -30), (1.55, -28), (2.2, 0)]), 0, 0), (0, 0, keys(t, [(0, 0), (0.8, 1.2), (1.2, -2.2), (2.2, 0)]))),
             "Head": ((keys(t, [(0, 0), (0.8, 12), (1.2, 22), (2.2, 0)]), 0, 0), (0, 0, keys(t, [(0, 0), (0.8, 0.8), (1.2, -0.6), (2.2, 0)]))),
             "Root": ((0, 0, 0), (0, 0, keys(t, [(0, 0), (0.8, 0.6), (1.2, -1.6), (1.6, -1.2), (2.2, 0)])))},
            {f"Thigh{n}": (keys(t, [(0, 0), (1.2, 18), (2.2, 0)]), 0, 0) for n, _ in SIDES},
            {f"Foot{n}": (keys(t, [(0, 0), (1.2, -18), (2.2, 0)]), 0, 0) for n, _ in SIDES},
            spin(t, 3.0, 1.0), C.scaled(hover(t), 0.4),
        )

    def attack2(t):
        # Ouvre les bras : le coeur s'emballe et fait pleuvoir des cristaux (Cast).
        k = keys(t, [(0, 0), (0.7, 1), (1.9, 1), (2.6, 0)])
        pulse = math.sin(t * 18) * 0.5 * k
        return C.combine(
            arms(forward_r=-12 * k, forward_l=-12 * k, out=66 * k, elbow=26 * k),
            {"Torso": ((-12 * k, 0, 0), (0, 0, 1.6 * k)), "Head": ((16 * k, 0, 0), (0, 0, 1.4 * k)),
             "Core": ((0, 0, 0), (0, (2.6 + pulse) * k, 0.6 * k)),
             "FistR": ((0, 0, 60 * k), (1.5 * k, 0, 0)), "FistL": ((0, 0, -60 * k), (-1.5 * k, 0, 0))},
            {"Orbit": ((0, 0, -360 * (t / 8.0 + 1.6 * F.smooth(clamp01(t / 2.4)))), (0, 0, 3.0 * k)), "Core": (0, 0, 360 * (t / 2.0 + 3 * F.smooth(clamp01(t / 2.4))))},
            C.scaled(hover(t), 0.5),
        )

    def hit(t):
        k = keys(t, [(0, 0), (0.1, 1), (0.3, 0.35), (0.6, 0)])
        return C.combine(C.scaled(scatter(1.0, seed=8, spread=0.06), k), {"Head": ((-20 * k, 0, 8 * k), (0, -0.8 * k, 0.9 * k))},
                         arms(out=14 * k), spin(t, 8.0, 2.0))

    def rage(t):
        k = C.env(t, 0.0, 2.4, 0.4)
        return C.combine(C.scaled(scatter(1.0, seed=3, spread=0.12), k * (0.75 + 0.25 * math.sin(t * 14))),
                         arms(out=58 * k, elbow=30 * k, forward_r=-14 * k, forward_l=-14 * k),
                         {"Head": ((18 * k, 0, 0), (0, 0, 1.5 * k)), "Core": ((0, 0, 0), (0, 3.0 * k, 0))},
                         {"Orbit": (0, 0, -360 * (t / 8.0 + 2.0 * F.smooth(clamp01(t / 2.2)))), "Core": (0, 0, 360 * (t / 2.0 + 4 * F.smooth(clamp01(t / 2.2))))})

    def death(t):
        # La magie lâche : le coeur s'éteint, les blocs tremblent puis tombent.
        import random
        rng = random.Random(4)
        pose = {}
        shake = C.env(t, 0.0, 1.1, 0.25)
        dropped = {}  # chute déjà héritée du parent
        for i, b in enumerate(rig.bones):
            pivot, parent = rig.bones[b]
            leaf = b.startswith(("Head", "Fist", "Foot", "Core"))
            t0 = 0.9 + rng.uniform(0, 0.5)
            fall = clamp01((t - t0) / 0.9) ** 2  # chute accélérée
            settle = F.smooth(clamp01((t - t0) / 1.4))
            rest_z = rng.uniform(1.6, 3.4)
            turn = 150 if leaf else 22
            r = (rng.uniform(-turn, turn), rng.uniform(-turn, turn), rng.uniform(-90, 90) if leaf else rng.uniform(-20, 20))
            dx, dy = rng.uniform(-4.5, 4.5), rng.uniform(-4, 4)
            jit = (math.sin(t * 50 + i) * 0.25 * shake, math.cos(t * 43 + i * 2) * 0.25 * shake, 0)
            total = -(pivot.z - rest_z) * fall
            own = total - dropped.get(parent, 0.0)
            dropped[b] = total
            pose[b] = (tuple(a * settle for a in r), (dx * settle + jit[0], dy * settle + jit[1], own))
        return pose

    rig.anim("Idle", 8.0, True, idle)
    rig.anim("Spawn", 4.2, False, spawn, {"Land": 2.9, "Roar": 3.1})
    rig.anim("Attack1", 2.2, False, attack1, {"Impact": 1.2})
    rig.anim("Attack2", 2.6, False, attack2, {"Cast": 0.9})
    rig.anim("Hit", 0.6, False, hit)
    rig.anim("Rage", 2.4, False, rage, {"Roar": 0.4})
    rig.anim("Death", 3.4, False, death, {"Fall": 1.4})


CAMERA = dict(target=(0, 0, 15), distance=92, azimuth=30, elevation=10, samples=56, sun=3.0,
              sky=((0.04, 0.06, 0.07), (0.1, 0.16, 0.2)))
SHOTS = (("Attack1", 0.95), ("Attack2", 1.3), ("Spawn", 1.3))

if __name__ == "__main__":
    build().export_all(camera=None if "--no-render" in sys.argv else CAMERA, pose_shots=() if "--fast" in sys.argv else SHOTS)
