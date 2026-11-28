"""
boss_demon.py : MALGRATH, le seigneur démon.

    blender --background --python blender/fantasy/boss_demon.py

Démon ailé en armure : cornes de bélier, épaulières à piques, sabots,
queue en fer de lance, ailes de chauve-souris, grande épée de lave dans
la main droite et orbe de feu dans la main gauche. 28 os.

Repère : sabots au sol (z = 0), le démon regarde vers +Y, 1 unité = 1 stud.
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

TAU = math.tau

SKIN = (122, 30, 44)
SKIN_DARK = (62, 16, 34)
IRON = (44, 42, 56)
GOLD = (214, 160, 62)
BONE = (232, 218, 190)
HORN = (58, 44, 48)
LAVA = (255, 96, 30)
LAVA_HOT = (255, 214, 110)
FEL = (255, 60, 120)
MEMB_IN = (48, 12, 30)
MEMB_OUT = (150, 34, 50)

SIDES = (("R", 1), ("L", -1))


def clamp01(x):
    return max(0.0, min(1.0, x))


def skin_grad(z0, z1):
    return lambda co: mix(SKIN_DARK, SKIN, clamp01((co.z - z0) / (z1 - z0)))


def build():
    F.clear_scene()
    rig = F.Rig("Demon")

    rig.bone("Root", (0, 0, 13.0))
    rig.bone("Spine", (0, 0, 14.6), "Root")
    rig.bone("Chest", (0, 0, 18.0), "Spine")
    rig.bone("Head", (0, 0.4, 23.9), "Chest")
    rig.bone("Jaw", (0, 1.0, 24.3), "Head")

    # ------------------------------------------------------------------
    # Bassin, ceinture à crâne, pagne d'armure
    # ------------------------------------------------------------------
    m = rig.mesh("Pelvis", "Root", color=SKIN)
    m.ellipsoid((0, 0, 12.9), (3.3, 2.4, 2.2), skin_grad(11, 15), u=16, v=10, bump=0.04)
    m.torus((0, 0, 13.9), 3.15, 0.5, IRON, seg=28, sides=8, flat=1.3)
    m.torus((0, 0, 14.35), 3.1, 0.13, GOLD, seg=28, sides=6, proxy=False)
    m.torus((0, 0, 13.45), 3.2, 0.13, GOLD, seg=28, sides=6, proxy=False)
    for i in range(7):
        a = math.radians(-60 + i * 20) + math.pi / 2
        for depth, (r, zc, h) in enumerate(((3.3, 11.6, 3.6), (3.45, 10.0, 2.4))):
            if depth == 1 and i % 2:
                continue
            c = Vector((math.cos(a) * r, math.sin(a) * r, zc))
            R = C.look_yaw((math.cos(a), math.sin(a), 0)) @ rot(-8, 0, 0)
            m.box(c, (1.25, 0.3, h), IRON, rotation=R, bevel=0.1, proxy=depth == 0 and i % 2 == 0)
            tip = c + Vector((0, 0, -h / 2))
            m.cone(tip, tip + Vector((math.cos(a) * 0.3, math.sin(a) * 0.3, -1.1)), 0.5, IRON, tip_color=GOLD, sides=4,
                   segments=2, flat=0.35, up=(math.cos(a), math.sin(a), 0), proxy=False)
    # Pagne arrière
    m.box((0, -3.1, 11.0), (3.4, 0.3, 4.2), shade(IRON, 0.85), rotation=rot(8, 0, 0), bevel=0.1)
    # Crâne de la ceinture
    m.ellipsoid((0, 3.5, 13.8), (0.95, 0.75, 1.05), BONE, u=12, v=8)
    m.box((0, 3.75, 12.9), (0.9, 0.5, 0.7), BONE, bevel=0.12, proxy=False)
    for sx in (-1, 1):
        m.ellipsoid((0.38 * sx, 4.12, 13.9), (0.26, 0.18, 0.3), (30, 10, 14), u=8, v=6, proxy=False)
        m.cone((0.7 * sx, 3.5, 14.5), (1.9 * sx, 3.3, 15.6), 0.26, BONE, tip_color=shade(BONE, 0.5), bend=(1.7 * sx, 3.4, 14.5),
               sides=5, segments=4, proxy=False)
    m.tint_noise(0.08, 0.6)
    m.dirt(0.8)

    # ------------------------------------------------------------------
    # Ventre (abdominaux) et torse
    # ------------------------------------------------------------------
    m = rig.mesh("Abdomen", "Spine", color=SKIN)
    m.tube([(0, 0, 13.6), (0, 0.2, 15.3), (0, 0.3, 17.0), (0, 0.1, 18.6)], lambda t: lerp(2.9, 3.7, t), lambda t, a, co: mix(SKIN_DARK, SKIN, t),
           sides=18, flat=0.78, up=(0, 1, 0))
    for row in range(3):
        for sx in (-1, 1):
            m.ellipsoid((0.82 * sx, 2.35 + row * 0.12, 14.6 + row * 1.25), (0.78, 0.5, 0.56), shade(SKIN, 1.08), u=10, v=6, proxy=False)
    for sx in (-1, 1):
        for j in range(3):
            m.ellipsoid((2.9 * sx, 0.9, 15.0 + j * 1.1), (0.6, 1.3, 0.5), shade(SKIN, 0.9), rotation=rot(0, 0, 25 * sx), u=8, v=6, proxy=False)
    m.dirt(0.9)

    m = rig.mesh("Chest", "Chest", color=SKIN)
    m.ellipsoid((0, 0.1, 20.2), (5.0, 3.0, 3.3), skin_grad(17, 23), u=22, v=12, bump=0.03)
    for name, sx in SIDES:
        m.ellipsoid((2.1 * sx, 2.2, 20.5), (2.1, 1.25, 1.65), shade(SKIN, 1.1), rotation=rot(0, 12 * sx, 0), u=14, v=8, proxy=False)  # pectoraux
        m.ellipsoid((2.6 * sx, -0.2, 22.6), (2.1, 1.7, 1.2), shade(SKIN, 0.88), rotation=rot(0, 24 * sx, 0), u=12, v=8, proxy=False)  # trapèzes
        m.ellipsoid((3.0 * sx, -1.9, 19.6), (2.0, 1.3, 2.6), shade(SKIN, 0.85), u=12, v=8, proxy=False)  # dos
    m.tube([(0, 0.2, 22.4), (0, 0.4, 24.0)], lambda t: lerp(1.75, 1.45, t), SKIN_DARK, sides=12, proxy=False)  # cou
    # Sangles croisées + plaque centrale
    for sx in (-1, 1):
        pts = []
        for j in range(13):
            t = j / 12
            x = lerp(-4.4, 4.4, t) * sx
            z = lerp(22.6, 17.6, t)
            y = math.sqrt(max(0.05, 1 - (x / 5.15) ** 2)) * 3.2 * (0.8 + 0.2 * math.sin(t * math.pi)) + 0.15
            pts.append((x, y, z))
        m.tube(pts, 0.34, IRON, sides=6, flat=0.45, up=(0, 1, 0), proxy=False)
    m.box((0, 3.1, 20.1), (1.9, 0.5, 1.9), IRON, rotation=rot(0, 45, 0), bevel=0.15, proxy=False)
    m.torus((0, 3.3, 20.1), 1.45, 0.14, GOLD, rotation=rot(90, 0, 0), seg=20, sides=6, proxy=False)
    # Piques le long de la colonne
    for j in range(5):
        b0 = Vector((0, -2.7 - 0.12 * j, 18.0 + j * 1.05))
        m.cone(b0, b0 + Vector((0, -1.6, 0.9)), 0.38, HORN, tip_color=BONE, sides=5, segments=3, proxy=False)
    m.tint_noise(0.07, 0.5)
    m.dirt(0.9)

    g = rig.mesh("ChestGlow", "Chest", "Neon", LAVA)
    # Rune du pacte au centre de la plaque + veines de lave
    for a0, a1 in (((0, -0.8), (0, 0.8)), ((-0.55, 0.35), (0.55, 0.35)), ((-0.55, 0.35), (0, -0.8)), ((0.55, 0.35), (0, -0.8))):
        g.tube([(a0[0], 3.42, 20.1 + a0[1]), (a1[0], 3.42, 20.1 + a1[1])], 0.1, LAVA_HOT, sides=4, proxy=False)
    g.ellipsoid((0, 3.36, 20.1), (0.3, 0.14, 0.3), LAVA_HOT, u=8, v=6)
    for sx in (-1, 1):
        g.tube([(0.9 * sx, 3.2, 20.6), (2.2 * sx, 3.15, 21.4), (3.3 * sx, 2.5, 21.1), (4.0 * sx, 1.9, 21.9)], lambda t: 0.1 * (1 - t * 0.7),
               LAVA, sides=4, proxy=False)
        g.tube([(0.8 * sx, 3.1, 19.5), (1.9 * sx, 3.0, 18.7), (2.2 * sx, 2.75, 17.9)], lambda t: 0.09 * (1 - t * 0.7), LAVA, sides=4, proxy=False)

    # ------------------------------------------------------------------
    # Tête
    # ------------------------------------------------------------------
    m = rig.mesh("Head", "Head", color=SKIN)
    m.ellipsoid((0, 0.7, 25.6), (1.75, 1.95, 1.9), skin_grad(24, 27.5), u=18, v=12, bump=0.03)
    m.ellipsoid((0, 1.9, 25.2), (1.25, 1.05, 1.1), shade(SKIN, 0.92), u=12, v=8, proxy=False)  # museau
    m.ellipsoid((0, 2.85, 25.45), (0.42, 0.4, 0.5), shade(SKIN, 0.8), u=8, v=6, proxy=False)  # nez
    for name, sx in SIDES:
        m.tube([(0.2 * sx, 2.3, 26.25), (0.95 * sx, 2.25, 26.55), (1.7 * sx, 1.5, 26.35)], lambda t: 0.36 * (1 - t * 0.4), SKIN_DARK, sides=7,
               proxy=False)  # arcades
        m.ellipsoid((1.45 * sx, 1.5, 25.0), (0.5, 0.75, 0.55), shade(SKIN, 0.9), u=8, v=6, proxy=False)  # pommettes
        m.cone((1.6 * sx, 0.3, 25.7), (3.0 * sx, -0.8, 27.0), 0.42, SKIN, tip_color=SKIN_DARK, sides=5, segments=3, flat=0.4,
               up=(0, 1, 0), proxy=False)  # oreilles
        # Grandes cornes de bélier : montent, partent en arrière puis reviennent vers l'avant
        horn = F.catmull([(1.15 * sx, 0.5, 27.0), (2.6 * sx, -0.2, 28.9), (4.1 * sx, -1.4, 29.6), (5.3 * sx, -1.2, 28.2),
                          (5.6 * sx, 0.6, 26.9), (4.9 * sx, 2.5, 27.2), (4.6 * sx, 3.6, 28.6)], per=5)
        m.tube(horn, lambda t: 0.95 * (1 - t) ** 0.75 + 0.05,
               lambda t, a, co: shade(mix(HORN, BONE, t ** 1.6), 0.8 + 0.25 * (math.sin(t * 60) > 0)), sides=8, proxy_step=5)
        m.cone((0.6 * sx, 0.9, 27.3), (1.0 * sx, 0.6, 29.6), 0.36, HORN, tip_color=BONE, sides=5, segments=3, proxy=False)
        # Crocs du haut
        m.cone((0.75 * sx, 2.75, 24.75), (0.8 * sx, 2.95, 23.75), 0.2, BONE, sides=5, segments=2, proxy=False)
        for j in range(3):
            m.cone(((0.15 + 0.2 * j) * sx, 2.95 - 0.04 * j, 24.7), ((0.15 + 0.2 * j) * sx, 3.0, 24.3), 0.1, BONE, sides=4, segments=2,
                   proxy=False)
    for j in range(5):
        b0 = Vector((0, 1.4 - j * 0.75, 27.3 - 0.07 * j * j))
        m.cone(b0, b0 + Vector((0, -0.5, 1.0 - 0.1 * j)), 0.3, HORN, tip_color=BONE, sides=5, segments=2, proxy=False)
    m.tint_noise(0.07, 0.8)
    m.dirt(0.9)

    g = rig.mesh("HeadGlow", "Head", "Neon", LAVA_HOT)
    for name, sx in SIDES:
        g.ellipsoid((0.82 * sx, 2.42, 25.95), (0.42, 0.16, 0.2), LAVA_HOT, rotation=rot(0, 16 * sx, 0), u=10, v=6)
        g.cone((1.15 * sx, 2.35, 26.0), (2.1 * sx, 1.9, 26.75), 0.12, LAVA, sides=4, segments=2, proxy=False)  # traînée de flamme
    rig.points["HeadTop"] = Vector((0, 0.6, 28.2))
    rig.points["Mouth"] = Vector((0, 3.2, 24.6))

    m = rig.mesh("Jaw", "Jaw", color=SKIN)
    m.ellipsoid((0, 1.75, 24.0), (1.3, 1.25, 0.75), shade(SKIN, 0.85), u=12, v=8)
    m.ellipsoid((0, 2.55, 23.75), (0.72, 0.6, 0.6), shade(SKIN, 0.78), u=10, v=6, proxy=False)
    for sx in (-1, 1):
        m.cone((0.95 * sx, 2.5, 24.2), (1.15 * sx, 2.9, 25.5), 0.24, BONE, bend=(1.3 * sx, 2.95, 24.7), sides=5, segments=3, proxy=False)
        for j in range(3):
            m.cone(((0.2 + 0.22 * j) * sx, 2.85, 24.3), ((0.2 + 0.22 * j) * sx, 2.9, 24.7), 0.09, BONE, sides=4, segments=2, proxy=False)
    m.cone((0, 2.6, 23.3), (0, 3.0, 21.9), 0.42, (24, 18, 24), sides=6, segments=3, proxy=False)  # barbiche
    m.dirt(0.9)

    # ------------------------------------------------------------------
    # Bras
    # ------------------------------------------------------------------
    for name, sx in SIDES:
        sh, el, wr = Vector((5.0 * sx, 0, 21.6)), Vector((7.0 * sx, -0.4, 16.6)), Vector((7.7 * sx, 1.4, 12.3))
        rig.bone(f"UpperArm{name}", sh, "Chest")
        rig.bone(f"Forearm{name}", el, f"UpperArm{name}")
        rig.bone(f"Hand{name}", wr, f"Forearm{name}")

        m = rig.mesh(f"UpperArm{name}", f"UpperArm{name}", color=SKIN)
        C.limb(m, sh, el, 1.65, 1.25, lambda t, a, co: mix(SKIN, SKIN_DARK, t * 0.5), bulge=0.6, sides=12)
        # Épaulière : coque de fer, liseré d'or, trois piques
        m.ellipsoid(sh + Vector((0.5 * sx, 0, 1.0)), (2.6, 2.5, 1.9), IRON, rotation=rot(0, -22 * sx, 0), u=16, v=10)
        m.torus(sh + Vector((0.3 * sx, 0, 0.25)), 2.45, 0.2, GOLD, rotation=rot(0, -22 * sx, 0), seg=24, sides=6, proxy=False)
        for j, (dx, dy, ln) in enumerate(((1.2, 0, 3.6), (0.2, 1.3, 2.4), (0.2, -1.3, 2.4))):
            b0 = sh + Vector(((0.6 + dx) * sx, dy, 2.2))
            m.cone(b0, b0 + Vector((1.5 * sx * (1 + dx * 0.4), dy * 0.8, ln)), 0.6, IRON, tip_color=BONE, bend=b0 + Vector((0.2 * sx, dy * 0.5, ln * 0.7)),
                   sides=6, segments=4, proxy=j == 0)
        m.tint_noise(0.07, 0.5)
        m.dirt(0.8)

        m = rig.mesh(f"Forearm{name}", f"Forearm{name}", color=SKIN)
        C.limb(m, el, wr, 1.3, 0.95, lambda t, a, co: mix(SKIN, SKIN_DARK, 0.3 + t * 0.4), bulge=0.35, sides=12)
        d = (wr - el).normalized()
        Rb = F.look_rot(d)
        for j, k in enumerate((0.42, 0.62, 0.82)):
            m.torus(el.lerp(wr, k), 1.32 - 0.1 * j, 0.3, IRON if j != 1 else GOLD, rotation=Rb, seg=16, sides=6, flat=1.5, proxy=j == 1)
        for j in range(3):
            b0 = el.lerp(wr, 0.35 + 0.2 * j) + Vector((1.1 * sx, -0.6, 0))
            m.cone(b0, b0 + Vector((1.2 * sx, -1.4, 0.5)), 0.32, IRON, tip_color=BONE, sides=5, segments=2, proxy=False)
        m.dirt(0.8)

        m = rig.mesh(f"Hand{name}", f"Hand{name}", color=SKIN_DARK)
        m.ellipsoid(wr + Vector((0, 0.3, -0.8)), (1.1, 1.0, 1.25), SKIN_DARK, u=12, v=8)
        if name == "L":
            # Main gauche ouverte, paume vers le haut : elle tient l'orbe
            for j in range(4):
                a = math.radians(-50 + j * 34)
                b0 = wr + Vector((math.sin(a) * 0.9, 0.8 + math.cos(a) * 0.5, -1.0))
                mid = b0 + Vector((math.sin(a) * 0.9, 1.0, 0.5))
                m.tube([b0, mid], 0.3, SKIN_DARK, sides=6, proxy=False)
                m.cone(mid, mid + Vector((math.sin(a) * 0.2, 0.5, 1.3)), 0.28, HORN, tip_color=BONE, sides=5, segments=3, proxy=False)
        else:
            for j in range(4):
                b0 = wr + Vector((-0.75 + j * 0.5, 1.0, -1.1))
                m.ellipsoid(b0, (0.32, 0.55, 0.5), shade(SKIN_DARK, 1.2), u=8, v=6, proxy=False)

    # Orbe de feu dans la main gauche
    hand_l = Vector((-7.7, 1.4, 12.3))
    g = rig.mesh("HandGlow", "HandL", "Neon", FEL)
    orb = hand_l + Vector((0.2, 2.2, 1.4))
    g.ellipsoid(orb, 1.15, FEL, u=14, v=10, bump=0.25, bump_scale=2.5)
    for j in range(7):
        a = j / 7 * TAU
        b0 = orb + Vector((math.cos(a) * 0.8, math.sin(a) * 0.8, 0.5))
        g.cone(b0, b0 + Vector((math.cos(a + 0.8) * 0.5, math.sin(a + 0.8) * 0.5, 1.6 + 0.6 * (j % 2))), 0.35, FEL, tip_color=LAVA_HOT,
               sides=5, segments=3, proxy=False)
    rig.points["Orb"] = orb

    # ------------------------------------------------------------------
    # Épée de lave (main droite)
    # ------------------------------------------------------------------
    hand_r = Vector((7.7, 1.4, 12.3))
    rig.bone("Sword", hand_r + Vector((0, 0.6, -0.9)), "HandR")
    grip = hand_r + Vector((0, 0.6, -0.9))
    d = Vector((0.1, 0.78, 0.62)).normalized()
    Rs = F.look_rot(d, up=(1, 0, 0))  # Z local = axe de la lame, X local = tranchant
    sword_at = lambda x, y, z: grip + Rs @ Vector((x, y, z))  # noqa: E731

    m = rig.mesh("Sword", "Sword", "Metal", IRON)
    m.tube([sword_at(0, 0, -2.6), sword_at(0, 0, 1.5)], 0.36, (60, 34, 30), sides=8)
    for j in range(6):
        m.torus(sword_at(0, 0, -2.2 + j * 0.62), 0.4, 0.09, GOLD, rotation=Rs, seg=10, sides=5, proxy=False)
    m.crystal(sword_at(0, 0, -2.5), sword_at(0, 0, -4.0), 0.6, GOLD, tip_color=BONE, sides=6, proxy=False)  # pommeau
    # Garde : deux ailes de fer recourbées vers la lame
    for sgn in (1, -1):
        m.cone(sword_at(0, 0, 1.7), sword_at(3.6 * sgn, 0, 3.4), 0.7, IRON, tip_color=GOLD, bend=sword_at(2.8 * sgn, 0, 1.3), sides=6,
               segments=5, flat=0.5, up=Rs @ Vector((0, 1, 0)))
    m.ellipsoid(sword_at(0, 0, 1.8), (0.95, 0.7, 0.8), IRON, rotation=Rs, u=10, v=6, proxy=False)
    # Lame dentelée : contour 2D extrudé
    L = 19.0
    outline = [(-1.35, 2.2), (-1.7, 4.0), (-1.3, 4.6), (-1.75, 7.2), (-1.3, 7.8), (-1.65, 10.6), (-1.2, 11.2), (-1.4, 14.0),
               (-0.95, 14.6), (-1.0, 16.8), (0, L + 2.4), (1.0, 16.8), (0.95, 14.6), (1.4, 14.0), (1.2, 11.2), (1.65, 10.6),
               (1.3, 7.8), (1.75, 7.2), (1.3, 4.6), (1.7, 4.0), (1.35, 2.2)]
    Rblade = Rs @ F.Matrix(((1, 0, 0), (0, 0, 1), (0, 1, 0)))  # contour (x, y) -> (tranchant, axe)
    m.prism(outline, 0.42, lambda co: mix(IRON, (110, 104, 124), clamp01((co - grip).length / 20)), origin=grip, rotation=Rblade, proxy=True)
    m.dirt(0.6)

    g = rig.mesh("SwordGlow", "Sword", "Neon", LAVA)
    core = [(-0.42, 2.6), (-0.6, 6.0), (-0.45, 10.0), (-0.3, 14.5), (0, L + 0.6), (0.3, 14.5), (0.45, 10.0), (0.6, 6.0), (0.42, 2.6)]
    g.prism(core, 0.6, lambda co: mix(LAVA, LAVA_HOT, clamp01((co - grip).length / 20)), origin=grip, rotation=Rblade, proxy=True)
    for j in range(6):
        z = 3.6 + j * 2.5
        for sgn in (1, -1):
            g.tube([sword_at(0.3 * sgn, 0, z), sword_at(1.15 * sgn, 0, z + 0.9)], 0.09, LAVA_HOT, sides=4, proxy=False)
    g.ellipsoid(sword_at(0, 0, 1.8), (0.42, 0.78, 0.42), LAVA_HOT, rotation=Rs, u=8, v=6, proxy=False)
    rig.points["SwordTip"] = sword_at(0, 0, L + 2.0)

    # ------------------------------------------------------------------
    # Jambes (pattes de bouc) et sabots
    # ------------------------------------------------------------------
    for name, sx in SIDES:
        hp, kn, an = Vector((2.2 * sx, 0, 12.6)), Vector((2.9 * sx, 2.2, 7.6)), Vector((2.9 * sx, -1.2, 3.6))
        rig.bone(f"Thigh{name}", hp, "Root")
        rig.bone(f"Shin{name}", kn, f"Thigh{name}")
        rig.bone(f"Hoof{name}", an, f"Shin{name}")
        m = rig.mesh(f"Thigh{name}", f"Thigh{name}", color=SKIN)
        C.limb(m, hp, kn, 2.1, 1.4, lambda t, a, co: mix(SKIN, SKIN_DARK, t * 0.6), bulge=0.7, sides=12)
        # Genouillère à pique
        m.ellipsoid(kn + Vector((0, 0.9, 0.2)), (1.3, 0.9, 1.4), IRON, u=10, v=8)
        m.cone(kn + Vector((0, 1.5, 0.4)), kn + Vector((0, 3.2, 1.6)), 0.5, IRON, tip_color=BONE, sides=5, segments=3, proxy=False)
        m.dirt(0.8)
        m = rig.mesh(f"Shin{name}", f"Shin{name}", color=SKIN_DARK)
        C.limb(m, kn, an, 1.35, 0.8, lambda t, a, co: mix(SKIN_DARK, (30, 16, 26), t), bulge=0.25, sides=10)
        for j in range(8):  # fourrure
            a = j / 8 * TAU
            b0 = an + Vector((math.cos(a) * 0.7, math.sin(a) * 0.7, 0.9))
            m.cone(b0, b0 + Vector((math.cos(a) * 0.7, math.sin(a) * 0.7, -1.4)), 0.36, (30, 16, 26), sides=4, segments=2, proxy=False)
        m.dirt(0.8)
        m = rig.mesh(f"Hoof{name}", f"Hoof{name}", color=HORN)
        m.tube([an, an + Vector((0, 1.0, -1.9))], lambda t: lerp(0.8, 0.95, t), (30, 16, 26), sides=10)
        for k in (-1, 1):  # sabot fendu
            m.ellipsoid(an + Vector((0.5 * k, 1.9, -2.75)), (0.62, 1.35, 0.85), HORN, u=10, v=6, proxy=k == 1)
            m.cone(an + Vector((0.5 * k, 2.8, -3.0)), an + Vector((0.6 * k, 4.0, -3.5)), 0.4, HORN, tip_color=BONE, sides=5, segments=2,
                   proxy=False)
        m.cone(an + Vector((0, -0.4, -1.0)), an + Vector((0, -1.6, -2.4)), 0.34, HORN, tip_color=BONE, sides=5, segments=2, proxy=False)
        m.dirt(0.7)

    # ------------------------------------------------------------------
    # Ailes
    # ------------------------------------------------------------------
    memb = C.membrane_color(MEMB_IN, MEMB_OUT, vein=(26, 8, 18))
    for name, sx in SIDES:
        S = Vector((1.8 * sx, -2.6, 21.0))
        E = Vector((7.2 * sx, -5.6, 27.4))
        B = Vector((1.9 * sx, -2.9, 15.6))
        M1 = Vector((6.4 * sx, -5.8, 14.2))
        tips = [Vector((17.5 * sx, -6.6, 32.5)), Vector((19.5 * sx, -8.0, 23.5)), Vector((14.5 * sx, -8.2, 14.6))]
        rig.bone(f"Wing1{name}", S, "Chest")
        rig.bone(f"Wing2{name}", E, f"Wing1{name}")
        m = rig.mesh(f"Wing1{name}", f"Wing1{name}", color=MEMB_IN)
        C.limb(m, S, E, 0.75, 0.5, SKIN_DARK, bulge=0.15, sides=8)
        m.sheet(C.seg(S, B, 6), C.seg(E, M1, 6), memb, across=6, sag=0.7, sag_dir=(0, -1, 0), scallop=0.2)
        m.tint_noise(0.08, 0.3)
        m = rig.mesh(f"Wing2{name}", f"Wing2{name}", color=MEMB_IN)
        fingers = []
        for j, tip in enumerate(tips + [M1]):
            ctrl = E.lerp(tip, 0.5) + Vector((0, -0.6, 1.2 - j * 0.5))
            pts = F.bezier(E, ctrl, tip, 8)
            fingers.append(pts)
            if j < 3:
                m.tube(pts, lambda t: 0.4 * (1 - t) + 0.06, SKIN_DARK, sides=6, proxy_step=4)
                m.cone(tip, tip + (tip - pts[-2]).normalized() * 1.3, 0.18, BONE, sides=4, segments=2, proxy=False)
        for j in range(3):
            m.sheet(fingers[j], fingers[j + 1], memb, across=6, sag=0.7, sag_dir=(0, -1, 0), scallop=0.28)
        m.cone(E, E + Vector((0.4 * sx, 0.8, 2.6)), 0.4, BONE, tip_color=shade(BONE, 0.5), bend=E + Vector((0, 1.4, 1.3)), sides=5,
               segments=3, proxy=False)
        m.tint_noise(0.08, 0.3)

    # ------------------------------------------------------------------
    # Queue
    # ------------------------------------------------------------------
    tail_ctrl = [(0, -2.2, 12.6), (0, -5.0, 10.4), (0, -8.0, 9.0), (0, -11.2, 9.4), (0, -13.6, 11.6)]
    tail = C.Spine(tail_ctrl, lambda s: lerp(1.15, 0.32, s), per=6)
    for i in range(4):
        rig.bone(f"Tail{i + 1}", tail_ctrl[i], f"Tail{i}" if i else "Root")
        m = rig.mesh(f"Tail{i + 1}", f"Tail{i + 1}", color=SKIN_DARK)
        tail.build(m, i, i + 1, lambda s, a, co: mix(SKIN, SKIN_DARK, s), sides=10, overlap=1)
        tail.spikes(m, i, i + 1, lambda s: 0.9 - 0.5 * s, HORN, BONE, every=3, lean=-0.3, width=0.3)
        if i == 3:
            tip = Vector(tail_ctrl[4])
            d = (tip - Vector(tail_ctrl[3])).normalized()
            m.cone(tip - d * 0.3, tip + d * 3.2, 1.1, HORN, tip_color=BONE, sides=4, segments=4, flat=0.3, power=0.8, up=(1, 0, 0))
            for k in (-1, 1):
                m.cone(tip, tip - d * 0.9 + Vector((1.6 * k, 0, 0)), 0.5, HORN, tip_color=BONE, sides=4, segments=2, flat=0.35,
                       up=(0, 0, 1), proxy=False)
        m.dirt(0.7)

    rig.points["WeakSpot"] = Vector((0, 0.3, 30.4))
    # Rune de faiblesse entre les cornes : cristal de lave
    g = rig.mesh("CrownGlow", "Head", "Neon", FEL)
    g.crystal((0, 0.3, 27.2), (0, 0.3, 30.2), 0.75, FEL, tip_color=LAVA_HOT)
    for j in range(5):
        a = j / 5 * TAU
        g.crystal((math.cos(a) * 0.8, 0.3 + math.sin(a) * 0.8, 27.3), (math.cos(a) * 1.5, 0.3 + math.sin(a) * 1.5, 28.9), 0.34, FEL,
                  tip_color=LAVA_HOT, proxy=False)

    animations(rig)
    return rig


# ---------------------------------------------------------------------
# Animations
# ---------------------------------------------------------------------

TAIL = [f"Tail{i}" for i in range(1, 5)]


def arm(name, sx, forward=0.0, out=0.0, elbow=0.0, twist=0.0, wrist=0.0):
    """forward : lève le bras vers l'avant ; out : l'écarte du corps ; elbow : plie le coude."""
    return {f"UpperArm{name}": (forward, -out * sx, twist * sx), f"Forearm{name}": (elbow, 0, 0), f"Hand{name}": (wrist, 0, 0)}


def wings(up=0.0, fold=0.0):
    pose = {}
    for name, sx in SIDES:
        pose[f"Wing1{name}"] = (0, -up * sx, 0)
        pose[f"Wing2{name}"] = (0, -up * 0.5 * sx, -fold * sx)
    return pose


def crouch(a):
    """Plie les jambes de bouc (degrés) et descend le bassin en conséquence."""
    pose = {}
    for name, sx in SIDES:
        pose[f"Thigh{name}"] = (a, 0, 0)
        pose[f"Shin{name}"] = (-a * 1.9, 0, 0)
        pose[f"Hoof{name}"] = (a * 0.9, 0, 0)
    drop = 5.5 * (1 - math.cos(math.radians(a))) + 4.5 * (1 - math.cos(math.radians(a * 0.9)))
    pose["Root"] = ((0, 0, 0), (0, 0, -drop))
    return pose


def breathing(t, period=3.6, k=1.0):
    s = math.sin(TAU * t / period)
    c = math.cos(TAU * t / period)
    return C.combine(
        {"Spine": (1.2 * s * k, 0, 0), "Chest": ((1.6 * s * k, 0, 1.2 * c * k), (0, 0, 0.12 * s * k)),
         "Head": (-2.0 * s * k, 0, 4.0 * math.sin(TAU * t / (period * 2)) * k), "Jaw": (-2.5 * max(0, c) * k, 0, 0)},
        arm("R", 1, forward=2 * s * k, out=3 + 1.5 * c * k, elbow=3 * s * k),
        arm("L", -1, forward=14 + 3 * s * k, out=5 + 2 * c * k, elbow=28 + 4 * s * k),
        {"Sword": (2.5 * c * k, 0, 0)},
        wings(up=5 * s * k, fold=4 * c * k),
        C.chain_wave(TAIL, t, period, 8 * k, axis=2, lag=0.8, grow=0.3),
        crouch(2 + 1.5 * s * k),
    )


def animations(rig):
    def idle(t):
        return breathing(t)

    def spawn(t):
        # Sort du sol dans un portail, bras écartés, puis rugit.
        rise = keys(t, [(0, -36), (2.0, 1.2), (2.4, 0)])
        k = C.env(t, 0.2, 2.5, 0.5)
        roar = C.env(t, 2.3, 3.4, 0.3)
        return C.combine(
            {"Root": ((0, 0, keys(t, [(0, 200), (2.0, 0)])), (0, 0, rise))},
            arm("R", 1, forward=10 * k, out=42 * k + 20 * roar, elbow=14 * k),
            arm("L", -1, forward=10 * k, out=42 * k + 20 * roar, elbow=14 * k),
            wings(up=24 * k + 14 * roar + 6 * math.sin(t * 9) * k, fold=-10 * k),
            {"Chest": (-10 * roar, 0, 0), "Head": (16 * roar + 1.5 * math.sin(t * 44) * roar, 0, 0), "Jaw": (-30 * roar, 0, 0)},
            C.chain_wave(TAIL, t, 1.1, 12, axis=2, lag=0.8, grow=0.3),
            crouch(10 * roar),
        )

    def attack1(t):
        # Lève l'épée au-dessus de la tête puis l'abat au sol : onde de choc (Impact).
        up = keys(t, [(0, 0), (0.7, 168), (0.95, 176), (1.15, 52), (1.5, 50), (2.2, 0)])
        return C.combine(
            arm("R", 1, forward=up, out=keys(t, [(0, 0), (0.7, 10), (1.15, -8), (2.2, 0)]),
                elbow=keys(t, [(0, 0), (0.7, 40), (0.95, 46), (1.15, 4), (2.2, 0)]), wrist=keys(t, [(0, 0), (0.7, 20), (1.15, 44), (1.5, 40), (2.2, 0)])),
            arm("L", -1, forward=keys(t, [(0, 0), (0.7, -30), (1.15, 30), (2.2, 0)]), out=keys(t, [(0, 0), (0.7, 30), (1.15, 14), (2.2, 0)]),
                elbow=keys(t, [(0, 0), (0.7, 30), (2.2, 0)])),
            {"Spine": (keys(t, [(0, 0), (0.7, 12), (0.95, 14), (1.15, -24), (1.5, -22), (2.2, 0)]), 0, keys(t, [(0, 0), (0.7, -14), (1.15, 12), (2.2, 0)])),
             "Chest": (keys(t, [(0, 0), (0.7, 10), (1.15, -16), (1.5, -14), (2.2, 0)]), 0, keys(t, [(0, 0), (0.7, -12), (1.15, 12), (2.2, 0)])),
             "Head": (keys(t, [(0, 0), (0.7, 10), (1.15, 18), (2.2, 0)]), 0, 0), "Jaw": (keys(t, [(0, 0), (0.9, -8), (1.15, -28), (1.7, 0)]), 0, 0)},
            wings(up=keys(t, [(0, 0), (0.7, 26), (0.95, 30), (1.15, -18), (2.2, 0)]), fold=keys(t, [(0, 0), (1.15, 14), (2.2, 0)])),
            crouch(keys(t, [(0, 0), (0.7, -1), (1.15, 30), (1.5, 28), (2.2, 0)])),
            C.chain_wave(TAIL, t, 1.1, 10, axis=2, lag=0.8, grow=0.3),
        )

    def attack2(t):
        # Brandit l'orbe et invoque des piliers de feu (Cast).
        k = keys(t, [(0, 0), (0.7, 1), (1.9, 1), (2.6, 0)])
        punch = keys(t, [(0, 0), (0.7, 0), (0.95, 1), (1.9, 0.9), (2.6, 0)])
        shake = math.sin(t * 40) * 1.5 * punch
        return C.combine(
            arm("L", -1, forward=96 * k + 40 * punch + shake, out=22 * k, elbow=-20 * punch + 10 * k, wrist=-20 * k),
            arm("R", 1, forward=-18 * k, out=24 * k, elbow=20 * k),
            {"Spine": (-6 * k + 10 * punch, 0, 8 * k), "Chest": (-8 * k + 8 * punch, 0, 10 * k),
             "Head": (10 * k, 0, -6 * k), "Jaw": (-26 * punch, 0, 0), "Sword": (-14 * k, 0, 0)},
            wings(up=22 * k + 5 * math.sin(t * 10) * k, fold=-8 * k),
            crouch(8 * k),
            C.chain_wave(TAIL, t, 0.9, 12, axis=2, lag=0.8, grow=0.3),
        )

    def hit(t):
        k = keys(t, [(0, 0), (0.1, 1), (0.3, 0.4), (0.6, 0)])
        return C.combine(
            {"Spine": (-8 * k, 0, 0), "Chest": (-10 * k, 0, 6 * k), "Head": (-22 * k, 0, 10 * k), "Jaw": (-18 * k, 0, 0)},
            arm("R", 1, out=14 * k, elbow=10 * k), arm("L", -1, forward=14, out=18 * k, elbow=28 + 12 * k),
            wings(up=-12 * k, fold=14 * k),
            crouch(14 * k),
        )

    def rage(t):
        k = C.env(t, 0.0, 2.4, 0.4)
        shake = math.sin(t * 44) * 1.5 * k
        return C.combine(
            {"Spine": (-10 * k, 0, 0), "Chest": (-14 * k, 0, shake), "Head": (24 * k + shake, 0, 0), "Jaw": (-34 * k, 0, 0)},
            arm("R", 1, forward=-10 * k, out=62 * k, elbow=30 * k), arm("L", -1, forward=-10 * k, out=62 * k, elbow=40 * k),
            {"Sword": (-30 * k, 0, 0)},
            wings(up=34 * k + 5 * math.sin(t * 11) * k, fold=-14 * k),
            crouch(12 * k),
            C.chain_wave(TAIL, t, 0.7, 16 * k, axis=2, lag=0.8, grow=0.3),
        )

    def death(t):
        # Tombe à genoux, lâche l'épée, puis bascule en avant.
        kneel = keys(t, [(0, 0), (0.4, -4), (1.4, 62), (3.6, 62)])
        fall = keys(t, [(0, 0), (1.5, 0), (2.5, 1), (3.6, 1)])
        stagger = math.sin(t * 10) * C.env(t, 0.0, 1.2, 0.3)
        c = crouch(kneel)
        base_drop = c["Root"][1][2]
        c["Root"] = ((-74 * fall, 0, 4 * stagger), (0, 3.0 * fall, base_drop - 2.2 * fall))
        return C.combine(
            c,
            {"Spine": (keys(t, [(0, 0), (0.4, 10), (1.4, -14), (3.6, -6)]), 0, 5 * stagger),
             "Chest": (keys(t, [(0, 0), (0.4, 12), (1.4, -18), (3.6, -4)]), 0, 0),
             "Head": (keys(t, [(0, 0), (0.4, 24), (1.4, -30), (3.6, -12)]), 0, keys(t, [(0, 0), (2.5, 26), (3.6, 26)])),
             "Jaw": (keys(t, [(0, 0), (0.4, -34), (1.6, -14), (3.6, -14)]), 0, 0)},
            arm("R", 1, forward=keys(t, [(0, 0), (1.4, 10), (2.5, 60), (3.6, 66)]), out=keys(t, [(0, 0), (0.4, 26), (2.5, 30), (3.6, 34)]),
                elbow=keys(t, [(0, 0), (1.4, 10), (3.6, 20)])),
            arm("L", -1, forward=keys(t, [(0, 14), (1.4, 10), (2.5, 64), (3.6, 70)]), out=keys(t, [(0, 5), (0.4, 26), (2.5, 34), (3.6, 38)]),
                elbow=keys(t, [(0, 28), (1.4, 10), (3.6, 24)])),
            {"Sword": ((keys(t, [(0, 0), (1.2, 20), (2.2, 76), (3.6, 80)]), 0, keys(t, [(0, 0), (2.2, 24), (3.6, 24)])),
                       (keys(t, [(0, 0), (1.2, 0), (2.4, 2.5), (3.6, 2.5)]), 0, keys(t, [(0, 0), (1.2, 0), (2.2, -2.0), (3.6, -2.0)])))},
            wings(up=keys(t, [(0, 0), (0.4, 22), (1.6, -30), (3.6, -34)]), fold=keys(t, [(0, 0), (1.6, 26), (3.6, 30)])),
            {b: (0, 0, keys(t, [(0, 0), (2.0, 14), (3.6, 14)])) for b in TAIL},
        )

    rig.anim("Idle", 3.6, True, idle)
    rig.anim("Spawn", 3.6, False, spawn, {"Land": 2.0, "Roar": 2.4})
    rig.anim("Attack1", 2.2, False, attack1, {"Impact": 1.15})
    rig.anim("Attack2", 2.6, False, attack2, {"Cast": 0.95})
    rig.anim("Hit", 0.6, False, hit)
    rig.anim("Rage", 2.4, False, rage, {"Roar": 0.4})
    rig.anim("Death", 3.6, False, death, {"Fall": 2.5})


CAMERA = dict(target=(0, 0, 16), distance=88, azimuth=28, elevation=8, samples=56, sun=3.0,
              sky=((0.06, 0.04, 0.07), (0.14, 0.1, 0.18)))
SHOTS = (("Attack1", 0.9), ("Attack2", 1.3), ("Rage", 1.2))

if __name__ == "__main__":
    build().export_all(camera=None if "--no-render" in sys.argv else CAMERA, pose_shots=() if "--fast" in sys.argv else SHOTS)
