// Exercise a real server process and a restored snapshot, never the active beta database.
import {spawn, execFileSync} from "node:child_process";
import {once} from "node:events";
import {mkdtemp, readdir, rm} from "node:fs/promises";
import {tmpdir} from "node:os";
import {createServer} from "node:net";
import {join, resolve} from "node:path";
import {fileURLToPath} from "node:url";
import {setTimeout as delay} from "node:timers/promises";
import assert from "node:assert/strict";
import WebSocket from "ws";

const folder = await mkdtemp(join(tmpdir(), "lisboa-check-"));
const server = resolve(process.argv[2] || "backend/target/release/poker-server");
const local = createServer();
local.listen(0,"127.0.0.1");
await once(local,"listening");
const port = local.address().port;
await new Promise(resolve => local.close(resolve));
const db = join(folder,"qa.sqlite3");
let child;
let ws;
let sequence = 0;

async function start(file) {
  child = spawn(server, [], {cwd:folder, stdio:"inherit", env:{
    ...process.env, PLAYER_DB:file, BIND_ADDR:"127.0.0.1", PORT:String(port), LAN_BEACON:"0", RUST_LOG:"error"
  }});
  for (let i=0;i<100;i++) {
    if (child.exitCode!==null) throw Error("Server failed");
    const result = await fetch("http://127.0.0.1:"+port+"/api/health").catch(()=>null);
    if (result?.ok && (await result.json()).protocol===2) break;
    await delay(50);
  }
  ws = new WebSocket("ws://127.0.0.1:"+port+"/ws");
  await once(ws,"open",{signal:AbortSignal.timeout(5000)});
}

async function stop() {
  if (child && child.exitCode===null && !child.signalCode) {
    const stopped=once(child,"exit");
    child.kill("SIGKILL");
    await stopped;
  }
  ws?.terminate();
}

function request(type,payload={}) {
  const reqId=++sequence;
  return new Promise((resolve,reject)=>{
    const timer=setTimeout(()=>reject(Error("Timeout "+type)),5000);
    function receive(raw) {
      const msg=JSON.parse(raw);
      if (msg.reqId!==reqId) return;
      clearTimeout(timer);
      ws.off("message",receive);
      resolve(msg);
    }
    ws.on("message",receive);
    ws.send(JSON.stringify({type,payload,reqId}));
  });
}

try {
  const credentials={email:"restart@example.org",password:"test-only-123",playerName:"测试",confirmPassword:"test-only-123"};
  await start(db);
  assert.equal((await request("auth:register",credentials)).ok,true);
  const player=(await request("auth:login",credentials)).data;
  await request("auth:profile",{playerName:"复测",avatarId:1,characterId:2});
  const room=(await request("room:create",{playerName:"复测",avatarId:1,bots:0,
    config:{maxPlayers:6,initialChips:2000,smallBlind:10,bigBlind:20,ante:0,turnSeconds:30}})).data;
  assert.ok(room.roomCode);
  assert.equal((await request("auth:me")).data.globalChips,8000);
  const backups=join(folder,"backups");
  execFileSync("python3",[fileURLToPath(new URL("backup.py",import.meta.url)),db,backups]);
  await stop();
  for (const file of [db,join(backups,(await readdir(backups))[0])]) {
    await start(file);
    const resumed=await request("auth:resume",{token:player.token});
    assert.equal(resumed.ok,file===db);
    const returned=resumed.ok ? resumed.data : (await request("auth:login",credentials)).data;
    assert.equal(returned.accountId,player.accountId);
    assert.equal(returned.globalChips,10000);
    assert.equal(returned.playerName,"复测");
    assert.equal((await request("room:reconnect",{roomCode:room.roomCode,reconnectToken:room.reconnectToken})).ok,false);
    await stop();
  }
  console.log("OK: abrupt restart, snapshot restore, profile, balance, persistent login, snapshot revocation and stale rooms");
} finally {
  await stop();
  await rm(folder,{recursive:true,force:true});
}
