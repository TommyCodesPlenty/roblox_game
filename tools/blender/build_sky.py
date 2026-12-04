"""
Builds the sky map: every floating island (normal and secret) of the 8 layers, at its real place
above the lobby, plus the treasure chest prop. Exports SkyArt.glb for Roblox Studio's 3D importer.

Run headless:  python build_sky.py <out_dir> [--render]

Island spots come from src/shared/Config/SkyMap.json, the same file the game reads, so the
islands always line up with their rewards. Each island is one mesh named Island_<Id>; its top
(the part you land on) is flat and sits exactly at the island's Y.

After import, run `require(game.ServerStorage.SetupSkyArt)()` in Studio's command bar: it fixes
the scale and rotation with the marker cubes, puts the islands in Workspace.SkyArt and moves the
Prop_ models to ReplicatedStorage.SkyProps.
"""

import json
import math
import os
import random
import sys

import bpy  # noqa: F401  (must load before mathutils)
from mathutils import Matrix, Vector

import build_lobby as L
from build_lobby import G, beam, box, cyl, sphere

HERE = os.path.dirname(os.path.abspath(__file__))
SKY = json.load(open(os.path.join(HERE, "..", "..", "src", "shared", "Config", "SkyMap.json")))

EXTRA = {
    "flame": (255, 150, 40), "ice": (200, 235, 255), "aurora": (90, 255, 170), "aurora2": (60, 200, 255),
    "storm": (70, 72, 92), "stormdark": (45, 46, 62), "lava": (255, 120, 20), "silver": (190, 195, 205),
    "cloudshade": (215, 225, 240), "moon": (150, 150, 160), "moondark": (105, 105, 118), "crystal": (170, 120, 255),
    "magenta": (255, 80, 200), "chrome": (205, 210, 220), "starlight": (255, 245, 170),
}
for name, rgb in EXTRA.items():
    if name not in L.PALETTE:
        L.PALETTE[name] = rgb
        L.NAMES.append(name)
assert len(L.NAMES) <= 256

# Colours per theme: top, top edge, band under the top, underside, underside 2, tip
THEMES = {
    "meadow": ("grass", "grass2", "dirt", "rock", "rockdark", "rockdark"),
    "cloud": ("white", "cloudshade", "white", "cloudshade", "skyblue", "skyblue"),
    "wind": ("lime", "grass2", "sand", "tan", "rock", "rock"),
    "storm": ("grassdark", "stormdark", "dirt", "storm", "stormdark", "stormdark"),
    "aurora": ("snow", "ice", "ice", "purple", "crystal", "aurora2"),
    "edge": ("moon", "concrete2", "moondark", "moondark", "darkmetal", "darkmetal"),
    "orbit": ("concrete2", "metal", "darkmetal", "darkmetal", "rust", "rust"),
    "meteor": ("rockdark", "rock", "lava", "rockdark", "black", "lava"),
}


def M(x, y, z):
    """Roblox world position -> Blender translation matrix (y is up in Roblox)."""
    return L.T(x, z, y)


def rot_z(deg):
    return Matrix.Rotation(math.radians(deg), 4, "Z")


