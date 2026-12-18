// Spell Survivors relay: a Cloudflare Worker (front door) + one SQLite-backed Durable Object per room.
//
// The relay is deliberately dumb. It hands out room codes, assigns peer ids (host = 1), tells the host who joined and
// left, and forwards binary frames host -> client(s) and client -> host. No game logic, nothing is stored except the
// room's token while it is open. See docs/ONLINE.md.
//
// Wire format
//   Text frames (JSON), relay -> peer:
//     {"t":"welcome","id":N,"v":1}          you are in; N is your peer id (host is always 1)
//     {"t":"join","id":N}                   (host only) a client joined
//     {"t":"leave","id":N}                  (host only) a client left
//     {"t":"error","code":"room_full",...}  then the socket is closed
//     {"t":"closed","reason":"host_left"}   the room is over, then the socket is closed
//   Text frame "ping" from a peer -> auto-response "pong" (answered by the runtime without waking the object).
//   Binary frames, peer -> relay:  [target u8][flags u8][payload...]
//     host: target 0 = every client, 2..255 = that client.  client: target is ignored (always the host).
//   Binary frames, relay -> peer:  [source u8][flags u8][payload...]
//     flags: bit0 = unreliable (a receiver may drop stale ones), bit6 = pong, bit7 = ping (end-to-end RTT probes,
//     not counted as room activity). The relay does not interpret the payload.

import { DurableObject } from "cloudflare:workers";

const PROTOCOL = 1;
const MAX_PLAYERS = 4;                 // host + 3 clients
const ALPHABET = "BCDFGHJKMNPQRSTVWXZ23456789"; // no vowels (no words), no L, 0, 1
const CODE_LEN = 5;
const MAX_FRAME = 64 * 1024;           // bytes; a snapshot at 600 enemies is ~6 KB
const RATE_PER_SEC = 400;              // sustained messages / s / socket (host ~30-100, client ~30-60)
const RATE_BURST = 800;
const RATE_STRIKES_MAX = 300;          // dropped messages before the socket is closed
const NO_HOST_TTL_MS = 2 * 60 * 1000;  // POST /room without a host connecting
const IDLE_TTL_MS = 20 * 60 * 1000;    // no game data at all
const MAX_LIFE_MS = 4 * 60 * 60 * 1000;
const CLOSE_HOST_LEFT = 4001;

const CORS = { "access-control-allow-origin": "*", "access-control-allow-headers": "*" };
const json = (obj, status = 200) =>
  new Response(JSON.stringify(obj), { status, headers: { "content-type": "application/json", ...CORS } });

function newCode() {
  const b = new Uint8Array(CODE_LEN);
  crypto.getRandomValues(b);
  let s = "";
  for (const x of b) s += ALPHABET[x % ALPHABET.length];
  return s;
}

function normalizeCode(raw) {
  return (raw || "").toUpperCase().replace(/[^A-Z0-9]/g, "");
}

function validCode(c) {
  if (c.length !== CODE_LEN) return false;
  for (const ch of c) if (!ALPHABET.includes(ch)) return false;
  return true;
}

