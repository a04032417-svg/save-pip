# SS-F8b — a daily raid and leaderboards (owner issue #11, the part F8a left), plan for critique

F8a gave heroes their abilities and ten feats. #11 also asks for daily tasks and a leaderboard. Codex
owns F8 but is at its review limit; per the owner's rule Claude builds, Codex reviews when back.

## Daily raid (solo, like the practice cove)
- One raid per UTC day, the same for everyone: the date picks one of the 9 stages and one twist from
  the existing modifiers (extra bees, fast ram, night) that the stage does not already have.
- Title: a **Daily** button beside Practice and Feats, labelled with today's stage and twist
  ("Daily · Ram's Lane · night"). Open on day one, whatever is unlocked: it is a side dish.
- It pays salvage like any raid, but records **no stage stars, best times or unlocks** (the campaign
  stays the way to progress).
- Score = treasure brought home × 1000 + whole seconds of tide left. This device keeps today's best and
  a day **streak** (yesterday played → +1, else 1). Two new feats: *Daily Raider* (finish a daily) and
  *Three in a Row* (a 3-day streak).
- The end card adds: "Daily score N · best today M · streak S days".

## Leaderboards through the platform (zero cost)
- Playgama Bridge has leaderboards with daily/weekly periods when the game's public token is set (the
  same token as web rooms). With `Bridge.leaderboards.type == in_game`, a daily score is sent to the
  board `daily_raid`, and the Daily panel shows today's top 5 with your rank. `native` boards get the
  score only; `native_popup` gets a "Leaderboard" button. `not_available` (anywhere else, and before
  the token): the local best and streak only — the panel says so in one line.
- The board id is created in the Playgama console by the owner (noted in the PR); nothing is sent before.

## Tests
- save_test: the daily pick is stable for a date and changes across dates; a twist never repeats the
  stage's own; score, best-of-day and streak rules (gap day resets); no stars/best times/unlocks.
- m3 solo: the Daily button starts the right stage with the twist and the settled card shows the score.
- web: Bridge leaderboard calls are skipped when `type` is not_available (no errors in the console).