# ----------------------------------------------------------------------------------------------
# Island body: flat walkable top, rocky (or fluffy, or metal) underside ending in a point.
# ----------------------------------------------------------------------------------------------
def island_body(g, m, R, theme, rng, n=18):
    top, edge, band, under, under2, tip = THEMES[theme]
    radii = [R * (0.86 + 0.22 * rng.random()) for _ in range(n)]
    # smooth the outline a bit
    radii = [(radii[i - 1] + 2 * radii[i] + radii[(i + 1) % n]) / 4 for i in range(n)]
    angles = [2 * math.pi * i / n for i in range(n)]

    def ring(scale, depth, jitter):
        pts = []
        for r, a in zip(radii, angles):
            rr = r * scale * (1 + jitter * (rng.random() - 0.5))
            pts.append(Vector((rr * math.cos(a), rr * math.sin(a), -depth - jitter * R * 0.08 * rng.random())))
        return pts

    rings = [
        ([Vector((r * 0.96 * math.cos(a), r * 0.96 * math.sin(a), 0)) for r, a in zip(radii, angles)], top),
        ([Vector((r * 1.0 * math.cos(a), r * 1.0 * math.sin(a), -1.2)) for r, a in zip(radii, angles)], edge),
        (ring(0.97, 3.5, 0.06), band),
        (ring(0.8, R * 0.3, 0.18), under),
        (ring(0.55, R * 0.62, 0.25), under2),
        (ring(0.26, R * 0.95, 0.3), tip),
    ]
    verts = [m @ Vector((0, 0, 0))]
    faces, cols = [], []
    for pts, _ in rings:
        verts.extend(m @ p for p in pts)
    # top fan (flat)
    for i in range(n):
        faces.append((0, 1 + i, 1 + (i + 1) % n))
        cols.append(top)
    # sides
    for k in range(len(rings) - 1):
        a0 = 1 + k * n
        b0 = 1 + (k + 1) * n
        for i in range(n):
            j = (i + 1) % n
            faces.append((a0 + i, b0 + i, b0 + j, a0 + j))
            cols.append(rings[k][1])
    tip_i = len(verts)
    verts.append(m @ Vector((R * 0.05 * (rng.random() - 0.5), 0, -R * 1.3)))
    last = 1 + (len(rings) - 1) * n
    for i in range(n):
        faces.append((last + i, tip_i, last + (i + 1) % n))
        cols.append(tip)
    g.add(verts, faces, cols)
    # a few hanging rocks under the island
    for _ in range(3):
        a = rng.uniform(0, 2 * math.pi)
        rr = R * rng.uniform(0.4, 0.7)
        hang = m @ Matrix.Translation((rr * math.cos(a), rr * math.sin(a), -R * rng.uniform(0.35, 0.6)))
        cyl(g, under2, R * rng.uniform(0.08, 0.14), R * 0.25, 6, hang @ Matrix.Rotation(math.pi, 4, "X"), r_top=0)
    if theme == "cloud":
        for _ in range(8):
            a = rng.uniform(0, 2 * math.pi)
            rr = R * rng.uniform(0.6, 0.95)
            sphere(g, "white", R * rng.uniform(0.18, 0.3),
                   m @ Matrix.Translation((rr * math.cos(a), rr * math.sin(a), -R * 0.12)), rings=5, segs=8)


def spots(R, rng, count, lo=0.45, hi=0.85):
    """Places for decoration on the top, away from the middle (landing) and the chest (angle 0)."""
    out = []
    tries = 0
    while len(out) < count and tries < count * 30:
        tries += 1
        a = rng.uniform(0, 2 * math.pi)
        if abs(math.atan2(math.sin(a), math.cos(a))) < math.radians(40):
            continue
        r = R * rng.uniform(lo, hi)
        p = (r * math.cos(a), r * math.sin(a))
        if all((p[0] - q[0]) ** 2 + (p[1] - q[1]) ** 2 > (R * 0.16) ** 2 for q in out):
            out.append(p)
    return out


def at(m, p, z=0.0):
    return m @ Matrix.Translation((p[0], p[1], z))


# ----------------------------------------------------------------------------------------------
# Decoration pieces
# ----------------------------------------------------------------------------------------------
def tree_round(g, m, s, leaf="leaf"):
    cyl(g, "trunk", 0.7 * s, 5 * s, 6, m)
    sphere(g, leaf, 4 * s, m @ Matrix.Translation((0, 0, 7.5 * s)), rings=4, segs=7)


def tree_pine(g, m, s, leaf="leafdark"):
    cyl(g, "trunk", 0.6 * s, 3 * s, 6, m)
    cyl(g, leaf, 4.2 * s, 7 * s, 7, m, r_top=0, z0=2.5 * s)
    cyl(g, leaf, 3.2 * s, 6 * s, 7, m, r_top=0, z0=6.5 * s)


