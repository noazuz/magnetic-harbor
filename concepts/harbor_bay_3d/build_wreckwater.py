"""Build the Wreckwater scenery with the Brasswater mesh tools (NumPy + Pillow).

Run python concepts/harbor_bay_3d/build_wreckwater.py from the project root.
Units match Brasswater: ten pixels per unit, gameplay on z=0, sea at y=0.
"""
import math
import re
from pathlib import Path

import numpy as np

import build_bay as bay
from build_bay import Part, R, V, blend, ink

ROOT = Path(__file__).resolve().parents[2]
PROFILE = (ROOT / "balance/wreckwater.tres").read_text(encoding="utf-8")
R.seed(346)


def points(name, dimensions=2):
    data = re.search(rf'"?{name}"? = PackedVector{dimensions}Array\(([^)]+)\)', PROFILE)
    return np.fromstring(data[1], sep=",").reshape(-1, dimensions)


LEFT = points("left_cliff")
RIGHT = points("right_cliff")
BED = points("профіль_дна")
SITES = points("decor_footprints", 4)
WIDTH = BED[-1, 0]
STONE = ink("567981")
LIME = ink("a1b6a7")
SLATE = ink("34495c")
OAK = ink("927457")
TRIM = ink("d0af73")
BLACK = ink("1e303c")
ROPE = ink("afa073")


def world(x, y, z=0):
    return V(x * .1, (92 - y) * .1, z)


def bottom(x):
    return np.interp(x, BED[:, 0], BED[:, 1])


def on_shelf(x, expected):
    """Find the supporting slope of the ledge nearest the foot of a prop."""
    heights = [bottom(x)]
    cliff = LEFT if x < WIDTH / 2 else RIGHT
    for (a, b), (c, d) in zip(cliff, cliff[1:]):
        if (c - a) * (WIDTH / 2 - x) > 0 and min(a, c) <= x <= max(a, c):
            heights.append(b + (x - a) * (d - b) / (c - a))
    return min(heights, key=lambda h: abs(h - expected))


def band(part, edge, offset, color):
    for i in range(1, len(edge)):
        pts = [edge[i], edge[i-1], offset[i-1], offset[i]]
        uv = [((v[0] + v[2]) * .17, (v[1] - v[2] * .4) * .21) for v in pts]
        part.quad("rock", pts, color * R.uniform(.95, 1.05), uv)


def shard(part, center, size, color):
    # Angular fragments for talus and distant basalt. Flat splits catch the
    # light individually, with one continuous grain across neighbouring faces.
    ring = []
    for i in range(7):
        angle = math.tau * i / 7
        ring.append(center + size * V(math.cos(angle), R.uniform(-.4, .4), -math.sin(angle)))
    for sign in (-1, 1):
        tip = center + size * V(R.uniform(-.35, .35), sign, R.uniform(-.38, .38))
        for i in range(7):
            pts = [ring[i], ring[(i + sign) % 7], tip]
            uv = [((v[0] + v[2]) * .24, (v[1] + v[2] * .3) * .24) for v in pts]
            part.tri("rock", pts, [color * R.uniform(.92, 1.12)]*3, uv)


def cutaway(name, knots, inward):
    # Keep every corner of the collision polyline. Chipped bevels and the
    # darker split face lie on its solid side. The shelf goes back into mist.
    edge = []
    for a, b in zip(knots, knots[1:]):
        count = math.ceil(np.linalg.norm(b - a) / 14)
        edge.extend(world(*p) for p in np.linspace(a, b, count, endpoint=False))
    edge.append(world(*knots[-1]))
    edge = np.array(edge)
    for start in range(0, len(edge) - 1, 65):
        p = Part(f"{name}_{start}")
        front = edge[start:start+66]
        last = front
        for depth, tint in [(.28, LIME), (.75, STONE), (1.7, SLATE * 1.14), (3, SLATE),
                            (5, SLATE * 1.12), (7, SLATE), (10, SLATE * 1.09),
                            (14, SLATE), (20, SLATE * 1.1), (30, SLATE), (46, SLATE), (63, SLATE)]:
            row = []
            for q in front:
                # Same displacement on both sides of a chunk boundary.
                noise = math.sin(q[0] * 2.7 + q[1] * 4.8 + depth * 7.2)
                u = q + inward * (depth + min(depth * .17, .44) * noise)
                u[2] = min(depth, 1) * (.57 + .22 * noise)
                row.append(u)
            band(p, last, row, tint)
            last = row
        last = front
        for depth in (.5, 1.3, 2.5, 4.6, 7.2, 11, 16, 24, 36):
            row = []
            for q in front:
                fault = math.sin(q[0] * .7 + q[1] * .51 + depth) + .45 * math.sin(q[1] * 2.1 + q[0] * 3.3)
                row.append(q + V(0, 0, -depth) - inward * depth * (.36 + fault * .085))
            band(p, row, last, blend(ink("789b8b"), ink("354b5b"), depth / 9))
            last = row
        for a, b in zip(front, front[1:]):
            if (a[0] < .01 and b[0] < .01) or min(a[0], b[0]) >= WIDTH * .1 - .01:
                continue
            for distance in (R.uniform(.32, .8), R.uniform(1, 4), R.uniform(4.5, 11), R.uniform(12, 29)):
                q = blend(a, b, R.random()) + inward * distance
                q[2] = .66
                size = min(distance * .65, R.uniform(.25, 1.44))
                shard(p, q, V(size, size * R.uniform(.29, .76), size * .55),
                      blend(SLATE, STONE, R.random()) * R.uniform(.69, 1.13))
            if b[0] > a[0] and R.random() < .62:
                depth = R.uniform(1.4, 6.8)
                q = (a + b)*.5 + V(0, 0, -depth) - inward * depth * .36
                size = R.uniform(.3, 1.35)
                shard(p, q, V(size, size*.6, size*.8), blend(STONE, SLATE, R.random()))


