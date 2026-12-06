"""Automatic art review with Gemini vision (free key): scores the contact sheet against the brief and writes
games/save-pip/assets/out/qa.json. Run by the keeper once per new art set; game art is not confidential."""
import base64
import json
import os
import pathlib
import re
import sys

import httpx

API = "https://generativelanguage.googleapis.com/v1beta"
ROOT = pathlib.Path(__file__).resolve().parent
BRIEF = """You review art for a kids' mobile game that must look like a real live-action family video, not a cartoon.
The contact sheet shows: wide photo backgrounds, seamless ground textures, cut-out props (bees, hive, rocks, ball,
plank, fan, seed) and two children (a boy and a girl) in poses idle, scared (covering head, never hurt), happy,
surprised. Judge strictly and answer ONLY with JSON:
{"photoreal": 1-10, "same_boy_face_all_poses": true/false, "same_girl_face_all_poses": true/false,
 "clean_cutouts": 1-10, "feet_visible_all_kids": true/false, "child_safe": true/false,
 "problems": ["file name: problem", ...], "redo": ["file names to regenerate"]}"""


def pick(h):
    r = httpx.get(f"{API}/models", params={"pageSize": 200}, headers=h, timeout=30).json()
    ms = [m["name"] for m in r.get("models", []) if "generateContent" in m.get("supportedGenerationMethods", [])
          and "gemini" in m["name"] and not any(x in m["name"] for x in ("lite", "tts", "image", "live", "audio", "embedding", "exp"))]
    ms.sort(key=lambda n: (("pro" in n), [float(x) for x in re.findall(r"\d+(?:\.\d+)?", n)[:1]] or [0]))
    return ms[-1] if ms else None


def main():
    raw = os.environ.get("GEMINI_API_KEY") or ""
    m = re.search(r"AIza[\w-]{30,}|AQ\.[\w.-]{20,}", raw)   # the secret may hold a pasted note; first key only
    key = m.group(0) if m else raw.strip()
    sheet = ROOT / "assets" / "contact.jpg"
    if not key or not sheet.exists():
        print("art_qa: skipped (no key or no contact sheet)")
        return 0
    h = {"x-goog-api-key": key, "Content-Type": "application/json"}
    model = pick(h)
    if not model:
        print("art_qa: no Gemini model available")
        return 0
    body = {"contents": [{"role": "user", "parts": [{"text": BRIEF},
                                                    {"inline_data": {"mime_type": "image/jpeg", "data": base64.b64encode(sheet.read_bytes()).decode()}}]}],
            "generationConfig": {"temperature": 0, "responseMimeType": "application/json"}}
    r = httpx.post(f"{API}/{model}:generateContent", headers=h, json=body, timeout=180)
    if r.status_code != 200:
        print("art_qa:", r.status_code, r.text[:300])
        return 0
    text = "".join(p.get("text", "") for p in r.json()["candidates"][0]["content"]["parts"])
    m = re.search(r"\{.*\}", text, re.S)
    out = {"model": model, "review": json.loads(m.group(0)) if m else {"raw": text[:2000]}}
    (ROOT / "assets" / "out" / "qa.json").write_text(json.dumps(out, indent=1, ensure_ascii=False))
    print("art_qa:", json.dumps(out)[:400])
    return 0


if __name__ == "__main__":
    sys.exit(main())
