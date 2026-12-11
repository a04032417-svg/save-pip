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
  - Payloads are JSON, and Bridge.mp sends JSON. Packed bytes go as one base64 string per batch: all packets queued since the last network tick are batched into one `send`.
  - The budget is in the four-seat section below (Codex, second review).
- **Codex (second review, on 73a8eb1)**: three details settled here.
  1. *Four-seat budget*: the 30 messages/s and 24 KB/s limits apply to every seat of a four-player raid (host plus three guests), including host fan-out. They count actual `send` calls after batching and splitting, and sends run on a fixed network tick, not on the browser frame rate. See "Four-seat budget".
  2. *Routing and sender*: delivery uses the SDK's `options.to`, and the sender comes only from the relay's `from` field. The fake relay reproduces exactly that contract. See "Relay contract".
  3. *Tests*: the "resend" unit test is replaced by ordered delivery, bounded queues and stale-packet handling. See "Test without Playgama's servers".
  - Portal QA still verifies the real `from` value and the four-player budget once the owner's token is configured.

## Relay contract (read from the vendored Bridge v2.5 SDK)
- **Send**: `Bridge.mp.send(type, data, {to})`. `to` is `"host"`, `"others"`, `"all"`, a Bridge player id or an array of ids (`multiplayer.gd` lines 231–239, `Bridge.MultiplayerTarget`).
- **Receive**: `message_received` delivers `{type, data, from}`. `from` is the sender's Bridge player id, set by the relay. `data` must be a Dictionary; the SDK replaces anything else with `{}`.
- **Limits in the client**: four players per room. Host timeout is 5 s. A send refused with `RATE_LIMITED` stays queued and is retried every 20 ms. The queue holds 1,000 messages; beyond that, sends are dropped with only a console warning. The relay's own rate and size limits (`PAYLOAD_TOO_LARGE`) are server-side and not visible in the client.
- **Routing rules for BridgePeer**:
  - A guest sends only to `"host"`. Guest-to-guest traffic goes through the host, as Godot's server relay already does.
  - The host sends a batch whose packets all go to one peer with `to: <that player id>`. Any other batch goes once with `to: "others"`, and each packet carries its Godot target (0 means everyone). A guest drops packets addressed to another peer. Identical bytes for several peers in one tick are sent once.
  - The sender's Godot peer id is looked up from `from` in the table built from `players`/`player_joined`. A `from` not in the table is dropped. Nothing in `data` names a sender, so a payload cannot claim to be another player.
  - Host is Godot peer 1 (`host_id`). Other ids are assigned on join and never reused within a room.

## Four-seat budget
- **Network tick**: 20 Hz from a physics-frame counter (every 3rd physics frame at 60 Hz), independent of the browser frame rate. A seat sends at most one batch per tick, plus split parts.
- **Game rates**: synchronizers at 20 Hz (`replication_interval` 0.05). `Net.send_input_state` moves from `_process` to the network tick, so a 144 Hz screen no longer sends 144 inputs/s.
  - Input carries the #50 jump press count and a new grab press count (same rule), so a press is never lost when only the newest input matters.
  - BridgePeer does not merge or drop outgoing packets; it only batches them.
- **Limits, per seat, measured in CI over a 60 s four-seat raid** (host plus three guests, guests driven by the existing bot steering):
  - sent: ≤ 30 relay `send` calls/s (expected 20) and ≤ 24 KB/s of JSON after base64;
  - received by each guest: ≤ 24 KB/s, which covers packets for other guests in an `"others"` batch;
  - a batch is split at 16 KB of JSON. Each part counts as a send.