def stratigraphy():
    # Distant overlapping shelves and eroded stone stacks, in three planes.
    # Each pillar widens towards a footing in the next bank below.
    for layer, z in enumerate((-24, -42, -63)):
        for section in range(5):
            p = Part(f"Basalt_{layer}_{section}")
            for side in (-1, 1):
                for i in range(9):
                    x = 70.4 + side * (i * 7 + R.uniform(9, 22) - layer * 6)
                    y = -section * 46 - R.uniform(19, 43) + i * 1.4
                    width = R.uniform(5, 11)
                    origin = V(x, y, z - R.uniform(0, 8))
                    color = blend(ink("233f54"), STONE, R.random() * .58)
                    skew = R.uniform(-.14, .14)
                    ring = None
                    for h, radius in [(0, .14), (-1.4, .46), (-6.5, .77), (-15, .91),
                                      (-23, 1.2), (-37, 1.6), (-72, 2.6)]:
                        row = []
                        for k in range(9):
                            theta = math.tau * k/9
                            r = width * radius * R.uniform(.75, 1.1)
                            row.append(origin + V(math.cos(theta)*r + h*skew,
                                                  h + R.uniform(-radius, radius), math.sin(theta)*r*.53))
                        row.append(row[0])
                        if ring:
                            band(p, row, ring, color * (1.24 if h > -3 else 1))
                        ring = row
                    p.rock(origin - V(0, .42, 0), (width*.28, 1, width*.24), color)


def kelp(p, root, size):
    for i in range(7):
        angle = i * 2.4
        s = size * R.uniform(.56, 1.06)
        direction = V(math.cos(angle), 0, math.sin(angle))
        green = blend(ink("32746b"), ink("94af6e"), R.random())
        prev = None
        for j in range(7):
            t = j / 6
            v = root + V(.057 * math.sin(i + 8*t), t, 0) * s + direction * s * (.37*t + .13*t*t)
            width = s * (.012 + .057 * math.sin(t * math.pi))
            pair = (v - direction * width, v + direction * width)
            if prev:
                p.quad("leaf", [*prev, pair[1], pair[0]], green * (.55 + .53*t),
                       [(0, t-1/6), (1, t-1/6), (1, t), (0, t)])
            prev = pair


def coral(p, root, size):
    color = R.choice([ink("c07d69"), ink("dfac79"), ink("a99ac1"), ink("70b0ac")])
    for i in range(5):
        fan = (i - 2) * .22
        elbow = root + V(fan * .73, .26, R.uniform(-.14, .14)) * size
        tip = root + V(fan, R.uniform(.6, 1) - abs(fan) * .42, .08) * size
        p.tube([root, elbow, tip], np.array([.055, .039, .016]) * size, 5, color, "rock")
        for k in (-1, 1):
            branch = blend(elbow, tip, R.random() * .6)
            end = branch + V(.13*k, .22, .1*k) * size
            p.tube([branch, end], [.032 * size, .011 * size], 5, color * 1.17, "rock")


