"""
creature.py : briques de modelage partagées par les boss
(colonne en segments, écailles, piques dorsales, pattes griffues,
ailes à membrane) et petits outils d'animation.
"""

import math

from fx_common import Matrix, Vector, catmull, clamp, lerp, mix, shade  # noqa: F401

TAU = math.tau


def seg(a, b, n=6):
    a, b = Vector(a), Vector(b)
    return [a.lerp(b, i / n) for i in range(n + 1)]


def frame_at(pts, i, up=(0, 0, 1)):
    """Repère (tangente, dessus, côté) d'une courbe au point i."""
    n = len(pts)
    tan = (pts[min(n - 1, i + 1)] - pts[max(0, i - 1)]).normalized()
    u = Vector(up)
    if abs(tan.dot(u)) > 0.95:
        u = Vector((0, -1, 0))
    nrm = (u - tan * u.dot(tan)).normalized()
    side = tan.cross(nrm).normalized()
    return tan, nrm, side


class Spine:
    """
    Une colonne (cou, dos, queue) : une courbe lisse + un rayon, découpée
    en segments rigides. Chaque segment est construit dans la mesh de son os.
    """

    def __init__(self, control_points, radius, flat=1.0, per=8):
        self.ctrl = [Vector(p) for p in control_points]
        self.pts = catmull(self.ctrl, per=per)
        self.per = per
        self.n = len(self.pts)
        self.radius = radius  # fonction s -> rayon, s de 0 à 1 sur toute la colonne
        self.flat = flat if callable(flat) else (lambda s: flat)

    def index_of(self, k):
        """Index du point de courbe correspondant au k-ième point de contrôle."""
        return min(self.n - 1, k * self.per)

    def s_at(self, i):
        return i / (self.n - 1)

    def point(self, i, angle=0.0, lift=0.0):
        """Point à la surface (angle 0 = dessus) + sa normale."""
        tan, nrm, side = frame_at(self.pts, i)
        s = self.s_at(i)
        r = self.radius(s)
        d = nrm * math.cos(angle) * self.flat(s) + side * math.sin(angle)
        out = d.normalized()
        return self.pts[i] + d * r + out * lift, out, tan

    def build(self, mesh, k0, k1, color, sides=14, overlap=1, proxy_step=None):
        """Segment entre les points de contrôle k0 et k1 (débordement `overlap` points de chaque côté)."""
        i0 = max(0, self.index_of(k0) - overlap)
        i1 = min(self.n - 1, self.index_of(k1) + overlap)
        pts = self.pts[i0:i1 + 1]
        s0, s1 = self.s_at(i0), self.s_at(i1)

        def col(t, ang, co):
            return color(lerp(s0, s1, t), ang, co) if callable(color) else color

        mesh.tube(pts, lambda t: self.radius(lerp(s0, s1, t)), col, sides=sides,
                  flat=lambda t: self.flat(lerp(s0, s1, t)), proxy_step=proxy_step or max(1, len(pts) // 2))
        return i0, i1

    def scales(self, mesh, k0, k1, color, rows=5, spread=1.9, size=1.0, every=1, toward_tail=True, jitter=0.0):
        """Écailles sur le dessus et les flancs d'un segment."""
        i0, i1 = self.index_of(k0), self.index_of(k1)
        for i in range(i0, i1, every):
            s = self.s_at(i)
            r = self.radius(s)
            for row in range(rows):
                a = lerp(-spread, spread, row / (rows - 1)) if rows > 1 else 0
                a += (0.5 * spread / rows) if (i // every) % 2 else 0
                if abs(a) > spread:
                    continue
                p, nrm, tan = self.point(i, a, lift=0.02 * r)
                c = color(s, abs(a), p) if callable(color) else color
                k = 1 + jitter * math.sin(i * 12.9898 + row * 78.233)
                mesh.scale_plate(p, nrm, -tan if toward_tail else tan, r * 0.42 * size * k, r * 0.5 * size * k, c)

    def spikes(self, mesh, k0, k1, height, color, tip_color, every=3, lean=0.5, start=0, width=0.22, sides=5):
        """Piques dorsales. height : nombre ou fonction s -> hauteur."""
        i0, i1 = self.index_of(k0), self.index_of(k1)
        for i in range(i0 + start, i1, every):
            s = self.s_at(i)
            h = height(s) if callable(height) else height
            if h <= 0.01:
                continue
            p, nrm, tan = self.point(i, 0.0, lift=-0.1 * h)
            tip = p + nrm * h - tan * h * lean
            mesh.cone(p, tip, h * width, color, tip_color=tip_color, bend=p + nrm * h * 0.6, sides=sides, segments=3,
                      flat=1.0, proxy=h > 1.0)


def belly_color(back, belly, edge=2.1, bands=22.0, band_dark=0.72):
    """Couleur d'une colonne : dos sombre, ventre clair découpé en plaques."""

    def f(s, ang, co):
        if ang > edge:
            k = 0.5 + 0.5 * math.cos(s * bands * TAU)
            return shade(belly, lerp(band_dark, 1.0, k ** 0.35))
        k = clamp((ang - (edge - 0.5)) / 0.5)
        top = mix(shade(back, 0.62), back, clamp(ang / 1.2))
        return mix(top, shade(back, 0.8), k)

    return f


def limb(mesh, a, b, r0, r1, color, bulge=0.0, sides=10, flat=1.0, proxy_step=None, up=None):
    """Segment de membre entre deux articulations, avec un muscle au milieu."""
    a, b = Vector(a), Vector(b)
    pts = seg(a, b, 6)
    mesh.tube(pts, lambda t: lerp(r0, r1, t) + bulge * math.sin(t * math.pi) ** 1.5, color, sides=sides, flat=flat,
              proxy_step=proxy_step or 3, up=up)
    mesh.ellipsoid(a, r0 * 1.02, color if not callable(color) else color(0, 0, a), u=10, v=6, proxy=False)


def clawed_foot(mesh, ankle, forward, size, skin, claw, toes=3, back_claw=True, spread=0.5, ground=0.0):
    """Pied posé au sol : paume + doigts + griffes."""
    ankle = Vector(ankle)
    f = Vector(forward).normalized()
    side = Vector((f.y, -f.x, 0))
    palm = Vector((ankle.x, ankle.y, ground + size * 0.45)) + f * size * 0.5
    mesh.ellipsoid(palm, (size * 0.95, size * 1.15, size * 0.5), skin, rotation=look_yaw(f), u=12, v=8)
    mesh.tube(seg(ankle, palm, 4), lambda t: size * lerp(0.62, 0.72, t), skin, sides=10, proxy_step=4)
    for i in range(toes):
        k = (i - (toes - 1) / 2) / max(1, (toes - 1) / 2) if toes > 1 else 0
        d = (f + side * k * spread).normalized()
        base = palm + d * size * 0.75 + side * k * size * 0.2
        mid = base + d * size * 0.9
        mid.z = ground + size * 0.36
        mesh.tube([base, (base + mid) / 2 + Vector((0, 0, size * 0.18)), mid], lambda t: size * lerp(0.36, 0.27, t),
                  skin, sides=8, proxy_step=2)
        mesh.ellipsoid(mid, size * 0.3, skin, u=8, v=6, proxy=False)
        tip = mid + d * size * 1.05
        tip.z = ground + size * 0.04
        mesh.cone(mid, tip, size * 0.25, claw, tip_color=shade(claw, 0.45), bend=mid + d * size * 0.65 + Vector((0, 0, size * 0.42)),
                  sides=6, segments=4, proxy=True)
    if back_claw:
        base = palm - f * size * 0.85
        tip = base - f * size * 0.9
        tip.z = ground + size * 0.05
        mesh.cone(base, tip, size * 0.22, claw, tip_color=shade(claw, 0.45), bend=base - f * size * 0.5 + Vector((0, 0, size * 0.4)),
                  sides=6, segments=3, proxy=False)


def look_yaw(forward):
    """Rotation autour de Z qui amène +Y sur `forward` (horizontal)."""
    f = Vector((forward[0], forward[1], 0)).normalized()
    s = Vector((f.y, -f.x, 0))
    return Matrix((s, f, Vector((0, 0, 1)))).transposed()


def membrane_color(inner, outer, vein=None):
    """Membrane d'aile : sombre près des os, plus claire et translucide vers le bord."""

    def f(t, u, co):
        k = math.sin(u * math.pi) ** 0.7 * (0.35 + 0.65 * t)
        c = mix(inner, outer, k)
        if vein:
            v = abs(math.sin(u * math.pi * 3.0)) ** 14
            c = mix(c, vein, v * 0.55)
        return c

    return f


# ---------------------------------------------------------------------
# Animation
# ---------------------------------------------------------------------

def combine(*poses):
    """Additionne plusieurs poses {os: rot | (rot, loc)}."""
    out = {}
    for pose in poses:
        for bone, value in pose.items():
            if len(value) == 2 and isinstance(value[0], (tuple, list)):
                r, l = value
            else:
                r, l = value, (0, 0, 0)
            if bone in out:
                r0, l0 = out[bone]
                out[bone] = (tuple(a + b for a, b in zip(r0, r)), tuple(a + b for a, b in zip(l0, l)))
            else:
                out[bone] = (tuple(r), tuple(l))
    return out


def scaled(pose, k):
    out = {}
    for bone, value in combine(pose).items():
        r, l = value
        out[bone] = (tuple(a * k for a in r), tuple(a * k for a in l))
    return out


def chain_wave(bones, t, period, amp, axis=2, lag=0.5, grow=0.0, phase=0.0):
    """Onde qui parcourt une chaîne d'os (queue, cou, tentacule)."""
    pose = {}
    for i, b in enumerate(bones):
        a = amp * (1 + grow * i) * math.sin(TAU * t / period - i * lag + phase)
        r = [0, 0, 0]
        r[axis] = a
        pose[b] = tuple(r)
    return pose


def env(t, t0, t1, fade=0.2):
    """Enveloppe 0 -> 1 -> 0 entre t0 et t1."""
    if t <= t0 or t >= t1:
        return 0.0
    a = clamp((t - t0) / fade)
    b = clamp((t1 - t) / fade)
    a = a * a * (3 - 2 * a)
    b = b * b * (3 - 2 * b)
    return min(a, b)
