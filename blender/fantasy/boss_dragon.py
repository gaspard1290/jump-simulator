"""
boss_dragon.py : IGNAROK, le dragon de braise.

    blender --background --python blender/fantasy/boss_dragon.py

Dragon à quatre pattes, ailes à membrane, cou et queue en segments,
cornes, piques dorsales, écailles, plaques de ventre et braises
lumineuses. 30 os, une pièce rigide par os (+ pièces néon).

Repère : pieds au sol (z = 0), le dragon regarde vers +Y, 1 unité = 1 stud.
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

# Palette
RED = (165, 34, 28)
DARK = (78, 14, 22)
BELLY = (236, 176, 92)
BONE = (240, 226, 196)
MEMBRANE_IN = (96, 18, 26)
MEMBRANE_OUT = (226, 92, 34)
GLOW = (255, 170, 40)
EYE = (255, 225, 90)

SIDES = (("R", 1), ("L", -1))  # le côté droit du dragon est vers +X


def build():
    F.clear_scene()
    rig = F.Rig("Dragon")
    skin = C.belly_color(RED, BELLY)

    # ------------------------------------------------------------------
    # Colonne : queue -> corps -> cou
    # ------------------------------------------------------------------
    tail_ctrl = [(0, -29.5, 12.5), (0, -27, 9.6), (0, -23.5, 7.6), (0, -19.5, 6.9), (0, -15.5, 7.2), (0, -11.5, 8.0),
                 (0, -7.5, 8.8)]
    body_ctrl = [(0, -7.5, 8.8), (0, -3.5, 9.3), (0, 1.0, 9.7), (0, 5.2, 10.4)]
    neck_ctrl = [(0, 5.2, 10.4), (0, 7.6, 12.6), (0, 9.2, 15.4), (0, 10.4, 18.4), (0, 12.2, 20.6)]

    tail = C.Spine(tail_ctrl, lambda s: lerp(0.35, 2.75, s ** 0.8), flat=1.0)
    body = C.Spine(body_ctrl, lambda s: 3.05 + 0.95 * math.sin(clamp01(s * 1.15) * math.pi) ** 0.8 + 0.5 * s, flat=1.06)
    neck = C.Spine(neck_ctrl, lambda s: lerp(2.7, 1.55, s ** 0.7), flat=1.05)

    # Os
    rig.bone("Root", (0, 0, 9.5))
    rig.bone("Tail1", tail_ctrl[6], "Root")
    for i, k in enumerate((5, 4, 3, 2, 1)):
        rig.bone(f"Tail{i + 2}", tail_ctrl[k], f"Tail{i + 1}")
    rig.bone("Neck1", neck_ctrl[0], "Root")
    rig.bone("Neck2", neck_ctrl[1], "Neck1")
    rig.bone("Neck3", neck_ctrl[2], "Neck2")
    rig.bone("Neck4", neck_ctrl[3], "Neck3")
    head_pivot = Vector(neck_ctrl[4])
    rig.bone("Head", head_pivot, "Neck4")
    Rh = rot(-22, 0, 0)  # la tête pique un peu du nez

    def H(x, y, z):
        return head_pivot + Rh @ Vector((x, y, z))

    rig.bone("Jaw", H(0, 0.6, -0.55), "Head")

    # Corps
    m = rig.mesh("Body", "Root", color=RED)
    body.build(m, 0, 3, skin, sides=20, overlap=2)
    m.ellipsoid((0, 4.6, 10.4), (3.9, 3.3, 4.0), lambda co: skin(0.9, 0.0 if co.z > 9.4 else 3.0, co), u=20, v=12, bump=0.04)
    m.ellipsoid((0, -6.2, 9.0), (3.4, 3.2, 3.3), lambda co: skin(0.1, 0.0 if co.z > 8.2 else 3.0, co), u=18, v=10)
    body.scales(m, 0, 3, lambda s, a, p: shade(RED, 1.05 - 0.25 * (a / 1.9)), rows=9, spread=1.75, size=0.62, every=2, jitter=0.15)
    body.spikes(m, 0, 3, lambda s: 2.3 + 0.9 * math.sin(s * math.pi), DARK, BONE, every=4, lean=0.45, start=2, width=0.24)
    # Omoplates et hanches : bosses musculaires
    for name, sx in SIDES:
        m.ellipsoid((2.7 * sx, 4.4, 10.4), (1.9, 2.6, 2.6), shade(RED, 0.8), u=12, v=8, bump=0.05)
        m.ellipsoid((2.7 * sx, -5.2, 9.5), (1.9, 2.7, 2.7), shade(RED, 0.8), u=12, v=8, bump=0.05)
        m.ellipsoid((2.1 * sx, 3.2, 13.0), (1.2, 1.6, 1.2), DARK, u=10, v=6)  # attache de l'aile
    m.tint_noise(0.1, 0.5)
    m.dirt(0.8)

    # Braises : fissures lumineuses entre les plaques du ventre + cristal du dos (point faible)
    g = rig.mesh("BodyGlow", "Root", "Neon", GLOW)
    for i in range(3, body.n - 3, 3):
        arc = []
        for j in range(9):
            a = math.pi + lerp(-0.75, 0.75, j / 8)
            p, nrm, _ = body.point(i, a, lift=0.03)
            arc.append(p)
        g.tube(arc, lambda t: 0.09 * math.sin(t * math.pi) + 0.03, GLOW, sides=4, proxy=i % 6 == 0, proxy_step=4)
    weak = Vector((0, -0.4, 13.2))
    for i in range(7):
        a = i / 7 * TAU
        r = 0 if i == 0 else 1.25
        b = Vector((weak.x + math.cos(a) * r, weak.y + math.sin(a) * r, 12.4))
        tip = b + Vector((math.cos(a) * r * 0.8, math.sin(a) * r * 0.8, 3.2 if i == 0 else 1.9 + 0.5 * (i % 2)))
        g.crystal(b, tip, 0.75 if i == 0 else 0.5, GLOW, tip_color=(255, 245, 170))
    rig.points["WeakSpot"] = Vector((0, -0.4, 15.4))

    # Queue : 6 segments
    for i in range(6):
        k1 = 6 - i
        k0 = k1 - 1
        m = rig.mesh(f"Tail{i + 1}", f"Tail{i + 1}", color=RED)
        tail.build(m, k0, k1, skin, sides=14, overlap=2)
        tail.scales(m, k0, k1, lambda s, a, p: shade(RED, 1.05 - 0.2 * (a / 1.6)), rows=5, spread=1.5, size=0.75, every=2, jitter=0.15)
        tail.spikes(m, k0, k1, lambda s: 0.5 + 2.1 * s, DARK, BONE, every=4, lean=-0.4, start=1, width=0.26)
        if i == 5:
            # Bout de la queue : pointe de lance en os + deux lames
            tip = Vector(tail_ctrl[0])
            d = (tip - Vector(tail_ctrl[1])).normalized()
            m.cone(tip - d * 0.6, tip + d * 4.6, 0.95, BONE, tip_color=shade(BONE, 0.55), sides=4, segments=4, flat=0.3,
                   power=0.8, up=(1, 0, 0))
            for sx in (1, -1):
                b0 = tip + d * 0.4
                m.cone(b0, b0 - d * 1.2 + Vector((sx * 2.1, 0, 0)), 0.55, BONE, tip_color=shade(BONE, 0.55), sides=4,
                       segments=3, flat=0.3, up=(0, 0, 1), proxy=False)
        m.tint_noise(0.1, 0.6)
        m.dirt(0.8)

    # Cou : 4 segments
    for i in range(4):
        m = rig.mesh(f"Neck{i + 1}", f"Neck{i + 1}", color=RED)
        neck.build(m, i, i + 1, skin, sides=16, overlap=2)
        neck.scales(m, i, i + 1, lambda s, a, p: shade(RED, 1.05 - 0.2 * (a / 1.6)), rows=6, spread=1.55, size=0.7, every=2, jitter=0.15)
        neck.spikes(m, i, i + 1, lambda s: 2.2 - 0.9 * s, DARK, BONE, every=4, lean=0.5, start=1, width=0.24)
        m.tint_noise(0.1, 0.6)
        m.dirt(0.8)

    # ------------------------------------------------------------------
    # Tête
    # ------------------------------------------------------------------
    m = rig.mesh("Head", "Head", color=RED)
    upper = lambda co: mix(DARK, RED, clamp01(((Rh.inverted() @ (co - head_pivot)).z + 0.2) / 1.6))  # noqa: E731
    m.ellipsoid(H(0, 0.9, 0.5), (1.95, 2.3, 1.55), upper, rotation=Rh, u=18, v=12, bump=0.05)
    # Museau
    snout = [H(0, 1.8, 0.35), H(0, 3.6, 0.15), H(0, 5.3, -0.05), H(0, 6.4, -0.2)]
    m.tube(snout, lambda t: lerp(1.5, 0.85, t), lambda t, a, co: mix(RED, DARK, clamp01(1 - a / 1.6) * 0.7), sides=14,
           flat=0.72, up=Rh @ Vector((0, 0, 1)))
    m.ellipsoid(H(0, 6.4, -0.2), (0.9, 0.8, 0.62), shade(RED, 0.8), rotation=Rh, u=12, v=8)
    for name, sx in SIDES:
        # Arcades, narines, joues
        m.tube([H(0.75 * sx, 0.6, 1.4), H(1.35 * sx, 1.9, 1.5), H(1.2 * sx, 3.3, 1.0)], lambda t: 0.5 * (1 - t * 0.5),
               DARK, sides=8, proxy=False)
        m.ellipsoid(H(0.5 * sx, 6.3, 0.3), (0.3, 0.4, 0.26), DARK, rotation=Rh, u=8, v=6, proxy=False)
        m.ellipsoid(H(1.55 * sx, 0.6, -0.1), (0.8, 1.5, 1.0), shade(RED, 0.85), rotation=Rh, u=10, v=8, proxy=False)
        # Deux grandes cornes vers l'arrière + deux petites + piques de joue
        m.cone(H(1.05 * sx, -0.4, 1.3), H(2.6 * sx, -5.6, 4.6), 0.72, BONE, tip_color=shade(BONE, 0.5),
               bend=H(2.6 * sx, -2.2, 1.9), sides=8, segments=8)
        m.cone(H(0.55 * sx, -0.9, 1.5), H(1.0 * sx, -3.9, 3.9), 0.45, BONE, tip_color=shade(BONE, 0.5),
               bend=H(0.9 * sx, -2.0, 2.0), sides=6, segments=5, proxy=False)
        for j in range(4):
            b0 = H(1.75 * sx, 0.9 - j * 0.75, -0.3 - 0.1 * j)
            m.cone(b0, b0 + Rh @ Vector((1.5 * sx, -1.4 - 0.2 * j, -0.2)), 0.3, BONE, tip_color=shade(BONE, 0.5),
                   sides=5, segments=3, proxy=False)
        # Dents du haut
        for j in range(7):
            y = 1.9 + j * 0.68
            w = lerp(1.25, 0.62, j / 6)
            long = 0.95 if j in (1, 5) else 0.55
            b0 = H(w * sx, y, -0.42 - j * 0.04)
            m.cone(b0, b0 + Rh @ Vector((0, 0.08, -long)), 0.17, BONE, sides=5, segments=2, proxy=False)
    # Crête d'écailles sur le crâne et le museau
    for j in range(9):
        y = -0.8 + j * 0.82
        h = 0.95 - 0.07 * j
        b0 = H(0, y, 1.75 - 0.2 * j * 0.9 + (0.25 if j < 3 else 0))
        m.cone(b0 - Rh @ Vector((0, 0, 0.35)), b0 + Rh @ Vector((0, -0.55, h)), 0.3, DARK, tip_color=BONE, sides=5,
               segments=2, proxy=False)
    for j in range(5):
        for sx in (-1, 1):
            p = H(0.75 * sx, 2.2 + j * 0.8, 0.95 - j * 0.16)
            m.scale_plate(p, Rh @ Vector((0.35 * sx, 0, 1)), Rh @ Vector((0, -1, 0)), 0.6, 0.7, shade(RED, 1.1))
    m.tint_noise(0.08, 0.8)
    m.dirt(0.9)

    g = rig.mesh("HeadGlow", "Head", "Neon", EYE)
    for name, sx in SIDES:
        g.ellipsoid(H(1.5 * sx, 2.0, 0.75), (0.2, 0.5, 0.3), EYE, rotation=Rh @ rot(0, 0, -18 * sx), u=10, v=6)
        g.ellipsoid(H(1.68 * sx, 2.05, 0.75), (0.06, 0.12, 0.26), (60, 10, 0), rotation=Rh, u=6, v=4, proxy=False)
        g.ellipsoid(H(0.5 * sx, 6.42, 0.3), (0.16, 0.2, 0.14), GLOW, rotation=Rh, u=6, v=4, proxy=False)
    rig.points["Mouth"] = H(0, 6.8, -0.8)
    rig.points["HeadTop"] = H(0, 0.5, 2.2)

    # Mâchoire
    m = rig.mesh("Jaw", "Jaw", color=RED)
    jaw = [H(0, 0.4, -0.75), H(0, 2.4, -1.0), H(0, 4.4, -0.95), H(0, 5.9, -0.75)]
    m.tube(jaw, lambda t: lerp(1.3, 0.62, t), lambda t, a, co: mix(BELLY, RED, clamp01((a - 1.1) / 0.8) * 0.0 + (0.0 if a > 1.4 else 1.0)),
           sides=12, flat=0.5, up=Rh @ Vector((0, 0, 1)))
    m.ellipsoid(H(0, 5.9, -0.75), (0.66, 0.6, 0.36), shade(BELLY, 0.9), rotation=Rh, u=10, v=6, proxy=False)
    for name, sx in SIDES:
        m.ellipsoid(H(1.3 * sx, 0.5, -0.6), (0.6, 1.1, 0.8), shade(RED, 0.8), rotation=Rh, u=8, v=6, proxy=False)
        for j in range(6):
            y = 2.1 + j * 0.66
            w = lerp(1.05, 0.5, j / 5)
            long = 0.85 if j in (0, 4) else 0.48
            b0 = H(w * sx, y, -0.72)
            m.cone(b0, b0 + Rh @ Vector((0, 0.05, long)), 0.15, BONE, sides=5, segments=2, proxy=False)
        m.cone(H(0.5 * sx, 1.2, -1.45), H(0.7 * sx, 0.2, -2.6), 0.26, DARK, tip_color=BONE, sides=5, segments=3, proxy=False)
    m.tint_noise(0.08, 0.8)
    m.dirt(0.9)
    g = rig.mesh("JawGlow", "Jaw", "Neon", GLOW)
    g.tube([H(0, 0.9, -0.62), H(0, 3.0, -0.72), H(0, 5.2, -0.6)], lambda t: lerp(0.85, 0.35, t), (255, 120, 30), sides=8,
           flat=0.3, up=Rh @ Vector((0, 0, 1)), proxy_step=2)

    # ------------------------------------------------------------------
    # Pattes
    # ------------------------------------------------------------------
    leg_skin = lambda t, a, co: mix(RED, DARK, clamp01(t * 0.55))  # noqa: E731
    for name, sx in SIDES:
        # Avant
        sh, el, wr = Vector((3.4 * sx, 4.6, 9.4)), Vector((4.5 * sx, 3.2, 5.0)), Vector((4.3 * sx, 5.2, 1.5))
        rig.bone(f"FrontUpper{name}", sh, "Root")
        rig.bone(f"FrontLower{name}", el, f"FrontUpper{name}")
        rig.bone(f"FrontFoot{name}", wr, f"FrontLower{name}")
        m = rig.mesh(f"FrontUpper{name}", f"FrontUpper{name}", color=RED)
        C.limb(m, sh, el, 1.75, 1.2, leg_skin, bulge=0.55, sides=12)
        m.cone(el, el + Vector((0.5 * sx, -1.7, 0.4)), 0.42, BONE, tip_color=shade(BONE, 0.5), sides=5, segments=3, proxy=False)
        for j in range(4):
            p = sh.lerp(el, 0.15 + j * 0.2) + Vector((1.25 * sx, 0, 0.2))
            m.scale_plate(p, (sx, 0, 0.2), (0, 0, -1), 1.0, 1.1, shade(RED, 1.1))
        m.tint_noise(0.1, 0.7)
        m.dirt(0.8)
        m = rig.mesh(f"FrontLower{name}", f"FrontLower{name}", color=RED)
        C.limb(m, el, wr, 1.15, 0.78, lambda t, a, co: mix(shade(RED, 0.8), DARK, t), bulge=0.25, sides=10)
        m.dirt(0.8)
        m = rig.mesh(f"FrontFoot{name}", f"FrontFoot{name}", color=DARK)
        C.clawed_foot(m, wr, (0.12 * sx, 1, 0), 1.25, shade(DARK, 1.15), BONE, toes=4, spread=0.55)
        m.dirt(0.8)

        # Arrière
        hp, kn, an = Vector((3.5 * sx, -5.4, 9.2)), Vector((5.0 * sx, -3.0, 5.2)), Vector((4.9 * sx, -6.4, 2.6))
        rig.bone(f"HindUpper{name}", hp, "Root")
        rig.bone(f"HindLower{name}", kn, f"HindUpper{name}")
        rig.bone(f"HindFoot{name}", an, f"HindLower{name}")
        m = rig.mesh(f"HindUpper{name}", f"HindUpper{name}", color=RED)
        C.limb(m, hp, kn, 2.3, 1.35, leg_skin, bulge=0.75, sides=12)
        for j in range(5):
            p = hp.lerp(kn, 0.1 + j * 0.18) + Vector((1.55 * sx, 0.2, 0.3))
            m.scale_plate(p, (sx, 0, 0.2), (0, 0, -1), 1.15, 1.25, shade(RED, 1.1))
        m.tint_noise(0.1, 0.7)
        m.dirt(0.8)
        m = rig.mesh(f"HindLower{name}", f"HindLower{name}", color=RED)
        C.limb(m, kn, an, 1.3, 0.8, lambda t, a, co: mix(shade(RED, 0.8), DARK, t), bulge=0.3, sides=10)
        m.cone(an, an + Vector((0, -1.5, 0.9)), 0.4, BONE, tip_color=shade(BONE, 0.5), sides=5, segments=3, proxy=False)
        m.dirt(0.8)
        m = rig.mesh(f"HindFoot{name}", f"HindFoot{name}", color=DARK)
        C.clawed_foot(m, an, (0.15 * sx, 1, 0), 1.45, shade(DARK, 1.15), BONE, toes=4, spread=0.5)
        m.dirt(0.8)

    # ------------------------------------------------------------------
    # Ailes
    # ------------------------------------------------------------------
    memb = C.membrane_color(MEMBRANE_IN, MEMBRANE_OUT, vein=DARK)
    for name, sx in SIDES:
        S = Vector((2.3 * sx, 3.2, 13.2))  # épaule
        E = Vector((9.5 * sx, 1.0, 20.5))  # coude
        W = Vector((17.5 * sx, 2.4, 17.2))  # poignet
        B = Vector((2.6 * sx, -5.5, 11.2))  # attache arrière sur le corps
        M1 = Vector((8.6 * sx, -7.4, 10.4))  # bord de fuite sous le coude
        tips = [Vector((28.5 * sx, 1.0, 22.0)), Vector((30.0 * sx, -4.5, 14.0)), Vector((25.0 * sx, -9.0, 8.6)),
                Vector((16.5 * sx, -10.0, 7.6))]
        rig.bone(f"Wing1{name}", S, "Root")
        rig.bone(f"Wing2{name}", E, f"Wing1{name}")
        rig.bone(f"Wing3{name}", W, f"Wing2{name}")

        m = rig.mesh(f"Wing1{name}", f"Wing1{name}", color=MEMBRANE_IN)
        C.limb(m, S, E, 0.8, 0.55, DARK, bulge=0.15, sides=8)
        m.sheet(C.seg(S, B, 7), C.seg(E, M1, 7), memb, across=7, sag=0.9, scallop=0.22)
        m.tint_noise(0.08, 0.3)

        m = rig.mesh(f"Wing2{name}", f"Wing2{name}", color=MEMBRANE_IN)
        C.limb(m, E, W, 0.55, 0.42, DARK, bulge=0.08, sides=8)
        m.cone(E, E + Vector((-0.4 * sx, -0.6, 2.4)), 0.42, BONE, tip_color=shade(BONE, 0.5), sides=5, segments=3, proxy=False)
        m.sheet(C.seg(E, M1, 7), C.seg(W, tips[3], 7), memb, across=7, sag=1.0, scallop=0.25)
        m.tint_noise(0.08, 0.3)

        m = rig.mesh(f"Wing3{name}", f"Wing3{name}", color=MEMBRANE_IN)
        fingers = []
        for j, tip in enumerate(tips):
            ctrl = W.lerp(tip, 0.5) + Vector((0, 0, 1.6 - j * 0.3))
            pts = F.bezier(W, ctrl, tip, 9)
            fingers.append(pts)
            m.tube(pts, lambda t: 0.44 * (1 - t) + 0.07, DARK, sides=6, proxy_step=3)
            m.cone(tip, tip + (tip - pts[-2]).normalized() * 1.5 + Vector((0, 0, -0.5)), 0.2, BONE,
                   tip_color=shade(BONE, 0.5), sides=5, segments=2, proxy=False)
        for j in range(3):
            m.sheet(fingers[j], fingers[j + 1], memb, across=6, sag=0.85, scallop=0.3)
        # Griffe du pouce au poignet
        m.cone(W, W + Vector((0.8 * sx, 2.6, 1.6)), 0.4, BONE, tip_color=shade(BONE, 0.5), bend=W + Vector((0, 1.4, 1.8)),
               sides=6, segments=4, proxy=False)
        m.ellipsoid(W, 0.6, DARK, u=8, v=6, proxy=False)
        m.tint_noise(0.08, 0.3)

    animations(rig)
    return rig


def clamp01(x):
    return max(0.0, min(1.0, x))


# ---------------------------------------------------------------------
# Animations
# ---------------------------------------------------------------------

TAIL = [f"Tail{i}" for i in range(1, 7)]
NECK = [f"Neck{i}" for i in range(1, 5)]


def wings(up=0.0, fold=0.0, sweep=0.0):
    """up : degrés vers le haut ; fold : repli du bras ; sweep : vers l'arrière."""
    pose = {}
    for name, sx in SIDES:
        pose[f"Wing1{name}"] = (0, -up * sx, -sweep * sx)
        pose[f"Wing2{name}"] = (0, -up * 0.45 * sx + fold * sx, -sweep * 0.5 * sx)
        pose[f"Wing3{name}"] = (0, -up * 0.3 * sx + fold * 0.8 * sx, 0)
    return pose


