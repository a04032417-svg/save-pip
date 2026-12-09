"""Quality gate: nothing ships unless it beats the competitors.

    python quality/gate.py --rubric game_screenshot --candidate path.png [--out report.json]

How it judges (Gemini vision, temperature 0, no Claude):
  * reference images of real competitor products are fetched at run time (Steam's public store API for games,
    see competitors.json); they are never committed;
  * the candidate is compared BLIND with every reference, twice (A/B, then B/A), on the rubric's criteria;
  * PASS only if the candidate wins against every reference in both orders, loses no critical criterion,
    and its own overall score is >= the rubric's minimum. Anything else is REJECT, with the concrete gaps.
Exit code 1 on REJECT, 2 when no judge is available (counts as not passed).
The key comes from GEMINI_API_KEY, or else from the Modal function ticker.judge (Modal secret "ci")."""
import argparse
import base64
import io
import json
import os
import pathlib
import random
import re
import sys

import httpx

HERE = pathlib.Path(__file__).resolve().parent
API = "https://generativelanguage.googleapis.com/v1beta"
UA = {"User-Agent": "save-pip-quality-gate/1.0"}


def rubrics():
    return json.loads((HERE / "rubrics.json").read_text())


def jpeg(data, side=1280):
    from PIL import Image
    im = Image.open(io.BytesIO(data)).convert("RGB")
    im.thumbnail((side, side))
    b = io.BytesIO()
    im.save(b, "JPEG", quality=88)
    return b.getvalue()


def competitor_refs(category, n):
    comp = json.loads((HERE / "competitors.json").read_text())[category]
    out = []
    for app in comp["steam_apps"]:
        try:
            d = httpx.get("https://store.steampowered.com/api/appdetails", params={"appids": app["id"], "l": "english"},
                          headers=UA, timeout=30).json()[str(app["id"])]["data"]
            shots = [s["path_full"] for s in d.get("screenshots", [])]
            for u in shots[: app.get("take", 2)]:
                out.append((f'{d["name"]}', jpeg(httpx.get(u, headers=UA, timeout=60).content)))
        except Exception as e:  # a missing reference must not let a weak candidate pass: fewer refs -> stricter min
            print("ref fetch failed:", app, str(e)[:120])
    random.Random(7).shuffle(out)
    return out[:n]


def gemini_key():
    raw = os.environ.get("GEMINI_API_KEY") or ""
    m = re.search(r"AIza[\w-]{30,}|AQ\.[\w.-]{20,}", raw)
    return m.group(0) if m else raw.strip()


def best_model(h):
    r = httpx.get(f"{API}/models", params={"pageSize": 200}, headers=h, timeout=30).json()
    ms = [m["name"] for m in r.get("models", []) if "generateContent" in m.get("supportedGenerationMethods", [])
          and "gemini" in m["name"] and not any(x in m["name"] for x in ("lite", "tts", "image", "live", "audio", "embedding", "exp"))]
    ms.sort(key=lambda n: (("pro" in n), [float(x) for x in re.findall(r"\d+(?:\.\d+)?", n)[:1]] or [0]))
    return ms[-1]


def ask(prompt, images):
    """images: list of jpeg bytes. Returns parsed JSON from Gemini (local key or Modal)."""
    key = gemini_key()
    if not key:
        import modal  # the key lives only in the Modal secret "ci"
        return modal.Function.from_name("ticker", "judge").remote(prompt, images)
    h = {"x-goog-api-key": key, "Content-Type": "application/json"}
    parts = [{"text": prompt}] + [{"inline_data": {"mime_type": "image/jpeg", "data": base64.b64encode(b).decode()}} for b in images]
    body = {"contents": [{"role": "user", "parts": parts}],
            "generationConfig": {"temperature": 0, "responseMimeType": "application/json"}}
    r = httpx.post(f"{API}/{best_model(h)}:generateContent", headers=h, json=body, timeout=300)
    r.raise_for_status()
    text = "".join(p.get("text", "") for p in r.json()["candidates"][0]["content"]["parts"])
    return json.loads(re.search(r"\{.*\}", text, re.S).group(0))


def duel(rub, cand, ref):
    crit = rub["criteria"]
    prompt = (f"{rub['brief']}\nTwo images: image 1 = A, image 2 = B. Judge as a strict AAA art director. "
              f"Score each 1-10 on: {', '.join(crit)}. Then say which is better overall. Be harsh: 10 = best-in-class "
              "shipped console game. Answer ONLY JSON: {\"A\": {criterion: score, ...}, \"B\": {...}, "
              "\"better\": \"A\"|\"B\", \"A_problems\": [..], \"B_problems\": [..]}")
    a = ask(prompt, [cand, ref])
    b = ask(prompt, [ref, cand])
    won = a.get("better") == "A" and b.get("better") == "B"
    lost_crit = [c for c in rub["critical"] if a["A"].get(c, 0) < a["B"].get(c, 0) or b["B"].get(c, 0) < b["A"].get(c, 0)]
    own = [sum(a["A"].values()) / len(a["A"]), sum(b["B"].values()) / len(b["B"])]
    return {"won_both_orders": won, "lost_critical": lost_crit, "candidate_overall": round(min(own), 2),
            "gaps": a.get("A_problems", []) + b.get("B_problems", [])}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--rubric", required=True)
    ap.add_argument("--candidate", required=True)
    ap.add_argument("--out")
    a = ap.parse_args()
    rub = rubrics()[a.rubric]
    cand = jpeg(pathlib.Path(a.candidate).read_bytes())
    refs = competitor_refs(rub["competitors"], rub.get("refs", 4))
    report = {"rubric": a.rubric, "candidate": a.candidate, "refs": [n for n, _ in refs], "duels": []}
    if len(refs) < rub.get("min_refs", 2):
        report["verdict"] = "REJECT"
        report["reason"] = "not enough competitor references to prove it beats them"
    else:
        try:
            report["duels"] = [{"vs": n, **duel(rub, cand, r)} for n, r in refs]
        except Exception as e:
            report["verdict"], report["reason"] = "NO_JUDGE", str(e)[:300]
        else:
            ok = all(d["won_both_orders"] and not d["lost_critical"] for d in report["duels"])
            score = min(d["candidate_overall"] for d in report["duels"])
            report["candidate_score"] = score
            report["verdict"] = "PASS" if ok and score >= rub["min_score"] else "REJECT"
    txt = json.dumps(report, indent=1, ensure_ascii=False)
    if a.out:
        pathlib.Path(a.out).write_text(txt)
    print(txt[:4000])
    return {"PASS": 0, "REJECT": 1}.get(report["verdict"], 2)


if __name__ == "__main__":
    sys.exit(main())
