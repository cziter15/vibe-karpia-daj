#!/usr/bin/env python3
"""Builds models/human/*.glb and textures/humans/* from the CC0 MakeHuman base mesh.

git clone --depth 1 https://github.com/makehumancommunity/makehuman mh
pip install numpy pillow scipy
python tools/make_humans.py mh
"""
import json, struct, sys
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter

ROOT = Path(__file__).resolve().parent.parent
MH = Path(sys.argv[1]) / "makehuman/data"
SIZE = 1024

BONES = [("hips", None), ("spine", "hips"), ("chest", "spine"), ("neck", "chest"), ("head", "neck")]
for s in "LR":
    BONES += [("clavicle_" + s, "chest"), ("upperarm_" + s, "clavicle_" + s), ("forearm_" + s, "upperarm_" + s),
              ("hand_" + s, "forearm_" + s), ("thigh_" + s, "hips"), ("shin_" + s, "thigh_" + s), ("foot_" + s, "shin_" + s)]
NAMES = [b[0] for b in BONES]
ID = {n: i for i, n in enumerate(NAMES)}
PARENT = [ID.get(p, -1) for _, p in BONES]

# face: quadrant of textures/faces.webp. Colours are sRGB.
CAST = {
    "Player":  dict(sex="male", age=.45, weight=.8, height=1.78, face=1, coat=(34, 82, 58), hat=(150, 33, 40), pompom=(160, 38, 46), trim=(150, 33, 40), satchel=True, hair=(96, 78, 62)),
    "Wife":    dict(sex="female", age=.8, weight=.85, height=1.64, face=0, coat=(160, 34, 40), hat=(150, 33, 40), pompom=(165, 40, 46), scarf=(198, 158, 38), hair=(172, 170, 168)),
    "Person0": dict(sex="male", age=.55, weight=.75, height=1.76, face=3, coat=(84, 42, 92), hat=(40, 40, 44), hair=(110, 104, 98)),
    "Person1": dict(sex="female", age=.2, weight=.5, height=1.68, face=2, coat=(172, 74, 40), hat=(40, 40, 44), hair=(52, 36, 28)),
    "Person2": dict(sex="male", age=.25, weight=.35, height=1.80, face=1, coat=(38, 84, 140), hat=(112, 70, 68), pompom=(40, 76, 128), hair=(40, 28, 22)),
    "Person3": dict(sex="female", age=.9, weight=.7, height=1.62, face=0, coat=(34, 116, 70), hat=(40, 40, 44), hair=(160, 158, 156)),
    "Rival0":  dict(sex="female", age=.35, weight=.85, height=1.70, face=2, coat=(152, 42, 108), hat=(112, 70, 68), pompom=(130, 38, 96), hair=(38, 24, 18)),
    "Rival1":  dict(sex="male", age=.6, weight=.6, height=1.82, face=3, coat=(150, 60, 34), hat=(36, 44, 68), backpack=(36, 46, 70), hair=(100, 94, 88)),
}
# Portrait landmarks: centre x, eye distance, eye y, nose y, mouth y, chin y.
# Measured on a 1092 px preview of the 1254 px atlas, hence the factor.
PORTRAITS = [[round(k * 1254 / 1092) for k in row] for row in (
    (287, 213, 198, 335, 408, 505), (826, 219, 192, 335, 412, 515),
    (284, 228, 745, 900, 978, 1070), (829, 222, 715, 860, 932, 1045))]


def load_obj():
    v, vt, faces, group = [], [], {}, None
    for line in open(MH / "3dobjs/base.obj"):
        p = line.split()
        if not p: continue
        if p[0] == "v": v.append([float(x) for x in p[1:4]])
        elif p[0] == "vt": vt.append([float(x) for x in p[1:3]])
        elif p[0] == "g": group = p[1]
        elif p[0] == "f":
            faces.setdefault(group, []).append([tuple(int(x) - 1 for x in c.split("/")[:2]) for c in p[1:]])
    return np.array(v), np.array(vt), faces

V0, VT, FACES = load_obj()
SKEL = json.load(open(MH / "rigs/default.mhskel"))
WEIGHTS = json.load(open(MH / "rigs/default_weights.mhw"))["weights"]


def target(verts, name, amount):
    if amount <= 0: return
    for line in open(MH / "targets/macrodetails" / (name + ".target")):
        p = line.split()
        if p and p[0] != "#": verts[int(p[0])] += amount * np.array([float(x) for x in p[1:4]])


def morph(c):
    v = V0.copy()
    for age, wa in (("young", 1 - c["age"]), ("old", c["age"])):
        target(v, f"caucasian-{c['sex']}-{age}", wa)
        target(v, f"universal-{c['sex']}-{age}-averagemuscle-averageweight", wa * (1 - c["weight"]))
        target(v, f"universal-{c['sex']}-{age}-averagemuscle-maxweight", wa * c["weight"])
    return v


def game_bone(mh):
    side = ""
    if mh.endswith((".L", ".R")):  # The game calls the -X side "L".
        side = "_R" if mh.endswith(".L") else "_L"
        mh = mh[:-2]
    for prefix, name in (("upperarm", "upperarm"), ("lowerarm", "forearm"), ("wrist", "hand"), ("finger", "hand"),
                         ("metacarpal", "hand"), ("upperleg", "thigh"), ("lowerleg", "shin"), ("foot", "foot"),
                         ("toe", "foot"), ("clavicle", "clavicle"), ("shoulder", "clavicle")):
        if mh.startswith(prefix): return ID[name + side]
    if mh in ("root", "pelvis"): return ID["hips"]
    if mh in ("spine05", "spine04"): return ID["spine"]
    if mh.startswith(("spine", "breast")): return ID["chest"]
    if mh.startswith("neck"): return ID["neck"]
    return ID["head"]


