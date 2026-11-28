"""
build_all.py : régénère TOUS les assets fantasy d'un coup.

    blender --background --python blender/fantasy/build_all.py
    blender --background --python blender/fantasy/build_all.py -- --no-render   (plus rapide)

Écrit :
    blender/export/fantasy/*.fbx          à importer dans Roblox Studio
    blender/blend/*.blend                 à ouvrir dans Blender
    blender/previews/*.png                aperçus
    src/ReplicatedStorage/Shared/Fantasy/ modules Luau lus par le jeu
"""

import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import auras_fantasy  # noqa: E402
import boss_demon  # noqa: E402
import boss_dragon  # noqa: E402
import boss_golem  # noqa: E402
import character_anims  # noqa: E402

RENDER = "--no-render" not in sys.argv

auras_fantasy.main(render=RENDER)
for module in (boss_dragon, boss_demon, boss_golem):
    module.build().export_all(camera=module.CAMERA if RENDER else None, pose_shots=module.SHOTS if RENDER else ())
character_anims.main(render=RENDER)
print("[Fantasy] Terminé.")
