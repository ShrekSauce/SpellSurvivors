# Online play (room codes through a Cloudflare relay)

Friends join over the internet with a 5-character room code. No port forwarding, no accounts. The old LAN / direct-IP mode (ENet, UDP 24680) is still there as a fallback. Several groups can play at the same time: every room is independent.

## How it works

```
 host game  --wss-->  Cloudflare Worker  --> Durable Object "Room ABCDE"  <--wss--  client games
```

- The **Worker** (`relay/src/index.js`) is the front door. `POST /room` makes a room and returns `{code, token}`. `GET /room/<code>/ws` upgrades to a WebSocket.
- Each room is one **Durable Object** (SQLite-backed, so it works on the free plan) that keeps the room's sockets and its host token. It uses the **WebSocket Hibernation API**, so an idle room costs nothing.
- The relay is dumb. It assigns peer ids (host = 1, clients 2 and up), tells the host who joined and left, and forwards binary frames host to client(s) and client to host with a 2-byte header. **No game logic and no game data is stored.**
- The game (still host-authoritative) is unchanged above the transport. `godot/net/relay_peer.gd` is a `MultiplayerPeerExtension` over a `WebSocketPeer`, so `Net`, RPCs, peer ids and transfer modes work as with ENet. Only `net.gd` knows which transport is active.
- **Unreliable is emulated** (everything is one TCP stream): if several snapshots queue up on a client, only the newest is kept; if the host's socket is backing up (a slow client), snapshots are skipped instead of queued. The host sends a snapshot once per 50 ms as one broadcast frame and the relay fans it out, so a 4-player room does not cost 3x the messages.
- Inputs are sent at 30 per second in online mode (each packet already repeats the last 4 commands).
- **Interpolation delay** is adaptive in online mode (`NetClient._adapt_delay`): it starts at the usual 100 ms and grows up to 400 ms when snapshots arrive in bursts, then shrinks slowly. On ENet it stays fixed at 100 ms.
- A ping to the host (through the relay, end to end) is shown in the lobby.

### Wire format

Text frames (JSON, relay to peer): `welcome {id}`, `join {id}` / `leave {id}` (host only), `error {code}`, `closed {reason}`. A text `ping` is answered with `pong` by the runtime without waking the room.
Binary frames: peer to relay `[target u8][flags u8][payload]` (host: target 0 = every client, N = client N; clients always reach the host), relay to peer `[source u8][flags u8][payload]`. Flags: bit0 unreliable, bits 2-3 channel, bit6 pong, bit7 ping (RTT probes, not counted as activity).
Close codes carry the reason too (`4004 room_not_found`, `4005 room_full`, `4001 host_left` and so on), because a text frame sent right before a close can be lost.
`PROTOCOL = 1` lives in `relay/src/index.js` and `godot/net/relay_config.gd`. A mismatch gives "Your game version does not match the server. Update the game."

### Limits and abuse protection

| what | value |
|---|---|
| players per room | 4 (host + 3), the 5th gets `room_full` |
| room code | 5 characters from `BCDFGHJKMNPQRSTVWXZ23456789` (no vowels, so no words; no L, 0, 1) = 14 million codes |
| frame size | 64 KB max (a 600-enemy snapshot is 6 KB), bigger closes the socket |
| rate | 400 messages/s per socket sustained (burst 800); a socket that keeps exceeding it is closed |
| room creation | 20 per minute per IP per Cloudflare location (Rate Limiting binding, `CREATE_LIMITER`) |
| lifetime | closed when the host leaves, 2 min after creation if no host connected, 20 min without any game data, 4 h at most |
| unknown / malformed codes | rejected before any room is touched |

## Setup / deploy

You need a free Cloudflare account. Nothing here logs in for you.

```
cd relay
npm install
npx wrangler login          # opens the browser once
npx wrangler deploy
```

`deploy` prints the Worker address, for example `https://spell-survivors-relay.<your-subdomain>.workers.dev`. Put it in **`godot/net/relay_config.gd`** (`DEFAULT_URL`, as `wss://spell-survivors-relay.<your-subdomain>.workers.dev`) and rebuild the game. Until you do, HOST ONLINE shows "Online play is not set up yet". Alternatives without a rebuild: the project setting `spellsurvivors/net/relay_url`, or the `--relay=wss://...` command line flag. If the first deploy asks for a subdomain, pick one in the Cloudflare dashboard under Workers & Pages.

If `wrangler deploy` complains about the `[[ratelimits]]` block (older wrangler or account), delete that block; the relay then just skips the room-creation limit.

Check it: open the Worker address in a browser, you should see `{"service":"spell-survivors-relay","protocol":1,...}`.

