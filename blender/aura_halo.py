"""
aura_halo.py : HALO CÉLESTE (aura "Halo", niveau 22)

Un anneau plat au-dessus de la tête, entouré de 16 petits rayons,
comme une couronne de lumière.

Lancer : blender --background --python blender/aura_halo.py
Résultat : blender/export/AuraHalo.fbx
"""

import importlib
import math
import os
import sys

import bpy

# Trouve aura_common.py, que le script soit lancé en ligne de commande
# (blender --background --python ...) ou depuis l'onglet Scripting.
HERE = os.path.dirname(os.path.abspath(__file__))
if not os.path.exists(os.path.join(HERE, "aura_common.py")):
    space = getattr(bpy.context, "space_data", None)
    text = getattr(space, "text", None)
    if text and text.filepath:
        HERE = os.path.dirname(bpy.path.abspath(text.filepath))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import aura_common as A  # noqa: E402

importlib.reload(A)

NAME = "AuraHalo"
RADIUS = 1.0  # rayon de l'anneau (studs)
THICKNESS = 0.13  # épaisseur du tube
FLATTEN = 0.45  # aplatissement vertical (1 = tube rond)
RAYS = 16  # rayons autour du halo
RAY_LENGTH = 0.45


def build():
    bm = A.bmesh.new()
    A.torus_ring(bm, RADIUS, THICKNESS, major_segments=64, minor_segments=10, flatten=FLATTEN)
    for i in range(RAYS):
        angle = i / RAYS * math.tau
        cx, cy = math.cos(angle), math.sin(angle)
        # Un rayon sur deux est plus long
        length = RAY_LENGTH * (1.0 if i % 2 == 0 else 0.6)
        start = RADIUS + THICKNESS * 0.6
        points = [(cx * (start + length * k / 4), cy * (start + length * k / 4), 0) for k in range(5)]
        A.tube_along(bm, points, lambda t: 0.06 * (1 - t) + 0.01, sides=6)
    obj = A.new_object(NAME, bm)
    A.add_material(obj, NAME + "_Mat", (255, 225, 120))
    return obj


if __name__ == "__main__":
    A.clear_scene()
    A.export_fbx(build(), NAME + ".fbx")
