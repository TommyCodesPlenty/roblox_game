"""
Builds every model used in the 3D flight (rockets, pickups, hazards, barrier bosses, clouds and
the parachute) and exports them as one FlightAssets.glb for Roblox Studio's 3D importer.

Run headless:  python build_flight.py <out_dir> [--render]

Same low-poly style and palette texture as the lobby (helpers come from build_lobby.py).
Every model is one mesh named exactly as src/shared/Config/FlightLook.luau expects.
Models face the camera along Blender -Y (Roblox +Z) and stand up along Blender +Z (Roblox +Y).
After import, run `require(game.ServerStorage.SetupFlightAssets)()` in Studio's command bar:
it fixes the rotation with the marker cubes and moves the models to ReplicatedStorage.FlightAssets.
"""

import math
import os
import random
import sys

import bpy  # noqa: F401  (must load before mathutils)
from mathutils import Matrix, Vector

import build_lobby as L
from build_lobby import G, beam, box, cyl, sphere, annulus

EXTRA = {
    "flame": (255, 150, 40), "ember": (255, 90, 30), "ice": (200, 235, 255), "aurora": (90, 255, 170),
    "aurora2": (60, 200, 255), "storm": (70, 72, 92), "stormdark": (45, 46, 62), "eye": (255, 245, 120),
    "pupil": (20, 20, 28), "beak": (250, 160, 40), "sail": (240, 80, 120), "deepred": (150, 20, 30),
    "chrome": (205, 210, 220), "magenta": (255, 80, 200), "lava": (255, 120, 20), "silver": (190, 195, 205),
}
for name, rgb in EXTRA.items():
    L.PALETTE[name] = rgb
    L.NAMES.append(name)
assert len(L.NAMES) <= 256

SPACING = 70
slot = [0]