def balloon(g, m, color, h):
    beam(g, "white", m @ Vector((0, 0, 0)), m @ Vector((0, 0, h)), 0.15)
    sphere(g, color, 2.2, m @ Matrix.Translation((0, 0, h + 2)), rings=5, segs=8)
    cyl(g, color, 0.5, 0.8, 6, m @ Matrix.Translation((0, 0, h - 0.2)), r_top=0.2)


def rock(g, m, s, color="rock"):
    sphere(g, color, s, m @ Matrix.Scale(1, 4) @ Matrix.Translation((0, 0, s * 0.3)), rings=3, segs=6)


def flowers(g, m, rng, R):
    for p in spots(R, rng, 10, 0.3, 0.9):
        c = rng.choice(["red", "yellow", "pink", "white", "purple"])
        box(g, "leaf", (0.3, 0.3, 1.2), at(m, p))
        box(g, c, (0.9, 0.9, 0.6), at(m, p, 1.2))


def windmill(g, m):
    cyl(g, "offwhite", 4, 16, 8, m, r_top=2.8)
    cyl(g, "red", 3.4, 4, 8, m, r_top=0, z0=16)
    hub = m @ Matrix.Translation((0, -3.4, 13))
    for k in range(4):
        a = math.radians(45 + 90 * k)
        tip = hub @ Vector((10 * math.cos(a), 0, 10 * math.sin(a)))
        beam(g, "wood", hub @ Vector((0, 0, 0)), tip, 0.6)
        mid = hub @ Vector((6 * math.cos(a), -0.2, 6 * math.sin(a)))
        box(g, "white", (1.6, 0.2, 3.5), Matrix.Translation(mid) @ Matrix.Rotation(-a + math.pi / 2, 4, "Y"))


def castle(g, m):
    box(g, "pink", (16, 16, 8), m)
    for cx, cy in ((-8, -8), (8, -8), (-8, 8), (8, 8)):
        t = m @ Matrix.Translation((cx, cy, 0))
        cyl(g, "white", 3, 14, 10, t)
        cyl(g, "pink", 3.8, 5, 10, t, r_top=0, z0=14)
    box(g, "skyblue", (4, 0.6, 6), m @ Matrix.Translation((0, -8.1, 0)))
    cyl(g, "white", 4, 6, 10, m @ Matrix.Translation((0, 0, 8)))
    cyl(g, "magenta", 4.6, 6, 10, m, r_top=0, z0=14)


def rainbow(g, m):
    cols = ["red", "orange", "yellow", "lime", "cyan", "blue", "purple"]
    for k, c in enumerate(cols):
        box(g, c, (6, 4, 1 + k * 1.6), m @ Matrix.Translation((0, -12 + k * 4, 0)))


def puffs(g, m, rng, R, count):
    for p in spots(R, rng, count, 0.4, 0.9):
        for _ in range(3):
            off = (p[0] + rng.uniform(-2, 2), p[1] + rng.uniform(-2, 2))
            sphere(g, "white", rng.uniform(2, 3.5), at(m, off, 1), rings=4, segs=7)


def kite_pole(g, m, rng):
    h = rng.uniform(10, 16)
    beam(g, "wood", m @ Vector((0, 0, 0)), m @ Vector((0, 0, h)), 0.4)
    c = rng.choice(["red", "yellow", "cyan", "magenta", "orange"])
    k = m @ Matrix.Translation((2.5, 0, h + 3))
    vs = [k @ Vector((0, 0, 3)), k @ Vector((1.8, 0, 0)), k @ Vector((0, 0, -3)), k @ Vector((-1.8, 0, 0))]
    g.add(vs, [(0, 1, 2, 3), (3, 2, 1, 0)], [c, c])
    beam(g, "white", m @ Vector((0, 0, h)), k @ Vector((0, 0, 0)), 0.1)