def gardens():
    # These are the existing exclusion envelopes, including the sparsely
    # planted lower walls. Find each root on the profile, not the rectangle.
    for index, (x, y, w, h) in enumerate(SITES):
        if index < 9 or w > 28 or h < 6:
            continue
        x += w * .5
        y = on_shelf(x, y + h)
        if abs(y - (SITES[index, 1] + h)) > h:
            y = SITES[index, 1] + h * .7
            cliff = LEFT if x < WIDTH / 2 else RIGHT
            x = np.interp(y, cliff[:, 1], cliff[:, 0])
        root = world(x, y, .08)
        p = bay.PARTS.get("Reef") or Part("Reef")
        p.rock(root, (.46, .25, .36), STONE)
        if index % 3 == 0:
            coral(p, root, h * .09)
        else:
            kelp(bay.PARTS.get("Seaweed") or Part("Seaweed"), root, h * .085)


def masonry(center, base, radius, rise, name):
    p = Part(name)
    origin = world(center, base, -.25)
    for side in (-1, 1):
        x = center + side * radius * 10
        foot = on_shelf(x, base)
        height = rise + (foot - base) * .1 + .34
        courses = max(2, round(height / .46))
        for j in range(courses):
            v = origin + V(side * radius, rise - (j + .5) * height / courses, 0)
            p.box(v, (R.uniform(.73, 1.02), height / courses * .97, 1.12),
                  blend(STONE, LIME, R.random()), "brick")
        p.box(origin + V(radius * side, rise, 0), (1.24, .33, 1.4), LIME, "brick")
    for j in range(13):
        t = math.pi * (j + .5) / 13
        a, b = math.cos(t), math.sin(t)
        v = origin + V(a * radius, rise + b * radius, 0)
        axes = np.array([V(b, -a, 0), V(a, b, 0), V(0, 0, 1)])
        p.box(v, (radius * .262, 1.16 if j == 6 else .85, 1.22),
              blend(STONE, LIME, R.uniform(.2, 1)), "brick", axes, taper=1.19)