def place():
    """Next free spot on the layout grid (only matters for the preview renders)."""
    i = slot[0]
    slot[0] += 1
    x = (i % 8) * SPACING
    y = (i // 8) * SPACING
    return Matrix.Translation(Vector((x, y, 0)))


def rot(axis, deg):
    return Matrix.Rotation(math.radians(deg), 4, axis)


def tr(x, y, z):
    return Matrix.Translation(Vector((x, y, z)))


def eyes(g, m, x, z, r, y=0.0, angry=False):
    """Two cartoon eyes on the front (-Y) side."""
    for side in (-1, 1):
        em = m @ tr(side * x, y, z)
        sphere(g, "white", r, em, rings=5, segs=8)
        sphere(g, "pupil", r * 0.5, em @ tr(0, -r * 0.75, -r * 0.1), rings=4, segs=6)
        if angry:
            bm = em @ tr(0, -r * 0.6, r * 1.05) @ rot("Y", side * 25)
            box(g, "pupil", (r * 2.2, r * 0.5, r * 0.45), bm)


def puff_cluster(g, m, color, spots):
    for x, y, z, r in spots:
        sphere(g, color, r, m @ tr(x, y, z), rings=5, segs=9)


# ------------------------------------------------------------------------------------------
# Rockets (5 looks that unlock with Engine levels)
# ------------------------------------------------------------------------------------------
def rocket_1():
    g = G("Rocket_1")
    m = place()
    L.rocket(g, m, 1.0, "white", "red", "blue")


def rocket_2():
    g = G("Rocket_2")
    m = place()
    L.rocket(g, m, 1.1, "offwhite", "blue", "yellow")
    for side in (-1, 1):
        bm = m @ tr(side * 2.4, 0, 0.6)
        cyl(g, "white", 0.7, 5.5, 10, bm, z0=0.4)
        cyl(g, "orange", 0.7, 1.6, 10, bm, r_top=0, z0=5.9)
        cyl(g, "darkmetal", 0.5, 0.6, 8, bm, r_top=0.7, z0=-0.2)


def rocket_3():
    g = G("Rocket_3")
    m = place()
    cyl(g, "darkmetal", 1.2, 1.2, 12, m, r_top=1.5)
    cyl(g, "white", 1.7, 10, 16, m, z0=1.2)
    cyl(g, "black", 1.75, 0.8, 16, m, z0=4)
    cyl(g, "navy", 1.75, 0.5, 16, m, z0=9)
    cyl(g, "white", 1.7, 4.2, 16, m, r_top=0.4, z0=11.2)
    cyl(g, "black", 0.4, 0.6, 8, m, r_top=0, z0=15.4)
    cyl(g, "darkglass", 0.6, 0.25, 10, m @ tr(0, -1.65, 8) @ rot("X", 90))
    for k in range(4):
        fm = m @ rot("Z", k * 90 + 45)
        box(g, "black", (0.3, 2.2, 3.4), fm, (0, 2.4, 0.2))
        box(g, "darkmetal", (1.2, 0.3, 1.2), fm, (0, 2.0, 10.0))


def rocket_4():
    g = G("Rocket_4")
    m = place()
    cyl(g, "darkmetal", 1.3, 1.2, 12, m, r_top=1.6)
    cyl(g, "gold", 1.9, 10.5, 16, m, z0=1.2)
    for z in (3.0, 7.5):
        cyl(g, "white", 1.97, 0.6, 16, m, z0=z)
    cyl(g, "white", 1.9, 4.5, 16, m, r_top=0, z0=11.7)
    cyl(g, "glass", 0.75, 0.3, 10, m @ tr(0, -1.85, 9.3) @ rot("X", 90))
    annulus(g, ["white", "gold"], 2.3, 3.0, 5.0, 5.6, 16, m)
    for k in range(4):
        fm = m @ rot("Z", k * 90)
        box(g, "deepred", (0.35, 2.6, 4.2), fm, (0, 2.8, 0.0))
    for side in (-1, 1):
        bm = m @ tr(side * 2.9, 0, 0.8)
        cyl(g, "white", 0.8, 6.5, 10, bm, z0=0.3)
        cyl(g, "gold", 0.8, 1.8, 10, bm, r_top=0, z0=6.8)


def rocket_5():
    g = G("Rocket_5")
    m = place()
    cyl(g, "darkmetal", 1.5, 1.2, 14, m, r_top=1.9)
    cyl(g, "purple", 2.0, 11, 18, m, z0=1.2, side_colors=["purple", "purple", "neonpurple"])
    for z in (2.5, 6.0, 9.5):
        cyl(g, "neoncyan", 2.06, 0.35, 18, m, z0=z)
    cyl(g, "purple", 2.0, 5.0, 18, m, r_top=0.3, z0=12.2)
    sphere(g, "neoncyan", 0.5, m @ tr(0, 0, 17.4), rings=4, segs=8)
    cyl(g, "darkglass", 0.9, 0.3, 12, m @ tr(0, -1.95, 9.8) @ rot("X", 90))
    annulus(g, ["neoncyan", "white"], 3.2, 3.7, 7.6, 8.1, 20, m @ rot("X", 20))
    for k in range(3):
        fm = m @ rot("Z", k * 120 + 90)
        box(g, "neonpurple", (0.35, 3.2, 4.8), fm, (0, 3.2, -0.2))
        bm = fm @ tr(0, 3.6, 0.6)
        cyl(g, "silver", 0.6, 4.0, 8, bm, z0=0)
        cyl(g, "neoncyan", 0.6, 1.0, 8, bm, r_top=0, z0=4.0)


# ------------------------------------------------------------------------------------------
# Pickups
# ------------------------------------------------------------------------------------------
def canister(g, m, body, band):
    cyl(g, body, 1.4, 3.6, 12, m)
    cyl(g, band, 1.45, 0.7, 12, m, z0=1.4)
    cyl(g, "darkmetal", 0.6, 0.7, 8, m, z0=3.6)
    box(g, "darkmetal", (1.8, 0.4, 0.4), m, (0, 0, 4.3))
    for side in (-1, 1):
        box(g, "darkmetal", (0.3, 0.4, 0.8), m, (side * 0.8, 0, 3.6))
    box(g, "white", (0.9, 0.1, 0.9), m @ tr(0, -1.42, 2.6) @ rot("Y", 45))


def pickup_fuel():
    canister(G("Pickup_Fuel"), place(), "red", "yellow")


def pickup_golden():
    g = G("Pickup_Golden")
    m = place()
    canister(g, m, "gold", "white")
    for k in range(6):
        a = k * 60
        sm = m @ tr(0, 0, 2.0) @ rot("Y", a)
        box(g, "eye", (0.25, 0.25, 1.4), sm, (0, 0, 2.2))


def pickup_coin():
    g = G("Pickup_Coin")
    m = place() @ rot("X", 90)
    cyl(g, "gold", 1.8, 0.45, 16, m, z0=-0.22)
    cyl(g, "yellow", 1.35, 0.55, 16, m, z0=-0.27)
    for k in range(5):
        sm = m @ rot("Z", k * 72)
        box(g, "gold", (0.45, 1.0, 0.7), sm, (0, 0.45, -0.35))


def pickup_ring():
    g = G("Pickup_Ring")
    m = place() @ tr(0, 0, 4) @ rot("X", 90)
    annulus(g, ["neoncyan", "white"], 3.2, 4.0, -0.4, 0.4, 20, m)


def pickup_dust():
    g = G("Pickup_Dust")
    m = place() @ tr(0, 0, 2)
    puff_cluster(g, m, "neonpurple", [(0, 0, 0, 1.4), (1.3, 0.2, 0.4, 1.0), (-1.2, 0, 0.5, 1.1), (0.2, 0, 1.3, 0.9)])
    for k, (x, z) in enumerate(((1.9, 1.8), (-2.0, 1.6), (0.3, -1.6), (-1.0, -1.2))):
        sm = m @ tr(x, -0.6, z) @ rot("Y", 45)
        box(g, "white" if k % 2 else "pink", (0.5, 0.5, 0.5), sm)


# ------------------------------------------------------------------------------------------
# Hazards
# ------------------------------------------------------------------------------------------
def hazard_bird():
    g = G("Hazard_Bird")
    m = place() @ tr(0, 0, 2)
    box(g, "white", (2.6, 1.3, 1.3), m)
    box(g, "white", (1.1, 1.1, 1.1), m, (1.6, 0, 0.6))
    box(g, "beak", (0.9, 0.4, 0.35), m, (2.5, 0, 0.9))
    box(g, "pupil", (0.2, 0.15, 0.2), m @ tr(1.8, -0.56, 1.3))
    for side in (-1, 1):
        wm = m @ tr(0, side * 0.6, 1.0) @ rot("X", side * -25)
        box(g, "silver", (1.5, 3.2, 0.25), wm, (0, side * 1.6, 0))
        box(g, "darkmetal", (1.4, 0.8, 0.26), wm, (0, side * 3.2, 0))
    box(g, "silver", (1.0, 1.0, 0.3), m, (-1.6, 0, 0.6))


def hazard_balloon():
    g = G("Hazard_Balloon")
    m = place()
    cyl(g, "wood", 0.9, 0.9, 8, m)
    for k in range(4):
        a = math.radians(45 + k * 90)
        beam(g, "darkmetal", m @ Vector((0.8 * math.cos(a), 0.8 * math.sin(a), 0.9)), m @ Vector((1.6 * math.cos(a), 1.6 * math.sin(a), 3.0)), 0.12)
    stripes = ["red", "yellow", "red", "white"]
    cyl(g, "red", 0.9, 1.0, 12, m, r_top=1.9, z0=2.9, side_colors=stripes)
    cyl(g, "red", 1.9, 2.6, 12, m, r_top=3.0, z0=3.9, side_colors=stripes)
    cyl(g, "red", 3.0, 2.0, 12, m, r_top=2.6, z0=6.5, side_colors=stripes)
    cyl(g, "red", 2.6, 1.0, 12, m, r_top=0, z0=8.5, side_colors=stripes)


def hazard_kite():
    g = G("Hazard_Kite")
    m = place() @ tr(0, 0, 4)
    top, right, bottom, left = (Vector((0, 0, 3)), Vector((2, 0, 0.6)), Vector((0, 0, -3.2)), Vector((-2, 0, 0.6)))
    centre = Vector((0, -0.3, 0.4))
    pts = [m @ p for p in (top, right, bottom, left, centre)]
    colors = ["sail", "yellow", "sail", "yellow"]
    for i in range(4):
        a, b = i, (i + 1) % 4
        g.add([pts[a], pts[b], pts[4]], [(0, 1, 2)], [colors[i]])
        g.add([pts[b], pts[a], pts[4] + (m.to_3x3() @ Vector((0, 0.6, 0)))], [(0, 1, 2)], [colors[i]])
    prev = m @ bottom
    for k in range(5):
        nxt = m @ Vector((math.sin(k) * 0.8, 0, -3.2 - (k + 1) * 1.1))
        beam(g, "white", prev, nxt, 0.12)
        box(g, "blue" if k % 2 else "yellow", (0.7, 0.2, 0.4), Matrix.Translation(nxt))
        prev = nxt


def hazard_cloud():
    g = G("Hazard_Cloud")
    m = place() @ tr(0, 0, 3)
    puff_cluster(g, m, "storm", [(0, 0, 0, 2.6), (2.6, 0.2, -0.4, 2.0), (-2.6, 0.1, -0.3, 2.1), (1.2, 0, 1.6, 1.9), (-1.0, 0.3, 1.5, 1.8)])
    eyes(g, m, 1.0, 0.4, 0.55, y=-2.3, angry=True)
    for x in (-1.5, 0.8):
        a = m @ Vector((x, -0.5, -2.2))
        b = m @ Vector((x + 0.7, -0.5, -3.4))
        c = m @ Vector((x - 0.1, -0.5, -4.4))
        beam(g, "yellow", a, b, 0.35)
        beam(g, "yellow", b, c, 0.35)


def hazard_jet():
    g = G("Hazard_Jet")
    m = place() @ tr(0, 0, 2) @ rot("Y", 90)
    cyl(g, "white", 1.0, 7.5, 12, m, z0=-3.75)
    cyl(g, "white", 1.0, 1.6, 12, m, r_top=0.2, z0=3.75)
    cyl(g, "white", 1.0, 1.4, 12, m, r_top=0.5, z0=-5.15)
    for k in range(5):
        box(g, "darkglass", (0.3, 0.2, 0.4), m @ tr(-0.5, -0.95, -2.5 + k * 1.2))
    box(g, "blue", (0.25, 9.0, 2.0), m, (0, 0, 0))
    box(g, "blue", (2.2, 0.25, 1.6), m, (1.1, 0, -4.8))
    box(g, "blue", (0.25, 3.2, 1.0), m, (0, 0, -4.8))


def hazard_gust():
    g = G("Hazard_Gust")
    m = place() @ tr(0, 0, 4)
    prev = None
    for k in range(34):
        a = k * 0.45
        r = 0.4 + k * 0.11
        p = m @ Vector((r * math.cos(a), -0.2 * math.sin(k * 0.3), r * math.sin(a)))
        if prev is not None:
            beam(g, "white" if k % 3 else "skyblue", prev, p, 0.35)
        prev = p


def hazard_lightning():
    g = G("Hazard_Lightning")
    m = place()
    pts = [(0, 12), (1.4, 8.6), (-0.6, 7.6), (1.2, 3.8), (-0.8, 3.0), (0.4, 0)]
    for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
        beam(g, "yellow", m @ Vector((x0, 0, z0)), m @ Vector((x1, 0, z1)), 0.8)
        beam(g, "white", m @ Vector((x0, -0.3, z0)), m @ Vector((x1, -0.3, z1)), 0.35)


def hazard_hail():
    g = G("Hazard_Hail")
    m = place() @ tr(0, 0, 2)
    random.seed(5)
    for _ in range(5):
        x, y, z = (random.uniform(-1.3, 1.3) for _ in range(3))
        sphere(g, random.choice(["ice", "white", "skyblue"]), random.uniform(0.7, 1.2), m @ tr(x, y, z), rings=3, segs=5)


def hazard_wisp():
    g = G("Hazard_Wisp")
    m = place() @ tr(0, 0, 3)
    sphere(g, "aurora", 1.6, m, rings=5, segs=10)
    for k in range(5):
        sphere(g, "aurora2" if k % 2 else "aurora", 1.2 - k * 0.2, m @ tr(math.sin(k) * 0.6, 0.3, -1.6 - k * 1.1), rings=4, segs=7)
    eyes(g, m, 0.55, 0.3, 0.35, y=-1.3)


def hazard_probe():
    g = G("Hazard_Probe")
    m = place() @ tr(0, 0, 1)
    box(g, "white", (1.8, 1.8, 1.4), m)
    box(g, "orange", (1.85, 1.85, 0.3), m, (0, 0, 0.55))
    for side in (-1, 1):
        box(g, "blue", (2.6, 0.12, 1.2), m, (side * 2.3, 0, 0.1))
    beam(g, "metal", m @ Vector((0, 0, 1.4)), m @ Vector((0, 0, 3.2)), 0.12)
    sphere(g, "white", 1.4, m @ tr(0, 0, 4.4), rings=5, segs=9)
    beam(g, "red", m @ Vector((0.6, 0, 0)), m @ Vector((1.0, 0, -1.4)), 0.1)


def hazard_flare():
    g = G("Hazard_Flare")
    m = place() @ tr(0, 0, 3)
    sphere(g, "lava", 1.8, m, rings=5, segs=10)
    sphere(g, "yellow", 1.2, m @ tr(0, -0.7, 0.1), rings=4, segs=8)
    for k in range(10):
        a = k * 36
        sm = m @ rot("Y", a) @ rot("X", 15 if k % 2 else -15)
        cyl(g, "flame" if k % 2 else "ember", 0.55, 1.6, 6, sm, r_top=0, z0=1.5)


def hazard_satellite():
    g = G("Hazard_Satellite")
    m = place() @ tr(0, 0, 3)
    box(g, "gold", (2.0, 2.0, 2.4), m, (0, 0, -1.2))
    box(g, "chrome", (2.1, 2.1, 0.3), m, (0, 0, 1.0))
    for side in (-1, 1):
        beam(g, "metal", m @ Vector((side * 1.0, 0, 0)), m @ Vector((side * 2.0, 0, 0)), 0.2)
        box(g, "navy", (3.6, 0.15, 2.0), m, (side * 3.8, 0, -1.0))
        for k in range(3):
            box(g, "cyan", (0.08, 0.17, 1.9), m, (side * (2.6 + k * 1.2), 0, -0.95))
    cyl(g, "white", 1.4, 0.8, 12, m @ tr(0, 0, 1.2), r_top=0.2)
    beam(g, "metal", m @ Vector((0, 0, 1.4)), m @ Vector((0, 0, 2.6)), 0.12)


def hazard_junk():
    g = G("Hazard_Junk")
    m = place() @ tr(0, 0, 2)
    random.seed(9)
    for _ in range(6):
        x, y, z = (random.uniform(-1.4, 1.4) for _ in range(3))
        jm = m @ tr(x, y, z) @ rot("X", random.uniform(0, 90)) @ rot("Z", random.uniform(0, 90))
        box(g, random.choice(["metal", "darkmetal", "rust", "silver"]), (random.uniform(0.6, 1.8), random.uniform(0.4, 1.2), random.uniform(0.3, 1.0)), jm)


def hazard_panel():
    g = G("Hazard_Panel")
    m = place() @ tr(0, 0, 3)
    box(g, "silver", (7.0, 0.2, 3.6), m, (0, 0, -1.8))
    for i in range(4):
        for j in range(2):
            box(g, "navy", (1.5, 0.25, 1.5), m, (-2.55 + i * 1.7, 0, -1.6 + j * 1.7))
    beam(g, "metal", m @ Vector((0, 0.2, 0)), m @ Vector((0, 1.6, 0)), 0.3)


def hazard_wrench():
    g = G("Hazard_Wrench")
    m = place() @ tr(0, 0, 3)
    box(g, "chrome", (0.7, 0.4, 4.6), m, (0, 0, -2.3))
    for side in (-1, 1):
        box(g, "chrome", (0.5, 0.42, 1.2), m @ tr(side * 0.6, 0, 2.4) @ rot("Y", side * -20), (0, 0, 0))
    box(g, "chrome", (1.6, 0.42, 0.6), m, (0, 0, 1.9))
    box(g, "red", (0.75, 0.45, 1.6), m, (0, 0, -2.3))


def hazard_meteor():
    g = G("Hazard_Meteor")
    m = place() @ tr(0, 0, 3)
    sphere(g, "rockdark", 2.4, m, rings=4, segs=7)
    for x, z in ((0.9, 0.8), (-1.0, -0.4), (0.3, -1.3)):
        sphere(g, "lava", 0.45, m @ tr(x, -2.0, z), rings=3, segs=6)
    for x, z in ((1.6, 1.2), (-1.4, 1.0)):
        sphere(g, "rock", 1.0, m @ tr(x, 0.2, z), rings=3, segs=6)


def hazard_comet():
    g = G("Hazard_Comet")
    m = place() @ tr(0, 0, 1.5)
    sphere(g, "ice", 1.6, m, rings=5, segs=8)
    cyl(g, "aurora2", 1.5, 6.5, 10, m, r_top=0, z0=0.6)
    cyl(g, "white", 0.9, 5.0, 8, m @ tr(0, -0.3, 0), r_top=0, z0=0.9)


def hazard_bossorb():
    g = G("Hazard_BossOrb")
    m = place() @ tr(0, 0, 2.5)
    sphere(g, "deepred", 1.6, m, rings=5, segs=9)
    for k in range(8):
        sm = m @ rot("Y", k * 45) @ rot("X", 30 if k % 2 else -30)
        cyl(g, "magenta", 0.4, 1.4, 6, sm, r_top=0, z0=1.4)


# ------------------------------------------------------------------------------------------
# Barrier bosses
# ------------------------------------------------------------------------------------------
def boss_fog_wall():
    g = G("Boss_1")
    m = place() @ tr(0, 0, 10)
    random.seed(1)
    spots = []
    for i in range(14):
        x = -22 + i * 3.4
        spots.append((x, random.uniform(-0.5, 1.5), random.uniform(-2.5, 2.5), random.uniform(3.5, 5.5)))
    puff_cluster(g, m, "concrete", spots)
    puff_cluster(g, m, "offwhite", [(x * 0.8, y - 1, z + 3, r * 0.8) for x, y, z, r in spots[::2]])
    eyes(g, m, 5, 2, 1.8, y=-4.8, angry=True)
    box(g, "pupil", (6, 0.4, 0.8), m @ tr(0, -5.2, -2.5))


def boss_cloud_whale():
    g = G("Boss_2")
    m = place() @ tr(0, 0, 10)
    for i, r in enumerate((6.5, 7.5, 7.2, 6.0, 4.6, 3.2, 2.2)):
        sphere(g, "white" if i % 2 == 0 else "offwhite", r, m @ tr(-9 + i * 4.2, 0, -i * 0.4), rings=6, segs=12)
    sphere(g, "skyblue", 5.5, m @ tr(-5, -1.6, -3.6), rings=5, segs=10)
    for side in (-1, 1):
        box(g, "skyblue", (2.5, 6, 0.8), m @ tr(18, side * 2.6, 0.4) @ rot("X", side * 30), (0, side * 2.2, 0))
        box(g, "skyblue", (4, 1, 6), m @ tr(-2, side * 6.6, -4.5) @ rot("X", side * 35), (0, 0, 0))
    eyes(g, m, 3, 1.8, 1.4, y=-6.8)
    for k in range(3):
        sphere(g, "white", 1.0 - k * 0.2, m @ tr(-6 + k * 0.8, 0, 7.5 + k * 1.8), rings=4, segs=6)


def boss_gale_ring():
    g = G("Boss_3")
    m = place() @ tr(0, 0, 18) @ rot("X", 90)
    annulus(g, ["skyblue", "white", "cyan"], 14, 18, -1.5, 1.5, 28, m)
    for k in range(6):
        bm = m @ rot("Z", k * 60 + 15)
        box(g, "white", (2.0, 9.0, 0.6), bm, (0, 9.5, -0.3))
    sphere(g, "white", 4.5, m, rings=6, segs=10)
    sphere(g, "pupil", 2.2, m @ tr(0, 0, 3.4), rings=5, segs=8)
    sphere(g, "eye", 0.8, m @ tr(0.6, 0.6, 5.3), rings=3, segs=6)


def boss_thunderhead():
    g = G("Boss_4")
    m = place() @ tr(0, 0, 14)
    random.seed(4)
    spots = [(random.uniform(-14, 14), random.uniform(-1, 3), random.uniform(-3, 5), random.uniform(4.5, 7.5)) for _ in range(12)]
    puff_cluster(g, m, "stormdark", spots)
    puff_cluster(g, m, "storm", [(x, y - 1.5, z - 2, r * 0.7) for x, y, z, r in spots[::3]])
    eyes(g, m, 4.5, 2, 1.9, y=-6.4, angry=True)
    box(g, "eye", (7, 0.5, 1.2), m @ tr(0, -7.0, -3))
    for x in (-10, -3, 5, 11):
        pts = [(x, -2), (x + 2, -6), (x - 0.5, -7.5), (x + 1.5, -12)]
        for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
            beam(g, "yellow", m @ Vector((x0, -2, z0)), m @ Vector((x1, -2, z1)), 0.9)


def boss_aurora_serpent():
    g = G("Boss_5")
    m = place() @ tr(0, 0, 12)
    prev = None
    for k in range(14):
        x = -20 + k * 2.9
        z = 6 * math.sin(k * 0.65)
        r = 3.4 - abs(k - 9) * 0.12
        sphere(g, "aurora" if k % 2 else "aurora2", r, m @ tr(x, 0, z), rings=5, segs=9)
        fm = m @ tr(x, 0, z + r * 0.8)
        cyl(g, "white", 0.6, 2.2, 5, fm, r_top=0)
        prev = (x, z)
    hx, hz = prev
    head = m @ tr(hx + 3.5, 0, hz + 1.5)
    box(g, "aurora2", (7, 5, 4.5), head)
    box(g, "aurora", (4, 4.6, 1.2), head, (3.5, 0, 0))
    eyes(g, head, 1.4, 3.2, 1.0, y=-2.4, angry=True)
    for side in (-1, 1):
        cyl(g, "eye", 0.6, 3.5, 6, head @ tr(-1.5, side * 1.5, 4.2) @ rot("Y", -40), r_top=0)


def boss_satellite_swarm():
    g = G("Boss_6")
    m = place() @ tr(0, 0, 16)
    sphere(g, "darkmetal", 6, m, rings=6, segs=12)
    sphere(g, "deepred", 2.6, m @ tr(0, -4.6, 0.5), rings=5, segs=10)
    sphere(g, "eye", 1.0, m @ tr(0.4, -6.6, 1.0), rings=3, segs=6)
    for k in range(8):
        a = k * math.pi / 4
        sm = m @ tr(14 * math.cos(a), 0, 11 * math.sin(a)) @ rot("Y", k * 25)
        box(g, "gold", (2.6, 2.6, 2.6), sm, (0, 0, -1.3))
        for side in (-1, 1):
            box(g, "navy", (3.6, 0.2, 2.0), sm, (side * 3.4, 0, -1.0))
        beam(g, "metal", m @ Vector((0, 0, 0)), sm @ Vector((0, 0, 0)), 0.3)


def boss_junk_titan():
    g = G("Boss_7")
    m = place() @ tr(0, 0, 2)
    random.seed(7)

    def junk_block(cx, cz, w, h, d=4.0):
        for _ in range(4):
            jm = m @ tr(cx + random.uniform(-w / 4, w / 4), random.uniform(-0.6, 0.6), cz + random.uniform(-h / 4, h / 4)) @ rot("Z", random.uniform(-15, 15))
            box(g, random.choice(["metal", "darkmetal", "rust", "silver"]), (w * 0.6, d, h * 0.6), jm)

    junk_block(0, 18, 14, 14)
    junk_block(-4, 6, 5, 12)
    junk_block(4, 6, 5, 12)
    head = m @ tr(0, 0, 28)
    box(g, "darkmetal", (8, 6, 6), head)
    box(g, "deepred", (6.5, 0.4, 1.4), head @ tr(0, -3.05, 3.4))
    for side in (-1, 1):
        arm = m @ tr(side * 11, 0, 22) @ rot("Y", side * 20)
        box(g, "rust", (3, 3, 12), arm, (0, 0, -12))
        box(g, "metal", (4.5, 4, 4), arm, (0, 0, -15.5))
        beam(g, "chrome", head @ Vector((side * 3, 0, 5)), head @ Vector((side * 5, 0, 9)), 0.4)


def boss_meteor_king():
    g = G("Boss_8")
    m = place() @ tr(0, 0, 16)
    sphere(g, "rockdark", 12, m, rings=7, segs=12)
    random.seed(8)
    for _ in range(10):
        a = random.uniform(0, 2 * math.pi)
        z = random.uniform(-8, 8)
        r = math.sqrt(max(144 - z * z, 1)) * 0.95
        sphere(g, "rock", random.uniform(2, 3.5), m @ tr(r * math.cos(a), r * math.sin(a), z), rings=3, segs=6)
    for x, z in ((-6, -4), (5, -6), (8, 3), (-8, 4)):
        beam(g, "lava", m @ Vector((x, -11, z)), m @ Vector((x * 0.6, -11.6, z + 3)), 0.7)
    eyes(g, m, 4, 2.5, 2.0, y=-10.2, angry=True)
    box(g, "lava", (8, 0.5, 1.4), m @ tr(0, -11.4, -4.5))
    crown = m @ tr(0, 0, 11)
    cyl(g, "gold", 6.5, 3, 12, crown, r_top=7)
    for k in range(6):
        cm = crown @ rot("Z", k * 60)
        cyl(g, "gold", 1.2, 4, 4, cm @ tr(6.2, 0, 3), r_top=0)
        sphere(g, "deepred" if k % 2 else "neoncyan", 0.8, cm @ tr(6.6, 0, 1.5), rings=3, segs=6)


# ------------------------------------------------------------------------------------------
# Decoration
# ------------------------------------------------------------------------------------------
def deco_cloud():
    g = G("Deco_Cloud")
    m = place() @ tr(0, 0, 4)
    puff_cluster(g, m, "white", [(0, 0, 0, 4), (4.5, 0.3, -0.8, 3.2), (-4.4, 0.2, -0.6, 3.4), (2, 0, 2.4, 3), (-1.6, 0.4, 2.2, 2.8)])


def deco_parachute():
    g = G("Deco_Parachute")
    m = place()
    canopy = m @ tr(0, 0, 8)
    stripes = ["red", "white", "orange", "white"]
    cyl(g, "red", 5.5, 1.6, 16, canopy, r_top=4.2, side_colors=stripes, caps=False)
    cyl(g, "red", 4.2, 1.4, 16, canopy, r_top=2.0, z0=1.6, side_colors=stripes, caps=False)
    cyl(g, "red", 2.0, 0.8, 16, canopy, r_top=0, z0=3.0, side_colors=stripes)
    # inside of the canopy so it is not see-through from below
    cyl(g, "white", 5.4, 0.1, 16, canopy, z0=0.05)
    for k in range(8):
        a = k * math.pi / 4
        beam(g, "white", m @ Vector((0, 0, 0)), canopy @ Vector((5.3 * math.cos(a), 5.3 * math.sin(a), 0)), 0.1)


def markers():
    # Used by SetupFlightAssets to fix rotation and scale after import. Deleted afterwards.
    for name, (x, z) in (("FlightMarker_Origin", (0, 0)), ("FlightMarker_X100", (100, 0)), ("FlightMarker_Z100", (0, 100))):
        box(G(name), "red", (1, 1, 1), L.T(x, z, -50.5))


BUILDERS = [
    rocket_1, rocket_2, rocket_3, rocket_4, rocket_5, deco_cloud, deco_parachute, pickup_ring,
    pickup_fuel, pickup_golden, pickup_coin, pickup_dust, hazard_bird, hazard_balloon, hazard_kite, hazard_cloud,
    hazard_jet, hazard_gust, hazard_lightning, hazard_hail, hazard_wisp, hazard_probe, hazard_flare, hazard_satellite,
    hazard_junk, hazard_panel, hazard_wrench, hazard_meteor, hazard_comet, hazard_bossorb,
]
BOSSES = [boss_fog_wall, boss_cloud_whale, boss_gale_ring, boss_thunderhead, boss_aurora_serpent, boss_satellite_swarm, boss_junk_titan, boss_meteor_king]


SHEETS = {
    "flight_rockets": ["Rocket_1", "Rocket_2", "Rocket_3", "Rocket_4", "Rocket_5", "Deco_Parachute"],
    "flight_pickups": ["Pickup_Fuel", "Pickup_Golden", "Pickup_Coin", "Pickup_Ring", "Pickup_Dust", "Deco_Cloud"],
    "flight_hazards_1": ["Hazard_Bird", "Hazard_Balloon", "Hazard_Kite", "Hazard_Cloud", "Hazard_Jet", "Hazard_Gust", "Hazard_Lightning", "Hazard_Hail"],
    "flight_hazards_2": ["Hazard_Wisp", "Hazard_Probe", "Hazard_Flare", "Hazard_Satellite", "Hazard_Junk", "Hazard_Panel", "Hazard_Wrench", "Hazard_Meteor", "Hazard_Comet", "Hazard_BossOrb"],
    "flight_bosses_1": ["Boss_1", "Boss_2", "Boss_3", "Boss_4"],
    "flight_bosses_2": ["Boss_5", "Boss_6", "Boss_7", "Boss_8"],
}


def render_previews(out_dir):
    """Lines each sheet's models up side by side, front on, and renders it (after the export)."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 20
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 520
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("Sky")
    world.node_tree.nodes.get("Background").inputs["Color"].default_value = (0.35, 0.6, 1.0, 1)
    world.node_tree.nodes.get("Background").inputs["Strength"].default_value = 0.8
    scene.world = world
    sun_data = bpy.data.lights.new("Sun", "SUN")
    sun_data.energy = 3.5
    sun = bpy.data.objects.new("Sun", sun_data)
    sun.rotation_euler = (math.radians(50), math.radians(-20), math.radians(-25))
    scene.collection.objects.link(sun)
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.type = "ORTHO"
    cam_data.clip_end = 5000
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    objects = {ob.name: ob for ob in bpy.data.objects if ob.type == "MESH"}
    for sheet, names in SHEETS.items():
        for ob in objects.values():
            ob.hide_render = ob.name not in names
        x = 0.0
        top = 0.0
        for name in names:
            ob = objects[name]
            corners = [Vector(c) for c in ob.bound_box]
            lo = Vector((min(c.x for c in corners), min(c.y for c in corners), min(c.z for c in corners)))
            hi = Vector((max(c.x for c in corners), max(c.y for c in corners), max(c.z for c in corners)))
            width = hi.x - lo.x
            ob.location = Vector((x - lo.x, -(lo.y + hi.y) / 2, -lo.z))
            x += width + max(2.0, width * 0.25)
            top = max(top, hi.z - lo.z)
        cam_data.ortho_scale = max(x, top * 1280 / 520) * 1.05
        cam.location = Vector((x / 2, -400, top / 2))
        cam.rotation_euler = (math.radians(90), 0, 0)
        scene.render.filepath = os.path.join(out_dir, sheet + ".png")
        bpy.ops.render.render(write_still=True)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    out_dir = os.path.abspath(argv[0] if argv else "out")
    os.makedirs(out_dir, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)

    for build in BUILDERS:
        build()
    # Bosses on their own rows so the preview is readable.
    slot[0] = 32
    for build in BOSSES:
        build()
    markers()

    img = L.palette_image()
    mat = L.make_material(img)
    report = L.make_objects(mat)
    total = 0
    for name, tris in sorted(report, key=lambda r: -r[1]):
        total += tris
        flag = "  <-- over 10k" if tris > 10000 else ""
        print(f"{name:24s} {tris:7d}{flag}")
    print(f"{len(report)} meshes, {total} triangles")

    glb = os.path.join(out_dir, "FlightAssets.glb")
    bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", export_yup=True, export_apply=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out_dir, "FlightAssets.blend"))
    print("exported", glb)
    if "--render" in argv:
        render_previews(out_dir)


if __name__ == "__main__":
    main()