def turbine(g, m):
    cyl(g, "white", 1.2, 22, 8, m, r_top=0.8)
    hub = m @ Matrix.Translation((0, -1.5, 22))
    sphere(g, "white", 1.4, hub, rings=4, segs=6)
    for k in range(3):
        a = math.radians(90 + 120 * k)
        beam(g, "white", hub @ Vector((0, 0, 0)), hub @ Vector((11 * math.cos(a), 0, 11 * math.sin(a))), 0.9)


def temple(g, m, stone="tan", roof="red"):
    box(g, stone, (20, 14, 1.2), m)
    for x in (-8, -3, 3, 8):
        for y in (-5, 5):
            cyl(g, "offwhite", 0.9, 9, 8, m @ Matrix.Translation((x, y, 1.2)))
    box(g, stone, (21, 15, 1.4), m @ Matrix.Translation((0, 0, 10.2)))
    vs = [m @ Vector(v) for v in ((-10.5, -7.5, 11.6), (10.5, -7.5, 11.6), (10.5, 7.5, 11.6), (-10.5, 7.5, 11.6), (-10.5, 0, 16), (10.5, 0, 16))]
    g.add(vs, [(0, 1, 5, 4), (3, 4, 5, 2), (0, 4, 3), (1, 2, 5)], [roof, roof, stone, stone])


def jet_wreck(g, m):
    tilt = m @ Matrix.Rotation(math.radians(12), 4, "Y")
    cyl(g, "silver", 2.6, 26, 10, tilt @ Matrix.Rotation(math.pi / 2, 4, "Y") @ Matrix.Translation((-2, 0, -13)))
    box(g, "silver", (8, 22, 0.6), tilt @ Matrix.Translation((0, 0, 1.5)))
    box(g, "red", (0.6, 4, 6), tilt @ Matrix.Translation((-12, 0, 2)))
    box(g, "darkglass", (3, 2.6, 1.5), tilt @ Matrix.Translation((10, 0, 2.2)))


def lightning_rod(g, m, rng):
    h = rng.uniform(14, 24)
    beam(g, "darkmetal", m @ Vector((0, 0, 0)), m @ Vector((0, 0, h)), 0.5)
    sphere(g, "yellow", 1.1, m @ Matrix.Translation((0, 0, h + 0.8)), rings=4, segs=6)
    for k in range(3):
        a = 2 * math.pi * k / 3
        beam(g, "darkmetal", m @ Vector((0, 0, h * 0.3)), m @ Vector((3 * math.cos(a), 3 * math.sin(a), 0)), 0.3)


def dead_tree(g, m, rng):
    beam(g, "trunk", m @ Vector((0, 0, 0)), m @ Vector((0, 0, 8)), 0.8)
    for _ in range(3):
        a = rng.uniform(0, 2 * math.pi)
        z = rng.uniform(4, 7)
        beam(g, "trunk", m @ Vector((0, 0, z)), m @ Vector((3 * math.cos(a), 3 * math.sin(a), z + 3)), 0.4)


def crystal(g, m, rng, colors=("aurora", "aurora2", "crystal", "magenta")):
    c = rng.choice(colors)
    h = rng.uniform(5, 13)
    tilt = m @ Matrix.Rotation(rng.uniform(-0.3, 0.3), 4, "X") @ Matrix.Rotation(rng.uniform(-0.3, 0.3), 4, "Y")
    cyl(g, c, rng.uniform(1.2, 2.2), h * 0.7, 6, tilt)
    cyl(g, c, 1.6, h * 0.4, 6, tilt, r_top=0, z0=h * 0.7)


def pond(g, m, R):
    cyl(g, "aurora2", R * 0.3, 0.3, 14, m, z0=0.05)
    cyl(g, "snow", R * 0.34, 0.2, 14, m)


def arch(g, m, colors=("aurora", "aurora2", "crystal", "magenta", "aurora")):
    for k in range(12):
        a0 = math.pi * k / 12
        a1 = math.pi * (k + 1) / 12
        p0 = m @ Vector((14 * math.cos(a0), 0, 14 * math.sin(a0)))
        p1 = m @ Vector((14 * math.cos(a1), 0, 14 * math.sin(a1)))
        beam(g, colors[k % len(colors)], p0, p1, 2.2)


