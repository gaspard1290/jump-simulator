"""
aura_torus.py : TORE D'ÉNERGIE (aura "Tore", niveau 25)

Un anneau ondulé horizontal autour de la taille du personnage.
Le petit rayon "respire" 8 fois sur le tour : en tournant (Spin dans
Config), l'anneau donne une impression de vague d'énergie.

Lancer : blender --background --python blender/aura_torus.py
     ou : Blender > onglet Scripting > Ouvrir > Run Script
Résultat : blender/export/AuraTorus.fbx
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

NAME = "AuraTorus"
MAJOR_RADIUS = 2.4  # rayon de l'anneau (studs, perso taille x1)
MINOR_RADIUS = 0.16  # épaisseur du tube
WAVES = 8  # nombre de bosses sur le tour
WAVE_AMOUNT = 0.45  # 0 = tore lisse


def build():
    bm = A.bmesh.new()
    A.torus_ring(
        bm,
        MAJOR_RADIUS,
        MINOR_RADIUS,
        major_segments=96,
        minor_segments=12,
        wave=lambda theta: 1 + WAVE_AMOUNT * math.sin(theta * WAVES),
    )
    # Deuxième anneau très fin, légèrement plus large, en contre-phase
    A.torus_ring(
        bm,
        MAJOR_RADIUS + 0.35,
        MINOR_RADIUS * 0.4,
        major_segments=96,
        minor_segments=8,
        wave=lambda theta: 1 + WAVE_AMOUNT * math.cos(theta * WAVES),
        z=0.12,
    )
    obj = A.new_object(NAME, bm)
    A.add_material(obj, NAME + "_Mat", (90, 230, 255))
    return obj


if __name__ == "__main__":
    A.clear_scene()
    A.export_fbx(build(), NAME + ".fbx")