def neck_curl(a, yaw=0.0):
    """a > 0 : le cou se redresse (tête vers le haut et l'arrière)."""
    return {"Neck1": (a * 0.35, 0, yaw * 0.3), "Neck2": (a * 0.3, 0, yaw * 0.3), "Neck3": (a * 0.2, 0, yaw * 0.25),
            "Neck4": (a * 0.15, 0, yaw * 0.15)}


def legs(front=0.0, hind=0.0):
    """Plie les pattes (degrés) : sert à s'accroupir ou à se cabrer."""
    pose = {}
    for name, sx in SIDES:
        pose[f"FrontUpper{name}"] = (front, 0, 0)
        pose[f"FrontLower{name}"] = (-front * 1.7, 0, 0)
        pose[f"FrontFoot{name}"] = (front * 0.7, 0, 0)
        pose[f"HindUpper{name}"] = (-hind, 0, 0)
        pose[f"HindLower{name}"] = (hind * 1.7, 0, 0)
        pose[f"HindFoot{name}"] = (-hind * 0.7, 0, 0)
    return pose


def breathing(t, period=4.0, k=1.0):
    s = math.sin(TAU * t / period)
    c = math.cos(TAU * t / period)
    return C.combine(
        {"Root": ((0.8 * s * k, 0, 0), (0, 0, 0.22 * s * k))},
        {"Neck1": (1.5 * c * k, 0, 2.5 * s * k), "Neck2": (1.5 * c * k, 0, 2.0 * s * k), "Neck3": (-1.5 * c * k, 0, -2.0 * s * k),
         "Head": (-2.0 * c * k, 0, -3.0 * s * k), "Jaw": (-3.0 * max(0, s) * k, 0, 0)},
        C.chain_wave(TAIL, t, period, 6.0 * k, axis=2, lag=0.75, grow=0.25),
        C.chain_wave(TAIL, t, period / 2, 1.5 * k, axis=0, lag=0.6),
        wings(up=4.0 * s * k, fold=2.0 * c * k),
    )