def dish(g, m, rng):
    beam(g, "metal", m @ Vector((0, 0, 0)), m @ Vector((0, 0, 6)), 0.8)
    face = m @ Matrix.Translation((0, 0, 7)) @ Matrix.Rotation(math.radians(rng.uniform(30, 60)), 4, "X")
    cyl(g, "white", 6, 2.5, 12, face, r_top=1, caps=True)
    beam(g, "darkmetal", face @ Vector((0, 0, 0)), face @ Vector((0, 0, 6)), 0.3)
    sphere(g, "red", 0.6, face @ Matrix.Translation((0, 0, 6.2)), rings=3, segs=5)


def antenna(g, m, rng):
    h = rng.uniform(12, 20)
    for k in range(3):
        a = 2 * math.pi * k / 3
        beam(g, "metal", m @ Vector((2 * math.cos(a), 2 * math.sin(a), 0)), m @ Vector((0, 0, h)), 0.3)
    sphere(g, "red", 0.6, m @ Matrix.Translation((0, 0, h)), rings=3, segs=5)


def solar_panel(g, m, rng):
    beam(g, "metal", m @ Vector((0, 0, 0)), m @ Vector((0, 0, 3)), 0.5)
    panel = m @ Matrix.Translation((0, 0, 3)) @ Matrix.Rotation(math.radians(30), 4, "X")
    box(g, "navy", (10, 5, 0.3), panel)
    for x in (-2.5, 0, 2.5):
        box(g, "silver", (0.2, 5.1, 0.35), panel @ Matrix.Translation((x, 0, 0)))


def container(g, m, rng):
    c = rng.choice(["rust", "blue", "orange", "darkmetal", "red"])
    box(g, c, (8, 4, 4), m @ rot_z(rng.uniform(0, 180)))


def wrench(g, m):
    beam(g, "chrome", m @ Vector((0, 0, 0)), m @ Vector((0, 0, 16)), 1.6)
    cyl(g, "chrome", 3, 1.6, 8, m @ Matrix.Translation((0, 0.8, 18)) @ Matrix.Rotation(math.pi / 2, 4, "X"))
    box(g, "black", (2, 2, 3), m @ Matrix.Translation((0, 0, 18.5)))


def station(g, m):
    cyl(g, "white", 5, 10, 10, m @ Matrix.Translation((0, 0, 4)) @ Matrix.Rotation(math.pi / 2, 4, "Y") @ Matrix.Translation((0, 0, -5)))
    box(g, "metal", (3, 3, 4), m)
    for side in (-1, 1):
        box(g, "navy", (4, 18, 0.4), m @ Matrix.Translation((side * 9, 0, 4)))
        beam(g, "metal", m @ Vector((side * 5, 0, 4)), m @ Vector((side * 7, 0, 4)), 0.5)


def glow_rock(g, m, rng):
    s = rng.uniform(2, 4.5)
    sphere(g, "rockdark", s, m @ Matrix.Translation((0, 0, s * 0.4)), rings=3, segs=6)
    for _ in range(3):
        a = rng.uniform(0, 2 * math.pi)
        box(g, "lava", (0.6, s * 1.3, 0.3), m @ Matrix.Translation((0, 0, s * 0.5)) @ rot_z(math.degrees(a)) @ Matrix.Translation((s * 0.7, 0, 0)))


def throne(g, m):
    box(g, "gold", (10, 8, 3), m)
    box(g, "purple", (8, 6, 1), m @ Matrix.Translation((0, 0, 3)))
    box(g, "gold", (10, 2, 14), m @ Matrix.Translation((0, 4, 3)))
    for x in (-5, 5):
        cyl(g, "gold", 0.8, 3, 6, m @ Matrix.Translation((x, 4, 17)), r_top=0)
    sphere(g, "starlight", 1.6, m @ Matrix.Translation((0, 4, 19)), rings=4, segs=8)