def base_weights():
    w = np.zeros((len(V0), len(BONES)))
    for mh, pairs in WEIGHTS.items():
        b = game_bone(mh)
        for i, x in pairs: w[i, b] += x
    total = w.sum(1, keepdims=True)
    w[total[:, 0] == 0, ID["head"]] = 1  # eyeball helpers
    return w / np.maximum(w.sum(1, keepdims=True), 1e-9)


def joints_of(v):
    def head(bone):
        return v[SKEL["joints"][SKEL["bones"][bone]["head"]]].mean(0)
    pick = {"hips": "root", "spine": "spine04", "chest": "spine02", "neck": "neck01", "head": "head"}
    for s, mh in (("L", "R"), ("R", "L")):
        pick.update({f"clavicle_{s}": f"clavicle.{mh}", f"upperarm_{s}": f"upperarm01.{mh}",
                     f"forearm_{s}": f"lowerarm01.{mh}", f"hand_{s}": f"wrist.{mh}", f"thigh_{s}": f"upperleg01.{mh}",
                     f"shin_{s}": f"lowerleg01.{mh}", f"foot_{s}": f"foot.{mh}"})
    j = np.array([head(pick[n]) for n in NAMES])
    j[ID["hips"]] = (j[ID["thigh_L"]] + j[ID["thigh_R"]]) / 2 + [0, .25, 0]
    return j


def rotation_between(a, b):
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    k, c = np.cross(a, b), a @ b
    K = np.array([[0, -k[2], k[1]], [k[2], 0, -k[0]], [-k[1], k[0], 0]])
    return np.eye(3) + K + K @ K / (1 + c)


def curl_fingers(v):
    """Relaxes the splayed rest hand; runs on the untouched A-pose, before any re-posing."""
    def head(bone):
        return v[SKEL["joints"][SKEL["bones"][bone]["head"]]].mean(0).copy()
    for side in "LR":
        across = head(f"finger2-1.{side}") - head(f"finger5-1.{side}")
        palm = np.cross(head(f"finger3-1.{side}") - head(f"wrist.{side}"), across)
        palm *= -np.sign(palm[1])  # palms face down in the A-pose
        for finger in range(2, 6):
            joints = [head(f"finger{finger}-{k}.{side}") for k in (1, 2, 3)]
            for k in (3, 2, 1):  # tip first, so every pivot is still in place
                pivot = joints[k - 1]
                along = head(f"finger{finger}-3.{side}") - head(f"finger{finger}-1.{side}")
                axis = np.cross(along, palm)
                axis /= np.linalg.norm(axis)
                amount = np.zeros(len(v))
                for m in range(k, 4):
                    for i, x in WEIGHTS.get(f"finger{finger}-{m}.{side}", []): amount[i] += x
                a = .42
                K = np.array([[0, -axis[2], axis[1]], [axis[2], 0, -axis[0]], [-axis[1], axis[0], 0]])
                R = np.eye(3) + np.sin(a) * K + (1 - np.cos(a)) * K @ K
                v += np.minimum(amount, 1)[:, None] * ((v - pivot) @ R.T + pivot - v)


def hang_arms(v, j, w):
    """Re-pose the A-pose so identity bone rotations mean arms at the sides."""
    for s, sign in (("L", -1), ("R", 1)):
        for bone, child, direction, moved in (
                ("upperarm_", "forearm_", (sign * .17, -1, 0), ("upperarm_", "forearm_", "hand_")),
                ("forearm_", "hand_", (sign * .08, -1, .12), ("forearm_", "hand_"))):
            pivot = j[ID[bone + s]].copy()
            R = rotation_between(j[ID[child + s]] - pivot, np.array(direction, float))
            ids = [ID[m + s] for m in moved]
            amount = w[:, ids].sum(1)[:, None]
            v += amount * ((v - pivot) @ R.T + pivot - v)
            for i in ids[1:]: j[i] = R @ (j[i] - pivot) + pivot
        # Same for the legs: bring the straddled base stance under the hips.
        ids = [ID[m + s] for m in ("thigh_", "shin_", "foot_")]
        pivot = j[ids[0]].copy()
        axis = j[ids[2]] - pivot
        R = rotation_between(axis, np.array([sign * .025 * np.linalg.norm(axis[1:]), axis[1], axis[2]]))
        amount = w[:, ids].sum(1)[:, None]
        v += amount * ((v - pivot) @ R.T + pivot - v)
        for i in ids[1:]: j[i] = R @ (j[i] - pivot) + pivot
    # Feet back on the floor, soles level.
    drop = v[np.unique(triangles("body")[0]), 1].min()
    v[:, 1] -= drop
    j[:, 1] -= drop


def normals(v, tris):
    n = np.zeros_like(v)
    fn = np.cross(v[tris[:, 1]] - v[tris[:, 0]], v[tris[:, 2]] - v[tris[:, 0]])
    for k in range(3): np.add.at(n, tris[:, k], fn)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)


