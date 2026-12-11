"""Two real tabs using the Web Smoke export and the same IndexedDB profile."""

import json
from itertools import count
from time import monotonic


def verify(browser, smoke_url):
    url = smoke_url.replace("smoke=1", "smoke=save")
    context = browser.new_context(viewport={"width": 800, "height": 450})
    INIT = """
        window.sketchSaveResults = {};
        window.sketchSaveReply = (token, result) => {
            window.sketchSaveResults[token] = JSON.parse(result);
        };
        window.profileRequests = 0;
        const get = IDBObjectStore.prototype.get;
        IDBObjectStore.prototype.get = function (key) {
            if (this.name === 'profiles' && key.endsWith('/airship.json')) window.profileRequests++;
            return get.call(this, key);
        };
        const put = IDBObjectStore.prototype.put;
        IDBObjectStore.prototype.put = function (...args) {
            if (window.abortSketchSave && this.name === 'profiles' &&
                    Object.keys(JSON.parse(args[0]).pending).length === 0) {
                this.transaction.abort();
                return;
            }
            return put.apply(this, args);
        };
    """
    context.add_init_script(INIT)
    errors = []
    tokens = count()

    def open_tab():
        page = context.new_page()
        page.on("pageerror", lambda error: errors.append(str(error)))
        def record_script_error(msg):
            if "SCRIPT ERROR" in msg.text:
                errors.append(msg.text)
                print(msg.text, flush=True)

        page.on("console", record_script_error)
        page.goto(url, wait_until="domcontentloaded")
        return page

    def dispatch(page, command, round_id="", amount=0):
        page.bring_to_front()
        page.wait_for_function("typeof window.sketchSaveCommand === 'function'", polling=50, timeout=120_000)
        token = str(next(tokens))
        page.evaluate("args => { window.sketchSaveCommand(...args); }", [token, command, round_id, amount])
        return token

    def reply(page, token):
        page.wait_for_function("token => token in window.sketchSaveResults", arg=token, polling=50, timeout=60_000)
        return page.evaluate("token => window.sketchSaveResults[token]", token)

    def race(a, b, command, first, second, amount=0):
        # Keep an earlier write transaction open until both Godot pages have submitted their
        # requests. This exercises actual overlap, even when one tab renders more slowly.
        a.evaluate("""() => new Promise(resolve => {
            const request = indexedDB.open('sketch-airship', 1);
            request.onsuccess = () => {
                const db = request.result;
                const tx = db.transaction('profiles', 'readwrite');
                const store = tx.objectStore('profiles');
                window.releaseSaveRace = false;
                tx.oncomplete = () => db.close();
                const keepAlive = () => {
                    resolve();
                    if (!window.releaseSaveRace) store.get('test-lock').onsuccess = keepAlive;
                };
                store.get('test-lock').onsuccess = keepAlive;
            };
        })""")
        try:
            before_a = a.evaluate("window.profileRequests")
            before_b = b.evaluate("window.profileRequests")
            one = dispatch(a, command, first, amount)
            a.wait_for_function("count => window.profileRequests > count", arg=before_a, polling=50, timeout=30_000)
            two = dispatch(b, command, second, amount)
            b.wait_for_function("count => window.profileRequests > count", arg=before_b, polling=50, timeout=30_000)
            assert not a.evaluate("token => token in window.sketchSaveResults", one)
            assert not b.evaluate("token => token in window.sketchSaveResults", two)
        finally:
            a.evaluate("window.releaseSaveRace = true")
        return reply(a, one), reply(b, two)

    try:
        a, b = open_tab(), open_tab()
        for tab in (a, b):
            reply(tab, dispatch(tab, "profile"))
        results = race(a, b, "settle", "tab-a", "tab-b", 14)
        assert all(result.get("credited") for result in results), results
        assert sorted(result["receipt"]["bonus"] for result in results) == [0, 5], results
        results = race(a, b, "settle", "same-round", "same-round", 2)
        assert sorted(result.get("credited") for result in results) == [False, True], results
        assert results[0]["receipt"] == results[1]["receipt"], results
        b.reload(wait_until="domcontentloaded")
        profile = reply(b, dispatch(b, "profile"))
        assert profile["view"]["salvage"] == 35 and profile["view"]["trophies"] == {"Sun Coin": 3}, profile

        results = race(a, b, "buy", "extra_bridge", "lantern_oil")
        assert sum(result["refusal"] == "" for result in results) == 1, results
        before = reply(a, dispatch(a, "profile"))["view"]
        assert len(before["upgrades"]) == 1 and before["salvage"] in (5, 15), before

        assert reply(a, dispatch(a, "queue", "interrupted", 9)) == {"queued": True}
        a.close()
        b.close()
        b = open_tab()
        after = reply(b, dispatch(b, "profile", "interrupted"))
        assert after["pending"] == {} and after["view"]["salvage"] == before["salvage"] + 9, after
        assert after["receipt"] == {"loot": 9, "bonus": 0, "total": 9}, after
        replay = reply(b, dispatch(b, "settle", "interrupted", 9))
        assert replay["credited"] is False and replay["receipt"] == after["receipt"], replay

        legacy = reply(b, dispatch(b, "legacy", amount=42))
        assert legacy["settled"] and legacy["view"]["salvage"] == 42, legacy
        legacy = reply(b, dispatch(b, "legacy", amount=99))
        assert legacy["view"]["salvage"] == 42, legacy

        b.evaluate("window.abortSketchSave = true")
        card = reply(b, dispatch(b, "card"))
        assert "Not saved yet" in card["text"] and "Salvage +" not in card["text"], card
        aborted = reply(b, dispatch(b, "profile"))
        assert len(aborted["pending"]) == 1 and aborted["view"] == after["view"], aborted
        b.evaluate("window.abortSketchSave = false")
        # The live retry should change the card only after credit commits.
        deadline = monotonic() + 30
        while monotonic() < deadline:
            card = reply(b, dispatch(b, "card-text"))
            if "Saved · Salvage +15 (10 loot + 5 star bonus)" in card["text"]:
                break
            # Stage 1 already had one star from the concurrency fixture. A fast clear pays
            # exactly one new star on top of the single chest.
            b.wait_for_timeout(250)
        else:
            raise AssertionError(card)
        # SS-27 (owner #27): every committed change is also written to the portal's storage (Playgama
        # Bridge; localStorage on this test platform). Copy that storage into a brand-new browser
        # profile, as a portal account would on another device: its first launch takes the progress.
        latest = reply(b, dispatch(b, "profile"))["view"]
        portal_copy = b.evaluate("() => JSON.stringify(Object.assign({}, localStorage))")
        assert not errors, errors
    finally:
        context.close()
    device = browser.new_context(viewport={"width": 800, "height": 450})
    try:
        device.add_init_script(INIT)
        json.loads(portal_copy)  # a JSON object literal, pasted into the script below
        device.add_init_script(
            "(() => { const saved = %s; for (const key in saved) localStorage.setItem(key, saved[key]); })()" % portal_copy)
        page = device.new_page()
        page.on("pageerror", lambda error: errors.append(str(error)))
        page.goto(url, wait_until="domcontentloaded")
        moved = reply(page, dispatch(page, "profile"))["view"]
        assert moved["salvage"] == latest["salvage"] and moved["upgrades"] == latest["upgrades"], (moved, latest)
        assert not errors, errors
    finally:
        device.close()
    print("[WEB_SAVE] PASS simultaneous tabs, purchase race, reload/replay, legacy import, abort, portal copy to a new device")
