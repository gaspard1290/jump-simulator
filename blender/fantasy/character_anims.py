"""
character_anims.py : animations du personnage (R15) de Jump Simulator.

    blender --background --python blender/fantasy/character_anims.py

Un mannequin R15 en blocs, dont les os portent le nom des articulations
Roblox (Root, Waist, Neck, RightShoulder, RightElbow, RightHip...).
Les animations sont jouées dans le jeu par CharacterAnimator.client.lua,
qui écrit Motor6D.Transform : rien à publier, pas d'AnimationId.

    Idle       respiration héroïque (boucle, quand on ne bouge pas)
    Jump       détente : bras lancés vers le haut, corps tendu
    Flip       salto avant groupé (grands sauts depuis un jump pad)
    Land       réception : flexion des genoux, bras en arrière
    SuperLand  atterrissage de super-héros (un genou et un poing au sol)
    LevelUp    charge, vrille de 360° bras en V, réception

Sorties :
    blender/blend/CharacterAnims.blend, blender/export/fantasy/CharacterAnims_Animated.fbx
    src/ReplicatedStorage/Shared/Fantasy/CharacterAnims.lua

Repère : (0, 0, 0) = HumanoidRootPart, pieds à z = -3, le perso regarde vers +Y.
"""

import math
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import fx_common as F  # noqa: E402
import creature as C  # noqa: E402
from fx_common import keys  # noqa: E402

TAU = math.tau
THIGH, SHIN = 0.8, 0.9
SKIN = (245, 205, 150)
SHIRT = (60, 140, 230)
PANTS = (50, 60, 90)
SIDES = (("Right", 1), ("Left", -1))


def build():
    F.clear_scene()
    rig = F.Rig("Character")
    rig.bone("Root", (0, 0, -1.0))
    rig.bone("Waist", (0, 0, -0.6), "Root")
    rig.bone("Neck", (0, 0, 1.0), "Waist")
    rig.mesh("LowerTorso", "Root", color=PANTS).box((0, 0, -0.8), (2, 1, 0.4), bevel=0.06)
    rig.mesh("UpperTorso", "Waist", color=SHIRT).box((0, 0, 0.2), (2, 1, 1.6), bevel=0.08)
    head = rig.mesh("Head", "Neck", color=SKIN)
    head.box((0, 0, 1.6), (1.2, 1.2, 1.2), bevel=0.2)
    for sx in (-1, 1):
        head.box((0.28 * sx, 0.6, 1.7), (0.16, 0.06, 0.3), (40, 40, 50), proxy=False)
    for name, sx in SIDES:
        rig.bone(f"{name}Shoulder", (1.0 * sx, 0, 0.56), "Waist")
        rig.bone(f"{name}Elbow", (1.5 * sx, 0, -0.1), f"{name}Shoulder")
        rig.bone(f"{name}Wrist", (1.5 * sx, 0, -0.9), f"{name}Elbow")
        rig.bone(f"{name}Hip", (0.5 * sx, 0, -1.0), "Root")
        rig.bone(f"{name}Knee", (0.5 * sx, 0, -1.0 - THIGH), f"{name}Hip")
        rig.bone(f"{name}Ankle", (0.5 * sx, 0, -1.0 - THIGH - SHIN), f"{name}Knee")
        rig.mesh(f"{name}UpperArm", f"{name}Shoulder", color=SHIRT).box((1.5 * sx, 0, 0.4), (1, 1, 1.2), bevel=0.08)
        rig.mesh(f"{name}LowerArm", f"{name}Elbow", color=SKIN).box((1.5 * sx, 0, -0.5), (1, 1, 0.9), bevel=0.08)
        rig.mesh(f"{name}Hand", f"{name}Wrist", color=SKIN).box((1.5 * sx, 0, -1.05), (1, 1, 0.3), bevel=0.06)
        rig.mesh(f"{name}UpperLeg", f"{name}Hip", color=PANTS).box((0.5 * sx, 0, -1.4), (1, 1, 0.9), bevel=0.08)
        rig.mesh(f"{name}LowerLeg", f"{name}Knee", color=PANTS).box((0.5 * sx, 0, -2.25), (1, 1, 1.0), bevel=0.08)
        rig.mesh(f"{name}Foot", f"{name}Ankle", color=(40, 40, 50)).box((0.5 * sx, 0.05, -2.85), (1, 1.1, 0.3), bevel=0.06)
    animations(rig)
    return rig


