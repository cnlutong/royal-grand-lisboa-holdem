// Read-only check through the public hostname. No account is created.
import assert from "node:assert/strict";
import { once } from "node:events";
import WebSocket from "ws";

const base = "https://game.hjxpj.win";
const options = {signal: AbortSignal.timeout(15000), redirect: "error", cache: "no-store"};
const health = await fetch(base + "/api/health", options);
assert.equal(health.status, 200);
assert.deepEqual(await health.json(), {ok:true, engine:"rust-poker-server", protocol:2});
const internal = await fetch(base + "/api/server-info", options);
assert.equal(internal.status, 404);
await internal.body?.cancel();

const socket = new WebSocket("wss://game.hjxpj.win/ws", {handshakeTimeout:8000});
try {
  await once(socket, "open", {signal:options.signal});
  const ts = Date.now();
  const reply = once(socket, "message", {signal:options.signal});
  socket.send(JSON.stringify({type:"ping", ts}));
  const [data] = await reply;
  const pong = JSON.parse(data);
  assert.equal(pong.type, "pong");
  assert.equal(pong.ts, ts);
  console.log("OK: HTTPS protocol 2, private route excluded, WSS ping/pong");
} finally {
  socket.terminate();
}
