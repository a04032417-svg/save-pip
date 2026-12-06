"""The Modal token must be read from whatever the user pastes, and its value never printed."""
import importlib.util
from pathlib import Path

spec = importlib.util.spec_from_file_location("mt", Path(__file__).resolve().parents[1] / "games" / "save-pip" / "modal_token.py")
mt = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mt)


def test_shapes():
    assert mt.parse("modal token set --token-id ak-AAA111 --token-secret as-BBB222 --profile=x") == {"id": "ak-AAA111", "secret": "as-BBB222"}
    assert mt.parse('[default]\ntoken_id = "ak-1"\ntoken_secret = "as-2"\n') == {"id": "ak-1", "secret": "as-2"}
    assert mt.parse("MODAL_TOKEN_ID=ak-x\nMODAL_TOKEN_SECRET=as-y") == {"id": "ak-x", "secret": "as-y"}
    assert mt.parse("import modal\napp = modal.App()") == {}


def test_diagnosis_never_contains_values(monkeypatch, capsys, tmp_path):
    monkeypatch.setenv("MODAL_ONE", "token id only: ak-SECRETVALUE123")
    monkeypatch.delenv("MODAL_TOKEN_ID", raising=False)
    monkeypatch.setenv("GITHUB_ENV", str(tmp_path / "env"))
    mt.main()
    out = capsys.readouterr().out
    assert "incomplete" in out and "SECRETVALUE123" not in out


def test_id_and_secret_from_two_secrets(monkeypatch, tmp_path):
    env = tmp_path / "env"
    monkeypatch.setenv("MODAL_ONE", "ak-ID123")
    monkeypatch.delenv("MODAL_TOKEN_ID", raising=False)
    monkeypatch.setenv("MODAL_TOKEN_SECRET", "as-SEC456")
    monkeypatch.setenv("GITHUB_ENV", str(env))
    mt.main()
    assert "MODAL_TOKEN_ID=ak-ID123" in env.read_text() and "MODAL_TOKEN_SECRET=as-SEC456" in env.read_text()
