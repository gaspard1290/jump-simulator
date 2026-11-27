"""
aura_spiral.py : DOUBLE SPIRALE (aura "Spirale", niveau 28)

Deux hélices qui montent autour du personnage, des pieds au-dessus
de la tête, et s'affinent vers le haut (comme une tornade).

Lancer : blender --background --python blender/aura_spiral.py
Résultat : blender/export/AuraSpiral.fbx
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

NAME = "AuraSpiral"
RADIUS_BOTTOM = 2.3  # rayon de l'hélice en bas (studs)
RADIUS_TOP = 1.4  # rayon en haut : la spirale se resserre
HEIGHT = 6.5  # hauteur totale (perso x1 = ~5 studs)
TURNS = 2.5  # tours complets
STRANDS = 2  # nombre d'hélices
TUBE_BOTTOM = 0.2  # épaisseur en bas
TUBE_TOP = 0.05  # épaisseur en haut
SAMPLES = 160  # points par hélice


def build():
    bm = A.bmesh.new()
    for strand in range(STRANDS):
        offset = strand / STRANDS * math.tau
        points = []
        for i in range(SAMPLES):
            t = i / (SAMPLES - 1)
            angle = offset + t * TURNS * math.tau
            r = RADIUS_BOTTOM + (RADIUS_TOP - RADIUS_BOTTOM) * t
            points.append((math.cos(angle) * r, math.sin(angle) * r, -HEIGHT / 2 + t * HEIGHT))
        A.tube_along(bm, points, lambda t: TUBE_BOTTOM + (TUBE_TOP - TUBE_BOTTOM) * t, sides=8)
        # Petite étoile au bout de chaque hélice
        A.sphere(bm, points[-1], TUBE_BOTTOM * 1.2, subdivisions=1)
    obj = A.new_object(NAME, bm)
    A.add_material(obj, NAME + "_Mat", (255, 120, 220))
    return obj


if __name__ == "__main__":
    A.clear_scene()
    A.export_fbx(build(), NAME + ".fbx")