# ---------------------------------------------------------------------
# Poses
# ---------------------------------------------------------------------

def leg(name, hip, tuck=0.0):
    """Plie une jambe en gardant le pied sous la hanche. Renvoie (pose, descente du bassin)."""
    a = math.radians(hip)
    b = math.asin(max(-1, min(1, THIGH / SHIN * math.sin(a))))
    pose = {f"{name}Hip": (hip + tuck, 0, 0), f"{name}Knee": (-(hip + math.degrees(b)) - tuck * 1.6, 0, 0),
            f"{name}Ankle": (math.degrees(b) + tuck * 0.4, 0, 0)}
    return pose, THIGH * (1 - math.cos(a)) + SHIN * (1 - math.cos(b))


def crouch(a, root_rot=(0, 0, 0)):
    p1, drop = leg("Right", a)
    p2, _ = leg("Left", a)
    return C.combine(p1, p2, {"Root": (root_rot, (0, 0, -drop))})


def arms(forward=0.0, out=0.0, elbow=0.0, right=1.0, left=1.0):
    pose = {}
    for name, sx in SIDES:
        k = right if sx > 0 else left
        pose[f"{name}Shoulder"] = (forward * k, -out * sx * k, 0)
        pose[f"{name}Elbow"] = (elbow * k, 0, 0)
    return pose


def animations(rig):
    def idle(t):
        s = math.sin(TAU * t / 3.0)
        c = math.cos(TAU * t / 3.0)
        return C.combine(
            {"Waist": (-2.0 + 1.5 * s, 0, 0), "Neck": (1.0 - 1.5 * s, 0, 3.0 * math.sin(TAU * t / 6.0))},
            arms(forward=-3 + 2 * c, out=7 + 2 * s, elbow=8 + 3 * s),
            crouch(3 + 1.5 * s),
        )

    def jump(t):
        k = keys(t, [(0, 0), (0.1, 1), (0.28, 0.7), (0.5, 0)])
        return C.combine(
            {"Waist": (-10 * k, 0, 0), "Neck": (12 * k, 0, 0)},
            arms(forward=165 * k, out=14 * k, elbow=-6 * k),
            {"RightHip": (-12 * k, 0, 0), "LeftHip": (18 * k, 0, 0), "RightKnee": (-8 * k, 0, 0), "LeftKnee": (-34 * k, 0, 0),
             "RightAnkle": (-30 * k, 0, 0), "LeftAnkle": (-26 * k, 0, 0)},
        )

    def flip(t):
        # Salto avant groupé : un tour complet en 0,8 s.
        k = C.env(t, 0.0, 0.8, 0.18)
        turn = -360 * F.smooth(t / 0.8)
        return C.combine(
            {"Root": ((turn, 0, 0), (0, 0, 0.5 * k)), "Waist": (-34 * k, 0, 0), "Neck": (-20 * k, 0, 0)},
            arms(forward=62 * k, out=8 * k, elbow=70 * k),
            {"RightHip": (104 * k, 0, 0), "LeftHip": (104 * k, 0, 0), "RightKnee": (-118 * k, 0, 0), "LeftKnee": (-118 * k, 0, 0)},
        )

    def land(t):
        a = keys(t, [(0, 0), (0.09, 46), (0.22, 34), (0.45, 0)])
        k = a / 46
        return C.combine(
            crouch(a),
            {"Waist": (-16 * k, 0, 0), "Neck": (10 * k, 0, 0)},
            arms(forward=-38 * k, out=22 * k, elbow=26 * k),
        )

    def super_land(t):
        # Genou droit et poing gauche au sol, bras droit en arrière, tête baissée puis relevée.
        k = keys(t, [(0, 0), (0.1, 1), (0.55, 1), (0.9, 0)])
        look = keys(t, [(0, 0), (0.1, -26), (0.4, -26), (0.6, 14), (0.9, 0)])
        right, _ = leg("Right", 0)
        return C.combine(
            {"Root": ((-10 * k, 0, 0), (0, 0, -1.28 * k)), "Waist": (-30 * k, 0, 10 * k), "Neck": (look, 0, 0)},
            {"LeftHip": (86 * k, 0, 0), "LeftKnee": (-96 * k, 0, 0), "LeftAnkle": (20 * k, 0, 0)},
            {"RightHip": (-8 * k, 0, 0), "RightKnee": (-88 * k, 0, 0), "RightAnkle": (-40 * k, 0, 0)},
            {"LeftShoulder": (58 * k, -6 * k, 0), "LeftElbow": (-4 * k, 0, 0), "LeftWrist": (-30 * k, 0, 0)},
            {"RightShoulder": (-62 * k, -34 * k, 0), "RightElbow": (22 * k, 0, 0)},
        )

    def level_up(t):
        # Charge (0-0,35 s), vrille bras en V (0,35-1,05 s), réception (1,05-1,6 s).
        charge = keys(t, [(0, 0), (0.3, 1), (0.42, 0), (1.6, 0)])
        air = keys(t, [(0, 0), (0.35, 0), (0.5, 1), (0.95, 1), (1.1, 0), (1.6, 0)])
        landk = keys(t, [(0, 0), (1.05, 0), (1.16, 1), (1.3, 0.6), (1.6, 0)])
        turn = 360 * F.smooth((t - 0.35) / 0.75) if t > 0.35 else 0
        up = keys(t, [(0, 0), (0.35, 0), (0.68, 1.5), (1.08, 0), (1.6, 0)])
        base = crouch(52 * charge + 40 * landk, root_rot=(0, 0, turn))
        r, l = base["Root"]
        base["Root"] = (r, (0, 0, l[2] + up))
        return C.combine(
            base,
            {"Waist": (-18 * charge + 12 * air - 14 * landk, 0, 0), "Neck": (8 * charge + 18 * air + 8 * landk, 0, 0)},
            arms(forward=-46 * charge + 172 * air - 30 * landk, out=14 * charge + 30 * air + 20 * landk, elbow=40 * charge + 22 * landk),
            {"RightHip": (30 * air, 0, 0), "RightKnee": (-70 * air, 0, 0), "LeftHip": (-10 * air, 0, 0), "LeftKnee": (-14 * air, 0, 0),
             "LeftAnkle": (-28 * air, 0, 0), "RightAnkle": (-20 * air, 0, 0)},
        )

    rig.anim("Idle", 6.0, True, idle)
    rig.anim("Jump", 0.5, False, jump)
    rig.anim("Flip", 0.8, False, flip)
    rig.anim("Land", 0.45, False, land)
    rig.anim("SuperLand", 0.9, False, super_land, {"Impact": 0.1})
    rig.anim("LevelUp", 1.6, False, level_up, {"Burst": 0.5})


