"""Gemini critique of a pull request without any browser (free Google AI Studio tier).

Reads the PR diff (and CI screenshots in games/*/shots when the PR changes them), asks Gemini for a sharp
critique with a MERGE / FIX FIRST verdict, and posts it as a PR comment. Only the repository owner can
trigger it, so the free quota cannot be spent by strangers.
"""
import base64, json, os, pathlib, re, subprocess, sys, urllib.request, urllib.error

API = "https://generativelanguage.googleapis.com/v1beta"
MAX_DIFF = 120_000
RULES = """You are the strict reviewer in a three-agent team (Claude and Codex write code, you critique).
Answer in Arabic, short. Sections:
A) Concrete bugs or risks (file:line where possible), or "none".
B) Test gaps.
C) For screenshots, if any: 8-item visual gate (lighting/SSAO, shadows, materials, foliage, water+foam,
   rim light, UI/HUD, camera) PASS/FAIL each, plus readability of the monster warnings.
D) Verdict: MERGE or FIX FIRST, with the exact fixes in priority order.
Judge only what the diff and images show; say what you could not check."""


def sh(*args):
    return subprocess.run(args, check=True, capture_output=True, text=True).stdout


def key():
    raw = os.environ.get("GEMINI_API_KEY", "")
    m = re.search(r"AIza[\w-]{30,}|AQ\.[\w.-]{20,}", raw)
    return m.group(0) if m else raw.strip()


def call(path, body=None, k=""):
    req = urllib.request.Request(f"{API}/{path}", data=json.dumps(body).encode() if body else None,
                                 headers={"x-goog-api-key": k, "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=120) as r:
        return json.load(r)


def pick_models(k):
    listed = call("models?pageSize=200", k=k).get("models", [])
    names = [m["name"] for m in listed if "generateContent" in m.get("supportedGenerationMethods", [])
             and "gemini" in m["name"] and not any(x in m["name"] for x in ("tts", "image", "embedding", "live", "audio"))]
    pro = sorted([n for n in names if "pro" in n], reverse=True)
    flash = sorted([n for n in names if "flash" in n and "lite" not in n], reverse=True)
    rest = [n for n in names if n not in pro + flash]
    # Two of each family at most, so a Flash fallback is always tried when Pro is closed to the free tier.
    return pro[:2] + flash[:2] + rest[:1]


def main():
    pr, repo = os.environ["PR"], os.environ["GITHUB_REPOSITORY"]
    extra = os.environ.get("ASK", "").strip()
    diff = sh("gh", "pr", "diff", pr, "--repo", repo)[:MAX_DIFF]
    files = sh("gh", "pr", "diff", pr, "--repo", repo, "--name-only").split()
    parts = [{"text": f"{RULES}\n\nExtra request from the owner's team: {extra or 'none'}\n\nPR #{pr} diff:\n{diff}"}]
    root = pathlib.Path(os.environ.get("PR_DIR", ".")).resolve()
    for f in files:
        p = (root / f)
        # Never follow a symlink or leave the PR checkout: a crafted "screenshot" could point at
        # /proc/self/environ and leak the token or the key (Codex P1).
        if p.is_symlink():
            continue
        p = p.resolve()
        if root not in p.parents or not p.is_file():
            continue
        if p.suffix.lower() in (".png", ".jpg", ".jpeg") and p.stat().st_size < 4_000_000:
            mime = "image/png" if p.suffix.lower() == ".png" else "image/jpeg"
            parts.append({"text": f"Screenshot: {f}"})
            parts.append({"inline_data": {"mime_type": mime, "data": base64.b64encode(p.read_bytes()).decode()}})
    k = key()
    if not k:
        text = "Gemini critic: the `GEMINI_API_KEY` secret is missing in this repository, so no critique was run."
    else:
        text, errors = None, []
        try:
            models = pick_models(k)
        except urllib.error.HTTPError as e:
            models, errors = [], [f"model list: HTTP {e.code}"]
        for model in models:
            try:
                out = call(f"{model}:generateContent", {"contents": [{"role": "user", "parts": parts}],
                                                        "generationConfig": {"temperature": 0.2}}, k)
                text = "".join(p.get("text", "") for p in out["candidates"][0]["content"]["parts"])
                text = f"**Gemini critique** ({model.split('/')[-1]})\n\n{text}"
                break
            except (urllib.error.HTTPError, KeyError, IndexError) as e:
                errors.append(f"{model.split('/')[-1]}: {getattr(e, 'code', type(e).__name__)}")
        if text is None:
            text = "Gemini critic could not get an answer: " + "; ".join(errors or ["no usable model listed"])
    sh("gh", "pr", "comment", pr, "--repo", repo, "--body", text[:60000])
    print(text[:400])


if __name__ == "__main__":
    sys.exit(main())
