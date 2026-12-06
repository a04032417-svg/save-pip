"""Save Pip live-action pipeline (free Kaggle T4 x2).
Wan2.1-VACE-1.3B (Apache-2.0) turns the photoreal kid photos into short live-action clips:
 - gameplay actions (idle / surprised / scared / happy) -> background removed -> sprite-sheet animations
 - story cutscenes between worlds (mp4).
Jobs are split across the available GPUs; results are saved as soon as each clip is done."""
import os, sys, subprocess, json, time, glob, math
T0 = time.time(); BUDGET = 11 * 3600
OUT = '/kaggle/working/video'; os.makedirs(OUT, exist_ok=True)
def say(*a):
    m = f'[{int(time.time() - T0)}s] ' + ' '.join(str(x) for x in a); print(m, flush=True)
    open(f'{OUT}/log.txt', 'a').write(m + '\n')

KIDS = ['girl', 'boy']
ACTIONS = {
    'idle': 'the child stands still and smiles, breathing gently, looks left and right curiously, tiny natural movements',
    'surprised': 'the child is startled, flinches, puts both hands on the cheeks with a surprised open mouth, then looks up',
    'scared': 'the child quickly crouches down and covers the head with both arms, then peeks up nervously',
    'happy': 'the child jumps up with joy twice and cheers with both arms raised, big laugh',
}
STORY = {
    'intro': 'a happy child skips across a bright sunny park meadow carrying a small picnic basket, colorful flowers, family day out, joyful',
    'w2': 'a happy child waves from the back window of a family car driving on a sunny road through red rock canyon cliffs',
    'w3': 'a happy child helps set up a colorful tent in a forest clearing at golden sunset, warm string lights, cozy camping',
    'end': 'a happy child hugs parents in front of a glowing tent under a starry night sky with fireflies, warm and joyful',
}
STYLE_STUDIO = 'full body visible head to toe, static camera, plain light grey studio background, bright soft lighting, live action kids family video, realistic, high detail'
STYLE_STORY = 'cinematic live action kids family video, vivid cheerful colors, smooth camera movement, realistic, high detail'
NEG = 'cartoon, animation, drawing, cgi, blurry, distorted face, deformed body, extra limbs, text, watermark, logo, dark, scary, injury, static image'

def jobs():
    j = []
    for kid in KIDS:
        for a in ACTIONS: j.append(('act', kid, a))
    for kid in KIDS:
        for s in STORY: j.append(('story', kid, s))
    return j

def worker(gpu, mine):
    os.environ['CUDA_VISIBLE_DEVICES'] = str(gpu)
    import torch
    from PIL import Image
    from diffusers import WanVACEPipeline, AutoencoderKLWan, UniPCMultistepScheduler
    from diffusers.utils import export_to_video
    mid = 'Wan-AI/Wan2.1-VACE-1.3B-diffusers'
    vae = AutoencoderKLWan.from_pretrained(mid, subfolder='vae', torch_dtype=torch.float32)
    # T4 (sm75) has no bf16 fast attention: bf16 fell back to the plain attention kernel, which needs the whole
    # attention matrix in memory -> every clip ran out of GPU memory. fp16 keeps the memory-efficient kernel.
    dtype = torch.bfloat16 if torch.cuda.get_device_capability(0)[0] >= 8 else torch.float16
    pipe = WanVACEPipeline.from_pretrained(mid, vae=vae, torch_dtype=dtype)
    pipe.scheduler = UniPCMultistepScheduler.from_config(pipe.scheduler.config, flow_shift=3.0)
    # streams weights layer by layer: the umt5-xxl text encoder alone (~11 GB) filled the 15 GB T4 with whole-model offload
    pipe.enable_sequential_cpu_offload()
    try: pipe.vae.enable_tiling()
    except Exception as e: say('vae tiling unavailable', repr(e)[:120])
    say('gpu', gpu, 'loaded', torch.cuda.get_device_name(0))
    refs = {}
    for kid in KIDS:
        hits = glob.glob(f'/kaggle/input/**/{kid}_idle.png', recursive=True)
        if hits:
            im = Image.open(hits[0]).convert('RGBA'); bg = Image.new('RGB', im.size, (205, 205, 205)); bg.paste(im, mask=im.split()[-1]); refs[kid] = bg
    say('refs', list(refs))
    for kind, kid, name in mine:
        if time.time() - T0 > BUDGET: say('budget reached'); break
        ref = refs.get(kid)
        if kind == 'act': prompt, w, h, n = f'{ACTIONS[name]}, {STYLE_STUDIO}', 480, 832, 33
        else: prompt, w, h, n = f'{STORY[name]}, {STYLE_STORY}', 832, 480, 49
        kw = {'reference_images': [ref.resize((w, int(ref.height * w / ref.width)) if kind == 'act' else (int(ref.width * h / ref.height), h))]} if ref else {}
        t = time.time()
        try:
            frames = pipe(prompt=prompt, negative_prompt=NEG, height=h, width=w, num_frames=n, num_inference_steps=28, guidance_scale=5.0,
                          generator=torch.Generator('cpu').manual_seed(7), **kw).frames[0]
        except Exception as e:
            say('FAILED', kind, kid, name, repr(e)[:300]); continue
        fn = f'{OUT}/{kind}_{kid}_{name}.mp4'; export_to_video(frames, fn, fps=16)
        say('clip', kind, kid, name, f'{int(time.time() - t)}s')
        if kind == 'act': sheet(frames, f'{kid}_{name}')

