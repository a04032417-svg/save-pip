"""SS-M5 web smoke test: serve the exported web build, open it in headless Chromium (software WebGL2),
start a solo raid through the page's ?smoke hook and fail on script errors or a missing raid.

usage: python3 tests/web_smoke.py <build/web dir> <screenshot.png> [chrome executable]
"""
import functools, http.server, json, socketserver, sys, threading, time
from playwright.sync_api import sync_playwright
from web_save import verify as verify_concurrent_saves

build, shot = sys.argv[1], sys.argv[2]
chrome = sys.argv[3] if len(sys.argv) > 3 else None
handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=build)
handler.log_message = lambda *a: None
server = socketserver.TCPServer(("127.0.0.1", 0), handler)
threading.Thread(target=server.serve_forever, daemon=True).start()
url = f"http://127.0.0.1:{server.server_address[1]}/index.html?smoke=1"

lines, errors = [], []
with sync_playwright() as p:
    browser = p.chromium.launch(executable_path=chrome, headless=True, args=[
        "--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist"])
    page = browser.new_page(viewport={"width": 1280, "height": 720})
    page.on("console", lambda m: lines.append(f"{m.type}: {m.text}"))
    page.on("pageerror", lambda e: errors.append(str(e)))
    page.goto(url)
    deadline = time.time() + 240
    while time.time() < deadline and not any("[WEB_SMOKE]" in l for l in lines):
        page.wait_for_timeout(500)
    marker = next((l for l in lines if "[WEB_SMOKE]" in l), "")
    print(marker or "\n".join(lines[-15:]), flush=True)
    if "[WEB_SMOKE] PASS" not in marker:
        sys.exit(1)
    # The marker is emitted only after the IndexedDB transaction completes.
    page.screenshot(path=shot, timeout=65_000)
    # Reload in the same browser profile: the airship must come back from the browser's storage.
    round_id = marker.rsplit("round ", 1)[-1].strip() if "round " in marker else ""
    page.goto(url.replace("smoke=1", f"smoke=check&round={round_id}"))
    deadline = time.time() + 240
    while time.time() < deadline and not any("[WEB_CHECK]" in l for l in lines):
        page.wait_for_timeout(500)
    page.close()
    if "[WEB_SMOKE] PASS" in marker and any("[WEB_CHECK] PASS" in line for line in lines):
        verify_concurrent_saves(browser, url)
    browser.close()
server.shutdown()

bad = [l for l in lines if "SCRIPT ERROR" in l or "Parse Error" in l or "Failed loading resource" in l] + errors
marker = next((l for l in lines if "[WEB_SMOKE]" in l), "")
check = next((l for l in lines if "[WEB_CHECK]" in l), "")
result = {"marker": marker, "check": check, "bad": bad[:10], "console_lines": len(lines)}
print(json.dumps(result, indent=2))
print("\n".join(lines[-15:]))
sys.exit(0 if "[WEB_SMOKE] PASS" in marker and "[WEB_CHECK] PASS" in check and not bad else 1)