def triangles(group):
    """Returns (vertex indices, uv indices), fanned from quads."""
    vi, ti = [], []
    for f in FACES[group]:
        for k in range(1, len(f) - 1):
            vi.append([f[0][0], f[k][0], f[k + 1][0]])
            ti.append([f[0][1], f[k][1], f[k + 1][1]])
    return np.array(vi), np.array(ti)


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise(p, scale, seed=0):
    q = p * scale
    i = np.floor(q).astype(np.int64)
    f = q - i
    f = f * f * (3 - 2 * f)
    def h(o):
        n = i + o
        x = n[..., 0] * 374761393 + n[..., 1] * 668265263 + n[..., 2] * 2147483647 + seed * 1013
        x = (x ^ (x >> 13)) * 1274126177
        return ((x ^ (x >> 16)) & 0xFFFF) / 65535.0
    out = 0
    for o in np.ndindex(2, 2, 2):
        weight = np.prod([f[..., k] if o[k] else 1 - f[..., k] for k in range(3)], axis=0)
        out = out + h(np.array(o)) * weight
    return out


def landmarks(v):
    eyes = [v[np.unique(triangles(g)[0])].mean(0) for g in ("helper-l-eye", "helper-r-eye")]
    eye = (eyes[0] + eyes[1]) / 2
    body = v[np.unique(triangles("body")[0])]
    mid = body[(np.abs(body[:, 0]) < .006) & (body[:, 1] < eye[1]) & (body[:, 1] > eye[1] - .2) & (body[:, 2] > eye[2] - .04)]
    nose = mid[np.argmax(mid[:, 2])]
    mouth_y = SKEL["joints"][SKEL["bones"]["oris05"]["head"]]
    return dict(eye=eye[1], eyez=eye[2], dist=abs(eyes[0][0] - eyes[1][0]), nose=nose[1] - .012,
                mouth=nose[1] - .034, chin=nose[1] - .085, top=body[:, 1].max())


def portrait_xy(p, lm, face):
    cx, ed, eye, nose, mouth, chin = PORTRAITS[face]
    x = cx + p[..., 0] / lm["dist"] * ed
    ys = [lm["chin"], lm["mouth"], lm["nose"], lm["eye"], lm["eye"] + .08]
    y = np.interp(p[..., 1], ys, [chin, mouth, nose, eye, eye - (nose - eye)])
    return x, y


def sample(img, x, y):
    x = np.clip(x, 1, img.shape[1] - 2); y = np.clip(y, 1, img.shape[0] - 2)
    x0, y0 = x.astype(int), y.astype(int)
    fx, fy = (x - x0)[..., None], (y - y0)[..., None]
    return (img[y0, x0] * (1 - fx) * (1 - fy) + img[y0, x0 + 1] * fx * (1 - fy)
            + img[y0 + 1, x0] * (1 - fx) * fy + img[y0 + 1, x0 + 1] * fx * fy)


def rasterize(uv, tris, uvt, attrs):
    out = np.zeros((SIZE, SIZE, attrs.shape[1]))
    mask = np.zeros((SIZE, SIZE), bool)
    for t, tu in zip(tris, uvt):
        p = uv[tu] * SIZE
        lo = np.maximum(np.floor(p.min(0)).astype(int), 0)
        hi = np.minimum(np.ceil(p.max(0)).astype(int) + 1, SIZE)
        d = (p[1, 1] - p[2, 1]) * (p[0, 0] - p[2, 0]) + (p[2, 0] - p[1, 0]) * (p[0, 1] - p[2, 1])
        if abs(d) < 1e-9 or (hi <= lo).any(): continue
        X, Y = np.meshgrid(np.arange(lo[0], hi[0]) + .5, np.arange(lo[1], hi[1]) + .5)
        a = ((p[1, 1] - p[2, 1]) * (X - p[2, 0]) + (p[2, 0] - p[1, 0]) * (Y - p[2, 1])) / d
        b = ((p[2, 1] - p[0, 1]) * (X - p[2, 0]) + (p[0, 0] - p[2, 0]) * (Y - p[2, 1])) / d
        c = 1 - a - b
        inside = (a > -.02) & (b > -.02) & (c > -.02)
        yy, xx = np.nonzero(inside)
        bary = np.stack([a[inside], b[inside], c[inside]], 1)
        out[yy + lo[1], xx + lo[0]] = bary @ attrs[t]
        mask[yy + lo[1], xx + lo[0]] = True
    return out, mask


def save(array, path, mask=None):
    a = np.clip(array, 0, 255).astype(np.uint8)
    if mask is not None:
        _, (iy, ix) = distance_transform_edt(~mask, return_indices=True)
        a = a[iy, ix]
    Image.fromarray(a).save(path, quality=92) if path.suffix == ".jpg" else Image.fromarray(a).save(path)


# Part categories used while painting.
CATS = ["torso", "arm", "hand", "head", "neck", "leg", "foot"]
CAT_OF = []
for n in NAMES:
    base = n.split("_")[0]
    CAT_OF.append(CATS.index({"hips": "torso", "spine": "torso", "chest": "torso", "clavicle": "torso",
                              "upperarm": "arm", "forearm": "arm", "hand": "hand", "head": "head",
                              "neck": "neck", "thigh": "leg", "shin": "leg", "foot": "foot"}[base]))