def sheet(frames, key):
    """Background-removed, stable-anchored frame animation packed into a sprite sheet."""
    from rembg import remove, new_session
    from PIL import Image
    import numpy as np
    sess = new_session('isnet-general-use')
    cut = [remove(f if isinstance(f, Image.Image) else Image.fromarray((np.asarray(f) * 255).astype('uint8')), session=sess) for f in frames[::2]]
    boxes = [c.split()[-1].point(lambda v: 255 if v > 24 else 0).getbbox() for c in cut]
    boxes = [b for b in boxes if b]
    if not boxes: say('no subject', key); return
    x0, y0 = min(b[0] for b in boxes), min(b[1] for b in boxes); x1, y1 = max(b[2] for b in boxes), max(b[3] for b in boxes)
    H = 300; W = int((x1 - x0) * H / (y1 - y0)); cols = 6; rows = math.ceil(len(cut) / cols)
    sh = Image.new('RGBA', (cols * W, rows * H), (0, 0, 0, 0))
    for i, c in enumerate(cut): sh.paste(c.crop((x0, y0, x1, y1)).resize((W, H), Image.LANCZOS), ((i % cols) * W, (i // cols) * H))
    sh.save(f'{OUT}/sheet_{key}.webp', quality=82, method=5)
    json.dump({'frames': len(cut), 'w': W, 'h': H, 'cols': cols, 'fps': 8}, open(f'{OUT}/sheet_{key}.json', 'w'))
    say('sheet', key, len(cut), W, H)

if __name__ == '__main__':
    if len(sys.argv) > 1:  # child process: python gen_video.py <gpu> <job-indices>
        g = int(sys.argv[1]); idx = [int(x) for x in sys.argv[2].split(',') if x]
        try: worker(g, [jobs()[i] for i in idx])
        except BaseException as e:
            import traceback; say('WORKER CRASH', g, repr(e)[:300], traceback.format_exc()[-600:]); raise
        sys.exit(0)
    subprocess.run([sys.executable, '-m', 'pip', 'install', '-q', 'diffusers>=0.35.1', 'transformers>=4.49', 'accelerate', 'ftfy', 'imageio', 'imageio-ffmpeg', 'rembg>=2.0.62', 'onnxruntime-gpu'], check=False)
    import torch
    # one worker: each worker holds the whole pipeline in RAM (~15 GB); two of them exceeded Kaggle's ~29 GB and one died silently
    n = 1; J = jobs(); say('gpus', torch.cuda.device_count(), 'workers', n, 'jobs', len(J))
    procs = [subprocess.Popen([sys.executable, __file__, str(g), ','.join(str(i) for i in range(len(J)) if i % n == g)]) for g in range(n)]
    for g, p in enumerate(procs): p.wait(); say('worker', g, 'exit code', p.returncode)
    files = sorted(os.listdir(OUT)); json.dump({'files': files, 'seconds': int(time.time() - T0)}, open(f'{OUT}/manifest.json', 'w'), indent=1)
    say('done', len(files))