def animations(rig):
    def idle(t):
        return breathing(t, 4.0)

    def spawn(t):
        # Descend du ciel en battant des ailes, se pose, puis rugit.
        z = keys(t, [(0, 60), (1.9, 3.0), (2.25, -1.2), (2.6, 0)])
        flap = math.sin(TAU * t / 0.62) * keys(t, [(0, 34), (1.9, 30), (2.4, 0)])
        roar = C.env(t, 2.5, 3.6, 0.3)
        return C.combine(
            {"Root": ((keys(t, [(0, 14), (1.9, 10), (2.3, -3), (2.7, 0)]), 0, 0), (0, 0, z))},
            wings(up=10 + flap, fold=-flap * 0.3),
            legs(front=keys(t, [(0, -25), (1.9, -20), (2.25, 22), (2.7, 0)]), hind=keys(t, [(0, -20), (1.9, -15), (2.25, 22), (2.7, 0)])),
            neck_curl(18 * roar),
            {"Head": (14 * roar + 2 * math.sin(t * 40) * roar, 0, 0), "Jaw": (-34 * roar, 0, 0)},
            C.chain_wave(TAIL, t, 1.2, 8, axis=0, lag=0.6),
        )

    def attack1(t):
        # Se cabre puis retombe de tout son poids : onde de choc (Impact).
        rear = keys(t, [(0, 0), (0.75, 30), (1.0, 32), (1.2, -5), (1.5, 2), (2.2, 0)])
        lift = keys(t, [(0, 0), (0.75, 3.0), (1.0, 3.2), (1.2, -1.0), (1.5, 0.2), (2.2, 0)])
        return C.combine(
            {"Root": ((rear, 0, 0), (0, 0, lift))},
            legs(front=keys(t, [(0, 0), (0.75, -38), (1.0, -42), (1.2, 18), (1.6, 0)]),
                 hind=keys(t, [(0, 0), (0.75, 26), (1.0, 28), (1.2, 16), (1.6, 0)])),
            {f"HindUpper{n}": (rear * 0.9, 0, 0) for n, _ in SIDES},
            wings(up=keys(t, [(0, 0), (0.75, 30), (1.0, 34), (1.2, -22), (1.6, 0)]), fold=keys(t, [(0, 0), (1.0, -10), (1.2, 8), (1.6, 0)])),
            neck_curl(keys(t, [(0, 0), (0.75, -22), (1.0, -26), (1.2, 12), (1.7, 0)])),
            {"Jaw": (keys(t, [(0, 0), (0.75, -25), (1.2, -30), (1.7, 0)]), 0, 0)},
            C.chain_wave(TAIL, t, 1.1, 10, axis=0, lag=0.7),
            C.scaled(breathing(t), 0.3),
        )

    def attack2(t):
        # Arme le cou en arrière puis crache des boules de feu (Cast).
        back = keys(t, [(0, 0), (0.6, 34), (0.85, 30), (1.0, -26), (2.0, -24), (2.6, 0)])
        shake = math.sin(t * 46) * 1.6 * C.env(t, 1.0, 2.0, 0.15)
        sweep = math.sin((t - 1.0) * TAU / 1.0) * 16 * C.env(t, 1.0, 2.05, 0.25)
        return C.combine(
            neck_curl(back, yaw=sweep),
            {"Head": (-back * 0.5 + shake, 0, sweep * 0.5), "Jaw": (keys(t, [(0, 0), (0.6, -6), (0.95, -40), (2.0, -38), (2.4, 0)]), 0, 0)},
            {"Root": ((keys(t, [(0, 0), (0.6, 5), (1.0, -5), (2.0, -4), (2.6, 0)]), 0, 0),
                      (0, keys(t, [(0, 0), (0.6, -1.0), (1.0, 1.4), (2.0, 1.2), (2.6, 0)]), 0))},
            wings(up=keys(t, [(0, 0), (0.6, 14), (1.0, -10), (2.0, -8), (2.6, 0)]), sweep=keys(t, [(0, 0), (1.0, 12), (2.0, 10), (2.6, 0)])),
            legs(front=keys(t, [(0, 0), (1.0, 10), (2.0, 9), (2.6, 0)]), hind=keys(t, [(0, 0), (0.6, 8), (1.0, 0), (2.6, 0)])),
            C.chain_wave(TAIL, t, 1.3, 9, axis=2, lag=0.7, grow=0.2),
        )

    def hit(t):
        k = keys(t, [(0, 0), (0.1, 1), (0.3, 0.4), (0.6, 0)])
        return C.combine(
            {"Root": ((-4 * k, 0, 3 * k), (0, 0, -0.9 * k))},
            neck_curl(16 * k, yaw=10 * k),
            {"Head": (12 * k, 0, -8 * k), "Jaw": (-20 * k, 0, 0)},
            wings(up=-14 * k, fold=10 * k),
            legs(front=12 * k, hind=12 * k),
            {b: (10 * k, 0, 0) for b in TAIL[:3]},
        )

    def rage(t):
        # Rugit vers le ciel, ailes grandes ouvertes.
        k = C.env(t, 0.0, 2.4, 0.4)
        shake = math.sin(t * 42) * 1.5 * k
        return C.combine(
            {"Root": ((10 * k, 0, 0), (0, 0, 0.8 * k))},
            neck_curl(24 * k),
            {"Head": (22 * k + shake, 0, shake), "Jaw": (-42 * k, 0, 0)},
            wings(up=30 * k + 4 * math.sin(t * 9) * k, fold=-12 * k),
            legs(front=-10 * k, hind=10 * k),
            C.chain_wave(TAIL, t, 0.8, 12 * k, axis=2, lag=0.8, grow=0.2),
        )

    def death(t):
        # S'effondre : les pattes cèdent, le cou tombe, les ailes s'affaissent.
        k = keys(t, [(0, 0), (0.5, -0.25), (1.6, 1.0), (3.5, 1.0)])
        stagger = math.sin(t * 9) * C.env(t, 0.0, 1.3, 0.3)
        return C.combine(
            {"Root": ((3 * stagger - 4 * k, 0, 9 * k + 3 * stagger), (0, 0, -5.2 * max(0, k)))},
            legs(front=44 * max(0, k), hind=40 * max(0, k)),
            neck_curl(keys(t, [(0, 0), (0.5, 24), (1.9, -52), (3.5, -52)]), yaw=keys(t, [(0, 0), (1.9, 30), (3.5, 30)])),
            {"Head": (keys(t, [(0, 0), (0.5, 18), (1.9, 6), (3.5, 6)]), keys(t, [(0, 0), (1.9, 35), (3.5, 35)]), keys(t, [(0, 0), (1.9, 20), (3.5, 20)])),
             "Jaw": (keys(t, [(0, 0), (0.5, -36), (1.9, -12), (3.5, -12)]), 0, 0)},
            wings(up=keys(t, [(0, 0), (0.5, 20), (1.8, -34), (3.5, -36)]), fold=keys(t, [(0, 0), (1.8, 16), (3.5, 18)]),
                  sweep=keys(t, [(0, 0), (1.8, 14), (3.5, 14)])),
            {b: (keys(t, [(0, 0), (1.8, 5 + 3 * i), (3.5, 5 + 3 * i)]), 0, keys(t, [(0, 0), (1.8, 9), (3.5, 9)])) for i, b in enumerate(TAIL)},
        )

    rig.anim("Idle", 4.0, True, idle)
    rig.anim("Spawn", 3.8, False, spawn, {"Land": 2.25, "Roar": 2.6})
    rig.anim("Attack1", 2.2, False, attack1, {"Impact": 1.2})
    rig.anim("Attack2", 2.6, False, attack2, {"Cast": 1.0})
    rig.anim("Hit", 0.6, False, hit)
    rig.anim("Rage", 2.4, False, rage, {"Roar": 0.4})
    rig.anim("Death", 3.5, False, death, {"Fall": 1.6})


CAMERA = dict(target=(0, -3, 11), distance=92, azimuth=38, elevation=14, samples=56, sun=3.2,
              sky=((0.07, 0.05, 0.06), (0.16, 0.14, 0.2)))
SHOTS = (("Attack1", 1.0), ("Attack2", 1.4), ("Rage", 1.2))
SIDE = dict(CAMERA, azimuth=90, elevation=6, distance=100)

if __name__ == "__main__":
    build().export_all(camera=None if "--no-render" in sys.argv else CAMERA, pose_shots=() if "--fast" in sys.argv else SHOTS)
