# F11 — playing together on the web (owner items 4 and 5)

Status: plan for critique (Gemini via `/gemini`, Codex via review). Nothing is built yet.

## Problem
- **#4**: the browser build is solo with three bots. Co-op, the heart of the game, works only on the desktop build.
- **#5**: desktop co-op needs a typed IP address. There are no room codes, no relay and no quick match.

## Finding (zero cost)
The vendored Playgama Bridge v2.5 has a multiplayer module, `Bridge.mp`. It offers:
- rooms: `create_room`, `join_room`, `join_or_create_room`, `room_id`, `invite_to_room`
- a host: `host_id` and the `host_changed` signal
- `player_joined` / `player_left`
- a relay: `send(type, data)` and `message_received`
- `sync_state`

It is live only where the platform runs it (`is_supported`), for example on Playgama itself. Elsewhere it reports unsupported. Using it costs us nothing and needs no server of our own.

## Requirements found in review
- **Codex P2 (blocking for go-live)**: Bridge multiplayer is "supported" only when `playgama-bridge-config.json` carries a Playgama SaaS public token (`saas.publicToken`), or the page gets `public_token`. The browser also needs WebSocket support, and the platform must not be on the SDK's exclusion list. Being hosted on Playgama is not enough by itself.
  - The token comes from the owner's Playgama developer account. That is the owner's action, and I asked for it.
  - Until a token is configured, the feature stays hidden and the web stays solo.
  - CI proves the adapter with a fake relay. A real relay check comes after the token arrives: a manual two-tab test on Playgama's QA tool.
- **Gemini**: the relay is a WebSocket service, so it is reliable and ordered. We add no ACK or resend layer of our own; that would only add latency.
  - Unreliable Godot traffic is sent over it like everything else. Stale unreliable packets are simply dropped by sequence number.
  - Payloads are JSON, and Bridge.mp sends JSON. Packed bytes go as one base64 string per batch: all packets for a frame are batched into one `send`, keeping the message count at one per peer per tick.
  - CI measures message counts and bytes per second for a 2-player raid and fails above a budget: 30 messages/s and 24 KB/s per peer.
- **Gemini (room codes)**: no derived short code. The room's own `room_id` is shown and typed as-is, with copy/paste, so it cannot collide. Where `invite_to_room` exists, the invite button is preferred.
- **Gemini (tests)**: the fake relay adds random delay (20–120 ms). It also closes a tab without `player_left` (unclean disconnect), and the host must time the guest out within 10 s.

## Design (F11a)
1. **BridgePeer** (`MultiplayerPeerExtension`) carries the game's existing traffic over `Bridge.mp`:
   - The RPCs and `MultiplayerSynchronizer`s stay as they are, so the game code is unchanged.
   - The Bridge host is Godot peer 1, and Bridge player ids map to stable Godot peer ids.
   - Packets go out as `send("p", {to, ch, mode, seq, b64})`, carrying the channel, the transfer mode and a sequence number.
   - Everything relies on the relay's ordering, so there is no resend layer. Unreliable traffic drops stale sequence numbers. A frame's packets are batched into one message, and a batch over the size limit is split.
2. **Rates over the relay**: synchronizers at 20 Hz and inputs at 30 Hz. The jump press count from #50 keeps jumps intact.
3. **Title on the web**: "Play with friends", shown only when `Bridge.mp.is_supported`. It offers:
   - **Quick match** (`join_or_create_room`, 4 seats)
   - **Make a room**, which shows the room's own id to copy and share, plus `invite_to_room` where supported
   - **Join with a room id**
   Anywhere else the web stays solo and the panel says why, in one plain line.
4. **Host loss**: when the Bridge host changes mid-raid, the room ends for everyone with the existing "host disconnected" path. The raid is lost; the airship save stays with the host. Host migration is out of scope.
5. **Desktop**: keeps ENet and IP. Room codes on desktop would need a server of our own, which is outside the zero-cost scope.

## Test without Playgama's servers
- The test page injects a fake `window.bridge.multiplayer` with the same API. It relays between two browser tabs through `BroadcastChannel`.
- Two real Godot tabs then play a raid together in CI:
  - the room is created and joined;
  - the host is the first player;
  - a guest stroke builds a bridge that the host sees;
  - a chest is carried and the raid is settled once;
  - when the guest leaves, the host continues;
  - when the host leaves, the guest returns to the title with a message.
- A unit test covers BridgePeer's sequence numbers, chunking and resend.

## Owners
- Game side (BridgePeer, lobby flow): Codex per FIX_PLAN. Claude can build it if Codex stays busy, and Codex then reviews.
- Portal wiring and the test relay: Claude.

## Risks
- The relay's bandwidth and latency are unknown, hence the lower rates and the chunking.
- The real relay can only be verified on Playgama. Our CI proves the adapter against an API-identical fake.
