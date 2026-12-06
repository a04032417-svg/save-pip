"""Save Pip art pipeline. Runs on a GPU (Kaggle T4, Colab) or, when no GPU is given, on CPU.
Photoreal SDXL (RealVisXL) images -> background removal -> trimmed sprites + seamless textures + contact sheet.
CPU mode uses RealVisXL Lightning (6 steps) and fewer candidates, so it finishes in hours instead of never."""
import os, sys, subprocess, json, time, shutil
from importlib import metadata
# Install BEFORE importing torch/numpy: pip may otherwise swap numpy under an already-imported copy
# (seen on Kaggle: rembg pulled numpy 2.5 -> "cannot import name '_slice' from numpy._core.umath").
# The preinstalled numpy is held fixed so pip picks package versions that fit it.
GPU = shutil.which('nvidia-smi') is not None and subprocess.run(['nvidia-smi'], capture_output=True).returncode == 0
def _have(p):
    try: return metadata.version(p)
    except metadata.PackageNotFoundError: return None
hold = [f'numpy=={_have("numpy")}'] if _have('numpy') else []
# no exact pins on the rest: Kaggle and Colab moved to Python 3.13, where rembg 2.0.59 does not exist
subprocess.run([sys.executable, '-m', 'pip', 'install', '-q', 'diffusers>=0.31', 'accelerate', 'rembg>=2.0.62',
                'onnxruntime-gpu' if GPU else 'onnxruntime', *hold], check=False)
import torch
GPU = GPU and torch.cuda.is_available()
DEV, DT = ('cuda', torch.float16) if GPU else ('cpu', torch.float32)
TEST = os.environ.get('ART_TEST') == '1'   # CI smoke test: tiny random SDXL, tiny images, same code paths
from diffusers import StableDiffusionXLPipeline, DPMSolverMultistepScheduler, AutoencoderKL
from PIL import Image, ImageDraw
from rembg import remove, new_session

WORK = os.environ.get('WORK_DIR', '/kaggle/working'); OUT = f'{WORK}/assets'; os.makedirs(OUT, exist_ok=True)
T0 = time.time(); log = []
def say(*a):
    m = ' '.join(str(x) for x in a); print(m, flush=True); log.append(m)

def load():
    if TEST:
        return StableDiffusionXLPipeline.from_pretrained('hf-internal-testing/tiny-stable-diffusion-xl-pipe', torch_dtype=DT).to(DEV)
    vae = AutoencoderKL.from_pretrained('madebyollin/sdxl-vae-fp16-fix', torch_dtype=DT)
    repos = ([('SG161222/RealVisXL_V4.0', {'variant': 'fp16'}), ('SG161222/RealVisXL_V4.0', {})] if GPU else
             [('SG161222/RealVisXL_V4.0_Lightning', {})]) + [('stabilityai/stable-diffusion-xl-base-1.0', {'variant': 'fp16'})]
    for repo, kw in repos:
        try:
            p = StableDiffusionXLPipeline.from_pretrained(repo, vae=vae, torch_dtype=DT, use_safetensors=True, **kw)
            say('model', repo, kw, DEV); return p.to(DEV)
        except Exception as e:
            say('load failed', repo, kw, repr(e)[:200])
    raise SystemExit('no model')
pipe = load()
pipe.scheduler = DPMSolverMultistepScheduler.from_config(pipe.scheduler.config, use_karras_sigmas=True,
                                                         **({} if GPU else {'algorithm_type': 'sde-dpmsolver++'}))
STEPS, CFG, N = (30, 6.0, 2) if GPU else (6, 1.5, 1)   # N = candidates per sprite
pipe.vae.enable_tiling()   # pipeline-level enable_vae_tiling() is gone in diffusers 0.43
NEG = ('cartoon, illustration, drawing, 3d render, cgi, painting, text, watermark, logo, frame, border, blurry, lowres, '
       'deformed, bad anatomy, extra fingers, extra limbs, cropped, cut off, multiple people, scary, injury, blood')
def gen(prompt, w, h, seed, steps=STEPS, cfg=CFG, **kw):
    g = torch.Generator(DEV).manual_seed(seed)
    if TEST: w, h, steps = 128, 128, 2
    return pipe(prompt=prompt, negative_prompt=NEG, width=w, height=h, num_inference_steps=steps, guidance_scale=cfg, generator=g, **kw).images[0]

def tiling(on):
    for m in list(pipe.unet.modules()) + list(pipe.vae.modules()):
        if isinstance(m, torch.nn.Conv2d): m.padding_mode = 'circular' if on else 'zeros'