def relics():
    masonry(1233, 887, 2.52, 1.79, "Gallery")
    masonry(1235, 583, 1.12, 1.49, "Doorway")
    p = Part("Remnants")
    for x, y, w, h in SITES[9:]:
        if w < 40 or x in (338, 474, 70, 1185, 167):
            continue
        for j in range(int(w // 9)):
            px = x + 6 + j * 9
            floor = on_shelf(px, y+h)
            for k in range(R.randint(1, 4)):
                q = world(px, floor - k * 4, -.13)
                p.box(q, (.87, .46, .94), blend(STONE, LIME, R.random()), "brick")
        if h >= 40:
            q = world(x + w*.34, on_shelf(x + w*.34, y+h), -.05)
            p.lathe(q, [(.65, -.3), (.65, .42), (.4, .49), (.37, h*.075),
                        (.54, h*.078), (.54, h*.09)], 9, LIME, "rock", False)
    for x, y in [(88, 972), (122, 988), (159, 1000), (296, 445)]:
        a = world(x, on_shelf(x, y) + 3, 0)
        p.beam(a, a + V(.14, 1.55, 0), .33, .32, OAK)
        p.beam(a + V(-1.12, 1.7, 0), a + V(1.06, .6, 0), .19, .24, OAK)
    for x, s in [(191, 1.15), (214, .66), (283, .75), (303, .45)]:
        q = world(x, on_shelf(x, 1025), .05)
        p.lathe(q, [(s*r, s*v) for r, v in [(.46, -.22), (.77, .62), (.8, 1.4),
                (.36, 1.9), (.35, 2.19), (.48, 2.22), (.48, 2.34), (.24, 2.34), (.24, 2)]],
                10, ink("bd8467"), "ground")
        for sign in (-1, 1):
            p.tube([q+V(sign*r, v, 0)*s for r, v in [(.32, 2), (.82, 1.97), (.98, 1.6), (.74, 1.3)]],
                   [.08]*4, 6, TRIM)
    dinghy = Part("Dinghy")
    pivot = world(395, 486, -1.18)
    bay.hull(dinghy, pivot, 9.2, -.15, .38, OAK, TRIM, holes={(4, 6, 1), (3, 6, 1), (4, 5, 1)})
    roll = np.array([[.95, .312, 0], [-.312, .95, 0], [0, 0, 1]])
    for vertices, normals, _, _ in dinghy.f.values():
        vertices[:] = (np.array(vertices) - pivot) @ roll.T + pivot
        normals[:] = np.array(normals) @ roll.T
    for x in (487, 507):
        bay.crate(dinghy, world(x, on_shelf(x, 520)-4, -.48), 1.62, R.uniform(-.25, .25))


def cord(part, a, b, sag, radius=.052):
    points = [blend(a, b, t) - V(0, sag * 4*t*(1-t), 0) for t in np.linspace(0, 1, 11)]
    part.tube(points, [radius]*11, 5, ROPE, "ground")


def sail(part, a, b, length):
    # A billowing, torn panel with a scalloped foot and two missing patches.
    def point(u, v):
        hang = .4 + .55 * math.sin(u * math.pi) + .08 * math.sin(41*u)
        belly = math.sin(v * math.pi) * math.sin(u * math.pi)
        return blend(a, b, u) + V(.68*v, -length*v*hang, 1.54*belly + .24*math.sin(28*u)*v)
    for i in range(18):
        for j in range(7):
            if (i in (5, 6, 7) and j in (3, 4)) or (i in (11, 15) and j > 3):
                continue
            uv = [(k/18, m/7) for k, m in [(i, j), (i+1, j), (i+1, j+1), (i, j+1)]]
            part.quad("ground", [point(*pair) for pair in uv],
                      ink("adb5a2") * (.82 if i % 4 == 0 else 1), uv)
        if i in (1, 4, 9, 13, 17):
            foot = point(i/18, 1)
            part.beam(foot, foot + V(-.35, -R.uniform(.5, 2), .18), .05, .16, LIME)


def ship():
    p = Part("Galleon")
    # The near planks come right up to the play plane. Their far twins
    # converge at the stem. The keel is buried in the actual sand profile.
    def frame(u, v, side=1):
        x = 340 + u*682 + (1-v) * (35 - 88*u)
        top = 1966 - 128 * (1-u)**2.6 - 89 * u**8 + 9*math.sin(u*5)
        y = (bottom(x)+12)*(1-v) + top*v
        breadth = max(0, math.sin(math.pi*u))**.53
        z = -3.6 + side * (3.7*breadth*(1-(1-v)**3) + .22*(1-u))
        return world(x, y, z)

    for side in (1, -1):
        for row in range(12):
            for col in range(38):
                if side == 1 and ((row in (5, 6) and col % 5 == 3) or
                                  (11 <= col <= 14 and 4 <= row < 10) or
                                  (col in (15, 16, 24) and row in (3, 4, 7))):
                    continue
                u, w = col / 38, (col+1) / 38
                v, t = row/12, (row+1)/12
                a, b, c, d = [frame(x, y, side) for x, y in ((u, v), (w, v), (w, t), (u, t))]
                color = blend(ink("453e39"), OAK, R.uniform(.35, 1.22))
                p.quad("wood", [a, b, c, d], color, [(0, 0), (.65, 0), (.65, .24), (0, .24)])
                if side == 1:
                    p.beam(d, c, .1, .077, BLACK)
                    if row == 7 and col % 5 == 3:
                        p.box((a+b)*.5 - V(0, .75, .32), (1.52, 1.6, .44), BLACK)
                        p.beam(a, b, .16, .15, TRIM)
        for h in (.32, .78, 1):
            rail = [frame(u, h, side) for u in np.linspace(0, 1, 39)]
            p.tube(rail, [.16 if h < 1 else .23]*39, 6, TRIM if h != .32 else OAK)
    for index in range(32):
        u = (index + .5)/32
        a, b = frame(u, 1), frame(u, 1, -1)
        if index % 8 != 5:
            p.beam(a, b, 2.06, .25, OAK)
        if index in (10, 12, 13, 19, 23):
            continue
        p.beam(frame(u, .2) - V(0, 0, .3), a + V(0, R.uniform(.3, 1.5), -.16), .36, .31, OAK)
        if index < 8 or index >= 22:
            p.beam(a + V(0, 1.04, 0), frame(min(1, u+1/32), 1) + V(0, 1.04, 0), .19, .16, TRIM)
    # Stern gallery with crossbars, arches and raised mouldings.
    for i in range(4):
        q = world(360 + i*20, 1858 + i*5, .18)
        p.box(q, (2.05, 4.8, 1.28), OAK)
        p.box(q + V(0, .33, .68), (1.54, 2.6, .12), BLACK)
        for dx in (-.8, 0, .8):
            p.box(q + V(dx, .33, .79), (.12, 2.7, .13), TRIM)
        for dy in (-1, .45, 1.65, 2.45):
            p.box(q + V(0, dy, .83), (2.11, .16, .24), TRIM)
        p.box(q - V(0, 2.43, 0), (2.09, .43, 2.18), OAK)
    for y in (1830, 1882):
        p.beam(world(346, y, 1.16), world(436, y+22, 1.16), .64, .47, TRIM)
    p.beam(world(346, 1830, -.85), world(436, 1852, -.85), 4.67, .39, SLATE)
    stem = frame(1, 1)
    scroll = [stem + V(math.cos(k)*r-.3, math.sin(k)*r+.7, .12)
              for k, r in zip(np.linspace(-1.55, 5, 19), np.linspace(1.18, .15, 19))]
    p.tube(scroll, [.24]*19, 7, TRIM)
    for i in range(75):
        u = R.uniform(.1, .94)
        q = frame(u, R.uniform(.1, .39))
        shard(p, q, V(.28, .23, .32), blend(STONE, LIME, R.random()))

    rig = Part("BrokenRigging")
    foot = frame(.44, 1) - V(0, 1.8, 1.55)
    tip = world(753, 1682, -1.9)
    rig.tube([foot, tip], [.69, .34], 11, OAK)
    for i in range(4):
        q = tip + V((i-2)*.16, -.5, 0)
        rig.beam(q, q + V(.47, R.uniform(.81, 2.1), 0), .13, .14, TRIM)
    for k in (.17, .41, .64, .87):
        for j in range(3):
            a = k + j * .007
            r = .78 - .32*k
            rig.tube([blend(foot, tip, a), blend(foot, tip, a+.005)], [r, r], 10, ROPE)
    hub = blend(foot, tip, .715) + V(0, 0, .7)
    left, right = hub + V(-10.9, 3.1, 0), hub + V(11.3, -3.8, 0)
    rig.tube([left, hub, right], [.15, .34, .13], 8, OAK)
    for end, u in ((left, .22), (right, .79)):
        cord(rig, tip - V(.64, 1.55, 0), end, 1.04)
        cord(rig, end, frame(u, 1), 2.1)
    for u in (.17, .28, .35, .6):
        cord(rig, hub, frame(u, 1), 1.8)
    sail(rig, blend(left, hub, .14), blend(left, hub, .91), 6.1)
    sail(rig, blend(hub, right, .1), blend(hub, right, .86), 6.95)


def horizon():
    # A single distant pine ridge. At z=-195 the camera projects it 4:1.
    p = Part("Headland")
    def ridge(x):
        return max(0, 5.2 + 2.5*math.sin(x*.054) + 1.25*math.sin(.139*x) + .9*math.cos(x*.27)) * max(0, 1 - ((x-70)/116)**4)
    for x in range(-46, 187, 5):
        h = ridge(x)
        p.rock((x, -.7, -198), (8, h+1.3, 7), ink("586865"), rough=.1)
        p.rock((x, -.31, -190), (7, .46*h+.9, 5), ink("867867"))
        for i in range(4):
            px = x + i * 1.28
            s = R.uniform(.45, 1.1) * min(1, h/2)
            if s > .18:
                p.lathe((px, ridge(px)*.74-.4, -194), [(1.2*s, 0), (.035, 3.56*s)], 5,
                        ink("334b4a"), "ground", False)
    x = 112
    q = V(x, ridge(x)*.65, -187)
    p.rock(q - V(0, 2, 0), (7, 2.6, 5), SLATE)
    tower = Part("Lighthouse")
    tower.lathe(q, [(1.5, 0), (1.31, 2), (1.18, 3.7), (1.02, 5.7), (.91, 7.4)],
                12, LIME, "brick", stripes=[ink("e7dfbe"), ink("bc4936")]*2)
    tower.lathe(q, [(1.46, 7.35), (1.46, 7.8)], 12, BLACK, "metal")
    tower.lathe(q, [(.81, 7.8), (.81, 9.4)], 10, ink("fff3ad"), "glow")
    tower.lathe(q, [(1.34, 9.4), (.14, 10.6), (.06, 11.56)], 12, BLACK, "metal")
    for sign in (-1, 1):
        tower.box(q + V(sign*.79, 8.6, .14), (.14, 1.67, .18), BLACK)
    # The moving near sheet joins this sea behind the crests.
    sea = Part("WaterSurface")
    sea.quad("water", [V(-1300, 0, 0), V(1450, 0, 0), V(1450, 0, -1200), V(-1300, 0, -1200)],
             ink("498e98"), [(0, 0), (1, 0), (1, 1), (0, 1)])


if __name__ == "__main__":
    cutaway("West", LEFT[2:-1], V(-1, 0, 0))
    cutaway("East", RIGHT[3:-1][::-1], V(1, 0, 0))
    cutaway("Bed", BED, V(0, -1, 0))
    stratigraphy()
    gardens()
    relics()
    ship()
    horizon()
    bay.OUT = ROOT / "art/models/wreckwater.glb"
    bay.write("Wreckwater", shared_tiles="brasswater_bay")