def shrine(g, m):
    """Every secret island has one: a ring of pillars around a glowing star."""
    cyl(g, "offwhite", 9, 1, 12, m)
    cyl(g, "gold", 7, 1.2, 12, m, z0=1)
    for k in range(6):
        a = 2 * math.pi * k / 6
        t = m @ Matrix.Translation((8 * math.cos(a), 8 * math.sin(a), 1))
        cyl(g, "offwhite", 0.9, 7, 6, t)
        box(g, "gold", (2.4, 2.4, 0.8), t @ Matrix.Translation((0, 0, 7)))
    star = m @ Matrix.Translation((0, 0, 7))
    sphere(g, "starlight", 2, star, rings=4, segs=8)
    for k in range(6):
        a = 2 * math.pi * k / 6
        beam(g, "starlight", star @ Vector((0, 0, 0)), star @ Vector((3.6 * math.cos(a), 0, 3.6 * math.sin(a))), 0.7)


def landing_ring(g, m, R):
    """Yellow ring in the middle of the top: land here."""
    n = 20
    for i in range(n):
        if i % 2:
            continue
        a0 = 2 * math.pi * i / n
        a1 = 2 * math.pi * (i + 1) / n
        r0, r1 = R * 0.16, R * 0.2
        vs = [m @ Vector((r * math.cos(a), r * math.sin(a), 0.08)) for r, a in ((r0, a0), (r1, a0), (r1, a1), (r0, a1))]
        g.add(vs, [(0, 1, 2, 3)], ["yellow"])


