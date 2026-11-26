"""
Builds the Rocket Incremental lobby map in Blender and exports it as one .glb for Roblox Studio's
3D importer (File > Import 3D).

Run headless:  python build_lobby.py <out_dir> [--render]
(needs the `bpy` package, which is Blender as a Python module, or run inside Blender with
`blender -b -P build_lobby.py -- <out_dir> --render`).

Every face is coloured by pointing its UVs at one swatch of a small palette texture, which gives the
flat, bright "classic Roblox" look with one 256x256 image for the whole map.

Coordinates: all layout below is written in Roblox studs (x, z on the ground, h = height).
P(x, z, h) converts to Blender (x, -z, h); the glTF exporter turns Blender Z-up into Roblox Y-up.
Numbers that the game code also uses (pad ring, station ring, spawn) must match
src/shared/Config/Lobby.luau.
"""

import math
import os
import random
import sys

import bpy  # must come before bmesh/mathutils
import bmesh
from mathutils import Matrix, Vector, noise

# ----------------------------------------------------------------------------------------------
# Layout shared with src/shared/Config/Lobby.luau
# ----------------------------------------------------------------------------------------------
PAD_COUNT = 8
PAD_RING = 110
PAD_RADIUS = 9
PAD_ANGLE_OFFSET = 22.5
STATION_RING = 230
STATIONS = {"Workshop": 40, "Store": 320, "Museum": 120, "Reactor": 240}
SPAWN = (0, 200)
SIGN_SPOTS = [(-62, 170), (62, 170)]  # sign frames, screens face +z (towards spawn)

MAP_HALF = 1000

# ----------------------------------------------------------------------------------------------
# Palette (classic Roblox-ish brick colours)
# ----------------------------------------------------------------------------------------------
PALETTE = {
    "grass": (75, 151, 75), "grass2": (88, 165, 80), "grassdark": (58, 125, 60),
    "sand": (226, 205, 150), "rock": (110, 104, 100), "rockdark": (86, 80, 78), "snow": (242, 244, 248),
    "dirt": (124, 92, 70), "concrete": (180, 180, 184), "concrete2": (160, 160, 165),
    "concretedark": (120, 120, 126), "asphalt": (48, 50, 56), "gravel": (140, 132, 120),
    "white": (245, 245, 245), "offwhite": (228, 226, 218), "black": (27, 30, 36),
    "red": (196, 40, 28), "blue": (13, 105, 172), "navy": (20, 40, 90), "yellow": (245, 205, 48),
    "orange": (226, 120, 40), "green": (40, 170, 80), "purple": (130, 70, 200), "cyan": (60, 190, 240),
    "glass": (130, 190, 225), "darkglass": (40, 70, 105), "metal": (165, 168, 175),
    "darkmetal": (70, 72, 80), "wood": (120, 80, 50), "trunk": (105, 70, 45), "leaf": (52, 130, 62),
    "leafdark": (39, 98, 52), "palm": (90, 160, 60), "water": (40, 110, 200), "lamp": (255, 240, 170),
    "neonpurple": (190, 110, 255), "neoncyan": (90, 230, 255), "brick": (160, 70, 55),
    "tan": (205, 180, 140), "skyblue": (150, 200, 235), "pink": (230, 130, 170), "lime": (150, 210, 70),
    "cream": (245, 235, 205), "rust": (190, 75, 40), "gold": (240, 190, 50),
}
NAMES = list(PALETTE)
assert len(NAMES) <= 256


def swatch_uv(color):
    i = NAMES.index(color)
    return ((i % 16) + 0.5) / 16, 1 - ((i // 16) + 0.5) / 16


# ----------------------------------------------------------------------------------------------
# Geometry groups: every group becomes one Blender object / one Roblox MeshPart
# ----------------------------------------------------------------------------------------------
class Group:
    def __init__(self, name):
        self.name = name
        self.verts = []
        self.faces = []
        self.colors = []
        self.keep_winding = False

    def add(self, verts, faces, colors):
        base = len(self.verts)
        self.verts.extend(verts)
        for face, color in zip(faces, colors):
            self.faces.append([base + i for i in face])
            self.colors.append(color)

    def tris(self):
        return sum(len(f) - 2 for f in self.faces)


GROUPS = {}


def G(name):
    if name not in GROUPS:
        GROUPS[name] = Group(name)
    return GROUPS[name]


def P(x, z, h=0.0):
    """Roblox ground coordinates -> Blender vector."""
    return Vector((x, -z, h))


def T(x, z, h=0.0):
    return Matrix.Translation(P(x, z, h))


def yaw(deg):
    """Rotation about the vertical axis (same sense in Roblox and Blender)."""
    return Matrix.Rotation(math.radians(deg), 4, "Z")


def frame(x, z, fx, fz, h=0.0):
    """A matrix whose local +Y points along ground direction (fx, fz) and local +X to its right."""
    f = P(fx, fz).normalized()
    r = Vector((f.y, -f.x, 0))
    m = Matrix.Identity(4)
    m.col[0][:3] = r
    m.col[1][:3] = f
    m.col[2][:3] = (0, 0, 1)
    m.col[3][:3] = P(x, z, h)
    return m


def box(g, color, size, m=Matrix.Identity(4), center=(0, 0, 0)):
    """Box of `size` (x, y, z in local space) whose bottom centre sits at local `center`."""
    sx, sy, sz = size
    cx, cy, cz = center
    vs = []
    for z in (cz, cz + sz):
        for y in (cy - sy / 2, cy + sy / 2):
            for x in (cx - sx / 2, cx + sx / 2):
                vs.append(m @ Vector((x, y, z)))
    faces = [(0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)]
    cols = color if isinstance(color, list) else [color] * 6
    g.add(vs, faces, cols)


def cyl(g, color, r, h, n=12, m=Matrix.Identity(4), r_top=None, z0=0.0, caps=True, side_colors=None):
    """Frustum along local Z from z0 to z0 + h. r_top=0 makes a cone."""
    rt = r if r_top is None else r_top
    vs = []
    for i in range(n):
        a = 2 * math.pi * i / n
        vs.append(m @ Vector((r * math.cos(a), r * math.sin(a), z0)))
    for i in range(n):
        a = 2 * math.pi * i / n
        vs.append(m @ Vector((rt * math.cos(a), rt * math.sin(a), z0 + h)))
    faces, cols = [], []
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, j, n + j, n + i))
        cols.append(side_colors[i % len(side_colors)] if side_colors else color)
    if caps:
        faces.append(tuple(reversed(range(n))))
        cols.append(color)
        if rt > 0:
            faces.append(tuple(range(n, 2 * n)))
            cols.append(color)
    g.add(vs, faces, cols)


