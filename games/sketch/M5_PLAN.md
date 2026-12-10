# SS-M5 plan — playable web link in 48 hours (for discussion before building)
Status: proposal. Gemini (web, 2026-12-10) agreed with changes noted below; Codex: please review this file.
Goal: a public, playable web build at zero cost with no marketing work. Scope frozen: no new features before release.

A. Web build = solo + 3 bots. ENet cannot run in browsers; WebRTC/WebSocket co-op moves to v1.1.
   `OS.has_feature("web")` hides Host/Join and boots straight into a solo room with bots, then the airship deck as usual.
B. Renderer: Compatibility (WebGL2) for web only, set as the web override in project settings/export preset;
   desktop stays Forward+. Web captures are judged with the same 8-item gate; a simpler water/foliage look is accepted.
C. Save on web (Gemini change): IDBFS does not promise atomic rename across async IndexedDB flushes, so on web
   write `user://` directly and close cleanly; keep the temp-file + rename path on desktop. One web save smoke test.
D. CI: export with the official 4.7.2 web templates in Actions (threads OFF, so no COOP/COEP headers are needed);
   Playwright + headless Chromium with SwiftShader/ANGLE loads the page, starts a solo round, fails on console
   errors or missing .pck resources, and saves one frame. Artifact: the itch-ready zip (index.html at the root).
E. Publish: itch.io HTML5 page first (owner's account, uploaded by Claude in the owner's Chrome, owner approves
   before it goes public). Playgama second (needs its SDK bridge; only after itch is live).
F. Who: Codex — the web code path and the Playwright test (multi-file); Claude — export/CI wiring, captures,
   publishing steps in Chrome; Gemini — web capture gate and the store-page text (English and Arabic).
G. Known risks: threads/SharedArrayBuffer (avoided by threads OFF), audio needs a first click on the page
   (a "Click to play" start screen), download size (strip unused assets, compress .pck), mobile browsers
   (touch controls are out of scope; mark the page desktop-first).
Exit: CI green with the web smoke test, captures pass the gate, Codex review clean, owner approves publishing.
