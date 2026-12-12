"""SS-F11 evidence (evidence branch only, not a CI gate): the four-seat relay budget from #55.

Usage: python3 four_seat_budget.py <Web Smoke export> <out.json> [Chromium executable]

One host and three guests in one room over tests/fake_relay.js, all four started through the real
title buttons. After the raid starts, every seat is driven by real key presses (W/A/S/D and Space)
for 60 s. For each seat it records the game's own BridgePeer counters (relay send calls and JSON
bytes) and, independently, what crossed the fake relay's BroadcastChannel: messages and bytes sent
by that seat and delivered to it. Limits (#55, "Four-seat budget"): sent <= 30 send calls/s and
<= 24 KB/s; received by each guest <= 24 KB/s. Writes all numbers as JSON; exits 1 over budget.
"""

import functools
import http.server
import json
import os
import random
import sys
import threading
import time

from playwright.sync_api import sync_playwright

VIEWPORT = {"width": 600, "height": 760}
TESTS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "games", "sketch", "tests")
MAX_MESSAGES = 30.0
MAX_BYTES = 24_000.0
WINDOW = 60.0

# Counts every relay message this tab sent or was delivered, as the fake relay addresses it.
# A second BroadcastChannel object in the same tab also sees the tab's own posts.
COUNTER = """
(() => {
  const ch = new BroadcastChannel('sketch-fake-relay');
  const c = { sent_messages: 0, sent_bytes: 0, recv_messages: 0, recv_bytes: 0 };
  window.relayMeter = c;
  ch.onmessage = (e) => {
    const m = e.data;
    if (!m || m.kind !== 'msg' || window.fakeRelayUnclean) return;
    const mp = window.bridge && window.bridge.multiplayer;
    if (!mp || !mp.isInRoom || m.room !== mp.roomId) return;
    const me = window.fakeRelayId;
    const n = String(m.type).length + JSON.stringify(m.data ?? null).length;
    if (m.from === me) { c.sent_messages += 1; c.sent_bytes += n; return; }
    const wanted = m.target === 'others' || (m.target === 'host' && mp.hostId === me) || m.target === me;
    if (wanted) { c.recv_messages += 1; c.recv_bytes += n; }
  };
})();
"""