sess = new_session('isnet-general-use')
def cutout(img, max_side):
    rgba = remove(img, session=sess)
    a = rgba.split()[-1]; bbox = a.point(lambda v: 255 if v > 20 else 0).getbbox()
    if not bbox: return None, {}
    W, H = rgba.size; touches = bbox[0] < 3 or bbox[1] < 3 or bbox[2] > W - 3 or bbox[3] > H - 3
    area = (bbox[2] - bbox[0]) * (bbox[3] - bbox[1]) / (W * H)
    c = rgba.crop(bbox); c.thumbnail((max_side, max_side), Image.LANCZOS)
    return c, {'touches_edge': touches, 'area': round(area, 3)}

manifest = {'sprites': {}, 'backgrounds': {}, 'textures': {}}
PHOTO = 'photorealistic photo, natural light, sharp focus, high detail, 35mm'

# ---------- backgrounds (wide, no ground in the bottom third so the level ground sits on top) ----------
BG = {
    'w1': 'wide landscape photo of a sunny park meadow with wildflowers and distant green trees, soft blue sky with fluffy white clouds, bright cheerful morning, no people',
    'w2': 'wide landscape photo of a sunny red rock canyon with sandstone cliffs, warm afternoon light, clear blue sky, no people',
    'w3': 'wide landscape photo of a magical forest clearing at blue hour with fireflies and warm glowing lanterns in the trees, moon in deep blue sky, cozy, no people',
}
for k, p in BG.items():
    for v in range(2):
        img = gen(f'{p}, {PHOTO}', 1344, 768, 100 + v)
        fn = f'bg_{k}_{v}.jpg'; img.resize((1600, 914), Image.LANCZOS).save(f'{OUT}/{fn}', quality=84)
        manifest['backgrounds'].setdefault(k, []).append(fn)
    say('bg', k, round(time.time() - T0))

# ---------- seamless ground textures ----------
TX = {
    'w1_top': 'top down photo of lush short green lawn grass, even soft lighting, seamless texture',
    'w1_soil': 'photo of rich brown garden soil with small pebbles, even soft lighting, seamless texture',
    'w2_top': 'top down photo of orange desert sand with small stones, even lighting, seamless texture',
    'w2_soil': 'photo of layered red sandstone rock surface, even lighting, seamless texture',
    'w3_top': 'top down photo of dark green forest moss, even lighting, seamless texture',
    'w3_soil': 'photo of dark forest soil with tiny roots, even lighting, seamless texture',
}
tiling(True)
for k, p in TX.items():
    img = gen(p, 1024, 1024, 200)
    fn = f'tx_{k}.jpg'; img.resize((512, 512), Image.LANCZOS).save(f'{OUT}/{fn}', quality=86); manifest['textures'][k] = fn
tiling(False)
say('textures', round(time.time() - T0))

# ---------- props (isolated, then background removed) ----------
PROPS = {
    'bee': ('macro photo of a single honey bee flying, side view, wings spread, isolated on pure white background', 192),
    'bee_big': ('macro photo of a single fat fuzzy bumblebee flying, side view, isolated on pure white background', 224),
    'bee_sneaky': ('macro photo of a single violet carpenter bee flying, side view, isolated on pure white background', 192),
    'hive': ('a natural wild honey beehive hanging from a short tree branch, isolated on pure white background, photo', 320),
    'rock_0': ('a single round grey granite boulder, isolated on pure white background, product photo', 256),
    'rock_1': ('a single round brown sandstone boulder, isolated on pure white background, product photo', 256),
    'ball': ('a single shiny red rubber bouncy ball, isolated on pure white background, product photo', 256),
    'plank': ('a single long straight wooden plank board, horizontal, isolated on pure white background, product photo', 512),
    'fan': ('a small white electric desk fan, side view, isolated on pure white background, product photo', 256),
    'seed': ('a single golden shiny seed, isolated on pure white background, macro product photo', 160),
}
for k, (p, side) in PROPS.items():
    best = None
    for v in range(N):
        c, meta = cutout(gen(f'{p}, {PHOTO}', 1024, 1024, 300 + v), side)
        if c is not None and (best is None or (not meta['touches_edge'] and best[1]['touches_edge'])): best = (c, meta)
    if best:
        best[0].save(f'{OUT}/{k}.png'); manifest['sprites'][k] = {'file': f'{k}.png', 'w': best[0].width, 'h': best[0].height, **best[1]}
say('props', round(time.time() - T0))

# ---------- children: a reference photo per kid, then poses that keep the same face via IP-Adapter ----------
KIDS = {
    'boy': 'a cheerful 6 year old boy with short brown hair, wearing a bright yellow t-shirt, blue denim shorts and white sneakers',
    'girl': 'a cheerful 6 year old girl with long brown hair in a ponytail, wearing a pink t-shirt dress and white sneakers',
}
STYLE = 'full body from head to toe, centered, plain light grey studio background, kids family video style, ' + PHOTO
POSES = {
    'scared': 'crouching down and covering his head with both arms, worried face looking up',
    'happy': 'jumping with joy, both arms raised high, big happy smile',
    'surprised': 'standing, both hands on cheeks, mouth open in surprise, wide eyes',
}
def best_kid(prompt, seeds, **kw):
    best = None
    for sd in seeds:
        c, meta = cutout(gen(prompt, 832, 1216, sd, **kw), 560)
        if c is None: continue
        score = (0 if meta['touches_edge'] else 1) + min(meta['area'], 0.45)
        if best is None or score > best[2]: best = (c, meta, score)
    return best
