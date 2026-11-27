"""
aura_common.py : outils partagés par les scripts d'aura de Jump Simulator.

Ne se lance pas tout seul : il est importé par aura_torus.py,
aura_spiral.py, aura_halo.py, aura_cosmic_ring.py et export_all.py.

Convention d'échelle
--------------------
On modélise en "studs" : 1 unité Blender = 1 stud Roblox, pour un
personnage de taille x1 (environ 5 studs de haut, centré sur son
HumanoidRootPart). L'export FBX se fait avec Scale 0.01 et
"Apply Transform", la convention du projet pour Roblox.

De toute façon, Auras.lua impose la taille finale de la MeshPart
(Config.Auras[i].Mesh.Size × taille du personnage) : si l'import
arrive trop grand ou trop petit dans Studio, ce n'est pas grave.

Limite Roblox : 20 000 triangles par mesh. Les auras font toutes
moins de 6 000 triangles.
"""

import math
import os

import bpy  # en premier : bmesh dépend de bpy
import bmesh  # noqa: E402

# Dossier où sont écrits les .fbx (blender/export/ à côté des scripts).
EXPORT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "export")

# Réglages FBX pour Roblox
FBX_SCALE = 0.01


def clear_scene():
    """Vide la scène (objets, meshes et matériaux orphelins)."""
    if bpy.context.object and bpy.context.object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for mesh in list(bpy.data.meshes):
        if mesh.users == 0:
            bpy.data.meshes.remove(mesh)
    for mat in list(bpy.data.materials):
        if mat.users == 0:
            bpy.data.materials.remove(mat)


def new_object(name, bm):
    """Crée un objet mesh à partir d'un bmesh et le met dans la scène."""
    mesh = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    for poly in mesh.polygons:
        poly.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def add_material(obj, name, rgb, emission=2.0):
    """Matériau émissif (aperçu dans Blender ; Roblox utilise Neon + Color)."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        color = (rgb[0] / 255, rgb[1] / 255, rgb[2] / 255, 1)
        bsdf.inputs["Base Color"].default_value = color
        # Le nom de l'entrée a changé entre Blender 3.x et 4.x
        for key in ("Emission Color", "Emission"):
            if key in bsdf.inputs:
                bsdf.inputs[key].default_value = color
                break
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = emission
    obj.data.materials.append(mat)
    return mat


def tube_along(bm, points, radius_at, sides=10, cap=True):
    """
    Construit un tube le long d'une liste de points 3D.
    radius_at(t) donne le rayon du tube à t (0 = début, 1 = fin).
    Renvoie la liste des anneaux de sommets.
    """
    rings = []
    count = len(points)
    for i, p in enumerate(points):
        # Tangente (différence avec les voisins)
        a = points[max(0, i - 1)]
        b = points[min(count - 1, i + 1)]
        tx, ty, tz = b[0] - a[0], b[1] - a[1], b[2] - a[2]
        tl = math.sqrt(tx * tx + ty * ty + tz * tz) or 1
        tx, ty, tz = tx / tl, ty / tl, tz / tl
        # Vecteur "haut" de référence (Z), corrigé s'il est parallèle
        ux, uy, uz = (0, 0, 1) if abs(tz) < 0.95 else (1, 0, 0)
        # n = t × u, puis b = t × n : un repère orthonormé autour de la tangente
        nx, ny, nz = ty * uz - tz * uy, tz * ux - tx * uz, tx * uy - ty * ux
        nl = math.sqrt(nx * nx + ny * ny + nz * nz) or 1
        nx, ny, nz = nx / nl, ny / nl, nz / nl
        bx, by, bz = ty * nz - tz * ny, tz * nx - tx * nz, tx * ny - ty * nx
        r = radius_at(i / (count - 1))
        ring = []
        for s in range(sides):
            ang = s / sides * math.tau
            c, si = math.cos(ang) * r, math.sin(ang) * r
            ring.append(bm.verts.new((p[0] + nx * c + bx * si, p[1] + ny * c + by * si, p[2] + nz * c + bz * si)))
        rings.append(ring)
    for i in range(count - 1):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(sides):
            bm.faces.new((r0[s], r0[(s + 1) % sides], r1[(s + 1) % sides], r1[s]))
    if cap:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    return rings


def torus_ring(bm, major, minor, major_segments=64, minor_segments=12, wave=None, z=0.0, flatten=1.0):
    """
    Tore fermé dans le plan XY (axe Z), centré sur (0, 0, z).
    wave(theta) -> facteur multiplié au petit rayon (pour un tore "vivant").
    flatten < 1 aplatit la section verticalement (halo plat).
    """
    rings = []
    for i in range(major_segments):
        theta = i / major_segments * math.tau
        cx, cy = math.cos(theta), math.sin(theta)
        r = minor * (wave(theta) if wave else 1)
        ring = []
        for j in range(minor_segments):
            phi = j / minor_segments * math.tau
            d = major + math.cos(phi) * r
            ring.append(bm.verts.new((cx * d, cy * d, z + math.sin(phi) * r * flatten)))
        rings.append(ring)
    for i in range(major_segments):
        r0, r1 = rings[i], rings[(i + 1) % major_segments]
        for j in range(minor_segments):
            bm.faces.new((r0[j], r1[j], r1[(j + 1) % minor_segments], r0[(j + 1) % minor_segments]))
    return rings


def sphere(bm, center, radius, subdivisions=2):
    """Petite icosphère (étoile / planète) ajoutée au bmesh."""
    result = bmesh.ops.create_icosphere(bm, subdivisions=subdivisions, radius=radius)
    bmesh.ops.translate(bm, verts=result["verts"], vec=center)
    return result["verts"]


def triangle_count(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def export_fbx(obj, filename):
    """Applique les transformations et exporte l'objet seul en .fbx pour Roblox."""
    os.makedirs(EXPORT_DIR, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    path = os.path.join(EXPORT_DIR, filename)
    bpy.ops.export_scene.fbx(
        filepath=path,
        use_selection=True,
        object_types={"MESH"},
        global_scale=FBX_SCALE,  # Scale 0.01 (convention du projet)
        apply_unit_scale=True,
        apply_scale_options="FBX_SCALE_ALL",
        bake_space_transform=True,  # "Apply Transform" dans l'exporteur
        axis_forward="-Z",
        axis_up="Y",  # Roblox : Y vers le haut
        use_mesh_modifiers=True,
        mesh_smooth_type="FACE",
        add_leaf_bones=False,
        bake_anim=False,
    )
    print(f"[Aura] {filename} exporté ({triangle_count(obj)} triangles) -> {path}")
    return path
