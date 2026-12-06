"""Builds the game art from ready-made photos (e.g. made in ChatGPT) on CPU, no GPU needed:
assets/provided/<key>.png|jpg  ->  assets/out/ (+ manifest.json) and assets/contact.jpg.
Keys: bg_w1..bg_w3, tx_w{1,2,3}_{top,soil}, the props below, and {boy,girl}_{idle,scared,happy,surprised}.
Anything already in assets/out (from a GPU run) is kept unless a provided photo replaces it."""
import json
import pathlib
import sys

from PIL import Image, ImageChops, ImageDraw

HERE = pathlib.Path(__file__).resolve().parent
SRC, OUT = HERE / "provided", HERE / "out"
OUT.mkdir(exist_ok=True)
SIDE = {"bee": 192, "bee_big": 224, "bee_sneaky": 192, "hive": 320, "rock_0": 256, "rock_1": 256, "ball": 256,
        "plank": 512, "fan": 256, "seed": 160,
        "butterfly": 128, "spike": 128, "hand": 160,
        "hat_cap": 256, "hat_flower": 256, "hat_crown": 256, "hat_wizard": 256, "hat_bow": 200}
KIDS = [f"{k}_{p}" for k in ("boy", "girl") for p in ("idle", "scared", "happy", "surprised")]


def load_manifest():
    p = OUT / "manifest.json"
    m = json.loads(p.read_text()) if p.exists() else {}
    for k in ("sprites", "backgrounds", "textures"):
        m.setdefault(k, {})
    return m


def cutout(img, side, sess):
    from rembg import remove
    rgba = remove(img.convert("RGB"), session=sess)
    a = rgba.split()[-1]
    box = a.point(lambda v: 255 if v > 20 else 0).getbbox()
    if not box:
        return None, {}
    W, H = rgba.size
    meta = {"touches_edge": box[0] < 3 or box[1] < 3 or box[2] > W - 3 or box[3] > H - 3,
            "area": round((box[2] - box[0]) * (box[3] - box[1]) / (W * H), 3)}
    c = rgba.crop(box)
    c.thumbnail((side, side), Image.LANCZOS)
    return c, meta


def head_of(c):
    """Where the child's head is in a cutout, so hats can sit on it: [face centre x, face top y, face width] as
    fractions of the sprite, plus the head tilt in radians. Tries upright first, then small rotations (a child
    looking up has a tilted face). None when no face is found (the game then shows no hat for that pose)."""
    try:
        import cv2
        import numpy as np
    except ImportError:
        return None
    from math import cos, sin, radians
    W, H = c.size
    bg = Image.new("RGB", c.size, (255, 255, 255))
    bg.paste(c, mask=c.split()[-1])
    cas = [cv2.CascadeClassifier(cv2.data.haarcascades + f) for f in
           ("haarcascade_frontalface_alt2.xml", "haarcascade_frontalface_default.xml")]
    for a in (0, 10, -10, 20, -20, 30, -30):
        g = cv2.cvtColor(np.array(bg.rotate(a, fillcolor=(255, 255, 255)) if a else bg), cv2.COLOR_RGB2GRAY)
        found = [f for cc in cas if not cc.empty() for f in cc.detectMultiScale(g, 1.05, 3, minSize=(W // 12, W // 12))]
        found = [f for f in found if f[1] + f[3] / 2 < H * 0.5]
        if not found:
            continue
        x, y, w, h = max(found, key=lambda f: f[2])
        r = radians(a)
        dx, dy = x + w / 2 - W / 2, y - H / 2  # top-centre of the face box, relative to the image centre
        ox, oy = dx * cos(r) - dy * sin(r) + W / 2, dx * sin(r) + dy * cos(r) + H / 2
        return [round(float(ox) / W, 4), round(float(oy) / H, 4), round(float(w) / W, 4), round(float(r), 3)]
    return None


def seamless(img, n=512):
    """Tileable texture: blend the image with itself shifted by half, using a soft cross mask."""
    img = img.convert("RGB").resize((n, n), Image.LANCZOS)
    sh = ImageChops.offset(img, n // 2, n // 2)
    mask = Image.new("L", (n, n))
    px = mask.load()
    for y in range(n):
        for x in range(n):
            dx, dy = abs(x - n / 2) / (n / 2), abs(y - n / 2) / (n / 2)
            px[x, y] = int(255 * max(dx, dy) ** 2)  # edges come from the shifted copy (whose edges are its centre)
    return Image.composite(sh, img, mask)


def main():
    files = {p.stem: p for p in sorted(SRC.glob("*")) if p.suffix.lower() in (".png", ".jpg", ".jpeg", ".webp")}
    if not files:
        print("compose: nothing provided")
        return 0
    m = load_manifest()
    sess = None
    for key, p in files.items():
        img = Image.open(p)
        if key.startswith("bg_w"):
            w = key[3:]
            fn = f"bg_{w}_0.jpg"
            im = img.convert("RGB")
            tw, th = 1600, 914  # crop to the game's background aspect, then size
            r = max(tw / im.width, th / im.height)
            im = im.resize((round(im.width * r), round(im.height * r)), Image.LANCZOS)
            l, t = (im.width - tw) // 2, (im.height - th) // 2
            im.crop((l, t, l + tw, t + th)).save(OUT / fn, quality=86)
            m["backgrounds"][w] = [fn]
        elif key.startswith("tx_"):
            fn = f"{key}.jpg"
            seamless(img).save(OUT / fn, quality=86)
            m["textures"][key[3:]] = fn
        elif key in SIDE or key in KIDS:
            if sess is None:
                from rembg import new_session
                sess = new_session("isnet-general-use")
            c, meta = cutout(img, SIDE.get(key, 560), sess)
            if c is None:
                print("compose: no subject found in", p.name)
                continue
            c.save(OUT / f"{key}.png")
            m["sprites"][key] = {"file": f"{key}.png", "w": c.width, "h": c.height, **meta, "source": "provided"}
            if key in KIDS:
                hd = head_of(c)
                if hd:
                    m["sprites"][key]["head"] = hd
                print("compose: head", key, hd)
        else:
            print("compose: unknown key", key)
            continue
        print("compose:", key)
    m["provided"] = sorted(files)
    (OUT / "manifest.json").write_text(json.dumps(m, indent=1))
    # contact sheet for review
    imgs = [f for f in sorted(OUT.iterdir()) if f.suffix in (".png", ".jpg")]
    cell, cols = 220, 6
    rows = (len(imgs) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * cell, rows * (cell + 18)), (60, 60, 70))
    d = ImageDraw.Draw(sheet)
    for i, f in enumerate(imgs):
        im = Image.open(f).convert("RGBA")
        im.thumbnail((cell - 8, cell - 8))
        x, y = (i % cols) * cell, (i // cols) * (cell + 18)
        sheet.paste(Image.new("RGB", (cell - 8, cell - 8), (235, 235, 235)), (x + 4, y + 4))
        sheet.paste(im, (x + 4, y + 4), im)
        d.text((x + 6, y + cell - 2), f.name, fill=(255, 255, 255))
    sheet.save(HERE / "contact.jpg", quality=78)
    print("compose: done", len(files), "provided")
    return 0


if __name__ == "__main__":
    sys.exit(main())