- **Over budget or stalled**: the reliable queue is bounded at 2 s of traffic or 512 KB, whichever comes first. Past that, the room ends cleanly with "connection too slow" instead of desyncing. Stale unreliable packets are dropped on receipt. A guest that hears nothing from the host for 5 s (the SDK's host timeout) returns to the title with a message.
- **Gemini (room codes)**: no derived short code. The room's own `room_id` is shown and typed as-is, with copy/paste, so it cannot collide. Where `invite_to_room` exists, the invite button is preferred.
- **Gemini (tests)**: the fake relay adds random delay (20–120 ms) but keeps each sender→receiver link in order, as a WebSocket does; a message is never delivered before an earlier one on the same link. It also closes a tab without `player_left` (unclean disconnect), and the host must time the guest out within 10 s.

## Design (F11a)
1. **BridgePeer** (`MultiplayerPeerExtension`) carries the game's existing traffic over `Bridge.mp`:
   - The RPCs and `MultiplayerSynchronizer`s stay as they are, so the game code is unchanged.
   - The Bridge host is Godot peer 1, and Bridge player ids map to stable Godot peer ids.
   - A batch goes out as `send("p", {seq, part, parts, pk: [{t, ch, mode, b64}]}, {to})`. Each packet carries its Godot target, channel and transfer mode; routing follows "Relay contract".
   - Everything relies on the relay's ordering, so there is no resend layer. Unreliable traffic drops stale sequence numbers. A tick's packets are batched into one message, and a batch over 16 KB is split into ordered parts.
2. **Rates over the relay**: one 20 Hz network tick for synchronizers and inputs (see "Four-seat budget"). The jump and grab press counts keep presses intact.
3. **Title on the web**: "Play with friends", shown only when `Bridge.mp.is_supported`. It offers:
   - **Quick match** (`join_or_create_room`, 4 seats)
   - **Make a room**, which shows the room's own id to copy and share, plus `invite_to_room` where supported
   - **Join with a room id**
   Anywhere else the web stays solo and the panel says why, in one plain line.
4. **Host loss**: when the Bridge host changes mid-raid, the room ends for everyone with the existing "host disconnected" path. The raid is lost; the airship save stays with the host. Host migration is out of scope.
5. **Desktop**: keeps ENet and IP. Room codes on desktop would need a server of our own, which is outside the zero-cost scope.

## Test without Playgama's servers
- The test page injects a fake `window.bridge.multiplayer` with the same API and the same contract: `send(type, data, {to})` with every `to` form, delivery as `{type, data, from}` with `from` set by the fake, non-Dictionary `data` replaced by `{}`, four seats, and an optional `RATE_LIMITED` pause. It relays between browser tabs through `BroadcastChannel` and delivers only to the addressed tabs.
- Two real Godot tabs then play a raid together in CI:
  - the room is created and joined;
  - the host is the first player;
  - a guest stroke builds a bridge that the host sees;
  - a chest is carried and the raid is settled once;
  - when the guest leaves, the host continues;
  - when the host leaves, the guest returns to the title with a message.
- A four-seat budget test (headless, BridgePeer against an in-process copy of the fake) runs a 60 s raid. It fails above the per-seat limits in "Four-seat budget" and prints the measured counts as JSON.
- Unit tests for BridgePeer (no resend layer to test):
  - *ordered delivery*: reliable packets, including a batch split into parts, arrive complete and in send order under jitter;
  - *bounded queues*: during a 1 s `RATE_LIMITED` pause, reliable packets wait and then drain in order. Past the 2 s / 512 KB bound, the room ends with "connection too slow";
  - *stale packets*: an unreliable packet older than the newest seen from that sender on that channel is dropped;
  - *routing and sender*: a guest ignores packets addressed to another peer, a message from an unknown `from` is dropped, and a payload cannot change the sender.

## Owners
- Game side (BridgePeer, lobby flow): Codex per FIX_PLAN. Claude can build it if Codex stays busy, and Codex then reviews.
- Portal wiring and the test relay: Claude.

## Risks
- The relay's bandwidth, rate limit and payload limit are unknown, hence the lower rates and the 16 KB parts. Portal QA logs any `RATE_LIMITED` or `PAYLOAD_TOO_LARGE`; either one means the budget is lowered before go-live.
- The real relay can only be verified on Playgama. Our CI proves the adapter against an API-identical fake.
