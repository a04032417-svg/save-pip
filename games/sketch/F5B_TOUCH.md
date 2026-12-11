# SS-F5b — touch follow-ups to #52 (plan for critique before building)

Promised in Claude's review of Codex's F5 (#52), plus one gap found while reading it.

1. **Key bar hidden on touch devices.** `Touch` sets `SketchSettings.touch_wording` once in `_ready`
   (true when `_touch_device`). The HUD keyboard bar is hidden for the whole session on those devices
   (not in the `hidden_by_menu` group there, so the pause menu cannot show it again).
2. **Touch wording.** `SketchSettings._how_to()` and `SketchTutorial.text_for()` pick touch lines when
   `touch_wording` is true: "Move: left stick", "Camera: drag with two fingers", "Chalk: draw with one
   finger on the right half of the screen", decoy/ping = "the Decoy / Ping button (marks the screen
   centre)", raft chest = "Grab", pause = "the ❚❚ button". Arabic for every new line in `lang_ar.gd`.
3. **Lesson pill above the touch controls.** On touch the pill's bottom edge moves from 64 px to
   124 px above the screen edge so it never covers the stick (top at ~111 px) or the buttons (~54 px).
4. **Gap: no pause on touch.** Without a keyboard a touch player cannot open the pause menu, the
   settings, or restart. Add a fifth touch control, a ❚❚ button at the top-right corner (48×48, below
   the timer row is avoided: placed at y = 12, x = width − 60), which sends a `ui_cancel` press via
   `Input.parse_input_event` — the same path Esc takes, so the overlay, settings and feats panels close
   in the same order as with Esc.

Tests: `tests/web_touch.gd` reports `keys_visible`, `how_to_touch` and the pause button; `web_touch.py`
taps ❚❚, expects the pause menu, taps Resume, and checks the key bar stayed hidden. Unit: save_test
checks both wordings have the same placeholder counts in English and Arabic.

Owner: Claude. Reviewers: Gemini (/gemini) then Codex.