def measure(url, out, chromium):
    errors = []
    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(executable_path=chromium, headless=True, args=[
            "--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader",
            "--ignore-gpu-blocklist", "--disable-background-timer-throttling",
            "--disable-renderer-backgrounding", "--disable-backgrounding-occluded-windows",
        ])
        context = browser.new_context(viewport=VIEWPORT)
        context.add_init_script(path=os.path.join(TESTS, "fake_relay.js"))
        context.add_init_script(script=COUNTER)
        pages = {}
        checkpoint = "browser startup"

        def open_tab(name):
            if not pages:
                page = context.new_page()
                page.goto(url + "?smoke=online")
            else:
                opener = next(iter(pages.values()))
                with opener.expect_popup() as popup:
                    opener.evaluate(f"window.open('{url}?smoke=online', '{name}', 'popup,width={VIEWPORT['width']},height={VIEWPORT['height']}')")
                page = popup.value
            page.on("pageerror", lambda error, n=name: errors.append(f"{n}: {error}"))
            page.on("console", lambda m, n=name: errors.append(f"{n}: {m.text}") if "SCRIPT ERROR" in m.text else None)
            pages[name] = page
            return page

        def state(page):
            return page.evaluate("Object.assign({}, window.sketchOnlineTest || {}, {meter: window.relayMeter || {}, t: performance.now()})")

        def wait_for(page, expression, timeout=60_000):
            nonlocal checkpoint
            checkpoint = "room code entry" if "sketchOnlineTest.field" in expression else expression
            page.wait_for_function(f"window.sketchOnlineTest && ({expression})", timeout=timeout)
            print(f"[FOUR_SEAT] {expression}", flush=True)

        def click(page, name):
            x, y = state(page)[name]
            width, height = page.evaluate("[innerWidth, innerHeight]")
            page.mouse.click(x * width, y * height)

        try:
            names = ["host", "guest1", "guest2", "guest3"]
            for name in names:
                open_tab(name)
            for name in names:
                wait_for(pages[name], "sketchOnlineTest.ready && sketchOnlineTest.FriendsButton", timeout=300_000)
            host = pages["host"]
            click(host, "FriendsButton")
            wait_for(host, "sketchOnlineTest.MakeRoom")
            click(host, "MakeRoom")
            wait_for(host, "sketchOnlineTest.state == 'WAITING' && sketchOnlineTest.room.length > 0")
            room = state(host)["room"]
            for i, name in enumerate(names[1:], start=2):
                guest = pages[name]
                click(guest, "FriendsButton")
                wait_for(guest, "sketchOnlineTest.RoomField")
                click(guest, "RoomField")
                time.sleep(0.5)
                guest.keyboard.press("Control+A")
                guest.keyboard.press("Backspace")
                guest.keyboard.type(room, delay=60)
                wait_for(guest, f"sketchOnlineTest.field == '{room}'")
                click(guest, "JoinRoom")
                wait_for(guest, "sketchOnlineTest.state == 'WAITING'")
                wait_for(host, f"sketchOnlineTest.seats == {i}", timeout=20_000)
            for name in names[1:] + ["host"]:
                wait_for(pages[name], "sketchOnlineTest.ReadyButton", timeout=20_000)
                click(pages[name], "ReadyButton")
            wait_for(host, "sketchOnlineTest.StartButton", timeout=30_000)
            click(host, "StartButton")
            for name in names:
                wait_for(pages[name], "sketchOnlineTest.state == 'PLAYING' && sketchOnlineTest.bridges !== undefined", timeout=240_000)
            host.evaluate("window.sketchOnlineCmd = 'gather'")
            time.sleep(1.5)
            pages["guest1"].evaluate("window.sketchOnlineCmd = 'bridge'")
            for page in pages.values():
                page.evaluate("document.querySelector('canvas') && document.querySelector('canvas').focus()")
            time.sleep(2.0)

            # The 60 s window: every seat presses movement keys and jumps, changing every 0.4-1.2 s.
            rng = random.Random(55)
            held = {name: None for name in names}
            before = {name: state(pages[name]) for name in names}
            started = time.time()
            while time.time() - started < WINDOW:
                for name in names:
                    page = pages[name]
                    if held[name]:
                        page.keyboard.up(held[name])
                    held[name] = rng.choice(["w", "a", "s", "d", "w", "d"])
                    page.keyboard.down(held[name])
                    if rng.random() < 0.35:
                        page.keyboard.press(" ")
                time.sleep(rng.uniform(0.4, 1.2))
            after = {name: state(pages[name]) for name in names}
            for name in names:
                if held[name]:
                    pages[name].keyboard.up(held[name])

            seats, failures = [], []
            for name in names:
                b, a = before[name], after[name]
                seconds = (a["t"] - b["t"]) / 1000.0
                rate = lambda key, src_a=a, src_b=b: (src_a.get(key, 0) - src_b.get(key, 0)) / seconds
                mrate = lambda key: (a["meter"].get(key, 0) - b["meter"].get(key, 0)) / seconds
                seat = {
                    "seat": name, "id": a.get("id"), "host": a.get("host"), "state": a.get("state"),
                    "seats_seen": a.get("seats"), "seconds": round(seconds, 2), "fps_end": a.get("fps"),
                    "peer_sent_messages_per_s": round(rate("sent_messages"), 2),
                    "peer_sent_bytes_per_s": round(rate("sent_bytes"), 1),
                    "relay_sent_messages_per_s": round(mrate("sent_messages"), 2),
                    "relay_sent_bytes_per_s": round(mrate("sent_bytes"), 1),
                    "relay_received_messages_per_s": round(mrate("recv_messages"), 2),
                    "relay_received_bytes_per_s": round(mrate("recv_bytes"), 1),
                    "packets_out_per_s": round(rate("packets_out"), 2),
                    "packets_in_per_s": round(rate("packets_in"), 2),
                    "totals": {"peer_sent_messages": a.get("sent_messages", 0) - b.get("sent_messages", 0),
                               "peer_sent_bytes": a.get("sent_bytes", 0) - b.get("sent_bytes", 0),
                               "relay_received_bytes": a["meter"].get("recv_bytes", 0) - b["meter"].get("recv_bytes", 0)},
                }
                seats.append(seat)
                print(f"[FOUR_SEAT] {json.dumps(seat)}", flush=True)
                if a.get("state") != "PLAYING" or a.get("seats") not in (None, 4) and a.get("host"):
                    failures.append(f"{name}: state {a.get('state')} seats {a.get('seats')}")
                if seat["peer_sent_messages_per_s"] > MAX_MESSAGES:
                    failures.append(f"{name} sent {seat['peer_sent_messages_per_s']} send calls/s")
                if max(seat["peer_sent_bytes_per_s"], seat["relay_sent_bytes_per_s"]) > MAX_BYTES:
                    failures.append(f"{name} sent {seat['peer_sent_bytes_per_s']} B/s")
                if not a.get("host") and seat["relay_received_bytes_per_s"] > MAX_BYTES:
                    failures.append(f"{name} received {seat['relay_received_bytes_per_s']} B/s")
            if seats[0]["peer_sent_messages_per_s"] == 0 or any(s["relay_received_bytes_per_s"] == 0 for s in seats):
                failures.append("no traffic measured on some seat: the measurement itself failed")
            result = {"limits": {"sent_messages_per_s": MAX_MESSAGES, "sent_bytes_per_s": MAX_BYTES,
                                 "guest_received_bytes_per_s": MAX_BYTES},
                      "window_s": WINDOW, "seats": seats, "failures": failures, "errors": errors[:20],
                      "pass": not failures and not errors}
        except Exception as error:
            result = {"pass": False, "checkpoint": checkpoint, "error_type": type(error).__name__,
                      "errors": errors[:20], "seats": {}}
            for name, page in pages.items():
                if not page.is_closed():
                    try:
                        snapshot = state(page)
                        result["seats"][name] = {key: snapshot.get(key) for key in ("state", "ready", "seats", "fps", "meter")}
                    except Exception as snapshot_error:
                        result["seats"][name] = {"error_type": type(snapshot_error).__name__}
        finally:
            browser.close()
    with open(out, "w") as f:
        json.dump(result, f, indent=1)
    print(json.dumps(result, indent=1), flush=True)
    if not result["pass"]:
        raise SystemExit(1)


def main():
    if len(sys.argv) < 3:
        raise SystemExit(__doc__)
    root, out = sys.argv[1], sys.argv[2]
    chromium = sys.argv[3] if len(sys.argv) > 3 else None
    handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=root)
    handler.log_message = lambda *args: None
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    try:
        measure(f"http://127.0.0.1:{server.server_port}/index.html", out, chromium)
    finally:
        server.shutdown()


if __name__ == "__main__":
    main()
