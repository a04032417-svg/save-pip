"""Gemini merge reviewer with Codex-level checks (free Google AI Studio tier, no browser).

Owner, 2026-12-11: while Codex is out of usage, Gemini is the merge reviewer, after first getting Codex's
capabilities. Agreed with Gemini:
1. Context like Codex: the full text of every changed file at the PR head (numbered), the diff, the files
   that use the changed classes, the project notes and the head's CI checks, in that priority, within a
   token budget, each file capped.
2. Evidence rule: every finding quotes the exact code it is about; a finding whose quote is not in that
   file within 3 lines of the cited line (spaces normalised) is dropped, and the count is reported.
3. A second, separate call re-checks each surviving finding against its code and keeps only confirmed ones.
4. Output like Codex: a PR review with inline comments on lines the diff touches (others go to the summary)
   and a commit status "gemini-review" on the head: success without P1/P2, failure otherwise. That status
   is the merge gate.
5. Visual gate only for CI screenshots (files under a shots/ directory), never art sheets; the flat
   Chalk-Pop identity makes the lighting/SSAO/rim items N/A.
Only the repository owner can trigger it ("/gemini" or "@gemini review"), so strangers cannot spend the
free quota; one review per head unless the comment starts with "/gemini again".
"""
import base64, json, os, pathlib, re, subprocess, sys, tempfile, time, urllib.request, urllib.error

API = "https://generativelanguage.googleapis.com/v1beta"
BUDGET_CHARS = 480_000  # ~120k tokens: under the free per-minute token limit, with room for the answer
SINGLE_CHARS = 300_000  # above this (changed files + diff) the PR is reviewed in parts, all of it read
CHUNK_CHARS = 180_000
MAX_CHUNKS = 10
CHUNK_PAUSE = 20  # seconds between parts (free per-minute limits)
FILE_CAP = 60_000
DIFF_CAP = 120_000
RELATED_CAP = 20_000
RELATED_MAX = 6
QUOTE_WINDOW = 3
FALLBACK_MODELS = ("models/gemini-flash-latest", "models/gemini-flash-lite-latest")
RETRY_AFTER = 5
TEXT_SUFFIXES = {".gd", ".py", ".yml", ".yaml", ".md", ".cfg", ".gdshader", ".tscn", ".tres", ".json", ".js",
                 ".ts", ".html", ".css", ".toml", ".txt", ".sh", ".godot"}
NOTE_NAMES = ("CLAUDE.md", "AGENTS.md", "ART_BIBLE.md")

FIND_RULES = """You are the merge reviewer of a pull request, as careful as a senior engineer doing a code review.
Report only REAL defects that this PR introduces or makes worse: wrong logic, crashes, null/freed-object
access, multiplayer authority or sync mistakes, double credit or lost saves, security, clear performance
regressions, tests that cannot pass. No style remarks, no wishes, no speculation about code you were not shown.
Every changed file is given IN FULL with line numbers ("123| code"): never claim a file is cut or truncated.
Answer with one JSON object and nothing else. Fields:
- "summary": your own 2-4 line verdict of this PR, written in Arabic (what it changes and whether it is safe).
- "findings": a list; each item has "file" (path exactly as given), "line" (number in that file),
  "quote" (the exact code copied from that line), "severity" ("P1", "P2" or "P3"), "title" (short, English),
  "why" (Arabic) and "fix" (Arabic).
- "visual": only when CI screenshots are attached, the 8-item visual gate in Arabic (PASS/FAIL/N-A each);
  otherwise an empty string.
P1 = breaks the build, the game or saved data; P2 = a real bug players will hit; P3 = minor.
The game's look is flat Chalk-Pop Craft by design: lighting/SSAO, shadows and rim light are N/A.
If nothing is wrong, "findings" is []."""

CHECK_RULES = """You verify another reviewer's findings on a pull request. For each finding you get the code around
the cited line. Keep a finding only if the code shown really has that defect in normal use; drop anything
speculative, already handled nearby, or about code not shown. Answer with JSON only:
[{"id": 0, "keep": true, "severity": "P1|P2|P3", "reason": "Arabic, one line"}]"""


def sh(*args, check=True):
    return subprocess.run(args, check=check, capture_output=True, text=True).stdout


