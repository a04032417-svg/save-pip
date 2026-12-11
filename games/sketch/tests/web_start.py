"""SS-M5.4 release check on the DISTRIBUTABLE web build (export preset "Web", no "smoke" feature).

1. Opened with ?smoke=1, the page must NOT run the CI hook: no [WEB_SMOKE] line, no synthetic raid.
2. A player's path works: clicking the normal "Play" button on the title starts a raid ([RAID] line).
3. SS-F3a: Playgama Bridge initializes, the game tells the portal "game_ready" before any click and
   "gameplay_started" when the raid begins.
4. SS-F10: the soundtrack loads ([MUSIC] loaded 3 tracks): the slim template keeps the Vorbis decoder.
Fails on script errors.

usage: python3 tests/web_start.py <build/web dir> <screenshot.png> [chrome executable]
"""
import functools, http.server, json, socketserver, sys, threading, time
from playwright.sync_api import sync_playwright

build, shot = sys.argv[1], sys.argv[2]
chrome = sys.argv[3] if len(sys.argv) > 3 else None
handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=build)
handler.log_message = lambda *a: None
server = socketserver.TCPServer(("127.0.0.1", 0), handler)
threading.Thread(target=server.serve_forever, daemon=True).start()
url = f"http://127.0.0.1:{server.server_address[1]}/index.html?smoke=1"
PLAY = (1032, 396)  # "Play · Stage N" on the title panel at 1280x720 (below the hero line, SS-F8a)

lines, errors = [], []
with sync_playwright() as p:
    browser = p.chromium.launch(executable_path=chrome, headless=True, args=[
        "--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist"])
    page = browser.new_page(viewport={"width": 1280, "height": 720})
    page.on("console", lambda m: lines.append(f"{m.type}: {m.text}"))
    page.on("pageerror", lambda e: errors.append(str(e)))
    page.goto(url)
    # Wait for the engine to finish booting (the title deck is built), then give a hook time to fire.
    deadline = time.time() + 240
    while time.time() < deadline and not any("Godot Engine" in l for l in lines):
        page.wait_for_timeout(500)
    page.wait_for_timeout(15000)
    hook_ran = any("[WEB_SMOKE]" in l or "[RAID]" in l for l in lines)
    ready_before_play = any("[PORTAL] game_ready" in l for l in lines)
    page.mouse.click(*PLAY)
    deadline = time.time() + 60
    while time.time() < deadline and not any("[PORTAL] gameplay_started" in l for l in lines):
        page.wait_for_timeout(500)
    page.wait_for_timeout(3000)
    page.screenshot(path=shot, timeout=65_000)
    browser.close()
server.shutdown()

bad = [l for l in lines if "SCRIPT ERROR" in l or "Parse Error" in l or "Failed loading resource" in l
       or "No loader found" in l or "music:" in l] + errors
# SS-F10: the slim template keeps the Vorbis decoder, so the soundtrack loads in the distributable build.
music = any("[MUSIC] loaded 3 tracks" in l for l in lines)
raid = next((l for l in lines if "[RAID]" in l), "")
bridge = any("PlaygamaBridge" in l and "initialized" in l for l in lines)
started = any("[PORTAL] gameplay_started" in l for l in lines)
result = {"smoke_hook_ran": hook_ran, "raid": raid, "bridge_initialized": bridge, "game_ready_before_play": ready_before_play,
          "gameplay_started": started, "music_loaded": music, "bad": bad[:10], "console_lines": len(lines)}
print(json.dumps(result, indent=2))
print("\n".join(lines[-12:]))
ok = not hook_ran and "[RAID] started stage" in raid and bridge and ready_before_play and started and music and not bad
print(f"[WEB_START] {'PASS' if ok else 'FAIL'}")
sys.exit(0 if ok else 1)