def sphere(g, color, r, m=Matrix.Identity(4), rings=6, segs=10, top_only=False):
    vs, faces = [], []
    ring_range = range(rings // 2, rings + 1) if top_only else range(rings + 1)
    rows = []
    for ri in ring_range:
        phi = math.pi * ri / rings
        z = r * math.cos(math.pi - phi)
        rr = r * math.sin(phi)
        row = []
        for si in range(segs):
            a = 2 * math.pi * si / segs
            row.append(len(vs))
            vs.append(m @ Vector((rr * math.cos(a), rr * math.sin(a), z)))
        rows.append(row)
    for a_row, b_row in zip(rows, rows[1:]):
        for si in range(segs):
            sj = (si + 1) % segs
            faces.append((a_row[si], a_row[sj], b_row[sj], b_row[si]))
    if top_only:
        faces.append(tuple(reversed(rows[0])))
    g.add(vs, faces, [color] * len(faces))


def beam(g, color, a, b, t=1.0):
    """Square beam of thickness t between Blender points a and b."""
    d = b - a
    length = d.length
    if length < 1e-6:
        return
    z = d.normalized()
    helper = Vector((0, 0, 1)) if abs(z.z) < 0.95 else Vector((1, 0, 0))
    x = helper.cross(z).normalized()
    y = z.cross(x)
    m = Matrix.Identity(4)
    m.col[0][:3] = x
    m.col[1][:3] = y
    m.col[2][:3] = z
    m.col[3][:3] = a
    box(g, color, (t, t, length), m)


def annulus(g, colors, r_in, r_out, h0, h1, n, m):
    for i in range(n):
        a0 = 2 * math.pi * i / n
        a1 = 2 * math.pi * (i + 1) / n
        pts = []
        for z in (h0, h1):
            for r, a in ((r_in, a0), (r_out, a0), (r_out, a1), (r_in, a1)):
                pts.append(m @ Vector((r * math.cos(a), r * math.sin(a), z)))
        faces = [(0, 3, 2, 1), (4, 5, 6, 7), (1, 2, 6, 5), (0, 4, 7, 3), (0, 1, 5, 4), (3, 7, 6, 2)]
        g.add(pts, faces, [colors[i % len(colors)]] * 6)


def ground_dir(angle):
    a = math.radians(angle)
    return math.sin(a), math.cos(a)


# ----------------------------------------------------------------------------------------------
# Terrain
# ----------------------------------------------------------------------------------------------
def smoothstep(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


RUNWAY_X = 520
CITY = (-960, -550, -420, 620)  # x0, x1, z0, z1


def flatness(x, z):
    """1 where the ground must be perfectly flat (complex, city, roads), 0 in the wild."""
    d = math.hypot(x, z)
    complex_zone = 1 - smoothstep(470, 530, d)
    vab = 1 - smoothstep(60, 110, max(abs(x) - 130, abs(z + 520) - 90, 0))
    runway = 1 - smoothstep(20, 60, max(abs(x - RUNWAY_X) - 40, abs(z + 200) - 470, 0))
    cx0, cx1, cz0, cz1 = CITY
    city = 1 - smoothstep(10, 60, max(cx0 - x, x - cx1, cz0 - z, z - cz1, 0))
    road = 1 - smoothstep(15, 45, max(abs(z - 440) - 15, 0) if -560 < x < 10 else 99)
    return max(complex_zone, vab, city, road, runway)


def height(x, z):
    flat = flatness(x, z)
    hills = 7 * noise.noise(Vector((x / 130, z / 130, 1.3))) + 3 * noise.noise(Vector((x / 45, z / 45, 7.7)))
    edge = max(-z - 690, x * -1 - 980, z - 790, 0)
    mountains = 0.0
    if edge > 0:
        ridge = 1 - abs(noise.noise(Vector((x / 220, z / 220, 3.1))))
        ramp = smoothstep(0, 260, edge) * 230
        mountains = ramp * (0.6 + 0.5 * ridge) + 12 * noise.noise(Vector((x / 90, z / 90, 9.9))) * smoothstep(0, 60, edge)
    h = (hills + mountains) * (1 - flat)
    # Ocean to the east: the land slopes down under the water line.
    coast = smoothstep(640, 730, x)
    h = h * (1 - coast) - 14 * coast
    return h


def terrain_color(h, slope, x):
    if h < 1.2 and x > 600:
        return "sand"
    if h > 150:
        return "snow"
    if slope > 0.9 or h > 95:
        return "rock" if (int(x) // 7) % 3 else "rockdark"
    if slope > 0.45:
        return "grassdark"
    return "grass" if (int(x * 0.13) + int(h)) % 4 else "grass2"


def build_terrain():
    """Four connected tiles (shared vertices, faces wound upward) so Roblox shows every triangle."""
    cell = 20
    n = (2 * MAP_HALF) // cell
    half = n // 2
    hs = [[height(-MAP_HALF + i * cell, -MAP_HALF + j * cell) for j in range(n + 1)] for i in range(n + 1)]
    for ti, (i0, i1) in enumerate(((0, half), (half, n))):
        for tj, (j0, j1) in enumerate(((0, half), (half, n))):
            g = G(f"Terrain_{'WE'[ti]}{'NS'[tj]}")
            g.keep_winding = True
            index = {}
            verts = []
            for i in range(i0, i1 + 1):
                for j in range(j0, j1 + 1):
                    index[(i, j)] = len(verts)
                    verts.append(P(-MAP_HALF + i * cell, -MAP_HALF + j * cell, hs[i][j]))
            faces, cols = [], []
            for i in range(i0, i1):
                for j in range(j0, j1):
                    a, b, c, d = index[(i, j)], index[(i + 1, j)], index[(i + 1, j + 1)], index[(i, j + 1)]
                    x0 = -MAP_HALF + i * cell
                    for tri, hts in (((a, c, b), (hs[i][j], hs[i + 1][j + 1], hs[i + 1][j])),
                                     ((a, d, c), (hs[i][j], hs[i][j + 1], hs[i + 1][j + 1]))):
                        slope = (max(hts) - min(hts)) / cell
                        faces.append(tri)
                        cols.append(terrain_color(sum(hts) / 3, slope, x0))
            g.add(verts, faces, cols)
    # A thick base under the map so its edge never looks paper-thin. The ocean is made in Studio.
    box(G("Terrain_Base"), "rockdark", (2 * MAP_HALF, 2 * MAP_HALF, 40), T(0, 0, -60))


# ----------------------------------------------------------------------------------------------
# Props
# ----------------------------------------------------------------------------------------------
def rocket(g, m, s=1.0, main="white", trim="red", stripe="blue"):
    """Small cartoon rocket, about 13 * s tall, base at local origin."""
    cyl(g, "darkmetal", 1.0 * s, 1.0 * s, 10, m, r_top=1.3 * s, z0=0.2 * s)
    cyl(g, main, 1.5 * s, 7.5 * s, 12, m, z0=1.2 * s)
    cyl(g, stripe, 1.56 * s, 0.6 * s, 12, m, z0=6.4 * s)
    cyl(g, trim, 1.5 * s, 3.6 * s, 12, m, r_top=0, z0=8.7 * s)
    cyl(g, "glass", 0.55 * s, 0.25 * s, 10, m @ Matrix.Translation((0, -1.45 * s, 5.0 * s)) @ Matrix.Rotation(math.radians(90), 4, "X"))
    for k in range(3):
        fm = m @ Matrix.Rotation(math.radians(k * 120 + 90), 4, "Z")
        box(g, trim, (0.35 * s, 2.0 * s, 3.2 * s), fm, (0, 2.1 * s, 0.0))


def showcase_rocket(g, m):
    """The giant rocket on the central mount (about 118 tall)."""
    cyl(g, "darkmetal", 6.5, 4, 16, m, r_top=7)
    cyl(g, "white", 7, 66, 20, m, z0=4)
    for z, c in ((14, "black"), (52, "red"), (55, "blue")):
        cyl(g, c, 7.15, 2, 20, m, z0=z)
    cyl(g, "black", 7, 5, 20, m, z0=70)  # interstage
    cyl(g, "white", 7, 24, 20, m, z0=75)
    cyl(g, "white", 7, 16, 20, m, r_top=2.2, z0=99)
    cyl(g, "red", 2.2, 3, 12, m, r_top=0, z0=115)
    for k in range(4):
        rm = m @ Matrix.Rotation(math.radians(45 + k * 90), 4, "Z")
        box(g, "darkmetal", (3.5, 0.6, 3.5), rm, (0, 7.6, 64))  # grid fins
        box(g, "black", (0.8, 1.2, 16), rm, (0, 7.3, 4))  # landing legs
        box(g, "black", (1.2, 6, 0.8), rm, (0, 9.5, 4))  # feet
    for k in range(9):  # engine bells
        a = 2 * math.pi * k / 8
        rr = 0 if k == 8 else 4.2
        em = m @ Matrix.Translation((rr * math.cos(a), rr * math.sin(a), 0))
        cyl(g, "darkmetal", 1.4, 2, 8, em, r_top=0.8, z0=-1.8)


def tree(g, x, z, kind, s=1.0, h0=None):
    h = height(x, z) if h0 is None else h0
    m = T(x, z, h) @ Matrix.Scale(s, 4)
    if kind == "pine":
        cyl(g, "trunk", 0.6, 4, 6, m)
        cyl(g, "leafdark", 4.2, 7, 7, m, r_top=0, z0=3)
        cyl(g, "leafdark", 3.2, 6, 7, m, r_top=0, z0=7)
    elif kind == "round":
        cyl(g, "trunk", 0.6, 4.5, 6, m)
        sphere(g, "leaf", 3.8, m @ Matrix.Translation((0, 0, 7)), rings=4, segs=7)
    else:  # palm
        lean = random.uniform(-0.25, 0.25)
        top = Vector((lean * 4, 0, 12))
        steps = 4
        prev = Vector((0, 0, 0))
        for k in range(1, steps + 1):
            t = k / steps
            p = Vector((lean * 4 * t * t, 0, 12 * t))
            beam(g, "trunk", m @ prev, m @ p, 0.9 * s)
            prev = p
        for k in range(6):
            a = 2 * math.pi * k / 6
            tip = top + Vector((5 * math.cos(a), 5 * math.sin(a), -2.5))
            beam(g, "palm", m @ top, m @ tip, 1.0 * s)


def streetlight(g, x, z, rot):
    m = T(x, z) @ yaw(rot)
    cyl(g, "darkmetal", 0.35, 14, 6, m)
    box(g, "darkmetal", (0.4, 4, 0.4), m, (0, 2, 13.6))
    box(g, "lamp", (1.2, 1.8, 0.5), m, (0, 3.6, 13.1))


def car(g, x, z, rot, color):
    m = T(x, z) @ yaw(rot)
    box(g, color, (4.4, 9, 2), m, (0, 0, 0.8))
    box(g, "glass", (3.8, 4.6, 1.6), m, (0, -0.4, 2.8))
    box(g, color, (3.9, 4.0, 0.3), m, (0, -0.4, 4.4))
    for wx in (-2.1, 2.1):
        for wy in (-2.8, 2.8):
            wm = m @ Matrix.Translation((wx, wy, 0.9)) @ Matrix.Rotation(math.radians(90), 4, "Y")
            cyl(g, "black", 0.9, 0.7, 8, wm, z0=-0.35)


# ----------------------------------------------------------------------------------------------
# Launch complex
# ----------------------------------------------------------------------------------------------
def build_complex():
    g = G("Complex_Ground")
    o = T(0, 0)
    cyl(g, "concrete", 155, 0.3, 64, o)
    annulus(g, ["concretedark"], 88, 89.5, 0.3, 0.36, 64, o)
    annulus(g, ["concretedark"], 132, 133.5, 0.3, 0.36, 64, o)
    annulus(g, ["yellow", "black"], 34, 36, 0.3, 0.38, 32, o)
    # Spawn plaza and roads.
    box(g, "concrete2", (90, 56, 0.32), T(*SPAWN))
    cyl(g, "blue", 9, 0.36, 24, T(*SPAWN))
    cyl(g, "white", 6.5, 0.4, 24, T(*SPAWN))
    road = G("Roads")
    box(road, "asphalt", (24, 225, 0.25), T(0, 340))  # south road to the junction
    box(road, "asphalt", (562, 24, 0.27), T(-275, 440))  # west road to the city
    box(road, "asphalt", (330, 24, 0.27), T(165, 440))  # east road to the runway
    box(road, "asphalt", (24, 300, 0.25), T(RUNWAY_X - 60, 290))
    for k in range(13):
        box(road, "yellow", (0.6, 8, 0.3), T(0, 240 + k * 16))
    for k in range(34):
        box(road, "white", (8, 0.6, 0.32), T(-14 - k * 16, 440))
    for k in range(20):
        box(road, "white", (8, 0.6, 0.32), T(14 + k * 16, 440))
    box(road, "gravel", (28, 312, 0.25), T(0, -310))  # crawlerway to the VAB
    box(road, "gravel", (8, 312, 0.28), T(-8, -310))
    box(road, "gravel", (8, 312, 0.28), T(8, -310))

    # Central mount, flame trench, tower and the showcase rocket.
    g = G("LaunchMount")
    box(g, "concretedark", (34, 12, 8), T(0, -11))
    box(g, "concretedark", (34, 12, 8), T(0, 11))
    box(g, "black", (34, 10, 1.5), T(0, 0, 0.2))
    box(g, "darkmetal", (18, 18, 1), T(0, 0, 8))
    for k in range(4):
        rm = T(0, 0, 8) @ yaw(45 + k * 90)
        box(g, "darkmetal", (1.5, 1.5, 6), rm, (0, 8.5, 0))
    showcase_rocket(G("ShowcaseRocket"), T(0, 0, 9))

    tw = G("LaunchTower")
    tx, tz, half, top = 24, 0, 5, 150
    corners = [(tx - half, tz - half), (tx + half, tz - half), (tx + half, tz + half), (tx - half, tz + half)]
    box(tw, "concretedark", (16, 16, 4), T(tx, tz))
    for cx, cz in corners:
        box(tw, "red", (1.4, 1.4, top), T(cx, cz, 4))
    level = 4
    flip = False
    while level < top:
        nxt = min(level + 12, top)
        for k in range(4):
            a = corners[k]
            b = corners[(k + 1) % 4]
            beam(tw, "red", P(a[0], a[1], nxt), P(b[0], b[1], nxt), 0.8)
            p1 = P(a[0], a[1], level if flip else nxt)
            p2 = P(b[0], b[1], nxt if flip else level)
            beam(tw, "red", p1, p2, 0.6)
        flip = not flip
        level = nxt
    box(tw, "darkmetal", (14, 14, 1.2), T(tx, tz, top))
    box(tw, "white", (8, 8, 7), T(tx, tz, top + 1.2))
    cyl(tw, "metal", 0.6, 40, 6, T(tx, tz, top + 8))  # lightning mast
    for arm_h, length in ((104, 12), (70, 12)):
        beam(tw, "darkmetal", P(tx - half, 0, arm_h), P(tx - half - length, 0, arm_h), 2.2)
    box(tw, "white", (6, 4, 4), T(tx - half - 10, 0, 102))  # crew access room
    beam(tw, "red", P(tx + half, 0, top + 4), P(tx + half + 26, 0, top + 4), 1.4)  # crane jib
    beam(tw, "darkmetal", P(tx + half + 24, 0, top + 4), P(tx + half + 24, 0, top - 16), 0.3)

    lights = G("Floodlights")
    for k in range(4):
        dx, dz = ground_dir(45 + k * 90)
        x, z = dx * 62, dz * 62
        m = T(x, z) @ yaw(-(45 + k * 90))
        cyl(lights, "darkmetal", 0.7, 34, 8, m)
        box(lights, "darkmetal", (6, 1, 4), m, (0, 0, 33))
        box(lights, "lamp", (5.2, 0.4, 3.2), m, (0, -0.6, 33.4))

    # Launch pads: base, hazard ring, little service tower and the player's rocket.
    for i in range(PAD_COUNT):
        angle = PAD_ANGLE_OFFSET + i * 360 / PAD_COUNT
        dx, dz = ground_dir(angle)
        x, z = dx * PAD_RING, dz * PAD_RING
        g = G(f"Pad{i + 1}")
        m = T(x, z)
        annulus(g, ["yellow", "black"], PAD_RADIUS, PAD_RADIUS + 1.6, 0.3, 0.9, 24, m)
        cyl(g, "darkmetal", PAD_RADIUS, 1.0, 24, m)
        cyl(g, "concretedark", 3.2, 1.05, 12, m)
        sm = frame(x + dx * (PAD_RADIUS - 1.5), z + dz * (PAD_RADIUS - 1.5), -dx, -dz, 1)
        box(g, "red", (1.4, 1.4, 17), sm)
        box(g, "red", (1.2, 4.5, 1.2), sm, (0, 2.6, 10.5))
        box(g, "white", (3, 3, 2), sm, (0, 0, 17))
        rocket(G(f"PadRocket{i + 1}"), T(x, z, 1.05))

    # Fence round the complex (gaps for the south road and the crawlerway).
    fence = G("Fence")
    n = 64
    radius = 335
    pts = []
    for k in range(n + 1):
        ang = 360 * k / n
        dx, dz = ground_dir(ang)
        pts.append((ang, dx * radius, dz * radius))
    for (a0, x0, z0), (a1, x1, z1) in zip(pts, pts[1:]):
        mid = (a0 + a1) / 2
        if abs(((mid + 180) % 360) - 180) < 6 or abs(mid - 180) < 6:
            continue
        cyl(fence, "darkmetal", 0.4, 8, 6, T(x0, z0, height(x0, z0) - 0.5))
        for hh in (3, 7.5):
            beam(fence, "metal", P(x0, z0, height(x0, z0) + hh), P(x1, z1, height(x1, z1) + hh), 0.35)


def station_frame(angle, v=0.0):
    dx, dz = ground_dir(angle)
    return frame(dx * STATION_RING, dz * STATION_RING, -dx, -dz) @ Matrix.Translation((0, v, 0))


def build_stations():
    # Workshop: arched hangar, orange.
    g = G("Station_Workshop")
    m = station_frame(STATIONS["Workshop"])
    box(g, "offwhite", (52, 36, 12), m)
    arch_n = 10
    for k in range(arch_n):
        a0 = math.pi * k / arch_n
        a1 = math.pi * (k + 1) / arch_n
        c = "orange" if k % 2 else "white"
        p = [Vector((26 * math.cos(a0), -18, 12 + 14 * math.sin(a0))), Vector((26 * math.cos(a1), -18, 12 + 14 * math.sin(a1))),
             Vector((26 * math.cos(a1), 18, 12 + 14 * math.sin(a1))), Vector((26 * math.cos(a0), 18, 12 + 14 * math.sin(a0)))]
        g.add([m @ q for q in p], [(0, 1, 2, 3)], [c])
    for yy in (-18, 18):
        pts = [m @ Vector((0, yy, 12))] + [m @ Vector((26 * math.cos(math.pi * k / arch_n), yy, 12 + 14 * math.sin(math.pi * k / arch_n))) for k in range(arch_n + 1)]
        faces = [(0, k, k + 1) for k in range(1, arch_n + 1)]
        g.add(pts, faces, ["offwhite"] * len(faces))
    box(g, "darkmetal", (32, 1, 20), m, (0, 18.1, 0))
    for k in range(5):
        box(g, "concretedark", (32.2, 1.2, 0.4), m, (0, 18.2, 3 + k * 3.8))
    box(g, "orange", (36, 1.4, 1.6), m, (0, 18.3, 20))
    box(g, "orange", (12, 4, 4), m, (0, 24, 0))
    rocket(g, m @ Matrix.Translation((-20, 26, 0)), 0.8, "white", "orange", "blue")
    for k in range(3):
        box(g, "wood", (3, 3, 3), m, (17 + (k % 2) * 3.2, 25, (k // 2) * 3))

    # Relic Museum: drum, glass dome and a portico, cyan.
    g = G("Station_Museum")
    m = station_frame(STATIONS["Museum"])
    cyl(g, "offwhite", 20, 16, 20, m @ Matrix.Translation((0, -4, 0)))
    cyl(g, "cyan", 21, 1.5, 20, m @ Matrix.Translation((0, -4, 16)))
    sphere(g, "glass", 19, m @ Matrix.Translation((0, -4, 17.5)), rings=8, segs=16, top_only=True)
    box(g, "offwhite", (30, 10, 1.5), m, (0, 18, 0))
    for k in range(6):
        cyl(g, "white", 1.1, 14, 8, m @ Matrix.Translation((-12.5 + k * 5, 20, 1.5)))
    box(g, "offwhite", (32, 11, 2.5), m, (0, 18.5, 15.5))
    prism = [Vector((-16, 13, 18)), Vector((16, 13, 18)), Vector((0, 13, 24)),
             Vector((-16, 24, 18)), Vector((16, 24, 18)), Vector((0, 24, 24))]
    g.add([m @ q for q in prism], [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], ["cyan"] * 5)
    box(g, "cyan", (12, 4, 4), m, (0, 28, 0))
    box(g, "concretedark", (5, 5, 4), m, (16, 30, 0))
    sphere(g, "rockdark", 2.6, m @ Matrix.Translation((16, 30, 6.4)), rings=4, segs=7)

    # Core Reactor: dark base, cooling tower, glowing purple rings.
    g = G("Station_Reactor")
    m = station_frame(STATIONS["Reactor"])
    box(g, "darkmetal", (44, 38, 6), m)
    tower = m @ Matrix.Translation((0, -4, 6))
    radii = [17, 15, 13, 12.5, 13.5, 15]
    for k in range(len(radii) - 1):
        cyl(g, "offwhite", radii[k], 7, 20, tower, r_top=radii[k + 1], z0=k * 7, caps=False)
    for k, z in enumerate((8, 22)):
        cyl(g, "neonpurple", radii[k * 2 + 1] + 0.3, 1.4, 20, tower, z0=z, caps=False)
    sphere(g, "neonpurple", 7, tower @ Matrix.Translation((0, 0, 38)), rings=6, segs=12)
    for side in (-1, 1):
        beam(g, "metal", m @ Vector((side * 18, 10, 7)), m @ Vector((side * 18, 10, 20)), 2)
        beam(g, "metal", m @ Vector((side * 18, 10, 20)), m @ Vector((side * 10, -4, 26)), 2)
    for k in range(8):
        box(g, "yellow" if k % 2 else "black", (5.5, 1, 1), m, (-19.25 + k * 5.5, 19.3, 5))
    box(g, "purple", (12, 4, 4), m, (0, 24, 0))

    # Store: shop with striped awning and a giant coin on the roof, green.
    g = G("Station_Store")
    m = station_frame(STATIONS["Store"])
    box(g, "cream", (48, 30, 16), m)
    box(g, "darkglass", (40, 0.6, 8), m, (0, 15.1, 2))
    box(g, "green", (48.5, 30.5, 1.5), m, (0, 0, 16))
    for k in range(12):
        c = "green" if k % 2 else "white"
        p = [Vector((-24 + k * 4, 15, 11)), Vector((-20 + k * 4, 15, 11)), Vector((-20 + k * 4, 21, 9)), Vector((-24 + k * 4, 21, 9))]
        g.add([m @ q for q in p], [(0, 1, 2, 3)], [c])
    box(g, "green", (28, 2, 8), m, (0, 13, 17.5))
    coin = m @ Matrix.Translation((0, -4, 19)) @ Matrix.Rotation(math.radians(90), 4, "X")
    cyl(g, "gold", 8, 2, 20, coin, z0=-1)
    cyl(g, "yellow", 5.5, 2.4, 20, coin, z0=-1.2)
    box(g, "green", (12, 4, 4), m, (0, 24, 0))

    # Sign frames near the spawn; the game draws the screens in front of them.
    g = G("SignFrames")
    for sx, sz in SIGN_SPOTS:
        m = frame(sx, sz, 0, 1)
        for px in (-12, 12):
            box(g, "darkmetal", (1.2, 1.2, 4), m, (px, -0.6, 0))
        box(g, "darkmetal", (28, 1.2, 16), m, (0, -0.6, 4))
        box(g, "yellow", (28.6, 1.3, 0.6), m, (0, -0.6, 20))

    # Welcome arch over the south road.
    g = G("WelcomeArch")
    for px in (-14, 14):
        box(g, "blue", (3, 3, 22), T(px, 250))
    box(g, "white", (34, 4, 4), T(0, 250, 22))
    box(g, "red", (34.4, 4.4, 1), T(0, 250, 26))


# ----------------------------------------------------------------------------------------------
# Big landmark buildings
# ----------------------------------------------------------------------------------------------
def build_landmarks():
    g = G("VAB")
    vx, vz = 0, -520
    box(g, "offwhite", (150, 110, 130), T(vx, vz))
    for k in range(-4, 5):
        if abs(k) <= 1:
            continue
        box(g, "concrete2", (2, 1, 130), T(vx + k * 15, vz + 55.3))
    box(g, "concretedark", (42, 1.4, 112), T(vx, vz + 55.4))
    for k in range(8):
        box(g, "concrete", (42.4, 1.6, 0.6), T(vx, vz + 55.5, 10 + k * 13))
    for k in range(7):  # flag stripes
        box(g, "red" if k % 2 == 0 else "white", (32, 1.2, 3), T(-50, vz + 55.6, 80 + k * 3))
    box(g, "navy", (13, 1.3, 12), T(-59.5, vz + 55.7, 89))
    logo = T(52, vz + 55.6, 95) @ Matrix.Rotation(math.radians(-90), 4, "X")
    cyl(g, "navy", 14, 1, 24, logo)
    annulus(g, ["white"], 11, 12.5, 1, 1.4, 24, logo)
    box(g, "yellow", (3, 1.2, 11), T(52, vz + 56.4, 87))  # rocket arrow: shaft
    g.add([P(46, vz + 57.1, 97.5), P(58, vz + 57.1, 97.5), P(52, vz + 57.1, 104)], [(0, 1, 2)], ["yellow"])
    for fx in (-3.2, 3.2):
        box(g, "orange", (2.4, 1.2, 4), T(52 + fx, vz + 56.4, 86))
    box(g, "concretedark", (152, 112, 2), T(vx, vz, 130))
    box(G("VAB_Annex"), "offwhite", (70, 50, 34), T(115, vz - 10))
    box(G("VAB_Annex"), "darkglass", (70.4, 50.4, 4), T(115, vz - 10, 22))

    # Crawler transporter on the crawlerway.
    g = G("Crawler")
    cx, cz = 0, -390
    box(g, "metal", (34, 30, 5), T(cx, cz, 5))
    for px in (-13, 13):
        for pz in (-10, 10):
            box(g, "black", (8, 9, 5), T(cx + px, cz + pz))
    box(g, "white", (5, 4, 4), T(cx - 14, cz + 13, 10))
    box(g, "white", (5, 4, 4), T(cx + 14, cz - 13, 10))
    box(g, "darkmetal", (20, 20, 2), T(cx, cz, 10))

    # Mission control with dishes.
    g = G("MissionControl")
    mx, mz = 380, -120
    box(g, "offwhite", (70, 40, 20), T(mx, mz))
    box(g, "darkglass", (70.6, 40.6, 5), T(mx, mz, 8))
    box(g, "blue", (71, 41, 1.5), T(mx, mz, 20))
    box(g, "offwhite", (20, 4, 6), T(mx, mz + 22))
    for k, (dx, dz) in enumerate(((-22, -8), (0, -8), (22, -8))):
        base = T(mx + dx, mz + dz, 21.5)
        cyl(g, "metal", 0.8, 7, 8, base)
        dish = base @ Matrix.Translation((0, 0, 7)) @ Matrix.Rotation(math.radians(-40 + k * 25), 4, "X")
        cyl(g, "white", 1.0, 3, 16, dish, r_top=7.5)
        cyl(g, "darkmetal", 0.3, 5, 6, dish)
    beam(g, "red", P(mx + 32, mz - 16, 21), P(mx + 32, mz - 16, 60), 1.0)
    for k in range(6):
        car(G("Cars_Complex"), mx - 30 + k * 10, mz + 40, 0, random.choice(["red", "blue", "white", "yellow", "black"]))

    # Tank farm.
    g = G("TankFarm")
    for k, (dx, dz) in enumerate(((0, 0), (26, 0), (13, 22))):
        tx, tz = 330 + dx, 250 + dz
        for lx in (-6, 6):
            for lz in (-6, 6):
                box(g, "darkmetal", (1, 1, 8), T(tx + lx, tz + lz))
        sphere(g, "white" if k != 2 else "orange", 10, T(tx, tz, 16), rings=8, segs=14)
    beam(g, "metal", P(330, 250, 3), P(356, 250, 3), 1.2)
    beam(g, "metal", P(343, 250, 3), P(343, 272, 3), 1.2)

    # Water tower between the complex and the city.
    g = G("WaterTower")
    wx, wz = -330, 300
    for lx, lz in ((-6, -6), (6, -6), (6, 6), (-6, 6)):
        beam(g, "darkmetal", P(wx + lx, wz + lz, 0), P(wx + lx * 0.6, wz + lz * 0.6, 34), 1.0)
    cyl(g, "blue", 11, 14, 16, T(wx, wz, 34))
    cyl(g, "white", 11.2, 2.5, 16, T(wx, wz, 40))
    cyl(g, "blue", 11, 6, 16, T(wx, wz, 48), r_top=1)

    # Lighthouse and pier on the coast.
    g = G("Lighthouse")
    lx, lz = 760, -320
    cyl(g, "rock", 12, 4, 12, T(lx, lz, -6))
    for k in range(6):
        r0 = 8 - k * 0.5
        cyl(g, "white" if k % 2 == 0 else "red", r0, 8, 14, T(lx, lz, -2 + k * 8), r_top=r0 - 0.5, caps=k == 0)
    cyl(g, "darkmetal", 5.5, 1, 14, T(lx, lz, 46))
    cyl(g, "lamp", 3.8, 5, 12, T(lx, lz, 47))
    cyl(g, "red", 5, 4, 12, T(lx, lz, 52), r_top=0)
    g = G("Pier")
    for k in range(10):
        box(g, "wood", (8, 14, 1), T(705 + k * 13, 150, 1))
        for side in (-3.5, 3.5):
            box(g, "trunk", (1, 1, 8), T(705 + k * 13, 150 + side, -7))


# ----------------------------------------------------------------------------------------------
# City
# ----------------------------------------------------------------------------------------------
WALLS = ["offwhite", "brick", "tan", "cream", "skyblue", "concrete", "pink", "sand"]


def building(g, x, z, w, d, floors, wall, rng, glass="darkglass"):
    m = T(x, z, 0.6)
    fh = 5
    box(g, wall, (w, d, 1.5), m)
    for k in range(floors):
        z0 = 1.5 + k * fh
        box(g, glass, (w + 0.2, d + 0.2, 1.8), m, (0, 0, z0 + 1.2))
    box(g, wall, (w - 0.6, d - 0.6, floors * fh), m, (0, 0, 1.5))
    top = 1.5 + floors * fh
    box(g, wall, (w + 0.6, d + 0.6, 1), m, (0, 0, top))
    if rng.random() < 0.6:
        box(g, "metal", (w * 0.3, d * 0.3, 3), m, (rng.uniform(-w / 5, w / 5), rng.uniform(-d / 5, d / 5), top + 1))
    if floors > 14 and rng.random() < 0.6:
        cyl(g, "metal", 0.4, 18, 6, m, z0=top + 1)
        box(g, "red", (1, 1, 1), m, (0, 0, top + 19))


def build_city():
    rng = random.Random(7)
    x0, x1, z0, z1 = CITY
    roads = G("City_Roads")
    xs = list(range(x0 + 10, x1 + 1, 100))
    zs = list(range(z0, z1 + 1, 100))
    for x in xs:
        box(roads, "asphalt", (20, z1 - z0 + 20, 0.22), T(x, (z0 + z1) / 2))
        for zz in range(z0, z1, 16):
            box(roads, "yellow", (0.5, 7, 0.26), T(x, zz))
    for z in zs:
        box(roads, "asphalt", (x1 - x0, 20, 0.24), T((x0 + x1) / 2, z))
    lights = G("City_Lights")
    for x in xs:
        for z in zs:
            streetlight(lights, x + 11, z + 11, 45)
    center = Vector((-750, 100))
    k = 0
    for bx in xs[:-1]:
        for bz in zs[:-1]:
            k += 1
            cx, cz = bx + 50, bz + 50
            g = G(f"City_Block{k:02d}")
            box(g, "concrete", (80, 80, 0.6), T(cx, cz))
            dist = (Vector((cx, cz)) - center).length
            roll = rng.random()
            if roll < 0.12:  # park
                box(g, "grass", (74, 74, 0.7), T(cx, cz))
                cyl(g, "concrete2", 7, 1.2, 16, T(cx, cz, 0.7))
                cyl(g, "water", 5.5, 1.3, 16, T(cx, cz, 0.7))
                cyl(g, "white", 0.8, 5, 8, T(cx, cz, 0.7))
                for _ in range(9):
                    tree(G("Trees_City"), cx + rng.uniform(-32, 32), cz + rng.uniform(-32, 32), "round", rng.uniform(0.8, 1.2), 0.7)
                continue
            tall = max(0.0, 1 - dist / 380)
            spots = [(-20, -20), (20, -20), (-20, 20), (20, 20)] if rng.random() < 0.6 else [(0, -20), (0, 20)]
            for sx, sz in spots:
                if len(spots) == 4:
                    w, d = rng.uniform(26, 34), rng.uniform(26, 34)
                else:
                    w, d = rng.uniform(56, 70), rng.uniform(26, 32)
                floors = int(rng.uniform(2, 5) + tall * rng.uniform(4, 26))
                wall = rng.choice(WALLS)
                glass = "glass" if floors > 12 and rng.random() < 0.5 else "darkglass"
                building(g, cx + sx, cz + sz, w, d, floors, wall, rng, glass)
                if floors <= 3:  # shop awning
                    awn = rng.choice(["red", "green", "blue", "orange"])
                    box(g, awn, (w * 0.8, 3, 0.5), T(cx + sx, cz + sz + d / 2 + 1.5, 6))
    cars = G("Cars_City")
    colors = ["red", "blue", "white", "yellow", "black", "green", "orange", "skyblue"]
    for _ in range(40):
        if rng.random() < 0.5:
            x = rng.choice(xs) + rng.choice([-5, 5])
            z = rng.uniform(z0 + 10, z1 - 10)
            car(cars, x, z, 0, rng.choice(colors))
        else:
            z = rng.choice(zs) + rng.choice([-5, 5])
            x = rng.uniform(x0 + 20, x1 - 20)
            car(cars, x, z, 90, rng.choice(colors))


# ----------------------------------------------------------------------------------------------
# Nature
# ----------------------------------------------------------------------------------------------
def build_nature():
    rng = random.Random(11)
    placed = 0
    tries = 0
    while placed < 1000 and tries < 15000:
        tries += 1
        x = rng.uniform(-MAP_HALF + 20, MAP_HALF - 20)
        z = rng.uniform(-MAP_HALF + 20, MAP_HALF - 20)
        h = height(x, z)
        if h < -0.5 or h > 120:
            continue
        if math.hypot(x, z) < 345 or abs(x) < 150 and -640 < z < -150:
            continue
        cx0, cx1, cz0, cz1 = CITY
        if cx0 - 20 < x < cx1 + 20 and cz0 - 20 < z < cz1 + 20:
            continue
        if abs(z - 440) < 26 and -570 < x < 340 or abs(x) < 70 and 150 < z < 460:
            continue
        if abs(x - RUNWAY_X) < 110 and -700 < z < 460 or -260 < x < -80 and 280 < z < 400 or 80 < x < 230 and 290 < z < 400:
            continue
        kind = "palm" if x > 600 else ("pine" if h > 30 or z < -620 else rng.choice(["round", "pine", "round"]))
        group = G(f"Trees_{int((x + MAP_HALF) // 400)}{int((z + MAP_HALF) // 400)}")
        random.seed(tries)
        tree(group, x, z, kind, rng.uniform(0.9, 1.5))
        placed += 1
    # A few rocks.
    rocks = G("Rocks")
    for _ in range(90):
        x = rng.uniform(-MAP_HALF, MAP_HALF)
        z = rng.uniform(-MAP_HALF, MAP_HALF)
        h = height(x, z)
        if h < 2 or math.hypot(x, z) < 380:
            continue
        sphere(rocks, "rock", rng.uniform(2, 6), T(x, z, h), rings=3, segs=6)



def build_extras():
    # Runway for returning shuttles, along the east side.
    g = G("Runway")
    rz0, rz1 = -670, 270
    length = rz1 - rz0
    mid = (rz0 + rz1) / 2
    box(g, "asphalt", (64, length, 0.3), T(RUNWAY_X, mid))
    for k in range(int(length // 40)):
        box(g, "white", (1.2, 18, 0.36), T(RUNWAY_X, rz0 + 20 + k * 40))
    for end in (rz0 + 14, rz1 - 14):
        for k in range(8):
            box(g, "white", (3, 20, 0.36), T(RUNWAY_X - 26 + k * 7.4, end))
    for side in (-31, 31):
        box(g, "white", (1, length, 0.34), T(RUNWAY_X + side, mid))
    box(g, "concrete2", (90, 70, 0.28), T(RUNWAY_X - 30, 160))  # apron by the hangar
    hangar = G("RunwayHangar")
    m = T(RUNWAY_X - 75, 200)
    box(hangar, "offwhite", (50, 40, 16), m)
    box(hangar, "blue", (52, 42, 2), m, (0, 0, 16))
    box(hangar, "darkmetal", (1, 30, 13), m, (25.2, 0, 0))
    tower = G("ControlTower")
    tm = T(RUNWAY_X - 90, -160)
    cyl(tower, "offwhite", 5, 40, 10, tm)
    cyl(tower, "darkglass", 9, 6, 10, tm, z0=40)
    cyl(tower, "white", 10, 1.5, 10, tm, z0=46)
    cyl(tower, "red", 0.4, 8, 6, tm, z0=47.5)
    # A parked shuttle-style glider on the apron (our own design).
    sh = G("Glider")
    gm = T(RUNWAY_X - 30, 160, 0.3) @ yaw(90)
    box(sh, "white", (6, 34, 6), gm, (0, 0, 2))
    cyl(sh, "white", 3, 6, 10, gm @ Matrix.Translation((0, 17, 5)) @ Matrix.Rotation(math.radians(-90), 4, "X"), r_top=0.6)
    sh.add([gm @ Vector(v) for v in ((-3, -14, 3), (3, -14, 3), (16, -14, 3), (3, 8, 3), (-3, 8, 3), (-16, -14, 3))],
          [(0, 1, 3, 4), (1, 2, 3), (5, 0, 4)], ["white", "white", "white"])
    box(sh, "black", (1, 8, 9), gm, (0, -13, 8))
    box(sh, "black", (6.2, 34.2, 1.4), gm, (0, 0, 1.2))
    for wx in (-2.5, 2.5):
        box(sh, "darkmetal", (0.8, 0.8, 2), gm, (wx, -6, 0))

    # Visitor center with a glass front, west of the south road.
    vc = G("VisitorCenter")
    vm = frame(-170, 340, 1, 0)
    box(vc, "offwhite", (70, 40, 16), vm)
    box(vc, "darkglass", (60, 0.6, 11), vm, (0, 20.1, 1))
    box(vc, "cyan", (72, 42, 1.5), vm, (0, 0, 16))
    box(vc, "concrete2", (40, 14, 0.4), vm, (0, 27, 0))
    sphere(vc, "skyblue", 9, vm @ Matrix.Translation((0, -4, 17.5)), rings=6, segs=12, top_only=True)
    for k in range(4):
        box(vc, "lamp", (1, 1, 4), vm, (-30 + k * 20, 33, 0))

    # Rocket garden: display rockets along the south road.
    garden = G("RocketGarden")
    styles = [("white", "red", "blue", 2.2), ("orange", "white", "black", 1.8), ("white", "blue", "red", 2.6),
              ("yellow", "red", "white", 1.6), ("skyblue", "white", "navy", 2.0), ("white", "green", "orange", 2.3)]
    spots = [(-40, 290), (40, 290), (-40, 345), (40, 345), (-40, 400), (40, 400)]
    for (x, z), (main, trim, stripe, sc) in zip(spots, styles):
        cyl(garden, "concretedark", 5, 1.2, 12, T(x, z))
        rocket(garden, T(x, z, 1.2), sc, main, trim, stripe)
    # Flags along the road.
    for k in range(8):
        for side in (-17, 17):
            z = 250 + k * 25
            cyl(garden, "metal", 0.25, 12, 6, T(side, z))
            box(garden, ["red", "blue", "yellow", "green", "orange", "cyan"][k % 6], (0.2, 4, 2.6), T(side, z + 2, 9))

    # Parking lot east of the south road, with cars.
    lot = G("ParkingLot")
    box(lot, "asphalt", (120, 80, 0.26), T(155, 345))
    for k in range(11):
        box(lot, "white", (0.5, 12, 0.3), T(100 + k * 11, 322))
        box(lot, "white", (0.5, 12, 0.3), T(100 + k * 11, 368))
    rng = random.Random(5)
    cars = G("Cars_Lot")
    for k in range(10):
        if rng.random() < 0.75:
            car(cars, 105.5 + k * 11, 322, 0, rng.choice(["red", "blue", "white", "black", "yellow", "skyblue"]))
        if rng.random() < 0.6:
            car(cars, 105.5 + k * 11, 368, 180, rng.choice(["red", "blue", "white", "black", "green", "orange"]))
    lights = G("Lot_Lights")
    for x in (100, 155, 210):
        for z in (310, 380):
            streetlight(lights, x, z, 90)

    # Benches and lamps around the spawn plaza.
    plaza = G("PlazaProps")
    sx, sz = SPAWN
    for side in (-1, 1):
        for k in range(3):
            bm = T(sx + side * 40, sz - 18 + k * 18) @ yaw(90 * side)
            box(plaza, "wood", (6, 1.6, 0.4), bm, (0, 0, 1.6))
            box(plaza, "wood", (6, 0.3, 1.6), bm, (0, 0.8, 2))
            box(plaza, "darkmetal", (0.4, 1.6, 1.6), bm, (-2.6, 0, 0))
            box(plaza, "darkmetal", (0.4, 1.6, 1.6), bm, (2.6, 0, 0))
        streetlight(plaza, sx + side * 46, sz + 26, 0)
        streetlight(plaza, sx + side * 46, sz - 26, 180)
    for k in range(6):
        tree(G("Trees_Plaza"), sx - 50 + k * 20, sz + 34, "round", 1.0, 0.3)


def build_markers():
    # Used by SetupLobbyArt to fix scale, rotation and position after import. Deleted afterwards.
    for name, (x, z) in (("Marker_Origin", (0, 0)), ("Marker_X100", (100, 0)), ("Marker_Z100", (0, 100))):
        box(G(name), "red", (1, 1, 1), T(x, z, -50.5))


# ----------------------------------------------------------------------------------------------
# Blender objects, export and preview renders
# ----------------------------------------------------------------------------------------------
def palette_image():
    img = bpy.data.images.new("RocketPalette", 256, 256, alpha=False)
    px = [0.0] * (256 * 256 * 4)
    for i, name in enumerate(NAMES):
        r, g, b = (c / 255 for c in PALETTE[name])
        cx, cy = i % 16, 15 - i // 16
        for yy in range(cy * 16, cy * 16 + 16):
            for xx in range(cx * 16, cx * 16 + 16):
                k = (yy * 256 + xx) * 4
                px[k:k + 4] = [r, g, b, 1.0]
    img.pixels = px
    img.pack()
    return img


def make_material(img):
    mat = bpy.data.materials.new("RocketPalette")
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.interpolation = "Closest"
    mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.85
    return mat


def make_objects(mat):
    col = bpy.data.collections.new("RocketLobby")
    bpy.context.scene.collection.children.link(col)
    report = []
    for name, g in GROUPS.items():
        if not g.faces:
            continue
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(v) for v in g.verts], [], g.faces)
        me.update()
        uv = me.uv_layers.new(name="UVMap")
        for poly, color in zip(me.polygons, g.colors):
            u, v = swatch_uv(color)
            for li in poly.loop_indices:
                uv.data[li].uv = (u, v)
        bm = bmesh.new()
        bm.from_mesh(me)
        if not g.keep_winding:
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        for poly in me.polygons:
            poly.use_smooth = False
        me.materials.append(mat)
        ob = bpy.data.objects.new(name, me)
        col.objects.link(ob)
        report.append((name, g.tris()))
    return report


def setup_render(out_dir):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    world = bpy.data.worlds.new("Sky")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.45, 0.68, 1.0, 1)
    bg.inputs["Strength"].default_value = 0.9
    scene.world = world
    sun_data = bpy.data.lights.new("Sun", "SUN")
    sun_data.energy = 4.0
    sun_data.angle = math.radians(3)
    sun = bpy.data.objects.new("Sun", sun_data)
    sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(140))
    scene.collection.objects.link(sun)
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.lens = 24
    cam_data.clip_end = 6000
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    shots = {
        "preview_overview": (P(420, 520, 380), P(-80, -40, 0)),
        "preview_spawn": (P(0, 175, 9), P(0, 0, 40)),
        "preview_pads": (P(-95, 60, 22), P(40, -40, 20)),
        "preview_city": (P(-330, 420, 40), P(-560, 120, 30)),
        "preview_vab": (P(60, -150, 30), P(0, -380, 60)),
    }
    for name, (loc, target) in shots.items():
        cam.location = loc
        direction = target - loc
        cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(out_dir, name + ".png")
        bpy.ops.render.render(write_still=True)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    out_dir = os.path.abspath(argv[0] if argv else "out")
    os.makedirs(out_dir, exist_ok=True)
    random.seed(3)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    build_terrain()
    build_complex()
    build_stations()
    build_landmarks()
    build_city()
    build_extras()
    build_nature()
    build_markers()

    img = palette_image()
    mat = make_material(img)
    report = make_objects(mat)
    total = 0
    for name, tris in sorted(report, key=lambda r: -r[1]):
        total += tris
        flag = "  <-- over 10k" if tris > 10000 else ""
        print(f"{name:24s} {tris:7d}{flag}")
    print(f"{len(report)} meshes, {total} triangles")

    glb = os.path.join(out_dir, "RocketLobby.glb")
    bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", export_yup=True, export_apply=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out_dir, "RocketLobby.blend"))
    print("exported", glb)

    if "--render" in argv:
        setup_render(out_dir)


if __name__ == "__main__":
    main()
