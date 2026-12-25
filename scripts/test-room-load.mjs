// Isolated local soak. Run after cargo build --release --bin poker-server in backend.
import assert from 'node:assert/strict'
import { spawn } from 'node:child_process'
import { once } from 'node:events'
import { setTimeout as sleep } from 'node:timers/promises'
import { fileURLToPath } from 'node:url'
import WebSocket from 'ws'

const tables = Number(process.env.TABLES || 40)
const hands = Number(process.env.HANDS || 4)
assert(Number.isInteger(tables) && tables > 0 && tables <= 100)
assert(Number.isInteger(hands) && hands > 0 && hands <= 20)
const port = 39673
const server = spawn(fileURLToPath(new URL('../backend/target/release/poker-server', import.meta.url)), [], {
  env: {...process.env, PORT:String(port), BIND_ADDR:'127.0.0.1', PLAYER_DB:':memory:'},
  stdio: ['ignore','ignore','inherit']
})
const sockets = new Set()
const timings = {action:[], resume:[], list:[]}
let completed = 0, retries = 0, seed = 7521
function jitter() {
  seed = (Math.imul(seed,1664525) + 1013904223) >>> 0
  if (seed % 10 === 0) { retries++; return 350 }
  return 30 + seed % 120
}
async function until(test, ms=15000) {
  const end = performance.now() + ms
  while (!test()) {
    if (performance.now() > end) throw new Error('Timed out: '+test)
    await sleep(12)
  }
}
class Player {
  async connect() {
    const ws = this.ws = new WebSocket('ws://127.0.0.1:'+port+'/ws')
    sockets.add(ws)
    const pending = new Map()
    let id = 0
    ws.on('message', raw => {
      const msg = JSON.parse(raw)
      if (msg.type === 'room:state' && ws === this.ws) this.snap = msg.payload
      pending.get(msg.reqId)?.(msg)
    })
    ws.on('close', () => {
      sockets.delete(ws)
      for (const fail of [...pending.values()]) fail({error:'connection closed'})
    })
    ws.on('error', () => {})
    await once(ws,'open')
    this.req = (type,payload={}) => new Promise((resolve,reject) => {
      const reqId = ++id
      const timer = setTimeout(()=>finish({error:'timeout'}),8000)
      function finish(msg) {
        clearTimeout(timer)
        pending.delete(reqId)
        if (!msg.ok) reject(new Error(type+' '+msg.error))
        else resolve(msg.data)
      }
      pending.set(reqId,finish)
      ws.send(JSON.stringify({type,payload,reqId}))
    })
  }
  async register(n) {
    await this.connect()
    const auth = {email:'load'+n+'@example.org',password:'localTest1',playerName:"测试",confirmPassword:'localTest1'}
    await this.req('auth:register',auth)
    this.token = (await this.req('auth:login',auth)).token
  }
  async rejoin(weak) {
    const {playerId, roomCode, reconnectToken} = this.session
    const original = this.snap
    const start = performance.now()
    this.ws.terminate()
    if (weak) await sleep(jitter())
    await this.connect()
    const staged = await this.req('auth:prepareResume',{token:this.token})
    const account = await this.req('auth:resume',{token:this.token})
    assert.equal(staged.nextToken, account.token)
    this.token = account.token
    if (weak) await sleep(jitter())
    const restored = await this.req('room:reconnect',{roomCode,reconnectToken})
    assert.equal(restored.playerId, playerId)
    assert.equal(restored.snapshot.roomCode,roomCode)
    assert.equal(restored.snapshot.mySeatIndex, original.mySeatIndex)
    assert.equal(restored.snapshot.handNumber, original.handNumber)
    assert.deepEqual(restored.snapshot.seats[original.mySeatIndex].cards,original.seats[original.mySeatIndex].cards)
    this.snap = restored.snapshot
    timings.resume.push(performance.now()-start)
  }
}
async function play(group,index) {
  const host = group[0]
  await host.req('room:start')
  for (let hand=1;hand<=hands;hand++) {
    await until(()=>group.every(p=>p.snap.handNumber===hand))
    // Interrupt one real player per hand, without interrupting the other sockets.
    await group[hand%4].rejoin(true)
    const end = performance.now()+40000
    while (host.snap.street !== 'showdown') {
      assert(performance.now()<end,'hand stalled')
      const {actingSeat,turnId} = host.snap
      const actor = group.bySeat[actingSeat]
      if (!actor || actor.snap.turnId !== turnId || actor.snap.actingSeat !== actingSeat) {
        await sleep(15)
        continue
      }
      const start = performance.now()
      await sleep(jitter())
      await actor.req('game:action',{type:'fold',turnId})
      timings.action.push(performance.now()-start)
      await until(()=>host.snap.actingSeat!==actingSeat || host.snap.turnId!==turnId)
    }
    const seats = host.snap.seats.filter(Boolean)
    assert.equal(seats.length,4 + index%2)
    assert.equal(seats.reduce((n,p)=>n+p.chips,0),seats.reduce((n,p)=>n+p.totalBuyIn,0))
    completed++
  }
  const balances = await Promise.all(group.map(async p => {
    await p.req('room:leave')
    const profile = await p.req('auth:me')
    assert.equal(profile.handsPlayed,hands)
    if (index%2) assert.equal(profile.globalChips,10000)
    p.ws.close()
    return profile.globalChips
  }))
  assert.equal(balances.reduce((x,y)=>x+y),40000)
}
const heartbeat = setInterval(()=>{
  for (const ws of sockets) if (ws.readyState===1) ws.send(JSON.stringify({type:'ping',ts:Date.now()}))
},5000)
try {
  await once(server,'spawn')
  await sleep(300)
  assert.equal(server.exitCode,null)
  const groups = Array.from({length:tables},()=>Array.from({length:4},()=>new Player()))
  for (let i=0;i<groups.length;i+=4) {
    await Promise.all(groups.slice(i,i+4).flatMap((g,k)=>g.map((p,j)=>p.register(4*(i+k)+j))))
  }
  await Promise.all(groups.map(async (group,i)=>{
    const host = group[0]
    host.session = await host.req('room:create',{playerName:'A',bots:i%2,password:'local',
      config:{maxPlayers:5,initialChips:2000,smallBlind:10,bigBlind:20,ante:0,turnSeconds:30,nextHandSeconds:5}})
    host.snap = host.session.snapshot
    for (const p of group.slice(1)) {
      p.session = await p.req('room:join',{playerName:'G',password:'local',roomCode:host.session.roomCode})
      p.snap = p.session.snapshot
    }
    group.sort((a,b)=>a.snap.mySeatIndex-b.snap.mySeatIndex)
    // Bots may occupy a seat in the middle.
    group.bySeat = Object.fromEntries(group.map(p=>[p.snap.mySeatIndex,p]))
  }))
  console.log('ready',tables,'tables',sockets.size,'connections')
  const start = performance.now()
  await Promise.all(groups.flat().map(p=>p.rejoin(false)))
  console.log('synchronized reconnect ms',Math.round(performance.now()-start))
  await Promise.all(groups.flat().map(async p=>{
    const t = performance.now()
    assert.equal((await p.req('room:list')).rooms.length,tables)
    timings.list.push(performance.now()-t)
  }))
  await Promise.all(groups.map(play))
  const info = await (await fetch('http://127.0.0.1:'+port+'/api/server-info')).json()
  assert.equal(info.activeRooms,0)
  assert.equal(completed,tables*hands)
  console.log({completed,retries,roomsRemaining:info.activeRooms})
  for (const [name,values] of Object.entries(timings)) {
    values.sort((a,b)=>a-b)
    console.log(name,values.length,'p50/p95/p99/max ms',...[.5,.95,.99,1].map(q=>Math.ceil(values[Math.ceil(q*values.length)-1])))
  }
} finally {
  clearInterval(heartbeat)
  for (const ws of sockets) ws.terminate()
  server.kill()
}
