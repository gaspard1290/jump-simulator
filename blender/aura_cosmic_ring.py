"""
aura_cosmic_ring.py : ANNEAU COSMIQUE (aura "Anneau cosmique", niveau 30)

Un anneau de planète autour du personnage : une bande principale,
un anneau fin plus large, et des étoiles / petites planètes posées
dessus. Il est incliné en jeu (Rotation dans Config) et tourne.

Lancer : blender --background --python blender/aura_cosmic_ring.py
Résultat : blender/export/AuraCosmicRing.fbx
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

NAME = "AuraCosmicRing"
RADIUS = 3.0  # rayon de la bande principale (studs)
OUTER_RADIUS = 3.6  # anneau fin extérieur
STARS = 10  # petites étoiles sur la bande
PLANETS = 3  # planètes plus grosses


def build():
    bm = A.bmesh.new()
    # Bande principale : tube très aplati (anneau de Saturne)
    A.torus_ring(bm, RADIUS, 0.16, major_segments=96, minor_segments=8, flatten=0.25)
    # Anneau fin extérieur
    A.torus_ring(bm, OUTER_RADIUS, 0.05, major_segments=96, minor_segments=6)
    # Anneau intérieur pointillé : des petites perles
    for i in range(24):
        angle = i / 24 * math.tau
        A.sphere(bm, (math.cos(angle) * (RADIUS - 0.45), math.sin(angle) * (RADIUS - 0.45), 0), 0.06, subdivisions=1)
    # Étoiles sur la bande
    for i in range(STARS):
        angle = i / STARS * math.tau + 0.2
        A.sphere(bm, (math.cos(angle) * RADIUS, math.sin(angle) * RADIUS, 0.05), 0.14, subdivisions=1)
    # Planètes (plus grosses, réparties sur l'anneau extérieur)
    for i in range(PLANETS):
        angle = i / PLANETS * math.tau + 0.9
        A.sphere(bm, (math.cos(angle) * OUTER_RADIUS, math.sin(angle) * OUTER_RADIUS, 0), 0.3, subdivisions=2)
    obj = A.new_object(NAME, bm)
    A.add_material(obj, NAME + "_Mat", (170, 110, 255))
    return obj


if __name__ == "__main__":
    A.clear_scene()
    A.export_fbx(build(), NAME + ".fbx")
