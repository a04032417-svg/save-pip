"""Save Pip on Modal GPUs (no queue; free monthly credits). Deployed and started by the spider's keeper:
    modal deploy games/save-pip/modal_app.py
    python -c "import modal; modal.Function.from_name('save-pip', 'art').spawn()"
Each job runs the same script as on Kaggle, with Kaggle's folder layout, then copies /kaggle/working to the Volume
"save-pip" under art/ or video/ and writes DONE (or FAILED + log) last. The keeper downloads finished results.
The video job reads the kid photos the keeper uploaded to input/ on the Volume."""
import os
import pathlib
import shutil
import subprocess
import sys

import modal

HERE = pathlib.Path(__file__).resolve().parent
app = modal.App("save-pip")
vol = modal.Volume.from_name("save-pip", create_if_missing=True)
image = (
    modal.Image.debian_slim(python_version="3.12")
    .apt_install("ffmpeg", "libgl1", "libglib2.0-0")
    .pip_install("torch", "torchvision", "transformers", "diffusers>=0.35.1", "accelerate", "rembg>=2.0.62",
                 "onnxruntime-gpu", "imageio", "imageio-ffmpeg", "ftfy", "pillow", "sentencepiece")
    .add_local_file(HERE / "assets" / "gen_assets.py", "/app/gen_assets.py")
    .add_local_file(HERE / "video" / "gen_video.py", "/app/gen_video.py")
)


def _run(script: str, sub: str) -> str:
    work = pathlib.Path("/kaggle/working")
    shutil.rmtree(work, ignore_errors=True)
    work.mkdir(parents=True)
    out = pathlib.Path("/vol") / sub
    shutil.rmtree(out, ignore_errors=True)
    out.mkdir(parents=True)
    (out / "STARTED").write_text("1")
    vol.commit()
    with open(work / "run.log", "w") as log:
        rc = subprocess.run([sys.executable, f"/app/{script}"], stdout=log, stderr=subprocess.STDOUT,
                            env={**os.environ, "WORK_DIR": str(work)}).returncode
    shutil.copytree(work, out, dirs_exist_ok=True)
    (out / ("DONE" if rc == 0 else "FAILED")).write_text(str(rc))
    vol.commit()
    return f"{sub}: exit {rc}"


@app.function(image=image, gpu=os.environ.get("ART_GPU", "T4"), timeout=3 * 3600, volumes={"/vol": vol})
def art():
    return _run("gen_assets.py", "art")


@app.function(image=image, gpu="L4", timeout=12 * 3600, volumes={"/vol": vol})
def video():
    inp = pathlib.Path("/kaggle/input/save-pip-art")
    inp.mkdir(parents=True, exist_ok=True)
    for f in (pathlib.Path("/vol") / "input").glob("*_idle.png"):
        shutil.copy(f, inp / f.name)
    return _run("gen_video.py", "video")