def provided(key):
    """A ready-made photo (e.g. from ChatGPT) committed in assets/provided/ wins over generating one."""
    import io, urllib.request
    p = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'provided', f'{key}.png')
    try:
        if os.path.exists(p): return Image.open(p).convert('RGB')
        u = f'https://raw.githubusercontent.com/a04032417-svg/save-pip/main/games/save-pip/assets/provided/{key}.png'
        return Image.open(io.BytesIO(urllib.request.urlopen(u, timeout=30).read())).convert('RGB')
    except Exception:
        return None
refs = {}
for kid, desc in KIDS.items():
    pr = None if TEST else provided(f'{kid}_idle')
    if pr is not None:   # the same face is then carried into every pose by IP-Adapter
        c, meta = cutout(pr, 560)
        if c is not None:
            c.save(f'{OUT}/{kid}_idle.png'); manifest['sprites'][f'{kid}_idle'] = {'file': f'{kid}_idle.png', 'w': c.width, 'h': c.height, **meta, 'source': 'provided'}
            bg = Image.new('RGB', c.size, (200, 200, 200)); bg.paste(c, mask=c.split()[-1]); refs[kid] = bg
            say('kid ref provided', kid); continue
    b = best_kid(f'{desc}, standing, facing the camera, smiling, arms relaxed, {STYLE}', [400, 401, 402, 403][:2 * N])
    if not b: say('kid ref failed', kid); continue
    b[0].save(f'{OUT}/{kid}_idle.png'); manifest['sprites'][f'{kid}_idle'] = {'file': f'{kid}_idle.png', 'w': b[0].width, 'h': b[0].height, **b[1]}
    bg = Image.new('RGB', b[0].size, (200, 200, 200)); bg.paste(b[0], mask=b[0].split()[-1]); refs[kid] = bg
say('kid refs', round(time.time() - T0))
if TEST:   # the real IP-Adapter does not fit the tiny test model; check its API is still there
    assert hasattr(pipe, 'load_ip_adapter') and hasattr(pipe, 'set_ip_adapter_scale'), 'ip-adapter API missing'
try:
    if TEST: raise RuntimeError('test mode: ip-adapter skipped')
    pipe.load_ip_adapter('h94/IP-Adapter', subfolder='sdxl_models', weight_name='ip-adapter-plus-face_sdxl_vit-h.safetensors', image_encoder_folder='models/image_encoder')
    pipe.set_ip_adapter_scale(0.55); have_ip = True
except Exception as e:
    say('ip-adapter failed', repr(e)[:200]); have_ip = False
for kid, desc in KIDS.items():
    for pose, pd in POSES.items():
        pd2 = pd.replace('his', 'her') if kid == 'girl' else pd
        kw = {'ip_adapter_image': refs[kid]} if have_ip and kid in refs else {}
        b = best_kid(f'{desc}, {pd2}, {STYLE}', [500, 501, 502][:N + 1], **kw)
        if b:
            fn = f'{kid}_{pose}.png'; b[0].save(f'{OUT}/{fn}'); manifest['sprites'][f'{kid}_{pose}'] = {'file': fn, 'w': b[0].width, 'h': b[0].height, **b[1]}
    say('kid poses', kid, round(time.time() - T0))

# ---------- contact sheet for review ----------
files = [f for f in sorted(os.listdir(OUT)) if f.endswith(('.png', '.jpg'))]
cell = 220; cols = 6; rows = (len(files) + cols - 1) // cols
sheet = Image.new('RGB', (cols * cell, rows * (cell + 18)), (60, 60, 70)); d = ImageDraw.Draw(sheet)
for i, f in enumerate(files):
    im = Image.open(f'{OUT}/{f}').convert('RGBA'); im.thumbnail((cell - 8, cell - 8))
    x, y = (i % cols) * cell, (i // cols) * (cell + 18)
    sheet.paste(Image.new('RGB', (cell - 8, cell - 8), (235, 235, 235)), (x + 4, y + 4)); sheet.paste(im, (x + 4, y + 4), im); d.text((x + 6, y + cell - 2), f, fill=(255, 255, 255))
sheet.save(f'{WORK}/contact.jpg', quality=78)
manifest['device'] = DEV; manifest['log'] = log; manifest['seconds'] = round(time.time() - T0)
json.dump(manifest, open(f'{OUT}/manifest.json', 'w'), indent=1)
say('done', manifest['seconds'])