def paint(name, c, v, j, w, tris, uvt, lm, faces_img, tex_dir):
    cats = np.zeros((len(v), len(CATS)))
    for b, cat in enumerate(CAT_OF): cats[:, cat] += w[:, b]
    attrs = np.concatenate([v, normals(v, tris), cats], 1)
    uv = VT.copy(); uv[:, 1] = 1 - uv[:, 1]
    buf, mask = rasterize(uv, tris, uvt, attrs)
    p, n, cat = buf[..., :3], buf[..., 3:6], np.argmax(buf[..., 6:], -1)
    x, y, z = p[..., 0], p[..., 1], p[..., 2]
    hipy, necky = j[ID["hips"]][1], j[ID["neck"]][1]
    hem = hipy - .02
    is_ = lambda k: cat == CATS.index(k)

    grain = noise(p, 260) - .5
    broad = noise(p, 14, 3) - .5
    cx, ed, eye, nose, mouth, chin = PORTRAITS[c["face"]]
    skin = np.median(faces_img[nose - 25:nose + 15, cx - int(ed * .75):cx - int(ed * .35)].reshape(-1, 3), 0)

    col = skin * (1 + .10 * broad + .07 * grain)[..., None]
    rough = np.full(x.shape, .62)
    height = np.zeros(x.shape)

    # Portrait projected onto the front of the head.
    face = portrait_xy(p, lm, c["face"])
    fw = (smoothstep(.15, .55, n[..., 2]) * smoothstep(lm["chin"] - .065, lm["chin"] - .025, y)
          * (1 - smoothstep(lm["eye"] + .055, lm["eye"] + .085, y))
          * (1 - smoothstep(lm["dist"] * .9, lm["dist"] * 1.22, np.abs(x))) * (z > lm["eyez"] - .07))
    fw = np.where(is_("head") | is_("neck"), fw, 0)[..., None]
    col = col * (1 - fw) + sample(faces_img, *face) * fw

    # Hair on the back and sides of the head.
    hair = (is_("head") | is_("neck")) & (y > lm["chin"] + .03) & \
           ((z < lm["eyez"] - .085) | (y > lm["eye"] + .075))
    strands = noise(p * [1, .12, 1], 420, 5)
    col[hair] = (np.array(c["hair"]) * (.65 + .7 * strands)[..., None])[hair]
    rough[hair] = .5

    def cloth(where, colour, r, weave, amount):
        nonlocal col, rough, height
        shade = 1 + amount * grain + .12 * broad
        col = np.where(where[..., None], np.array(colour) * shade[..., None], col)
        rough = np.where(where, r, rough)
        height = np.where(where, weave, height)

    # Trousers: denim twill with side seams.
    twill = np.sin((x + y + z) * 900)
    pants = (is_("leg") | is_("torso") | is_("foot")) & (y <= hem)
    cloth(pants, (42, 50, 68), .85, .25 * twill, .28)
    seam = pants & (np.abs(n[..., 2]) < .09)
    col[seam] *= .7

    # Quilted jacket: stitched horizontal channels, zipper, ribbed hem and cuffs.
    jacket = ((is_("torso") | is_("arm") | is_("leg")) & (y > hem)) | (is_("neck") & (y < necky + .035))
    channel = np.abs(np.sin((y - hem) * np.pi / .085))
    cloth(jacket, c["coat"], .42, 3.0 * channel ** .5 + .12 * np.sin(x * 1500) * np.sin(y * 1500), .14)
    col[jacket & (channel < .16)] *= .66
    trim = np.array(c.get("trim", [k * .55 for k in c["coat"]]))
    wrist_y = j[ID["hand_L"]][1]
    rib = jacket & ((y < hem + .045) | (is_("arm") & (y < wrist_y + .06)))
    cloth(rib, trim, .8, 1.4 * np.sin(np.arctan2(x, z) * 90), .2)
    front = jacket & (z > j[ID["chest"]][2]) & is_("torso")
    zipper = front & (np.abs(x) < .009)
    col[zipper] = (44, 44, 50)
    col[front & (np.abs(x) < .0025)] = (128, 128, 136)
    rough[zipper] = .3
    pocket = front & (np.abs(y - (hipy + .12) - (np.abs(x) - .10) * .5) < .006) & (np.abs(np.abs(x) - .11) < .05)
    col[pocket] = (25, 25, 28)
    collar = (is_("neck") | is_("torso")) & (y > necky - .03) & (y < necky + .035)
    cloth(collar, c.get("scarf", trim), .85, 1.8 * np.sin(np.arctan2(x, z) * 60 + y * 500), .25)

    if c.get("satchel"):
        strap = front | (jacket & is_("torso"))
        strap &= np.abs(y - (hipy + .26) - x * 1.35) < .022
        cloth(strap, (128, 30, 34), .7, np.sin(x * 900), .2)

    gloves = is_("hand") | (is_("arm") & (y < wrist_y + .012))
    cloth(gloves, (30, 28, 30), .55, .5 * grain, .2)
    boots = is_("foot") | (is_("leg") & (y < .17))
    cloth(boots, (38, 31, 28), .45, grain, .25)
    col[boots & (y < .035)] = (16, 15, 15)
    col[boots & (np.abs(y - .17) < .012)] = (75, 62, 52)
    laces = boots & (np.sin(z * 420) > .55) & (n[..., 1] > .45) & (y > .06)
    col[laces] = (92, 80, 68)

    # Soft ambient darkening where surfaces face down.
    col = col * (.86 + .14 * np.clip(n[..., 1] + .7, 0, 1))[..., None]
    height = gaussian_filter(height, .7)
    gy, gx = np.gradient(height)
    nm = np.stack([-gx * .9, gy * .9, np.ones_like(gx)], -1)
    nm /= np.linalg.norm(nm, axis=-1, keepdims=True)

    save(col, tex_dir / f"{name}_albedo.jpg", mask)
    save((nm * .5 + .5) * 255, tex_dir / f"{name}_normal.png", mask)
    orm = np.stack([np.ones_like(rough), rough, np.zeros_like(rough)], -1) * 255
    save(orm, tex_dir / f"{name}_orm.png", mask)


