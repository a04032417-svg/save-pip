"""Start a normal raid and build a real bridge using Chromium's native touch events.

Usage: python3 tests/web_touch.py <Web Smoke export> <screenshot.png> [Chromium executable]
"""

import functools
import os
import http.server
import sys
import threading

from playwright.sync_api import sync_playwright

VIEWPORT = {"width": 390, "height": 844}


def verify(url, screenshot, chromium):
    errors = []
    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(executable_path=chromium, headless=True, args=[
            "--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader",
            "--ignore-gpu-blocklist",
        ])
        # SS-F5b: SKETCH_DPR=3 checks a high-density phone (its window is 3x the CSS pixels).
        dpr = float(os.environ.get("SKETCH_DPR", "1"))
        page = browser.new_page(viewport=VIEWPORT, is_mobile=True, has_touch=True, device_scale_factor=dpr)
        page.on("pageerror", lambda error: errors.append(str(error)))
        page.on("console", lambda m: errors.append(m.text) if "SCRIPT ERROR" in m.text else None)
        cdp = page.context.new_cdp_session(page)

        def touch(event, *positions):
            cdp.send("Input.dispatchTouchEvent", {
                "type": event,
                "touchPoints": [
                    {"x": x, "y": y, "id": i} for i, (x, y) in enumerate(positions)
                ],
            })

        def state():
            return page.evaluate("window.sketchTouchTest")

        def wait_for(expression, timeout=25_000):
            page.wait_for_function(f"window.sketchTouchTest && ({expression})", timeout=timeout)
            print(f"[WEB_TOUCH] {expression}", flush=True)

        def pixels(point):
            return point[0] * VIEWPORT["width"], point[1] * VIEWPORT["height"]

        try:
            page.goto(url)
            wait_for("sketchTouchTest.ready && sketchTouchTest.play", timeout=120_000)
            assert not state()["touch"], "Touch controls were shown on the title"
            page.touchscreen.tap(*pixels(state()["play"]))
            wait_for("sketchTouchTest.touch && sketchTouchTest.position")
            assert state()["bridges"] == 0
            # SS-F5b: touch words, no key bar under the controls, the lesson pill above them.
            assert state()["how_to_touch"], "How to play still names keys and mouse buttons"
            wait_for("sketchTouchTest.keys_visible === false")
            wait_for("sketchTouchTest.pill_bottom !== undefined")
            assert state()["pill_bottom"] <= state()["controls_top"] + 0.001, (state()["pill_bottom"], state()["controls_top"])
            # Grab arrives as an event, like the E key (it was an internal event no node received).
            page.touchscreen.tap(*pixels(state()["interact"]))
            wait_for("sketchTouchTest.grab_events >= 1")
            # The pause button opens the pause menu, releases its press, and Resume brings the controls back.
            page.touchscreen.tap(*pixels(state()["pause"]))
            wait_for("sketchTouchTest.paused && sketchTouchTest.resume && !sketchTouchTest.cancel_held")
            assert not state()["touch"], "the touch controls stayed over the pause menu"
            page.touchscreen.tap(*pixels(state()["resume"]))
            wait_for("!sketchTouchTest.paused && sketchTouchTest.touch")
            # Twice more (Gemini on #56): nothing left held, the controls come back each time.
            for _ in range(2):
                page.touchscreen.tap(*pixels(state()["pause"]))
                wait_for("sketchTouchTest.paused && sketchTouchTest.resume && !sketchTouchTest.cancel_held")
                page.touchscreen.tap(*pixels(state()["resume"]))
                wait_for("!sketchTouchTest.paused && sketchTouchTest.touch && !sketchTouchTest.cancel_held")
            # Turning the phone: the controls and the pause button stay on screen, then back to portrait.
            page.set_viewport_size({"width": VIEWPORT["height"], "height": VIEWPORT["width"]})
            page.wait_for_timeout(1500)
            turned = state()
            assert turned["touch"] and 0 < turned["pause"][0] < 1 and 0 < turned["pause"][1] < 0.5 and 0.5 < turned["controls_top"] < 1, turned
            page.set_viewport_size(VIEWPORT)
            page.wait_for_timeout(1500)

            # A second free finger changes a stroke into orbit. Releasing it must not drop a decoy.
            initial_yaw = state()["yaw"]
            touch("touchStart", (265, 510))
            touch("touchStart", (265, 510), (300, 485))
            touch("touchMove", (251, 510), (286, 485))
            wait_for(f"Math.abs(sketchTouchTest.yaw - ({initial_yaw})) > 0.04")
            touch("touchEnd")
            assert state()["points"] == state()["decoys"] == 0

            # Confirm the virtual stick moves the hero. Then frame the bridge using the smoke fixture
            # so timing and bots cannot decide where the finger needs to land.
            stick_x, stick_y = pixels(state()["stick"])
            # On a narrow phone the hit area includes the visible outer edge and its margin.
            touch("touchStart", (stick_x + 54, stick_y))
            wait_for("sketchTouchTest.stick_captured")
            touch("touchMove", (stick_x + 16, stick_y - 35))
            wait_for("sketchTouchTest.position[0] > -14.0")
            touch("touchEnd")
            page.evaluate("window.sketchTouchCrossing = true")
            wait_for("sketchTouchTest.cross.length === 2")
            # Gemini on #56: by the Sun Coin the prompt names the Grab button, not the E key.
            wait_for("sketchTouchTest.prompt && sketchTouchTest.prompt.length > 0")
            assert state()["prompt"].startswith("GRAB"), state()["prompt"]
            start, end = map(pixels, state()["cross"])

            # Notify the game of focus loss while a finger is holding a chalk stroke.
            touch("touchStart", start)
            wait_for("sketchTouchTest.points > 0")
            page.evaluate("window.sketchTouchBlur = true")
            wait_for("window.sketchTouchBlur === false && sketchTouchTest.points === 0")
            touch("touchEnd")
            page.evaluate("window.sketchTouchFocus = true")
            wait_for("window.sketchTouchFocus === false && sketchTouchTest.touch")
            assert not state()["submitted_bridge"] and state()["bridges"] == 0

            touch("touchStart", start)
            wait_for("sketchTouchTest.points > 0")
            for step in range(1, 8):
                t = step / 7
                point = tuple(a + (b - a) * t for a, b in zip(start, end))
                touch("touchMove", point)
            wait_for("sketchTouchTest.points >= 3")
            touch("touchEnd")
            wait_for("sketchTouchTest.submitted_bridge && sketchTouchTest.bridges > 0")

            page.touchscreen.tap(*pixels(state()["deploy_decoy"]))
            wait_for("sketchTouchTest.decoys > 0")
            page.touchscreen.tap(*pixels(state()["ping"]))
            wait_for("sketchTouchTest.pings > 0")
            assert not errors, errors
        finally:
            print(state(), flush=True)
            if errors:
                print(errors, flush=True)
            page.screenshot(path=screenshot, timeout=30_000)
            browser.close()


if __name__ == "__main__":
    build, screenshot, *chrome = sys.argv[1:]
    handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=build)
    with http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler) as server:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        verify(f"http://127.0.0.1:{server.server_port}/index.html?smoke=touch", screenshot,
               chrome[0] if chrome else None)
    print("[WEB_TOUCH] PASS")