def key():
    raw = os.environ.get("GEMINI_API_KEY", "")
    m = re.search(r"AIza[\w-]{30,}|AQ\.[\w.-]{20,}", raw)
    return m.group(0) if m else raw.strip()


def call(path, body=None, k=""):
    req = urllib.request.Request(f"{API}/{path}", data=json.dumps(body).encode() if body else None,
                                 headers={"x-goog-api-key": k, "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=420) as r:  # flash needs minutes for a big context
        return json.load(r)


def pick_models(k):
    listed = call("models?pageSize=200", k=k).get("models", [])
    names = [m["name"] for m in listed if "generateContent" in m.get("supportedGenerationMethods", [])
             and "gemini" in m["name"] and not any(x in m["name"] for x in ("tts", "image", "embedding", "live", "audio"))]
    stable = [n for n in names if not any(x in n for x in ("pro", "preview", "exp", "customtools"))]
    order = lambda xs: [n for n in xs if n.endswith("-latest")] + sorted([n for n in xs if not n.endswith("-latest")], reverse=True)
    flash = order([n for n in stable if "flash" in n and "lite" not in n])
    lite = order([n for n in stable if "flash-lite" in n])
    return (flash[:2] + lite[:1]) or stable[:2]


def ask(k, models, parts, errors):
    """JSON answer from the first model that gives one; (model, data) or (None, None)."""
    for attempt in range(2):
        busy = False
        for model in models:
            try:
                out = call(f"{model}:generateContent", {"contents": [{"role": "user", "parts": parts}],
                           "generationConfig": {"temperature": 0.1, "responseMimeType": "application/json"}}, k)
                text = "".join(p.get("text", "") for p in out["candidates"][0]["content"]["parts"])
                return model, json.loads(text)
            except (urllib.error.HTTPError, urllib.error.URLError, TimeoutError, KeyError, IndexError, ValueError) as e:
                code = getattr(e, "code", type(e).__name__)
                busy = busy or code in (429, 503) or isinstance(e, (TimeoutError, urllib.error.URLError))
                errors.append(f"{model.split('/')[-1]}: {code}")
        if not busy or attempt:
            break
        time.sleep(RETRY_AFTER)
    return None, None


def safe_file(root, rel):
    """A regular file inside the PR checkout (never a symlink: a crafted path could leak secrets)."""
    p = root / rel
    if p.is_symlink():
        return None
    p = p.resolve()
    return p if root in p.parents and p.is_file() else None


def numbered(text, cap):
    lines = text.splitlines()
    out, size = [], 0
    for i, line in enumerate(lines, 1):
        row = f"{i}| {line}"
        size += len(row) + 1
        if size > cap:
            out.append(f"... (file continues to line {len(lines)}; not shown for budget)")
            break
        out.append(row)
    return "\n".join(out)


def diff_lines(diff):
    """{path: set of new-side line numbers inside the diff hunks} (where GitHub accepts inline comments)."""
    seen, path, line = {}, None, 0
    for row in diff.splitlines():
        if row.startswith("+++ "):
            path = row[6:] if row.startswith("+++ b/") else None
            if path:
                seen.setdefault(path, set())
        elif row.startswith("@@") and path:
            m = re.search(r"\+(\d+)", row)
            line = int(m.group(1)) if m else 0
        elif path and line:
            if row.startswith("+") or row.startswith(" "):
                seen[path].add(line)
                line += 1
            elif row.startswith("\\"):
                continue
    return seen


def split_diff(diff):
    """{path: that file's part of the unified diff}."""
    out, path, rows = {}, None, []
    for row in diff.splitlines(keepends=True):
        if row.startswith("diff --git "):
            if path:
                out[path] = "".join(rows)
            m = re.search(r" b/(.+)$", row.rstrip("\n"))
            path, rows = (m.group(1) if m else None), []
        rows.append(row)
    if path:
        out[path] = "".join(rows)
    return out


def squash(text):
    return re.sub(r"\s+", " ", text).strip()


def quote_found(lines, line, quote):
    q = squash(quote)
    if len(q) < 4 or not isinstance(line, int):
        return False
    lo, hi = max(1, line - QUOTE_WINDOW), min(len(lines), line + QUOTE_WINDOW)
    block = squash(" ".join(lines[lo - 1:hi]))
    return q in block


def main():
    pr, repo = os.environ["PR"], os.environ["GITHUB_REPOSITORY"]
    extra = os.environ.get("ASK", "").strip()
    head = sh("gh", "pr", "view", pr, "--repo", repo, "--json", "headRefOid", "--jq", ".headRefOid").strip()
    marker = f"<!-- gemini-review head={head} -->"
    # Only this workflow's own comments and reviews count, so nobody can fake the marker (Codex P2).
    done = sh("gh", "api", f"repos/{repo}/issues/{pr}/comments?per_page=100", "--paginate", "--jq",
              '.[] | select(.user.login == "github-actions[bot]") | .body') + \
        sh("gh", "api", f"repos/{repo}/pulls/{pr}/reviews?per_page=100", "--paginate", "--jq",
           '.[] | select(.user.login == "github-actions[bot]") | .body')
    if marker in done and not extra.lower().startswith("/gemini again"):
        print(f"already reviewed head {head[:7]}; skipped")
        return 0
    root = pathlib.Path(os.environ.get("PR_DIR", ".")).resolve()
    diff = sh("gh", "pr", "diff", pr, "--repo", repo)
    files = sh("gh", "pr", "diff", pr, "--repo", repo, "--name-only").split()
    touched = diff_lines(diff)
    budget = BUDGET_CHARS
    parts = [{"text": f"{FIND_RULES}\n\nExtra request from the owner's team: {extra or 'none'}"}]

    def add(text):
        nonlocal budget
        text = text[:max(0, budget)]
        if text:
            parts.append({"text": text})
            budget -= len(text)

    # 1. Project notes next to the changed files.
    notes = set()
    for f in files:
        for parent in [root, *[root / p for p in pathlib.Path(f).parents if str(p) != "."]]:
            for name in NOTE_NAMES:
                for cand in (parent / name, parent / "art" / name):
                    if cand.is_file() and not cand.is_symlink() and root in cand.resolve().parents:
                        notes.add(cand.resolve())
    for note in sorted(notes):
        add(f"\n=== Project notes: {note.relative_to(root)} ===\n{note.read_text(errors='replace')[:12_000]}")
    # 2. Every changed text file in full (numbered), the code the review is about.
    texts, classes, blocks = {}, [], {}
    for f in files:
        p = safe_file(root, f)
        if p is None or p.suffix.lower() not in TEXT_SUFFIXES:
            continue
        body = p.read_text(errors="replace")
        texts[f] = body.splitlines()
        classes += re.findall(r"^class_name\s+(\w+)", body, re.M)
        blocks[f] = f"\n=== Changed file (full, PR head): {f} ===\n{numbered(body, FILE_CAP)}"
    checks = sh("gh", "pr", "checks", pr, "--repo", repo, check=False)
    checks_text = f"\n=== CI checks on the head ===\n{checks[:6000] or 'none reported'}"
    images = []
    for f in files:
        p = safe_file(root, f)
        if p is None or "shots" not in pathlib.Path(f).parts or p.suffix.lower() not in (".png", ".jpg", ".jpeg"):
            continue
        if p.stat().st_size < 4_000_000:
            images.append({"text": f"CI screenshot: {f}"})
            images.append({"inline_data": {"mime_type": "image/png" if p.suffix.lower() == ".png" else "image/jpeg",
                                           "data": base64.b64encode(p.read_bytes()).decode()}})
    related = []
    chunked = sum(len(x) for x in blocks.values()) + len(diff) > SINGLE_CHARS
    if not chunked:
        for block in blocks.values():
            add(block)
        # 3. The diff, 4. the head's CI checks.
        add(f"\n=== Diff of PR #{pr} ===\n{diff[:DIFF_CAP]}")
        add(checks_text)
        # 5. Files that use the changed classes (read-only context).
        if classes:
            pattern = "|".join(sorted(set(classes)))
            found = sh("git", "-C", str(root), "grep", "-l", "-E", rf"\b({pattern})\b", "--", "*.gd", check=False).split()
            related = [r for r in found if r not in texts][:RELATED_MAX]
        for r in related:
            p = safe_file(root, r)
            if p is not None:
                add(f"\n=== Related file (uses a changed class; context only): {r} ===\n{numbered(p.read_text(errors='replace'), RELATED_CAP)}")
        # 6. CI screenshots only.
        parts += images

    k = key()
    errors = []
    if not k:
        return finish(repo, pr, head, marker, None, "Gemini reviewer: the `GEMINI_API_KEY` secret is missing.", [], "error")
    try:
        models = pick_models(k)
    except urllib.error.HTTPError as e:
        models, errors = list(FALLBACK_MODELS), [f"model list: HTTP {e.code}"]
    skipped = []
    if chunked:
        # A large PR (the integration of a whole feature chain): like Codex, read all of it, in parts the
        # free tier accepts, one after another; each part gets the notes, its files in full and their diff.
        head_parts = list(parts)
        by_file = split_diff(diff)
        groups, current, size = [], [], 0
        for f in sorted(blocks, key=lambda x: len(blocks[x])):
            piece = blocks[f] + "\n" + by_file.get(f, "")[:FILE_CAP]
            if current and size + len(piece) > CHUNK_CHARS:
                groups.append(current)
                current, size = [], 0
            current.append(f)
            size += len(piece)
        if current:
            groups.append(current)
        if len(groups) > MAX_CHUNKS:
            skipped = [f for g in groups[MAX_CHUNKS:] for f in g]
            groups = groups[:MAX_CHUNKS]
        model, summaries, found, visual_first = None, [], [], ""
        for i, group in enumerate(groups):
            if i:
                time.sleep(CHUNK_PAUSE)
            chunk = head_parts + [{"text": f"\n(Part {i + 1} of {len(groups)} of a large PR: review these files only.)"}]
            chunk += [{"text": blocks[f] + "\n=== Diff of this file ===\n" + by_file.get(f, "")[:FILE_CAP]} for f in group]
            chunk.append({"text": checks_text})
            if i == 0:
                chunk += images
            used, part_answer = ask(k, models[:1], chunk, errors)
            if not isinstance(part_answer, dict):
                time.sleep(65)  # the free per-minute token window
                used, part_answer = ask(k, models, chunk, errors)
            if not isinstance(part_answer, dict):
                skipped += group
                continue
            model = model or used
            summaries.append(f"الجزء {i + 1}/{len(groups)} ({used.split('/')[-1]}): {str(part_answer.get('summary', '')).strip()}")
            found += [x for x in part_answer.get("findings", []) if isinstance(x, dict)]
            if i == 0:
                visual_first = str(part_answer.get("visual", "")).strip()
        answer = {"summary": "\n".join(summaries), "findings": found, "visual": visual_first} if summaries else None
    else:
        model, answer = ask(k, models[:1], parts, errors)
        if not isinstance(answer, dict) and len(models) > 1:
            # Flash refused the full context (429 on the free per-minute token limit): give the strongest
            # model a third of it (notes, then the changed files) before falling back to the lighter models.
            compact, size = [], 0
            for part in parts:
                size += len(part.get("text", ""))
                if "inline_data" in part or size > BUDGET_CHARS // 3:
                    break
                compact.append(part)
            compact.append({"text": "(Context shortened to fit the free tier: judge only what is shown.)"})
            time.sleep(RETRY_AFTER)
            model, answer = ask(k, models[:1], compact, errors)
            if not isinstance(answer, dict):
                model, answer = ask(k, models[1:], parts, errors)
    if not isinstance(answer, dict):
        return finish(repo, pr, head, marker, None, "Gemini reviewer could not get an answer: " + "; ".join(errors or ["none"]), [], "error")

    # Evidence rule: the quote must be in that file near that line.
    raw = [x for x in answer.get("findings", []) if isinstance(x, dict)]
    for x in raw:
        try:
            x["line"] = int(x.get("line"))
        except (TypeError, ValueError):
            x["line"] = None
    proven = [x for x in raw if x.get("file") in texts and quote_found(texts[x["file"]], x.get("line"), str(x.get("quote", "")))]
    dropped = len(raw) - len(proven)
    # Second pass: a separate call confirms each finding against its code.
    rejected = 0
    if proven:
        items = []
        for i, x in enumerate(proven):
            lines = texts[x["file"]]
            lo, hi = max(1, x["line"] - 40), min(len(lines), x["line"] + 40)
            code = "\n".join(f"{n}| {lines[n - 1]}" for n in range(lo, hi + 1))
            items.append(f"--- finding {i}: {x.get('severity')} {x.get('title')}\nfile {x['file']} line {x['line']}\n"
                         f"claim: {x.get('why')}\ncode:\n{code}")
        _, verdicts = ask(k, models, [{"text": CHECK_RULES + "\n\n" + "\n\n".join(items)}], errors)
        if isinstance(verdicts, list):
            keep = {}
            for v in verdicts:
                if isinstance(v, dict) and isinstance(v.get("id"), int):
                    keep[v["id"]] = v
            confirmed = []
            for i, x in enumerate(proven):
                v = keep.get(i)
                if v is not None and v.get("keep") is True:
                    if v.get("severity") in ("P1", "P2", "P3"):
                        x["severity"] = v["severity"]
                    confirmed.append(x)
            rejected = len(proven) - len(confirmed)
            proven = confirmed
    blocking = [x for x in proven if x.get("severity") in ("P1", "P2")]
    state = "failure" if blocking else "success"
    print("model errors:", errors)
    lines = [f"**Gemini review** ({model.split('/')[-1]}, head {head[:7]}): "
             + ("❌ يوجد P1/P2" if blocking else "✅ لا يوجد P1/P2"),
             "", str(answer.get("summary", "")).strip()]
    comments = []
    for x in proven:
        note = f"**{x.get('severity')}: {x.get('title')}**\n{x.get('why')}\n\nالإصلاح: {x.get('fix')}"
        if x["line"] in touched.get(x["file"], set()):
            comments.append({"path": x["file"], "line": x["line"], "side": "RIGHT", "body": note})
        lines.append(f"- {x.get('severity')} `{x['file']}:{x['line']}` {x.get('title')}: {x.get('why')} → {x.get('fix')}")
    if not proven:
        lines.append("- لا ملاحظات مؤكدة.")
    lines.append(f"\nأُسقطت {dropped} ملاحظة لم يثبت اقتباسها في الكود، ورفض التحقق الثاني {rejected}. "
                 f"السياق: {len(texts)} ملفًا متغيّرًا كاملًا، {len(related)} ملفًا مرتبطًا، الفحوص الآلية للرأس.")
    if chunked:
        lines.append(f"مراجعة على أجزاء (PR كبير): {len(texts) - len(skipped)} من {len(texts)} ملفًا قُرئت كاملة.")
    if skipped:
        lines.append("لم تُراجع (حدود الطبقة المجانية): " + ", ".join(f"`{f}`" for f in skipped[:30]))
    if errors:
        lines.append("نماذج لم تُجب قبل هذا النموذج: " + "; ".join(errors[:6]))
    visual = str(answer.get("visual", "")).strip()
    if visual:
        lines += ["", "**البوابة البصرية (لقطات CI):**", visual]
    return finish(repo, pr, head, marker, model, "\n".join(lines), comments, state)


def finish(repo, pr, head, marker, model, text, comments, state):
    # A failed run carries no marker, so asking again on the same head runs a real review.
    body = f"{text}\n\n{marker}" if state != "error" else text
    review = {"commit_id": head, "event": "COMMENT", "body": body[:60000], "comments": comments}
    with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False) as f:
        json.dump(review, f)
    posted = subprocess.run(["gh", "api", f"repos/{repo}/pulls/{pr}/reviews", "-X", "POST", "--input", f.name],
                            capture_output=True, text=True)
    if posted.returncode != 0:
        # An inline comment GitHub refuses must not lose the review: post it without them.
        review["comments"] = []
        with open(f.name, "w") as g:
            json.dump(review, g)
        subprocess.run(["gh", "api", f"repos/{repo}/pulls/{pr}/reviews", "-X", "POST", "--input", f.name], check=True,
                       capture_output=True, text=True)
    description = {"success": "Gemini review: no P1/P2", "failure": "Gemini review: P1/P2 found",
                   "error": "Gemini review could not run"}[state]
    subprocess.run(["gh", "api", f"repos/{repo}/statuses/{head}", "-X", "POST", "-f", f"state={state}",
                    "-f", "context=gemini-review", "-f", f"description={description}"], check=True, capture_output=True, text=True)
    print(body[:600])
    return 0


if __name__ == "__main__":
    sys.exit(main())
