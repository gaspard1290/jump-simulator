"""
export_all.py : génère et exporte les 4 auras d'un coup.

    blender --background --python blender/export_all.py

Écrit dans blender/export/ :
    AuraHalo.fbx        (niveau 22)
    AuraTorus.fbx       (niveau 25)
    AuraSpiral.fbx      (niveau 28)
    AuraCosmicRing.fbx  (niveau 30)

Puis suivre blender/README.md pour les importer dans Roblox Studio.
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

import aura_cosmic_ring  # noqa: E402
import aura_halo  # noqa: E402
import aura_spiral  # noqa: E402
import aura_torus  # noqa: E402

for module in (aura_halo, aura_torus, aura_spiral, aura_cosmic_ring):
    importlib.reload(module)
    A.clear_scene()
    A.export_fbx(module.build(), module.NAME + ".fbx")

print("[Aura] Terminé : 4 fichiers dans", A.EXPORT_DIR)