def laplacian(v, tris, where, rounds):
    e = np.concatenate([tris[:, [0, 1]], tris[:, [1, 2]], tris[:, [2, 0]]])
    e = np.concatenate([e, e[:, ::-1]])
    deg = np.bincount(e[:, 0], minlength=len(v))[:, None]
    for _ in range(rounds):
        s = np.zeros_like(v)
        np.add.at(s, e[:, 0], v[e[:, 1]])
        avg = s / np.maximum(deg, 1)
        v += (avg - v) * (where[:, None] * .6)


def drape(v, where, hem):
    """Pushes the torso out to the convex outline of nearby slices, so a jacket hangs loose."""
    ids = np.nonzero(where > .05)[0]
    src = v[ids][:, [0, 2]].copy()
    ys = v[ids, 1].copy()
    centre = np.array([0, (src[:, 1].max() + src[:, 1].min()) / 2])
    src -= centre
    angles = np.linspace(-np.pi, np.pi, 72, endpoint=False)
    dirs = np.stack([np.sin(angles), np.cos(angles)], 1)
    for k, i in enumerate(ids):
        near = (np.abs(ys - ys[k]) < .09) & (where[ids] > .8)
        support = np.max((src[near] @ dirs.T) * (1 - .12 * np.abs(ys[near] - ys[k])[:, None] / .09), axis=0)
        radius = np.linalg.norm(src[k])
        if radius < 1e-4: continue
        cos = dirs @ (src[k] / radius)
        hull = np.min(support[cos > .3] / cos[cos > .3])
        grow = max(hull - radius, 0) * where[i]
        v[i, [0, 2]] += src[k] / radius * grow * .6


def dress(v, j, w, tris):
    """Shapes clothing volume into the body itself, so it skins as one surface."""
    out = v.copy()
    cats = np.zeros((len(v), len(CATS)))
    for b, cat in enumerate(CAT_OF): cats[:, cat] += w[:, b]
    k = {n: cats[:, i] for i, n in enumerate(CATS)}
    y = v[:, 1]
    hipy, necky = j[ID["hips"]][1], j[ID["neck"]][1]
    hem = hipy - .02
    foot = np.maximum(k["foot"], (k["leg"] + k["foot"]) * (y < .16))
    coat = (k["torso"] + k["arm"] + k["leg"]) * smoothstep(hem - .012, hem + .012, y) + k["neck"] * (y < necky + .035)
    head = k["head"] + k["neck"] * (y >= necky + .035)
    laplacian(out, tris, np.clip(coat, 0, 1), 14)
    laplacian(out, tris, np.clip(foot, 0, 1), 30)
    laplacian(out, tris, np.clip((k["torso"] + k["leg"]) * (y < hipy), 0, 1), 8)
    drape(out, np.clip(k["torso"] + k["leg"], 0, 1) * smoothstep(hem - .012, hem + .012, y) * (1 - smoothstep(necky - .25, necky - .11, y)), hem)
    n = normals(out, tris)
    offset = .010 * (k["leg"] + k["torso"]) * (y <= hem) * (1 - foot)
    channel = np.abs(np.sin((y - hem) * np.pi / .085))
    offset += coat * (.023 + .012 * channel ** .5) * (1 - .45 * k["arm"])
    offset += foot * .020 + k["hand"] * .004
    offset += .016 * np.exp(-((y - necky) / .022) ** 2) * (k["neck"] + k["torso"]) * (1 - np.clip(head, 0, 1))
    out += n * offset[:, None]
    low = out[:, 1] < .035
    out[low & (foot > .5), 1] = np.maximum(out[low & (foot > .5), 1] * .25, 0)  # flat sole
    return out


def clip(pos, wts, tris, field):
    """Keeps the part of a triangle mesh where field >= 0."""
    P, W, T, cache = [], [], [], {}
    def point(a, b=None):
        key = (a, a) if b is None else (min(a, b), max(a, b))
        if key not in cache:
            a, b = key
            t = 0 if a == b else field[a] / (field[a] - field[b])
            cache[key] = len(P)
            P.append(pos[a] * (1 - t) + pos[b] * t); W.append(wts[a] * (1 - t) + wts[b] * t)
        return cache[key]
    for tri in tris:
        poly = []
        for i in range(3):
            a, b = int(tri[i]), int(tri[(i + 1) % 3])
            if field[a] >= 0: poly.append(point(a))
            if (field[a] >= 0) != (field[b] >= 0): poly.append(point(a, b))
        T += [[poly[0], poly[i], poly[i + 1]] for i in range(1, len(poly) - 1)]
    return np.array(P), np.array(W), np.array(T)


def cyl_uv(p, around=6, up=8):
    u = (np.arctan2(p[:, 0], p[:, 2]) / (2 * np.pi) + .5) * around
    return np.stack([u, -p[:, 1] * up], 1)


def rounded_box(centre, half, bone, power=.35):
    rows, cols = 16, 24
    a = np.linspace(-np.pi / 2, np.pi / 2, rows)[:, None]
    b = np.linspace(-np.pi, np.pi, cols)[None, :]
    s = lambda q: np.sign(q) * np.abs(q) ** power
    p = np.stack([s(np.cos(a)) * s(np.sin(b)), s(np.sin(a)) * np.ones_like(b), s(np.cos(a)) * s(np.cos(b))], -1)
    p = (p * half + centre).reshape(-1, 3)
    T = []
    for r in range(rows - 1):
        for k in range(cols - 1):
            i = r * cols + k
            T += [[i, i + 1, i + cols], [i + 1, i + cols + 1, i + cols]]
    w = np.zeros((len(p), len(BONES))); w[:, ID[bone]] = 1
    return p, w, np.array(T)


