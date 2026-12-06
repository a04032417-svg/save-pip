"""Reads the Modal token from one pasted secret, whatever the user copied from Modal, and exports
MODAL_TOKEN_ID / MODAL_TOKEN_SECRET for the next steps. Prints only a safe diagnosis (never the values).
Accepted shapes: `modal token set --token-id ak-.. --token-secret as-..`, ~/.modal.toml (token_id = "..",
token_secret = ".."), env lines (MODAL_TOKEN_ID=..), or the two values anywhere in the text."""
import os
import re
import sys

PATS = {
    "id": [r"--token-id[ =]+[\"']?([\w-]+)", r"token_id\s*=\s*[\"']([\w-]+)", r"MODAL_TOKEN_ID\s*[=:]\s*[\"']?([\w-]+)", r"\b(ak-[\w]+)"],
    "secret": [r"--token-secret[ =]+[\"']?([\w-]+)", r"token_secret\s*=\s*[\"']([\w-]+)", r"MODAL_TOKEN_SECRET\s*[=:]\s*[\"']?([\w-]+)", r"\b(as-[\w]+)"],
}


def parse(raw: str) -> dict:
    out = {}
    for k, pats in PATS.items():
        for p in pats:
            m = re.search(p, raw or "")
            if m:
                out[k] = m.group(1)
                break
    return out


def diagnose(raw: str) -> str:
    raw = raw or ""
    words = [w for w in ("modal token set", "--token-id", "--token-secret", "token_id", "token_secret", "ak-", "as-",
                         "import modal", "def ", "http") if w in raw]
    return f"length {len(raw)}, lines {raw.count(chr(10)) + 1 if raw else 0}, contains {words or 'none of the expected markers'}"


def main():
    if os.environ.get("MODAL_TOKEN_ID") and os.environ.get("MODAL_TOKEN_SECRET"):
        print("modal token: set directly")
        return 0
    raw = os.environ.get("MODAL_ONE", "")
    t = parse(raw)
    # the two values may also come from separate secrets (ID in MODEL, secret in MODAL_TOKEN_SECRET, or the reverse)
    t.setdefault("id", os.environ.get("MODAL_TOKEN_ID") or None)
    t.setdefault("secret", os.environ.get("MODAL_TOKEN_SECRET") or None)
    t = {k: v for k, v in t.items() if v}
    if not t:
        print("modal token: no Modal secret")
        return 0
    if "id" in t and "secret" in t:
        env = os.environ.get("GITHUB_ENV")
        print(f"::add-mask::{t['id']}")
        print(f"::add-mask::{t['secret']}")
        if env:
            with open(env, "a") as f:
                f.write(f"MODAL_TOKEN_ID={t['id']}\nMODAL_TOKEN_SECRET={t['secret']}\n")
        print("modal token: read from the pasted secret")
    else:
        print(f"modal token: incomplete (found {sorted(t) or 'nothing'}); secret {diagnose(raw)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