// An accepted-then-rejected socket: the client gets a readable error instead of an opaque failed handshake.
function rejectSocket(code, message, closeCode, extra = {}) {
  const pair = new WebSocketPair();
  const [client, server] = Object.values(pair);
  server.accept();
  server.send(JSON.stringify({ t: "error", code, message, v: PROTOCOL, ...extra }));
  server.close(closeCode, code);
  return new Response(null, { status: 101, webSocket: client });
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const parts = url.pathname.split("/").filter(Boolean);
    if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: CORS });

    if (parts.length === 0) return json({ service: "spell-survivors-relay", protocol: PROTOCOL, maxPlayers: MAX_PLAYERS });

    const clientVersion = parseInt(url.searchParams.get("v") || "0", 10);

    // POST /room -> { code, token }
    if (parts[0] === "room" && parts.length === 1 && request.method === "POST") {
      if (clientVersion !== PROTOCOL) {
        return json({ error: "version_mismatch", message: "Update the game: this server speaks protocol " + PROTOCOL, protocol: PROTOCOL }, 426);
      }
      if (env.CREATE_LIMITER) {
        const ip = request.headers.get("cf-connecting-ip") || "local";
        const { success } = await env.CREATE_LIMITER.limit({ key: ip });
        if (!success) return json({ error: "rate_limited", message: "Too many rooms, try again in a minute" }, 429);
      }
      for (let i = 0; i < 8; i++) {
        const code = newCode();
        const stub = env.ROOM.get(env.ROOM.idFromName(code));
        const token = await stub.init(code);
        if (token) return json({ code, token, protocol: PROTOCOL, maxPlayers: MAX_PLAYERS });
      }
      return json({ error: "busy", message: "Could not allocate a room code" }, 503);
    }

    // GET /room/<code>/ws  (WebSocket upgrade)
    if (parts[0] === "room" && parts.length === 3 && parts[2] === "ws") {
      if (request.headers.get("upgrade") !== "websocket") return json({ error: "expected_websocket" }, 426);
      if (clientVersion !== PROTOCOL) {
        return rejectSocket("version_mismatch", "Update the game to join this room", 4426, { server_v: PROTOCOL });
      }
      const code = normalizeCode(parts[1]);
      if (!validCode(code)) return rejectSocket("room_not_found", "No such room", 4004);
      return env.ROOM.get(env.ROOM.idFromName(code)).fetch(request);
    }

    return json({ error: "not_found" }, 404);
  },
};