def knit(path, horizontal=False):
    a = np.linspace(0, 1, 256, endpoint=False)
    X, Y = np.meshgrid(a, a)
    rib = .78 + .22 * np.abs(np.sin(X * np.pi * 16))
    stitch = .9 + .1 * np.sin((Y * 32 + np.abs((X * 16) % 1 - .5)) * 2 * np.pi)
    rnd = np.random.default_rng(3).normal(1, .05, X.shape)
    save((255 * rib * stitch * rnd)[..., None].repeat(3, 2), path)


def strands(path):
    r = np.random.default_rng(7)
    a = gaussian_filter(r.random((256, 256)), (9, .7), mode="wrap")
    a = (a - a.mean()) / a.std()
    save(np.clip(200 + 38 * a, 90, 255)[..., None].repeat(3, 2), path)


# --- Animation clips -----------------------------------------------------------------------
# Rotations are euler XYZ in radians. Negative X swings a hanging limb forward (+Z).
def cycle(kind, t, stand):
    a = t * 2 * np.pi
    rot, hips = {}, np.array([0.0, stand, 0.0])
    run = kind == "run"
    if kind == "idle":
        breathe = np.sin(a)
        rot["spine"] = (.015 + .010 * breathe, 0, 0)
        rot["chest"] = (-.012 * breathe, 0, 0)
        rot["head"] = (-.01, .05 * np.sin(a), 0)
        hips[1] += -.004 + .003 * breathe
        for i, s in enumerate("LR"):
            sign = i * 2 - 1
            rot["upperarm_" + s] = (.02, 0, sign * (.02 + .012 * breathe))
            rot["forearm_" + s] = (-.10, 0, 0)
            rot["thigh_" + s] = (-.02, 0, sign * .015)
            rot["shin_" + s] = (.04, 0, 0)
            rot["foot_" + s] = (-.02, 0, -sign * .015)
        return rot, hips
    stride, lift = (.70, 1.55) if run else (.44, .95)
    hips[1] += (-.035 + .040 * np.cos(2 * a)) if run else (-.012 - .020 * np.cos(2 * a))
    rot["hips"] = (0, .09 * np.sin(a), .040 * np.cos(a))
    rot["spine"] = (.17 if run else .05, -.09 * np.sin(a), -.025 * np.cos(a))
    rot["chest"] = (.04 if run else 0, -.09 * np.sin(a), -.015 * np.cos(a))
    rot["head"] = (-.17 if run else -.05, .09 * np.sin(a), 0)
    for i, s in enumerate("LR"):
        sign = i * 2 - 1
        swing = np.sin(a) * sign
        flex = max(0, np.cos(a) * sign)  # knee folds while the leg travels forward
        knee = .09 + lift * flex ** 1.6 + .12 * max(0, -np.cos(a) * sign) * max(0, np.sin(2 * a * sign))
        thigh = swing * stride - .28 * knee
        rot["thigh_" + s] = (thigh, 0, 0)
        rot["shin_" + s] = (knee, 0, 0)
        rot["foot_" + s] = (-thigh - knee + .22 * flex - .16 * swing, 0, 0)
        rot["upperarm_" + s] = (-swing * (.85 if run else .42), 0, sign * .03)
        rot["forearm_" + s] = ((-1.45 if run else -.28) - .22 * max(0, swing), 0, 0)
    return rot, hips


def wave(t):
    a = t * 2 * np.pi
    rot = {}
    for i, s in enumerate("LR"):
        sign = i * 2 - 1
        rot["upperarm_" + s] = (-.25, 0, sign * (2.15 + .10 * np.sin(a)))
        rot["forearm_" + s] = (0, 0, sign * (.55 + .45 * np.sin(a)))
    return rot, None


def quat(e):
    cx, cy, cz = np.cos(np.array(e) / 2); sx, sy, sz = np.sin(np.array(e) / 2)
    # Same order as Godot's Basis.from_euler default (YXZ).
    qx, qy, qz = np.array([sx, 0, 0, cx]), np.array([0, sy, 0, cy]), np.array([0, 0, sz, cz])
    def mul(a, b):
        x1, y1, z1, w1 = a; x2, y2, z2, w2 = b
        return np.array([w1 * x2 + x1 * w2 + y1 * z2 - z1 * y2, w1 * y2 - x1 * z2 + y1 * w2 + z1 * x2,
                         w1 * z2 + x1 * y2 - y1 * x2 + z1 * w2, w1 * w2 - x1 * x2 - y1 * y2 - z1 * z2])
    return mul(mul(qy, qx), qz)


