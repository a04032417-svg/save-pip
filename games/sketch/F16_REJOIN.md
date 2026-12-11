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

## After Gemini's FIX FIRST on the plan
- **Tokens cannot be guessed or seen**: 128 random bits, sent only to the host in the auth exchange,
  never replicated to other players. A kept seat is single-use: the first matching token takes it and
  the record is deleted. A spoofer would need the token itself.
- **Nothing replicates before the host says so**: SceneMultiplayer ignores every non-auth packet from a
  pending peer (its poll drops them) and sends spawns only after both sides complete. The guest builds
  its island only after the host's explicit `REJOIN` reply; the host completes its side in that reply.
- **Raid ends during a rejoin**: the guest's early island is dropped by the room update (HUB), exactly
  as for everyone else; the host then seats it like any airship joiner. Tested.
- **Web relay**: rooms are closed to quick match during a raid. When a player drops mid-raid the host
  reopens the room for 2 minutes so the room id works again; a stranger who lands in it meanwhile is
  turned away by the lobby ("This round has already started."). After a rejoin or 2 minutes it closes.

## Built (this PR)
Desktop/ENet rejoin with the token, the HELLO-first admission, the island built before completion,
the same hero and trim, and the Rejoin raid button. The web-relay part (reopen the room for a pending
rejoin, rejoin by room id) lands right after #57 is merged into this chain, since it needs
`SketchOnline` and `Lobby.room_code` from that PR.