# ----------------------------------------------------------------------------------------------
# One island
# ----------------------------------------------------------------------------------------------
def build_island(info):
    rng = random.Random(info["Seed"])
    R = info["Radius"]
    theme = info["Theme"]
    name = info["Name"]
    m = M(info["X"], info["Y"], info["Z"])
    g = G("Island_" + info["Id"])
    island_body(g, m, R, theme, rng)
    landing_ring(g, m, R)

    if info["Secret"]:
        shrine(g, at(m, (-R * 0.05, 0)))
    if theme == "meadow":
        for p in spots(R, rng, 6):
            (tree_round if rng.random() < 0.6 else tree_pine)(g, at(m, p), rng.uniform(0.8, 1.2))
        flowers(g, m, rng, R)
        for p in spots(R, rng, 3, 0.5, 0.8):
            balloon(g, at(m, p), rng.choice(["red", "yellow", "cyan", "pink"]), rng.uniform(8, 14))
        if "Windmill" in name:
            windmill(g, at(m, (-R * 0.5, R * 0.3)))
        if "Picnic" in name:
            box(g, "red", (8, 8, 0.15), at(m, (-R * 0.35, -R * 0.35)))
            box(g, "wood", (2.5, 1.6, 1.5), at(m, (-R * 0.35, -R * 0.35)))
        if "Nest" in name:
            cyl(g, "wood", 6, 3, 10, at(m, (R * 0.1, R * 0.45)), r_top=7)
            for k in range(3):
                sphere(g, "gold", 1.4, at(m, (R * 0.1 + k * 1.8 - 1.8, R * 0.45), 3), rings=4, segs=6)
    elif theme == "cloud":
        puffs(g, m, rng, R, 8)
        if "Castle" in name:
            castle(g, at(m, (-R * 0.45, 0)))
        if "Rainbow" in name:
            rainbow(g, at(m, (-R * 0.45, 0)))
        if "Sleepy" in name:
            box(g, "skyblue", (12, 7, 2), at(m, (-R * 0.45, 0)))
            box(g, "white", (4, 6, 2.6), at(m, (-R * 0.45 - 4, 0)))
        if "Whale" in name:
            for k in range(5):
                beam(g, "white", at(m, (R * 0.6, -R * 0.4 + k * 4)) @ Vector((0, 0, 0)), at(m, (R * 0.1, -R * 0.4 + k * 4)) @ Vector((0, 0, 14)), 1.2)
    elif theme == "wind":
        for p in spots(R, rng, 5):
            kite_pole(g, at(m, p), rng)
        for p in spots(R, rng, 4, 0.6, 0.9):
            rock(g, at(m, p), rng.uniform(2, 3.5), "tan")
        if "Cliffs" in name:
            turbine(g, at(m, (-R * 0.5, -R * 0.3)))
            turbine(g, at(m, (-R * 0.4, R * 0.45)))
        if "Temple" in name:
            temple(g, at(m, (-R * 0.45, 0)))
        if "Wreck" in name or "Hangar" in name:
            jet_wreck(g, at(m, (-R * 0.4, 0)))
        if "Hangar" in name:
            box(g, "darkmetal", (18, 2, 10), at(m, (-R * 0.3, R * 0.55)))
    elif theme == "storm":
        for p in spots(R, rng, 4):
            lightning_rod(g, at(m, p), rng)
        for p in spots(R, rng, 4, 0.5, 0.85):
            dead_tree(g, at(m, p), rng)
        for p in spots(R, rng, 4, 0.6, 0.9):
            crystal(g, at(m, p), rng, ("cyan", "yellow", "storm"))
        if "Spire" in name:
            cyl(g, "stormdark", 4, 30, 8, at(m, (-R * 0.4, 0)), r_top=1)
            sphere(g, "yellow", 2.4, at(m, (-R * 0.4, 0), 31), rings=4, segs=8)
    elif theme == "aurora":
        for p in spots(R, rng, 10, 0.4, 0.9):
            crystal(g, at(m, p), rng)
        if "Pond" in name:
            pond(g, at(m, (-R * 0.45, 0)), R)
        if "Arch" in name:
            arch(g, at(m, (-R * 0.2, 0)))
        if "Garden" in name:
            for p in spots(R, rng, 5, 0.3, 0.6):
                tree_pine(g, at(m, p), 0.9, "aurora2")
    elif theme == "edge":
        for p in spots(R, rng, 3, 0.45, 0.8):
            dish(g, at(m, p), rng)
        for p in spots(R, rng, 3, 0.5, 0.9):
            antenna(g, at(m, p), rng)
        for p in spots(R, rng, 5, 0.5, 0.9):
            rock(g, at(m, p), rng.uniform(1.5, 3), "moondark")
        if "Dock" in name:
            station(g, at(m, (-R * 0.45, 0)))
    elif theme == "orbit":
        for p in spots(R, rng, 4):
            solar_panel(g, at(m, p), rng)
        for p in spots(R, rng, 4, 0.5, 0.9):
            container(g, at(m, p), rng)
        if "Wrench" in name:
            wrench(g, at(m, (-R * 0.45, 0)))
        if "Station" in name or "Pod" in name:
            station(g, at(m, (-R * 0.45, 0)))
    elif theme == "meteor":
        for p in spots(R, rng, 8, 0.4, 0.9):
            glow_rock(g, at(m, p), rng)
        if "Throne" in name:
            throne(g, at(m, (-R * 0.5, 0)) @ rot_z(90))
        if "Forge" in name:
            cyl(g, "darkmetal", 5, 6, 8, at(m, (R * 0.05, R * 0.5)), r_top=4)
            sphere(g, "lava", 3, at(m, (R * 0.05, R * 0.5), 6), rings=4, segs=8)


def chest():
    """Treasure chest prop (one per island, placed by the game). Front faces Roblox +Z."""
    g = G("Prop_Chest")
    m = L.T(0, 0, -200)
    box(g, "wood", (6, 4, 3), m)
    lid = m @ Matrix.Translation((0, 0, 3))
    cyl(g, "wood", 2, 6, 10, lid @ Matrix.Rotation(math.pi / 2, 4, "Y") @ Matrix.Translation((0, 0, -3)))
    for x in (-2.2, 2.2):
        box(g, "gold", (0.6, 4.2, 3.2), m @ Matrix.Translation((x, 0, 0)))
        cyl(g, "gold", 2.1, 0.6, 10, lid @ Matrix.Translation((x, 0, 0)) @ Matrix.Rotation(math.pi / 2, 4, "Y") @ Matrix.Translation((0, 0, -0.3)))
    box(g, "gold", (1.4, 0.4, 1.6), m @ Matrix.Translation((0, -2.1, 2.2)))