class Glb:
    def __init__(self):
        self.bin = bytearray()
        self.g = dict(asset={"version": "2.0", "generator": "make_humans.py"}, accessors=[], bufferViews=[],
                      images=[], textures=[], materials=[], meshes=[], nodes=[], skins=[], animations=[])

    def acc(self, a, kind, ctype=5126, target=None, minmax=False):
        a = np.ascontiguousarray(a, {5126: "<f4", 5125: "<u4", 5121: "u1"}[ctype])
        while len(self.bin) % 4: self.bin.append(0)
        view = dict(buffer=0, byteOffset=len(self.bin), byteLength=a.nbytes)
        if target: view["target"] = target
        self.bin += a.tobytes()
        self.g["bufferViews"].append(view)
        d = dict(bufferView=len(self.g["bufferViews"]) - 1, componentType=ctype,
                 count=len(a), type=kind)
        if minmax:
            d["min"] = np.atleast_1d(a.min(0)).tolist(); d["max"] = np.atleast_1d(a.max(0)).tolist()
        self.g["accessors"].append(d)
        return len(self.g["accessors"]) - 1

    def texture(self, uri):
        self.g["images"].append({"uri": uri})
        self.g["textures"].append({"source": len(self.g["images"]) - 1})
        return {"index": len(self.g["textures"]) - 1}

    def material(self, name, albedo=None, colour=(255, 255, 255), rough=.8, normal=None, orm=None):
        lin = [(k / 255) ** 2.2 for k in colour] + [1]
        pbr = dict(baseColorFactor=lin, roughnessFactor=1 if orm else rough, metallicFactor=1 if orm else 0)
        m = dict(name=name, pbrMetallicRoughness=pbr, doubleSided=True)
        if albedo: pbr["baseColorTexture"] = self.texture(albedo)
        if orm: pbr["metallicRoughnessTexture"] = self.texture(orm)
        if normal: m["normalTexture"] = self.texture(normal)
        self.g["materials"].append(m)
        return len(self.g["materials"]) - 1

    def surface(self, pos, nrm, uv, wts, tris, material):
        top = np.argsort(-wts, axis=1)[:, :4]
        val = np.take_along_axis(wts, top, 1)
        val /= val.sum(1, keepdims=True)
        top[val == 0] = 0
        return dict(material=material, indices=self.acc(tris.reshape(-1), "SCALAR", 5125, 34963), attributes=dict(
            POSITION=self.acc(pos, "VEC3", target=34962, minmax=True), NORMAL=self.acc(nrm, "VEC3", target=34962),
            TEXCOORD_0=self.acc(uv, "VEC2", target=34962), JOINTS_0=self.acc(top, "VEC4", 5121, 34962),
            WEIGHTS_0=self.acc(val, "VEC4", target=34962)))

    def write(self, path):
        while len(self.bin) % 4: self.bin.append(0)
        self.g["buffers"] = [{"byteLength": len(self.bin)}]
        j = json.dumps(self.g, separators=(",", ":")).encode()
        j += b" " * (-len(j) % 4)
        with open(path, "wb") as f:
            f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(j) + len(self.bin)))
            f.write(struct.pack("<II", len(j), 0x4E4F534A) + j)
            f.write(struct.pack("<II", len(self.bin), 0x004E4942) + bytes(self.bin))