SHOTS = (("Idle", 0.75), ("Jump", 0.12), ("Flip", 0.4), ("Land", 0.1), ("SuperLand", 0.3), ("LevelUp", 0.25), ("LevelUp", 0.7),
         ("LevelUp", 1.16))


def main(render=True):
    rig = build()
    objects = rig.build_objects()
    rig.build_armature()
    rig.bake_actions(step=1)
    index = {name: f'"{name}"' for name in rig.bones}
    header = ("-- GÉNÉRÉ par blender/fantasy/character_anims.py : ne pas modifier à la main.\n"
              "-- Pistes par nom de Motor6D (R15). R = quaternions (x, y, z, w), P = positions en studs pour un perso x1.")
    F.write_luau(os.path.join(F.LUAU_DIR, "CharacterAnims.lua"), F.anims_to_luau(rig.anims, index, header))
    if render:
        from PIL import Image
        tiles = []
        for i, (name, t) in enumerate(SHOTS):
            rig.set_pose(name, t)
            F.setup_render(target=(0, 0, -0.4), distance=13, azimuth=35, elevation=10, width=480, height=560, samples=24,
                           ground_z=-3.0, sky=((0.08, 0.1, 0.16), (0.3, 0.38, 0.55)))
            path = os.path.join(F.PREVIEW_DIR, f"_char_{i}.png")
            F.render(path)
            tiles.append(path)
        sheet = Image.new("RGB", (480 * 4, 560 * 2))
        for i, path in enumerate(tiles):
            sheet.paste(Image.open(path).convert("RGB"), ((i % 4) * 480, (i // 4) * 560))
            os.remove(path)
        sheet.save(os.path.join(F.PREVIEW_DIR, "CharacterAnims.png"))
    rig.bake_reset()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(F.BLEND_DIR, "CharacterAnims.blend"))
    F.export_fbx(objects + [rig.armature], os.path.join(F.EXPORT_DIR, "CharacterAnims_Animated.fbx"), animated=True)


if __name__ == "__main__":
    main(render="--no-render" not in sys.argv)
