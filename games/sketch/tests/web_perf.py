"""SS-N27 (owner's negatives #27): CPU cost of a raid on a phone-sized page with the CPU slowed 4x.

Usage: python3 tests/web_perf.py <Web Smoke export> [Chromium executable]
The browser renders with SwiftShader (software), so the frame rate says nothing about a phone GPU; what is
measured is the game's own CPU time per frame (scripts + physics), which a slow phone CPU pays in full.
Passes when its median stays under 16 ms with the CPU throttled 4x (room for 30 fps on a phone 4x slower
than this machine, with half the frame left for rendering).
"""
import functools
import http.server
import statistics
import sys
import threading
import time

from playwright.sync_api import sync_playwright

VIEWPORT = {"width": 390, "height": 844}
BUDGET_MS = 16.0


def measure(url, chromium):
    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(executable_path=chromium, headless=True, args=[
            "--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist",
        ])
        page = browser.new_page(viewport=VIEWPORT, is_mobile=True, has_touch=True, device_scale_factor=2)
        cdp = page.context.new_cdp_session(page)
        page.goto(url)
        page.wait_for_function("window.sketchTouchTest && sketchTouchTest.ready && sketchTouchTest.play", timeout=120_000)
        play = page.evaluate("sketchTouchTest.play")
        page.touchscreen.tap(play[0] * VIEWPORT["width"], play[1] * VIEWPORT["height"])
        page.wait_for_function("window.sketchTouchTest && sketchTouchTest.touch && sketchTouchTest.position", timeout=60_000)
        time.sleep(3)

        def sample():
            rows = []
            for _ in range(16):
                data = page.evaluate("window.sketchTouchTest")
                rows.append((data["process_ms"], data["physics_ms"], data["fps"]))
                time.sleep(0.5)
            return [statistics.median(r[i] for r in rows) for i in range(3)]

        base = sample()
        cdp.send("Emulation.setCPUThrottlingRate", {"rate": 4})
        time.sleep(3)
        slow = sample()
        browser.close()
    print(f"[WEB_PERF] unthrottled: process {base[0]:.1f} ms, physics step {base[1]:.1f} ms; "
          f"4x: process {slow[0]:.1f} ms, physics step {slow[1]:.1f} ms", flush=True)
    return slow[0] + slow[1], slow[2]


def main():
    root = sys.argv[1]
    chromium = sys.argv[2] if len(sys.argv) > 2 else None
    handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=root)
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    cpu, fps = measure(f"http://127.0.0.1:{server.server_address[1]}/index.html?smoke=touch", chromium)
    server.shutdown()
    verdict = "PASS" if cpu < BUDGET_MS else "FAIL"
    print(f"[WEB_PERF] {verdict} median CPU per frame {cpu:.1f} ms at 4x CPU throttle (software-GL fps {fps:.0f}, not meaningful)")
    sys.exit(0 if verdict == "PASS" else 1)


if __name__ == "__main__":
    main()
