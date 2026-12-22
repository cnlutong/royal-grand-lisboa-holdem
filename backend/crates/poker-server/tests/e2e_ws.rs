use std::time::Duration;

use futures_util::{SinkExt, StreamExt};
use poker_core::PokerRoomOptions;
use poker_server::build_router;
use poker_server::state::AppState;
use serde_json::{json, Value};
use tokio::net::TcpListener;
use tokio_tungstenite::{connect_async, tungstenite::Message};

struct TestClient {
    ws: tokio_tungstenite::WebSocketStream<
        tokio_tungstenite::MaybeTlsStream<tokio::net::TcpStream>,
    >,
    req_seq: u64,
    last_state: Option<Value>,
}

impl TestClient {
    async fn connect(url: &str) -> Self {
        let (ws, _) = connect_async(url).await.expect("connect ws");
        Self {
            ws,
            req_seq: 0,
            last_state: None,
        }
    }

    async fn request(&mut self, msg_type: &str, payload: Value) -> Value {
        self.req_seq += 1;
        let req_id = self.req_seq;
        let frame = json!({
            "reqId": req_id,
            "type": msg_type,
            "payload": payload,
        });
        self.ws
            .send(Message::Text(frame.to_string().into()))
            .await
            .expect("send req");

        let deadline = tokio::time::Instant::now() + Duration::from_secs(5);
        loop {
            let next = tokio::time::timeout_at(deadline, self.ws.next())
                .await
                .expect("ack timeout")
                .expect("ws stream closed")
                .expect("ws read error");

            if let Message::Text(txt) = next {
                let v: Value = serde_json::from_str(&txt).expect("valid json");
                if v.get("type").and_then(|t| t.as_str()) == Some("room:state") {
                    self.last_state = v.get("payload").cloned();
                    continue;
                }
                if v.get("reqId").and_then(|r| r.as_u64()) == Some(req_id) {
                    return v;
                }
            }
        }
    }

    async fn wait_state<F>(&mut self, predicate: F) -> Value
    where
        F: Fn(&Value) -> bool,
    {
        if let Some(ref s) = self.last_state {
            if predicate(s) {
                return s.clone();
            }
        }
        let deadline = tokio::time::Instant::now() + Duration::from_secs(5);
        loop {
            let next = tokio::time::timeout_at(deadline, self.ws.next())
                .await
                .expect("state timeout")
                .expect("ws closed")
                .expect("ws error");
            if let Message::Text(txt) = next {
                let v: Value = serde_json::from_str(&txt).expect("json");
                if v.get("type").and_then(|t| t.as_str()) == Some("room:state") {
                    let payload = v["payload"].clone();
                    self.last_state = Some(payload.clone());
                    if predicate(&payload) {
                        return payload;
                    }
                }
            }
        }
    }

    async fn ping(&mut self, ts: u64) -> u64 {
        let frame = json!({ "type": "ping", "ts": ts });
        self.ws
            .send(Message::Text(frame.to_string().into()))
            .await
            .expect("send ping");
        let deadline = tokio::time::Instant::now() + Duration::from_secs(3);
        loop {
            let next = tokio::time::timeout_at(deadline, self.ws.next())
                .await
                .expect("pong timeout")
                .expect("ws closed")
                .expect("ws error");
            if let Message::Text(txt) = next {
                let v: Value = serde_json::from_str(&txt).expect("json");
                if v.get("type").and_then(|t| t.as_str()) == Some("pong") {
                    return v["ts"].as_u64().unwrap();
                }
            }
        }
    }
}

async fn start_test_server() -> (String, std::sync::Arc<AppState>) {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let port = listener.local_addr().unwrap().port();
    let state = AppState::new(
        port,
        PokerRoomOptions {
            runout_step_ms: 20,
            next_hand_delay_ms: 5000,
            fixed_bot_think_ms: Some(15),
        },
    );
    let app = build_router(state.clone());
    tokio::spawn(async move {
        let _ = axum::serve(listener, app).await;
    });
    (format!("ws://127.0.0.1:{port}/ws"), state)
}

