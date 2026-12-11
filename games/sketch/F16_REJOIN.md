# SS-16 — a dropped player rejoins the raid in the same seat (owner issue #16), plan for critique

Codex owns #16 but is at its review limit; per the owner's rule the work moves to Claude, Codex
reviews when back. Today a guest who loses the connection mid-raid can only come back between raids:
`Lobby._authorize_peer` refuses everyone while a raid runs ("This round has already started.").

## Who may come back
- Every device keeps a random **player token** (settings.cfg). A guest's first auth message is
  `HELLO <token>`; the host answers only after it (today it answers at once).
- When a guest leaves during STARTING/PLAYING, the host keeps `{token: {hero, trim}}` for that raid.
- Mid-raid the host admits a guest **only if its token is in that list** and a seat is free (a bot
  holds it: `main.gd` already frees a bot for a joining player). Anyone else still hears "This round
  has already started." The list empties when the raid ends.

## Loading before admission (the hard part)
The host's spawners replicate every live node to a peer the moment it is admitted, so the island
must exist on the returning guest first. The host's reply is `REJOIN <stage> <island>`; the guest sets
`Lobby.stage/island`, builds the raid scene (`prepare_round`), and only then completes its side of
the authentication. Admission happens when both sides have completed, so spawns land on a built
island. The auth timeout is 2.8 s today; a returning guest gets 10 s (web loading is slower).

## Same seat
The host restores the kept hero and trim before `main.gd` spawns the player, so the avatar and the
hero's ability come back. Carried treasure is not restored: a drop already put the chest down.

## How the player gets back
- After "Lost connection to the host." mid-raid, the title shows **Rejoin raid** for 2 minutes. It
  reconnects to the same IP:port (desktop) or the same room id (web).
- Web: the room stays joinable by id during a raid but leaves quick match. If the relay cannot do
  that (it only has open/closed), rejoin is desktop-only until portal QA shows a way.

## Tests
- m3: a guest drops mid-raid (process killed), comes back with its token: same hero, a bot gone, raid
  goes on; a stranger is still refused mid-raid; the list empties when the raid ends.
- relay_test / web_online: a returning web guest by room id, if the relay allows it.
