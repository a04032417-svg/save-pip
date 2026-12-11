"""SS-F11a: browser tabs play one web room over the fake Playgama relay (tests/fake_relay.js).

Usage: python3 tests/web_online.py <Web Smoke export> <screenshot.png> [Chromium executable]

Through the real title buttons, with at most two game tabs alive at once (software rendering):
1. A makes a room, B joins by its id; A leaves: B is back on the title, told the host left.
   Then A's tab goes silent instead (an abrupt host loss): B is back on the title too.
2. A makes a new room, B joins again; both ready, A starts: the raid runs for both.
3. B's chalk line across the first gap is built by the host (A) and seen by B.
4. The relay budget: at most 30 messages/s and 24 KB/s per player during the raid.
5. B's tab vanishes without a word: A drops B within 10 s and the raid goes on.
2b. C tries A's room id mid-raid: the room is closed to it, with a plain reason.
4b. B's connection drops: Rejoin raid on B's title puts B back in its seat (SS-16b).
"""

import functools
import http.server
import os
import sys
import threading
import time

from playwright.sync_api import sync_playwright

VIEWPORT = {"width": 600, "height": 760}
HERE = os.path.dirname(os.path.abspath(__file__))
MAX_MESSAGES = 30.0
MAX_BYTES = 24_000.0