#[tokio::test]
async fn e2e_ws_ping_create_join_play_and_reconnect() {
    let (ws_url, state) = start_test_server().await;

    let mut host = TestClient::connect(&ws_url).await;
    assert_eq!(host.ping(123456).await, 123456);

    // 1. Host creates room
    let create_ack = host
        .request(
            "room:create",
            json!({
                "playerName": "龙哥测试",
                "avatarId": 0,
                "characterId": 0,
                "config": {
                    "maxPlayers": 6,
                    "initialChips": 1000,
                    "smallBlind": 10,
                    "bigBlind": 20,
                    "ante": 0,
                    "turnSeconds": 30
                },
                "bots": 0
            }),
        )
        .await;
    assert_eq!(create_ack["ok"], true);
    let room_code = create_ack["data"]["roomCode"].as_str().unwrap().to_string();
    assert_eq!(room_code.len(), 6);

    // 2. Guest joins room
    let mut guest = TestClient::connect(&ws_url).await;
    let join_ack = guest
        .request(
            "room:join",
            json!({
                "roomCode": room_code,
                "playerName": "莉莎测试",
                "avatarId": 4,
                "characterId": 4
            }),
        )
        .await;
    assert_eq!(join_ack["ok"], true);
    let guest_token = join_ack["data"]["reconnectToken"].as_str().unwrap().to_string();

    // 3. Host starts hand
    let start_ack = host.request("room:start", json!({})).await;
    assert_eq!(start_ack["ok"], true);

    let host_snap = host
        .wait_state(|s| s["street"] == "preflop" && s["actingSeat"] == 0)
        .await;
    let guest_snap = guest
        .wait_state(|s| s["street"] == "preflop" && s["actingSeat"] == 0)
        .await;

    // Hole card privacy verified across sockets
    assert!(host_snap["seats"][0]["cards"].is_array());
    assert!(host_snap["seats"][1]["cards"].is_null());
    assert!(guest_snap["seats"][0]["cards"].is_null());
    assert!(guest_snap["seats"][1]["cards"].is_array());

    // 4. Guest disconnects and reconnects cleanly using reconnectToken
    drop(guest);
    let _ = host
        .wait_state(|s| s["seats"][1]["connected"] == false)
        .await;

    let mut guest_reconnected = TestClient::connect(&ws_url).await;
    let rec_ack = guest_reconnected
        .request(
            "room:reconnect",
            json!({
                "roomCode": room_code,
                "reconnectToken": guest_token
            }),
        )
        .await;
    assert_eq!(rec_ack["ok"], true);
    assert_eq!(rec_ack["data"]["snapshot"]["street"], "preflop");
    assert!(rec_ack["data"]["snapshot"]["seats"][1]["cards"].is_array());

    // 5. Play a raise -> fold showdown
    assert_eq!(
        host.request("game:action", json!({ "type": "raise", "raiseTo": 60 }))
            .await["ok"],
        true
    );
    let _ = guest_reconnected
        .wait_state(|s| s["actingSeat"] == 1)
        .await;
    assert_eq!(
        guest_reconnected
            .request("game:action", json!({ "type": "fold" }))
            .await["ok"],
        true
    );

    let final_snap = host.wait_state(|s| s["street"] == "showdown").await;
    assert_eq!(final_snap["seats"][0]["chips"], 1020);
    assert_eq!(final_snap["seats"][1]["chips"], 980);

    // 6. Both leave -> room auto-removed
    assert_eq!(host.request("room:leave", json!({})).await["ok"], true);
    assert_eq!(
        guest_reconnected.request("room:leave", json!({})).await["ok"],
        true
    );
    assert_eq!(state.room_count().await, 0);
}

#[tokio::test]
async fn e2e_ws_solo_human_with_bots_plays_automatically() {
    let (ws_url, _state) = start_test_server().await;
    let mut host = TestClient::connect(&ws_url).await;

    let create_ack = host
        .request(
            "room:create",
            json!({
                "playerName": "单人玩家",
                "avatarId": 1,
                "characterId": 2,
                "config": {
                    "maxPlayers": 6,
                    "initialChips": 1000,
                    "smallBlind": 10,
                    "bigBlind": 20,
                    "ante": 0,
                    "turnSeconds": 30
                },
                "bots": 2,
                "botLevel": "normal",
                "botStyle": "random"
            }),
        )
        .await;
    assert_eq!(create_ack["ok"], true);

    assert_eq!(host.request("room:start", json!({})).await["ok"], true);
    // In 3-handed (Host=Dealer=0, Bot1=SB=1, Bot2=BB=2), Host acts first preflop
    let _ = host
        .wait_state(|s| s["street"] == "preflop" && s["actingSeat"] == 0)
        .await;
    // Host folds -> Bots finish the hand by themselves automatically via Actor timers!
    assert_eq!(
        host.request("game:action", json!({ "type": "fold" }))
            .await["ok"],
        true
    );
    let settled = host.wait_state(|s| s["street"] == "showdown").await;
    assert!(settled["showdownResults"].is_array());
}