def build(name, c, faces_img, tex_dir, out_dir):
    v = morph(c)
    curl_fingers(v)
    w = base_weights()
    j = joints_of(v)
    body_t, body_uv = triangles("body")
    used = np.unique(body_t)
    floor = v[used, 1].min()
    scale = c["height"] / (v[used, 1].max() - floor)
    v = (v - [0, floor, 0]) * scale
    j = (j - [0, floor, 0]) * scale
    hang_arms(v, j, w)
    lm = landmarks(v)

    paint(name, c, v, j, w, body_t, body_uv, lm, faces_img, tex_dir)
    dv = dress(v, j, w, body_t)
    n = normals(dv, body_t)

    glb = Glb()
    rel = "../../textures/humans/"
    uv = VT.copy(); uv[:, 1] = 1 - uv[:, 1]
    # Split vertices along UV seams; normals stay shared, so seams remain smooth.
    pairs, inverse = np.unique(np.stack([body_t.ravel(), body_uv.ravel()], 1), axis=0, return_inverse=True)
    prims = [glb.surface(dv[pairs[:, 0]], n[pairs[:, 0]], uv[pairs[:, 1]], w[pairs[:, 0]],
                         inverse.reshape(-1, 3)[:, [0, 1, 2]],
                         glb.material("body", rel + f"{name}_albedo.jpg", normal=rel + f"{name}_normal.png",
                                      orm=rel + f"{name}_orm.png"))]

    def add(pos, wts, tris, mat, uvs=None):
        prims.append(glb.surface(pos, normals(pos, tris), cyl_uv(pos) if uvs is None else uvs, wts, tris, mat))

    eye_mat = glb.material("eyes", "../../textures/faces.webp", rough=.15)
    for g in ("helper-l-eye", "helper-r-eye"):
        t, _ = triangles(g)
        ids, inv = np.unique(t, return_inverse=True)
        p = v[ids]
        px, py = portrait_xy(p, lm, c["face"])
        add(p, w[ids], inv.reshape(-1, 3), eye_mat, np.stack([px, py], 1) / faces_img.shape[0])

    ids, inv = np.unique(body_t, return_inverse=True)
    hv, hw, ht = v[ids], w[ids], inv.reshape(-1, 3)
    hn = normals(hv, ht)
    head = sum(hw[:, ID[b]] for b in ("head", "neck"))
    z0 = lm["eyez"]
    # Hat line slopes from the forehead down to the nape.
    line = np.interp(hv[:, 2], [z0 - .17, z0 - .07, z0], [lm["eye"] - .008, lm["eye"] + .040, lm["eye"] + .062])

    female = c["sex"] == "female"
    side = np.minimum(line + .025 - hv[:, 1], hv[:, 1] - (lm["chin"] + (-.035 if female else .045)))
    behind = (z0 - (.055 if female else .095)) - hv[:, 2]
    field = np.where(head > .5, np.minimum(side, behind), -1)
    p, q, t = clip(hv + hn * (.022 if female else .006), hw, ht, field)
    if female:  # loose bob that flares a little toward the ends
        flare = smoothstep(lm["eye"], lm["chin"], p[:, 1])
        p[:, 0] *= 1 + .16 * flare
        p[:, 2] -= .012 * flare
    add(p, q, t, glb.material("hair", rel + "hair.png", [min(255, k * 1.25) for k in c["hair"]], .55), cyl_uv(p, 3, 4))

    hat = glb.material("hat", rel + "knit.png", [min(255, k * 1.15) for k in c["hat"]], .9)
    crown = np.where(head > .5, hv[:, 1] - line, -1)
    lift = smoothstep(lm["eye"] + .06, lm["top"], hv[:, 1])
    shell = hv + hn * .017 + np.outer(lift, [0, .022, -.008])
    p, q, t = clip(shell, hw, ht, crown)
    add(p, q, t, hat)
    p, q, t = clip(hv + hn * .027, hw, ht, np.minimum(crown, .038 - crown))  # turned-up brim
    add(p, q, t, hat)
    if "pompom" in c:
        top = shell[np.argmax(shell[:, 1])]
        p, q, t = rounded_box(top + [0, .028, -.01], np.array([.042] * 3), "head", 1.0)
        r = np.random.default_rng(1).normal(1, .09, len(p))[:, None]
        p = (p - p.mean(0)) * r + p.mean(0)
        add(p, q, t, glb.material("pompom", rel + "knit.png", c["pompom"], 1))

    front = lambda y: dv[used][(np.abs(dv[used, 0]) < .03) & (np.abs(dv[used, 1] - y) < .04), 2]
    if "backpack" in c:
        y = j[ID["chest"]][1] + .01
        p, q, t = rounded_box([0, y, front(y).min() - .075], np.array([.16, .21, .085]), "chest")
        add(p, q, t, glb.material("backpack", rel + "knit.png", c["backpack"], .75))
        p, q, t = rounded_box([0, y - .08, front(y).min() - .165], np.array([.11, .08, .025]), "chest")
        add(p, q, t, glb.material("pocket", rel + "knit.png", (130, 58, 44), .75))
    if c.get("satchel"):
        y = j[ID["hips"]][1] + .03
        edge = .227  # measured against the hips; hanging hands must not count
        p, q, t = rounded_box([edge + .02, y, -.02], np.array([.055, .11, .13]), "hips")
        add(p, q, t, glb.material("satchel", rel + "knit.png", (140, 34, 38), .7))

    nodes = []
    for i, (bone, parent) in enumerate(BONES):
        offset = j[i] - (j[PARENT[i]] if PARENT[i] >= 0 else 0)
        nodes.append(dict(name=bone, translation=offset.tolist()))
        if PARENT[i] >= 0: nodes[PARENT[i]].setdefault("children", []).append(i)
    inverse_bind = np.tile(np.eye(4), (len(BONES), 1, 1))
    inverse_bind[:, 3, :3] = -j  # column major
    glb.g["skins"] = [dict(joints=list(range(len(BONES))), skeleton=0,
                           inverseBindMatrices=glb.acc(inverse_bind.reshape(-1, 16), "MAT4"))]
    glb.g["meshes"] = [dict(name=name, primitives=prims)]
    nodes.append(dict(name="Body", mesh=0, skin=0))
    nodes.append(dict(name="Armature", children=[0, len(BONES)]))
    glb.g["nodes"] = nodes
    glb.g["scenes"] = [dict(nodes=[len(nodes) - 1])]; glb.g["scene"] = 0

    stand = j[ID["hips"]][1]
    for clip_name, length, keys, pose in (
            ("idle", 3.2, 33, lambda t: cycle("idle", t, stand)), ("walk", 1.0, 33, lambda t: cycle("walk", t, stand)),
            ("run", .7, 33, lambda t: cycle("run", t, stand)), ("wave", .9, 25, wave)):
        times = np.linspace(0, 1, keys)
        poses = [pose(t) for t in times]
        ta = glb.acc(times * length, "SCALAR", minmax=True)
        samplers, channels = [], []
        def channel(node, path, values, kind):
            samplers.append(dict(input=ta, output=glb.acc(values, kind), interpolation="LINEAR"))
            channels.append(dict(sampler=len(samplers) - 1, target=dict(node=node, path=path)))
        for bone in poses[0][0]:
            channel(ID[bone], "rotation", np.array([quat(p[0][bone]) for p in poses]), "VEC4")
        if poses[0][1] is not None:
            channel(ID["hips"], "translation", np.array([p[1] for p in poses]), "VEC3")
        glb.g["animations"].append(dict(name=clip_name, samplers=samplers, channels=channels))
    glb.write(out_dir / f"{name}.glb")
    print(name, "ok", sum(glb.g["accessors"][p["indices"]]["count"] // 3 for p in prims), "triangles")


if __name__ == "__main__":
    tex, out = ROOT / "textures/humans", ROOT / "models/human"
    tex.mkdir(parents=True, exist_ok=True); out.mkdir(parents=True, exist_ok=True)
    knit(tex / "knit.png"); strands(tex / "hair.png")
    faces = np.array(Image.open(ROOT / "textures/faces.webp").convert("RGB"), float)
    for name, cfg in CAST.items():
        build(name, cfg, faces, tex, out)