def verify(url, screenshot, chromium):
    errors = []
    logs = []
    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(executable_path=chromium, headless=True, args=[
            "--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader",
            "--ignore-gpu-blocklist", "--disable-background-timer-throttling",
            "--disable-renderer-backgrounding", "--disable-backgrounding-occluded-windows",
        ])
        context = browser.new_context(viewport=VIEWPORT)
        context.add_init_script(path=os.path.join(HERE, "fake_relay.js"))
        pages = {}

        def watch(name, page):
            page.on("pageerror", lambda error, n=name: errors.append(f"{n}: {error}"))
            page.on("console", lambda m, n=name: errors.append(f"{n}: {m.text}") if "SCRIPT ERROR" in m.text else logs.append(f"{n}: {m.text}"))
            pages[name] = page
            return page

        def open_tab(name):
            # Every player gets a window of its own: a WebGL tab behind another one gets about one
            # frame a second, far under the lobby's heartbeat. Popups share the context (and so the
            # BroadcastChannel the fake relay uses) but have their own window.
            if not pages:
                page = watch(name, context.new_page())
                page.goto(url + "?smoke=online")
                return page
            opener = next(p for p in pages.values() if not p.is_closed())
            with opener.expect_popup() as popup:
                opener.evaluate(f"window.open('{url}?smoke=online', '{name}', 'popup,width={VIEWPORT['width']},height={VIEWPORT['height']}')")
            return watch(name, popup.value)

        def state(page):
            return page.evaluate("window.sketchOnlineTest || {}")

        def wait_for(page, expression, timeout=60_000):
            page.wait_for_function(f"window.sketchOnlineTest && ({expression})", timeout=timeout)
            print(f"[WEB_ONLINE] {expression}", flush=True)

        def click(page, name):
            x, y = state(page)[name]
            width, height = page.evaluate("[innerWidth, innerHeight]")
            page.mouse.click(x * width, y * height)

        def make_room(page):
            if "MakeRoom" not in state(page):
                click(page, "FriendsButton")
                wait_for(page, "sketchOnlineTest.MakeRoom")
            click(page, "MakeRoom")
            wait_for(page, "sketchOnlineTest.state == 'WAITING' && sketchOnlineTest.room.length > 0")
            assert state(page)["RoomCode"], "the host does not see the room id to share"
            return state(page)["room"]

        def type_room(page, room):
            if "RoomField" not in state(page):
                click(page, "FriendsButton")
                wait_for(page, "sketchOnlineTest.RoomField")
            click(page, "RoomField")
            time.sleep(0.5)
            page.keyboard.press("Control+A")
            page.keyboard.press("Backspace")
            page.keyboard.type(room, delay=60)
            wait_for(page, f"sketchOnlineTest.field == '{room}'")
            click(page, "JoinRoom")

        def rates(page, seconds):
            before = state(page)
            time.sleep(seconds)
            after = state(page)
            return ((after["sent_messages"] - before["sent_messages"]) / seconds,
                    (after["sent_bytes"] - before["sent_bytes"]) / seconds)

        try:
            a = open_tab("A")
            b = open_tab("B")
            for page in [a, b]:
                wait_for(page, "sketchOnlineTest.ready && sketchOnlineTest.FriendsButton", timeout=180_000)

            # 1. The host leaves the lobby: the friend is told and back on the title.
            room = make_room(a)
            type_room(b, room)
            wait_for(b, "sketchOnlineTest.state == 'WAITING'")
            wait_for(a, "sketchOnlineTest.seats == 2")
            click(a, "LeaveButton")
            wait_for(b, "sketchOnlineTest.state == 'OFFLINE'", timeout=20_000)
            assert state(b)["message"] == "The host disconnected.", state(b)["message"]

            # 1b. The host's tab goes silent (no leave, no messages): the friend is back on the title.
            wait_for(a, "sketchOnlineTest.state == 'OFFLINE' && sketchOnlineTest.MakeRoom")
            room = make_room(a)
            type_room(b, room)
            wait_for(b, "sketchOnlineTest.state == 'WAITING'")
            wait_for(a, "sketchOnlineTest.seats == 2")
            a.evaluate("window.fakeRelayUnclean = true")
            started = time.time()
            wait_for(b, "sketchOnlineTest.state == 'OFFLINE'", timeout=20_000)
            print(f"[WEB_ONLINE] silent host noticed after {time.time() - started:.1f} s: {state(b)['message']}", flush=True)
            assert state(b)["message"] in ("Lost connection to the host.", "The host disconnected."), state(b)["message"]
            wait_for(a, "sketchOnlineTest.seats == 1", timeout=15_000)
            a.evaluate("window.fakeRelayUnclean = false")
            click(a, "LeaveButton")

            # 2. A new room, the same friend: the raid starts for both.
            wait_for(a, "sketchOnlineTest.state == 'OFFLINE' && sketchOnlineTest.MakeRoom")
            room = make_room(a)
            type_room(b, room)
            wait_for(b, "sketchOnlineTest.state == 'WAITING'")
            wait_for(a, "sketchOnlineTest.seats == 2")
            click(b, "ReadyButton")
            click(a, "ReadyButton")
            wait_for(a, "sketchOnlineTest.StartButton")
            click(a, "StartButton")
            for page in [a, b]:
                wait_for(page, "sketchOnlineTest.state == 'PLAYING' && sketchOnlineTest.bridges !== undefined", timeout=180_000)

            for _ in range(1):
                time.sleep(2)
                for name, page in [("A", a), ("B", b)]:
                    st = state(page)
                    print(f"[WEB_ONLINE] perf {name}: fps {st['fps']} process {st['process_ms']:.0f} ms physics {st['physics_ms']:.0f} ms out {st.get('packets_out')} in {st.get('packets_in')} objects {st['objects']}", flush=True)
            # 2b. Mid-raid, with no seat kept, the room is closed: a late friend is turned away with a reason.
            c = open_tab("C")
            wait_for(c, "sketchOnlineTest.ready && sketchOnlineTest.FriendsButton", timeout=180_000)
            type_room(c, room)
            wait_for(c, "sketchOnlineTest.message == 'That crew is mid-raid. Quick match finds an open crew, or try this code again in a few minutes.'", timeout=20_000)
            assert state(c)["state"] == "OFFLINE"
            c.close()

            # 3. The friend's line across the first gap is built by the host and seen by both.
            a.evaluate("window.sketchOnlineCmd = 'gather'")
            time.sleep(1.5)
            friend_id = state(b)["id"]
            b.evaluate("window.sketchOnlineCmd = 'bridge'")
            wait_for(a, f"sketchOnlineTest.cooldowns.includes('bridge_{friend_id}')", timeout=20_000)
            wait_for(b, "sketchOnlineTest.bridges >= 1", timeout=20_000)

            # 4. The relay budget during the raid.
            for name, page in [("host", a), ("friend", b)]:
                messages, payload = rates(page, 8.0)
                print(f"[WEB_ONLINE] {name}: {messages:.1f} messages/s, {payload / 1000:.1f} KB/s, fps {state(page)['fps']}", flush=True)
                assert messages <= MAX_MESSAGES, f"{name} sent {messages:.1f} messages/s"
                assert payload <= MAX_BYTES, f"{name} sent {payload:.0f} bytes/s"

            # 4b. SS-16b: the friend's connection drops (the tab stays): back on the title with Rejoin raid;
            # the host keeps the seat and reopens the room; Rejoin puts the friend back with the same hero.
            hero = state(b)["hero"]
            b.evaluate("window.fakeRelayUnclean = true")
            wait_for(b, "sketchOnlineTest.state == 'OFFLINE' && sketchOnlineTest.can_rejoin && sketchOnlineTest.RejoinButton", timeout=20_000)
            wait_for(a, "sketchOnlineTest.seats == 1", timeout=15_000)
            b.evaluate("window.fakeRelayUnclean = false")
            time.sleep(1.0)
            click(b, "RejoinButton")
            wait_for(b, "sketchOnlineTest.state == 'PLAYING' && sketchOnlineTest.bridges !== undefined", timeout=60_000)
            wait_for(a, "sketchOnlineTest.seats == 2", timeout=15_000)
            assert state(b)["hero"] == hero, (state(b)["hero"], hero)
            print(f"[WEB_ONLINE] friend rejoined the running raid with hero {hero}", flush=True)

            # 5. A tab that vanishes without leaving: dropped within 10 s, the raid goes on.
            b.evaluate("window.fakeRelayUnclean = true")
            b.close()
            started = time.time()
            wait_for(a, "sketchOnlineTest.seats == 1", timeout=15_000)
            waited = time.time() - started
            print(f"[WEB_ONLINE] silent friend dropped after {waited:.1f} s", flush=True)
            assert waited <= 10.5, f"the silent friend was dropped after {waited:.1f} s"
            assert state(a)["state"] == "PLAYING"

            a.screenshot(path=screenshot)
        except Exception:
            for name, page in pages.items():
                if not page.is_closed():
                    print(f"[WEB_ONLINE] {name}: {state(page)}", flush=True)
            for line in logs[-40:]:
                print(line, flush=True)
            raise
        finally:
            browser.close()
    if errors:
        print("\n".join(errors[:20]))
        raise SystemExit(1)
    print("[WEB_ONLINE] PASS", flush=True)


def main():
    if len(sys.argv) < 3:
        raise SystemExit(__doc__)
    root, screenshot = sys.argv[1], sys.argv[2]
    chromium = sys.argv[3] if len(sys.argv) > 3 else None
    handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=root)
    handler.log_message = lambda *args: None
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    try:
        verify(f"http://127.0.0.1:{server.server_port}/index.html", screenshot, chromium)
    finally:
        server.shutdown()


if __name__ == "__main__":
    main()
