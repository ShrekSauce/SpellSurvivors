// Protocol test against a running local relay (npx wrangler dev --port 8787). Usage: node test/relay_test.mjs [http://127.0.0.1:8787]
const BASE = process.argv[2] || "http://127.0.0.1:8787";
const WS = BASE.replace(/^http/, "ws");
let fails = 0;
const check = (name, ok, extra = "") => { console.log((ok ? "  ok   " : "  FAIL ") + name + (ok ? "" : " " + extra)); if (!ok) fails++; };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function createRoom() {
  const r = await fetch(`${BASE}/room?v=1`, { method: "POST" });
  return { status: r.status, ...(await r.json()) };
}
function open(code, role, token, v = 1) {
  const q = `v=${v}&role=${role}` + (token ? `&token=${token}` : "");
  const ws = new WebSocket(`${WS}/room/${code}/ws?${q}`);
  ws.binaryType = "arraybuffer";
  const c = { ws, text: [], bin: [], closed: null };
  ws.onmessage = (e) => (typeof e.data === "string" ? c.text.push(JSON.parse(e.data)) : c.bin.push(new Uint8Array(e.data)));
  ws.onclose = (e) => { c.closed = { code: e.code, reason: e.reason }; };
  c.ready = new Promise((res) => { ws.onopen = res; ws.onerror = res; });
  return c;
}
const last = (c, t) => c.text.filter((m) => m.t === t).pop();

const A = await createRoom();
const B = await createRoom();
check("rooms created, codes differ", A.code && B.code && A.code !== B.code, JSON.stringify([A.code, B.code]));
check("code format (5 chars, no vowels)", /^[BCDFGHJKMNPQRSTVWXZ2-9]{5}$/.test(A.code), A.code);
check("old client version rejected on POST (426)", (await fetch(`${BASE}/room?v=0`, { method: "POST" })).status === 426);

const hA = open(A.code, "host", A.token); const hB = open(B.code, "host", B.token);
await Promise.all([hA.ready, hB.ready]); await sleep(300);
check("host welcome id=1", last(hA, "welcome")?.id === 1);

const cA1 = open(A.code, "client"); const cB1 = open(B.code, "client");
await Promise.all([cA1.ready, cB1.ready]); await sleep(300);
check("client welcome id>=2", last(cA1, "welcome")?.id >= 2);
check("host told about join", last(hA, "join")?.id === last(cA1, "welcome")?.id);

// forwarding: client -> host, host -> client, broadcast, no cross-talk
cA1.ws.send(new Uint8Array([1, 0, 11, 22, 33]));
cB1.ws.send(new Uint8Array([1, 0, 99]));
await sleep(300);
check("client->host arrives with source id", hA.bin.length === 1 && hA.bin[0][0] === last(cA1, "welcome").id && hA.bin[0][2] === 11);
check("room B host got only B's frame", hB.bin.length === 1 && hB.bin[0][2] === 99);
hA.ws.send(new Uint8Array([0, 1, 7, 7]));
await sleep(300);
check("host broadcast reaches A's client with source 1, unreliable flag", cA1.bin.length === 1 && cA1.bin[0][0] === 1 && cA1.bin[0][1] === 1);
check("host broadcast does not reach room B", cB1.bin.length === 0);

// fill room A to 4 players, 5th rejected
const cA2 = open(A.code, "client"), cA3 = open(A.code, "client");
await Promise.all([cA2.ready, cA3.ready]); await sleep(300);
check("4 players fit", last(cA2, "welcome") && last(cA3, "welcome"));
const cA4 = open(A.code, "client"); await cA4.ready; await sleep(300);
check("5th player rejected: room_full", last(cA4, "error")?.code === "room_full" && cA4.closed);
// targeted send
const id2 = last(cA2, "welcome").id;
cA2.bin.length = 0; cA3.bin.length = 0;
hA.ws.send(new Uint8Array([id2, 0, 5]));
await sleep(300);
check("targeted host frame reaches only its target", cA2.bin.length === 1 && cA3.bin.length === 0);

// errors
const bad = open("BBBBB", "client"); await bad.ready; await sleep(300);
check("unknown code rejected: room_not_found", last(bad, "error")?.code === "room_not_found");
const junk = open("!!", "client"); await junk.ready; await sleep(300);
check("malformed code rejected", last(junk, "error")?.code === "room_not_found");
const old = open(A.code, "client", null, 0); await old.ready; await sleep(300);
check("old protocol on WS: version_mismatch", last(old, "error")?.code === "version_mismatch");
const fake = open(B.code, "host", "nope"); await fake.ready; await sleep(300);
check("host with wrong token rejected", last(fake, "error")?.code === "bad_token");

// oversize frame closes the socket
cB1.ws.send(new Uint8Array(70000)); await sleep(400);
check("oversize frame closes socket (1009)", cB1.closed?.code === 1009, JSON.stringify(cB1.closed));

// client leaves -> host told; host leaves -> everyone closed, room gone
cA3.ws.close(); await sleep(300);
check("host told about leave", last(hA, "leave")?.id === last(cA3, "welcome").id);
hA.ws.close(); await sleep(500);
check("host leaving closes the room for clients", cA1.closed && last(cA1, "closed")?.reason === "host_left");
const late = open(A.code, "client"); await late.ready; await sleep(300);
check("closed room is gone: room_not_found", last(late, "error")?.code === "room_not_found");
check("room B unaffected", hB.closed === null);
hB.ws.close(); await sleep(200);
console.log(fails ? "RELAY TEST FAIL" : "RELAY TEST PASS");
process.exit(fails ? 1 : 0);
