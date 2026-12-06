"""AniGen (MIT, VAST-AI) on a free Kaggle GPU: the kids' photos -> rigged 3D characters (mesh.glb with skeleton+skin).
AniGen asks for 18 GB; a T4 has 16 GB, so if the plain run runs out of memory the models are CPU-offloaded
(weights stream to the GPU per layer) and the run is repeated."""
import os, sys, subprocess, glob, shutil, json, time, urllib.request, traceback
T0 = time.time(); OUT = '/kaggle/working/anigen'; os.makedirs(OUT, exist_ok=True)
def say(*a):
    m = f'[{int(time.time() - T0)}s] ' + ' '.join(str(x) for x in a); print(m, flush=True); open(f'{OUT}/log.txt', 'a').write(m + '\n')
def sh(c):
    say('$', c[:160]); r = subprocess.run(c, shell=True, capture_output=True, text=True)
    open(f'{OUT}/setup.log', 'a').write(f'$ {c}\n{r.stdout[-6000:]}\n{r.stderr[-6000:]}\n'); say('rc', r.returncode); return r.returncode
W = '/kaggle/temp/AniGen'
if not os.path.isdir(W): sh(f'git clone --recurse-submodules --depth 1 https://github.com/VAST-AI-Research/AniGen {W}')
os.chdir(W)
sh('bash -c "source ./setup.sh --basic"')
sh(f'{sys.executable} -m pip install -q huggingface_hub accelerate')
inp = '/kaggle/temp/in'; os.makedirs(inp, exist_ok=True)
for k in ('boy_idle', 'girl_idle'):
    urllib.request.urlretrieve(f'https://raw.githubusercontent.com/a04032417-svg/save-pip/main/games/save-pip/assets/provided/{k}.png', f'{inp}/{k}.png')
sys.path.insert(0, W)
import torch
say('gpu', torch.cuda.get_device_name(0), round(torch.cuda.get_device_properties(0).total_memory / 2**30, 1), 'GB')
from anigen.utils.ckpt_utils import ensure_ckpts
ensure_ckpts(); say('ckpts ready')
from anigen.pipelines.anigen_image_to_3d import AnigenImageTo3DPipeline
from PIL import Image
def run(offload):
    torch.cuda.empty_cache()
    p = AnigenImageTo3DPipeline.from_pretrained(ss_flow_path='ckpts/anigen/ss_flow_solo', slat_flow_path='ckpts/anigen/slat_flow_auto', device='cuda', use_ema=False)
    if offload:
        from accelerate import cpu_offload
        for m in p.models.values():
            if isinstance(m, torch.nn.Module): cpu_offload(m, execution_device=torch.device('cuda'))
        type(p).device = property(lambda self: torch.device('cuda'))
    else:
        p.cuda()
    say('loaded', 'offload' if offload else 'gpu')
    for f in sorted(glob.glob(f'{inp}/*.png')):
        name = os.path.splitext(os.path.basename(f))[0]; d = f'{OUT}/{name}'; os.makedirs(d, exist_ok=True); t = time.time()
        o = p.run(Image.open(f), seed=42, cfg_scale_ss=7.5, cfg_scale_slat=3.0, joints_density=1, output_glb=f'{d}/mesh.glb')
        o['processed_image'].save(f'{d}/processed_image.png'); say('done', name, f'{int(time.time() - t)}s', os.path.getsize(f'{d}/mesh.glb'))
try:
    run(False)
except torch.cuda.OutOfMemoryError as e:
    say('OOM on plain run -> retry with CPU offload', repr(e)[:200]); import gc; gc.collect()
    try: run(True)
    except Exception: say('FAILED offload', traceback.format_exc()[-1500:])
except Exception:
    say('FAILED', traceback.format_exc()[-1500:])
json.dump({'files': sorted(glob.glob(f'{OUT}/**/*', recursive=True)), 'seconds': int(time.time() - T0)}, open(f'{OUT}/manifest.json', 'w'), indent=1)
say('end')