## Playing

- **Host:** MULTIPLAYER, **HOST ONLINE**. The lobby shows the room code big, with **COPY CODE**. Tell your friends the code.
- **Join:** MULTIPLAYER, type the code, **JOIN**. The box accepts a room code (5 characters) or an IP / old join code; it tells them apart by format.
- **HOST LAN** is the old direct mode (join code or IP, UDP port forwarding for internet).
- Messages shown: relay unreachable, room not found, room full, version mismatch, host left (also: room idle / expired).

## Local testing

```
cd relay && npm install
npx wrangler dev --port 8787                       # local relay, no Cloudflare login
node test/relay_test.mjs                           # protocol test: two rooms, forwarding, full room, bad codes, host leaves
cd ../godot && bash tools/relay_test.sh 60         # headless games through a local relay (2 rooms at once + lobby tests)
```

`tools/relay_test.sh` env: `ROOMS=A` (one room), `STRESS=600` (600 enemies), `RELAY_DELAY_MS=40 RELAY_JITTER_MS=40` (the local relay delays every forwarded frame by that much, in order, one way). Dev flags for the game: `--host-online`, `--join=<code>`, `--relay=ws://127.0.0.1:8787`, `--netstats` (adds relay message counts and the client's buffer in ms).

## Costs: Cloudflare free plan

Sources checked (December 2026): [Durable Objects pricing](https://developers.cloudflare.com/durable-objects/platform/pricing/), [limits](https://developers.cloudflare.com/durable-objects/platform/limits/), [WebSockets best practices](https://developers.cloudflare.com/durable-objects/best-practices/websockets/), [Rate Limiting binding](https://developers.cloudflare.com/workers/runtime-apis/bindings/rate-limit/).

- Durable Objects are available on the free plan **only with the SQLite storage backend**, which is what `wrangler.toml` uses (`new_sqlite_classes`).
- Free allowance per day: **100,000 requests**, **13,000 GB-s** of duration, 5 million rows read, 100,000 rows written, 5 GB storage.
- **Billing of WebSocket messages:** each incoming message counts toward requests at a **20:1 ratio** (100 messages = 5 requests). Opening a socket is one request. **Messages the room sends out are not billed.** Hibernating rooms are not billed for duration.
- Limits: 32 MiB per received message (we cap at 64 KB), 30 s CPU per message (we use well under 1 ms). The pages do not state a connections-per-object limit; a room has 4.
- The text `ping` keepalive is answered by the runtime and is not billed.

**Estimate for one 4-player, 20-minute session** (3 clients): messages the relay receives per second = host about 45 (one snapshot broadcast at 20 Hz, events, details) + 3 clients x about 31 (30 inputs/s + pings and picks) = about 140 per second. 1200 s x 140 = 168,000 messages = **about 8,400 billed requests**. Duration while active: 128 MB x 1200 s = about 150 GB-s. So the **request quota is the limit: about 11 such sessions per day** across everyone using your relay (2-player sessions are about 4,500 requests, so about 22 per day). Duration allows about 85 sessions per day, storage and rows are negligible. Room creation and socket opens add a handful of requests per session.
Measured values from the local test are in `docs/DECISIONS.md`. If the daily quota runs out, Cloudflare rejects requests until the next day (00:00 UTC) and HOST ONLINE reports the server as unreachable; the LAN mode keeps working. The paid Workers plan ($5/month) raises the allowance to 1 million requests/month included, then $0.15 per million.

## Privacy

- Traffic passes through **your** Cloudflare account. Players need no account and no login; the game sends no names, only the gameplay data it already sent over ENet (wizard choice, inputs, snapshots).
- The relay stores only a room's code, host token and creation time while the room exists, and deletes it when the room closes. It does not log or store game traffic. Cloudflare itself sees connection metadata (IP addresses) as it does for any Worker. `observability` is off in `wrangler.toml`.
- Anyone who knows a room code can try to join while the room has a free slot; the host sees who joined. Codes are random and rooms close with the host.

## Open risks / things to know

- TCP head-of-line blocking: a lost packet stalls the stream for a round trip, so online play is a little less smooth than ENet on a lossy connection. The adaptive buffer hides most of it.
- A 600-enemy snapshot stream is about 120 KB/s per client download; fine on broadband, heavy on mobile data.
- Free-plan quota is shared by everyone who finds your relay URL. Treat the URL as semi-private; for a wider audience move to the paid plan.
- Not run against the real Cloudflare network by the build (no login in the build environment): TLS, real latency and the production hibernation behaviour are verified only locally with `wrangler dev`.
