"""Reliable clock for the projects, on Modal (GitHub's scheduler skipped most runs, and the private repo's free
Actions minutes ran out). Every hour (Modal's free tier without a card is $1/month: an hourly CPU tick costs
well under that):
  1. asks GitHub to run this repo's `keeper` workflow (public repo: Actions minutes are free);
  2. runs one cycle of the private repo's own controller (ops/cycle.sh) here on Modal CPU; its output stays in
     Modal's private logs.
Needs the Modal secret "ci" with GITHUB_TOKEN (fine-grained: contents + actions read/write on save-pip and
commerce-intel), KAGGLE_API_TOKEN and GEMINI_API_KEY. Deployed by .github/workflows/deploy-ticker.yml."""
import os
import subprocess

import modal

app = modal.App("ticker")
image = (modal.Image.debian_slim(python_version="3.12").apt_install("git")
         .pip_install("kaggle>=1.8", "six", "httpx", "beautifulsoup4", "lxml", "numpy"))
OWNER = "a04032417-svg"


def _say(*a):
    print(*a, flush=True)


@app.function(image=image, secrets=[modal.Secret.from_name("ci")], schedule=modal.Period(hours=1),
              timeout=25 * 60, max_containers=1, cpu=0.25, memory=1024)
def tick():
    import httpx
    tok = os.environ["GITHUB_TOKEN"].strip()
    h = {"Authorization": f"Bearer {tok}", "Accept": "application/vnd.github+json"}
    r = httpx.post(f"https://api.github.com/repos/{OWNER}/save-pip/actions/workflows/keeper.yml/dispatches",
                   headers=h, json={"ref": "main"}, timeout=30)
    _say("game keeper dispatch:", r.status_code)
    d = "/tmp/ci"
    subprocess.run(["rm", "-rf", d])
    c = subprocess.run(["git", "clone", "-q", "--depth", "1", f"https://x-access-token:{tok}@github.com/{OWNER}/commerce-intel", d],
                       capture_output=True, text=True)
    if c.returncode:
        _say("clone failed:", c.stderr.replace(tok, "***")[-300:])
        return
    p = subprocess.run(["bash", "ops/cycle.sh"], cwd=d, capture_output=True, text=True,
                       env={**os.environ, "PT_CACHE": "/tmp/ptc"})
    out = (p.stdout + p.stderr).replace(tok, "***")
    _say("private cycle exit", p.returncode)
    _say(out[-3000:])