export class Room extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.env = env;
    this.lastActivity = Date.now();
    this.peers = null;            // Map id -> WebSocket (rebuilt after hibernation)
    this.buckets = new Map();     // id -> {tokens, t, strikes}
    this.sendQueue = new Map();   // dev latency simulation: id -> last release time
    this.ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }

  // ---------------------------------------------------------------- lifecycle

  /** Called by the Worker right after picking a code. Returns the host token, or null if the code is taken. */
  async init(code) {
    const st = await this.ctx.storage.get("room");
    if (st) return null;
    const tb = new Uint8Array(16);
    crypto.getRandomValues(tb);
    const token = [...tb].map((x) => x.toString(16).padStart(2, "0")).join("");
    await this.ctx.storage.put("room", { code, token, created: Date.now(), nextId: 2 });
    this.lastActivity = Date.now();
    await this.reschedule();
    return token;
  }

  async reschedule() {
    const st = await this.ctx.storage.get("room");
    if (!st) return;
    const hostUp = this.hostSocket() !== null;
    const next = hostUp
      ? Math.min(this.lastActivity + IDLE_TTL_MS, st.created + MAX_LIFE_MS)
      : st.created + NO_HOST_TTL_MS;
    await this.ctx.storage.setAlarm(Math.max(next, Date.now() + 1000));
  }

  async alarm() {
    const st = await this.ctx.storage.get("room");
    if (!st) return;
    const now = Date.now();
    if (this.hostSocket() === null && now - st.created >= NO_HOST_TTL_MS) return this.closeRoom("no_host");
    if (now - st.created >= MAX_LIFE_MS) return this.closeRoom("expired");
    if (this.hostSocket() !== null && now - this.lastActivity >= IDLE_TTL_MS) return this.closeRoom("idle");
    await this.reschedule();
  }

  async closeRoom(reason) {
    const socks = this.ctx.getWebSockets();
    await this.ctx.storage.deleteAlarm();
    await this.ctx.storage.deleteAll();
    for (const ws of socks) {
      try {
        ws.send(JSON.stringify({ t: "closed", reason }));
        ws.close(CLOSE_HOST_LEFT, reason);
      } catch (_) { /* already gone */ }
    }
    this.peers = new Map();
  }

  // ---------------------------------------------------------------- sockets

  ensurePeers() {
    if (this.peers) return this.peers;
    this.peers = new Map();
    for (const ws of this.ctx.getWebSockets()) {
      const a = ws.deserializeAttachment();
      if (a && a.id) this.peers.set(a.id, ws);
    }
    return this.peers;
  }

  hostSocket() {
    return this.ensurePeers().get(1) || null;
  }

  async fetch(request) {
    const url = new URL(request.url);
    const role = url.searchParams.get("role") === "host" ? "host" : "client";
    const st = await this.ctx.storage.get("room");
    if (!st) return rejectSocket("room_not_found", "No such room", 4004);
    const peers = this.ensurePeers();

    let id;
    if (role === "host") {
      if (url.searchParams.get("token") !== st.token) return rejectSocket("bad_token", "Not the host of this room", 4003);
      if (peers.has(1)) return rejectSocket("host_exists", "This room already has a host", 4003);
      id = 1;
    } else {
      if (!peers.has(1)) return rejectSocket("room_not_found", "The host is not connected", 4004);
      if (peers.size >= MAX_PLAYERS) return rejectSocket("room_full", "The room is full (max " + MAX_PLAYERS + " players)", 4005);
      id = st.nextId;
      while (peers.has(id) || id < 2 || id > 250) id = id >= 250 ? 2 : id + 1;
      st.nextId = id >= 250 ? 2 : id + 1;
      await this.ctx.storage.put("room", st);
    }

    const pair = new WebSocketPair();
    const [client, server] = Object.values(pair);
    this.ctx.acceptWebSocket(server);
    server.serializeAttachment({ id, role });
    peers.set(id, server);
    this.buckets.set(id, { tokens: RATE_BURST, t: Date.now(), strikes: 0 });
    this.lastActivity = Date.now();
    server.send(JSON.stringify({ t: "welcome", id, v: PROTOCOL, code: st.code }));
    if (role === "client") {
      peers.get(1).send(JSON.stringify({ t: "join", id }));
    }
    await this.reschedule();
    return new Response(null, { status: 101, webSocket: client });
  }

  allow(id) {
    const now = Date.now();
    let b = this.buckets.get(id);
    if (!b) { b = { tokens: RATE_BURST, t: now, strikes: 0 }; this.buckets.set(id, b); }
    b.tokens = Math.min(RATE_BURST, b.tokens + ((now - b.t) / 1000) * RATE_PER_SEC);
    b.t = now;
    if (b.tokens >= 1) { b.tokens -= 1; return true; }
    b.strikes++;
    return false;
  }

  deliver(dest, buf) {
    const delay = parseInt(this.env.DEV_DELAY_MS || "0", 10);
    if (!delay) { try { dest.send(buf); } catch (_) {} return; }
    // Dev only: simulated one-way latency + jitter, in order per destination.
    const jitter = parseInt(this.env.DEV_JITTER_MS || "0", 10);
    const key = dest.deserializeAttachment()?.id || 0;
    const now = Date.now();
    const at = Math.max(this.sendQueue.get(key) || 0, now + delay + Math.random() * jitter);
    this.sendQueue.set(key, at);
    setTimeout(() => { try { dest.send(buf); } catch (_) {} }, at - now);
  }

  async webSocketMessage(ws, message) {
    const a = ws.deserializeAttachment();
    if (!a) return;
    if (typeof message === "string") return; // "ping" never gets here (auto-response); nothing else is accepted
    if (message.byteLength < 2 || message.byteLength > MAX_FRAME) {
      ws.close(1009, "frame_size");
      return;
    }
    if (!this.allow(a.id)) {
      if (this.buckets.get(a.id).strikes > RATE_STRIKES_MAX) ws.close(1008, "rate_limited");
      return;
    }
    const v = new Uint8Array(message);
    const flags = v[1];
    if ((flags & 0xc0) === 0) this.lastActivity = Date.now();
    const peers = this.ensurePeers();
    if (a.role === "host") {
      const target = v[0];
      v[0] = 1;
      if (target === 0) {
        for (const [id, dest] of peers) if (id !== 1) this.deliver(dest, message);
      } else {
        const dest = peers.get(target);
        if (dest && target !== 1) this.deliver(dest, message);
      }
    } else {
      const host = peers.get(1);
      v[0] = a.id;
      if (host) this.deliver(host, message);
    }
  }

  async webSocketClose(ws, code, reason, wasClean) {
    await this.dropSocket(ws);
  }

  async webSocketError(ws, error) {
    await this.dropSocket(ws);
  }

  async dropSocket(ws) {
    const a = ws.deserializeAttachment();
    try { ws.close(1000, "bye"); } catch (_) {}
    if (!a) return;
    const peers = this.ensurePeers();
    if (peers.get(a.id) === ws) peers.delete(a.id);
    this.buckets.delete(a.id);
    if (a.role === "host") {
      await this.closeRoom("host_left");
    } else {
      const host = peers.get(1);
      if (host) try { host.send(JSON.stringify({ t: "leave", id: a.id })); } catch (_) {}
    }
  }
}