def markers():
    for name, (x, z) in (("SkyMarker_Origin", (0, 0)), ("SkyMarker_X100", (100, 0)), ("SkyMarker_Z100", (0, 100))):
        box(G(name), "red", (1, 1, 1), L.T(x, z, -50.5))


def render_previews(out_dir):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 20
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    world = bpy.data.worlds.new("Sky")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.45, 0.68, 1.0, 1)
    bg.inputs["Strength"].default_value = 0.9
    scene.world = world
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy = 4.0
    sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(140))
    scene.collection.objects.link(sun)
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    cam.data.clip_end = 20000
    scene.collection.objects.link(cam)
    scene.camera = cam
    shots = {
        "sky_layers_1_2": (["L1_", "L2_"], 1000),
        "sky_layers_3_4": (["L3_", "L4_"], 1000),
        "sky_layers_5_6": (["L5_", "L6_"], 1000),
        "sky_layers_7_8": (["L7_", "L8_"], 1000),
    }
    islands = {i["Id"]: i for i in SKY["Islands"]}
    for out_name, (prefixes, _) in shots.items():
        chosen = [i for k, i in islands.items() if any(k.startswith(p) for p in prefixes)]
        for ob in bpy.data.objects:
            if ob.type == "MESH":
                ob.hide_render = not any(ob.name == "Island_" + i["Id"] for i in chosen)
        ys = [i["Y"] for i in chosen]
        cy = (min(ys) + max(ys)) / 2
        span = max(ys) - min(ys) + 400
        # look from the south-east, a little below the middle so the undersides show too
        target = Vector((0, 0, cy))
        pos = Vector((1500, -1700, cy - 150))
        cam.location = pos
        direction = target - pos
        cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        cam.data.lens = 24 if span > 1000 else 30
        scene.render.filepath = os.path.join(out_dir, out_name + ".png")
        bpy.ops.render.render(write_still=True)
    # close-ups of single islands
    for iid in ("L1_BalloonMeadow", "L2_CottonCastle", "L3_GaleTemple", "L4_EyeOfTheStorm", "L5_AuroraArch", "L8_StarThrone"):
        info = islands[iid]
        for ob in bpy.data.objects:
            if ob.type == "MESH":
                ob.hide_render = ob.name != "Island_" + iid
        R = info["Radius"]
        target = L.P(info["X"], info["Z"], info["Y"] - R * 0.3)
        pos = target + Vector((R * 1.6, -R * 2.3, R * 1.1))
        cam.location = pos
        cam.rotation_euler = (target - pos).to_track_quat("-Z", "Y").to_euler()
        cam.data.lens = 30
        scene.render.filepath = os.path.join(out_dir, "island_" + iid + ".png")
        bpy.ops.render.render(write_still=True)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    out_dir = os.path.abspath(argv[0] if argv else "out")
    os.makedirs(out_dir, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)

    for info in SKY["Islands"]:
        build_island(info)
    chest()
    markers()

    img = L.palette_image()
    mat = L.make_material(img)
    report = L.make_objects(mat)
    total = 0
    for name, tris in sorted(report, key=lambda r: -r[1]):
        total += tris
        flag = "  <-- over 10k" if tris > 10000 else ""
        print(f"{name:34s} {tris:7d}{flag}")
    print(f"{len(report)} meshes, {total} triangles")

    glb = os.path.join(out_dir, "SkyArt.glb")
    bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", export_yup=True, export_apply=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out_dir, "SkyArt.blend"))
    print("exported", glb)
    if "--render" in argv:
        render_previews(out_dir)


if __name__ == "__main__":
    main()
