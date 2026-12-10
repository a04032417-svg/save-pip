"""Gemini critique of a pull request without any browser (free Google AI Studio tier).

Reads the PR diff (and CI screenshots in games/*/shots when the PR changes them), asks Gemini for a sharp
critique with a MERGE / FIX FIRST verdict, and posts it as a PR comment. Only the repository owner can
trigger it, so the free quota cannot be spent by strangers.
"""
import base64, json, os, pathlib, re, subprocess, sys, time, urllib.request, urllib.error

API = "https://generativelanguage.googleapis.com/v1beta"
# About 15k tokens: enough for one milestone slice, small enough for the free per-minute token limit.
MAX_DIFF = 60_000
FALLBACK_MODELS = ("models/gemini-flash-latest", "models/gemini-flash-lite-latest")
RETRY_AFTER = 5  # seconds; one retry only, so an exhausted daily quota fails fast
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
    with urllib.request.urlopen(req, timeout=240) as r:
        return json.load(r)


def pick_models(k):
    listed = call("models?pageSize=200", k=k).get("models", [])
    names = [m["name"] for m in listed if "generateContent" in m.get("supportedGenerationMethods", [])
             and "gemini" in m["name"] and not any(x in m["name"] for x in ("tts", "image", "embedding", "live", "audio"))]
    # The free tier has no Pro, and preview/experimental models have tighter limits: every call to them
    # was a wasted 429 before Flash-Lite answered. Stable Flash first, then Flash-Lite, three at most.
    stable = [n for n in names if not any(x in n for x in ("pro", "preview", "exp", "customtools"))]
    # The moving "-latest" alias first, then the newest versioned names (Gemini: not oldest first).
    order = lambda xs: [n for n in xs if n.endswith("-latest")] + sorted([n for n in xs if not n.endswith("-latest")], reverse=True)
    flash = order([n for n in stable if "flash" in n and "lite" not in n])
    lite = order([n for n in stable if "flash-lite" in n])
    return (flash[:2] + lite[:1]) or stable[:2]


def main():
    pr, repo = os.environ["PR"], os.environ["GITHUB_REPOSITORY"]
    extra = os.environ.get("ASK", "").strip()
    head = sh("gh", "pr", "view", pr, "--repo", repo, "--json", "headRefOid", "--jq", ".headRefOid").strip()
    marker = f"<!-- gemini-critic head={head} -->"
    # One critique per commit: asking again on the same head spends quota for the same answer.
    # "/gemini again" forces a new one (for example with a different question).
    # Only this workflow's own comments count, so nobody can fake the marker to block a critique (Codex P2).
    done = sh("gh", "api", f"repos/{repo}/issues/{pr}/comments?per_page=100", "--paginate", "--jq",
              '.[] | select(.user.login == "github-actions[bot]") | .body')
    if marker in done and not extra.lower().startswith("/gemini again"):
        print(f"already critiqued head {head[:7]}; skipped")
        return 0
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
            # A busy model list must not cost the whole critique: fall back to the stable aliases.
            models, errors = list(FALLBACK_MODELS), [f"model list: HTTP {e.code}"]
        for attempt in range(2):
            busy = False
            for model in models:
                try:
                    out = call(f"{model}:generateContent", {"contents": [{"role": "user", "parts": parts}],
                                                            "generationConfig": {"temperature": 0.2}}, k)
                    text = "".join(p.get("text", "") for p in out["candidates"][0]["content"]["parts"])
                    text = f"**Gemini critique** ({model.split('/')[-1]}, head {head[:7]})\n\n{text}\n\n{marker}"
                    break
                except (urllib.error.HTTPError, urllib.error.URLError, TimeoutError, KeyError, IndexError) as e:
                    code = getattr(e, "code", type(e).__name__)
                    # A read timeout (big image payloads) counts as busy, like 429/503 (failed on #30).
                    busy = busy or code in (429, 503) or isinstance(e, (TimeoutError, urllib.error.URLError))
                    errors.append(f"{model.split('/')[-1]}: {code}")
            if text is not None or not busy or attempt:
                break
            time.sleep(RETRY_AFTER)
        if text is None:
            text = "Gemini critic could not get an answer: " + "; ".join(errors or ["no usable model listed"])
    sh("gh", "pr", "comment", pr, "--repo", repo, "--body", text[:60000])
    print(text[:400])


if __name__ == "__main__":
    sys.exit(main())
