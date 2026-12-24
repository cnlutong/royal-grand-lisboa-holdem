// Loopback-only fault injection. WebSocket frames retain order on each direction.
// The random extra hold models TCP retransmission, explicit drops test missing app messages.
import {WebSocketServer, WebSocket} from 'ws'
const proxy = new WebSocketServer({host:'127.0.0.1',port:39672})
let seed = 8943, cuts = 0, drop = '', holds = 0, frames = 0, sockets = 0
function random() {
  seed = (Math.imul(seed,1664525)+1013904223) >>> 0
  return seed / 2**32
}
proxy.on('connection',client=>{
  sockets++
  const upstream = new WebSocket('ws://127.0.0.1:39671/ws')
  const requests = new Map()
  let blackhole = false
  function stop() {
    for (const ws of [client,upstream]) if (ws.readyState<2) ws.terminate()
  }
  for (const [source,target] of [[client,upstream],[upstream,client]]) {
    let last = 0
    source.on('error',stop)
    source.on('close',stop)
    source.on('message',bytes=>{
      const msg = JSON.parse(bytes)
      if (source===client && msg.type==='test:fault') {
        if (msg.blackhole) blackhole = true
        if (msg.drop) drop = msg.drop
        if (msg.cut) {
          cuts = msg.cut
          stop()
        }
        return
      }
      if (blackhole) return
      if (source===client && msg.reqId) requests.set(msg.reqId,msg.type)
      if (source===upstream) {
        const name = msg.type || requests.get(msg.reqId)
        if (msg.reqId) requests.delete(msg.reqId)
        if (name===drop && drop) {
          console.log('dropped',name)
          drop = ''
          return
        }
        if (cuts && ['auth:resume','room:reconnect'].includes(name) &&
            name===(cuts%2 ? 'room:reconnect':'auth:resume')) {
          console.log('cut before delivery',name)
          cuts--
          stop()
          return
        }
      }
      const now = performance.now()
      frames++
      const retransmit = random()<.10
      if (retransmit) holds++
      last = Math.max(last+1, now+200+random()*250)+(retransmit?550:0)
      setTimeout(()=>{
        if (!blackhole && target.readyState===1) target.send(bytes.toString())
      },last-now)
    })
  }
})
process.on('SIGTERM',()=>{
  console.log('fault proxy',{frames,holds,sockets})
  process.exit()
})
