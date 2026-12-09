import importlib.util, io, json, pathlib, sys
from PIL import Image

spec = importlib.util.spec_from_file_location("gate", pathlib.Path(__file__).parents[1] / "quality" / "gate.py")
gate = importlib.util.module_from_spec(spec); spec.loader.exec_module(gate)


def img(tmp_path):
    p = tmp_path / "c.png"; Image.new("RGB", (64, 36), (90, 140, 60)).save(p); return p


def run(monkeypatch, tmp_path, cand_scores, better_first, better_second):
    b = io.BytesIO(); Image.new("RGB", (8, 8)).save(b, "JPEG")
    monkeypatch.setattr(gate, "competitor_refs", lambda c, n: [("Ref", b.getvalue())] * 3)
    crit = gate.rubrics()["game_environment"]["criteria"]
    calls = iter([better_first, better_second] * 3)
    def ask(prompt, images):
        w = next(calls)
        cand = {c: cand_scores for c in crit}; ref = {c: 8 for c in crit}
        a_is_cand = ask.n % 2 == 0; ask.n += 1
        return {"A": cand if a_is_cand else ref, "B": ref if a_is_cand else cand, "better": w}
    ask.n = 0
    monkeypatch.setattr(gate, "ask", ask)
    out = tmp_path / "r.json"
    monkeypatch.setattr(sys, "argv", ["gate", "--rubric", "game_environment", "--candidate", str(img(tmp_path)), "--out", str(out)])
    return gate.main(), json.loads(out.read_text())


def test_pass_only_when_beats_all_in_both_orders(monkeypatch, tmp_path):
    code, rep = run(monkeypatch, tmp_path, 9, "A", "B")
    assert code == 0 and rep["verdict"] == "PASS"


def test_reject_when_order_flips(monkeypatch, tmp_path):
    code, rep = run(monkeypatch, tmp_path, 9, "A", "A")   # judge just prefers whatever is first
    assert code == 1 and rep["verdict"] == "REJECT"


def test_reject_when_worse(monkeypatch, tmp_path):
    code, rep = run(monkeypatch, tmp_path, 6, "B", "A")
    assert code == 1


def test_reject_without_references(monkeypatch, tmp_path):
    monkeypatch.setattr(gate, "competitor_refs", lambda c, n: [])
    monkeypatch.setattr(sys, "argv", ["gate", "--rubric", "game_environment", "--candidate", str(img(tmp_path))])
    assert gate.main() == 1
