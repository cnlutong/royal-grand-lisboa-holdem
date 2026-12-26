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

    async fn register_login(&mut self, email: &str) -> Value {
        let data = json!({"playerName":"玩家","email":email,"password":"secret123","confirmPassword":"secret123"});
        assert_eq!(
            self.request("auth:register", data.clone()).await["ok"],
            true
        );
        let reply = self.request("auth:login", data).await;
        assert_eq!(reply["ok"], true);
        reply["data"].clone()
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
    test_server_with_pacing(false, None).await
}

async fn test_server_with_pacing(
    pace_actions: bool,
    next_hand_delay_ms: Option<u64>,
) -> (String, std::sync::Arc<AppState>) {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let port = listener.local_addr().unwrap().port();
    let state = AppState::new(
        port,
        PokerRoomOptions {
            pace_actions,
            runout_step_ms: 20,
            next_hand_delay_ms,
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
    let (ws_url, state) = test_server_with_pacing(true, None).await;

    let mut host = TestClient::connect(&ws_url).await;
    host.register_login("host@example.org").await;
    assert_eq!(host.ping(123456).await, 123456);

    let host_badge = "A35龙腾四海";
    // 1. Host creates room
    let create_ack = host
        .request(
            "room:create",
            json!({
                "playerName": "龙哥测试",
                "avatarId": host_badge,
                "characterId": 0,
                "config": {
                    "maxPlayers": 6,
                    "initialChips": 1000,
                    "smallBlind": 10,
                    "bigBlind": 20,
                    "ante": 0,
                    "turnSeconds": 30,
                    "nextHandSeconds": 10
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
    let profile = guest.register_login("guest@example.org").await;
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
    for reply in [&create_ack, &join_ack] {
        assert_eq!(reply["data"]["snapshot"]["seats"][0]["avatarId"], host_badge);
        assert_eq!(reply["data"]["snapshot"]["config"]["nextHandSeconds"], 10);
        assert_eq!(reply["data"]["snapshot"]["config"]["turnSeconds"], 30);
    }
    let guest_token = join_ack["data"]["reconnectToken"]
        .as_str()
        .unwrap()
        .to_string();

    // 3. Host starts hand
    let start_ack = host.request("room:start", json!({})).await;
    assert_eq!(start_ack["ok"], true);

    let host_snap = host
        .wait_state(|s| s["street"] == "preflop" && s["actingSeat"] == 0)
        .await;
    let target = &host_snap["seats"][1]["accountId"];
    assert_eq!(target, &profile["accountId"]);
    assert_eq!(&join_ack["data"]["snapshot"]["seats"][1]["accountId"], target);
    let public = host.request("auth:player", json!({"accountId":target})).await;
    assert_eq!(public["data"]["accountId"], profile["accountId"]);
    assert_eq!(public["data"]["chips"], 10000);
    assert!(public["data"].get("email").is_none());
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
    let resumed = guest_reconnected
        .request("auth:resume", json!({"token":profile["token"]}))
        .await;
    assert_eq!(resumed["data"]["handsPlayed"], 1);
    assert_eq!(resumed["data"]["globalChips"], 9000);
    let mut other = TestClient::connect(&ws_url).await;
    other.register_login("other@example.org").await;
    assert_eq!(
        other
            .request(
                "room:reconnect",
                json!({"roomCode":room_code,"reconnectToken":guest_token})
            )
            .await["ok"],
        false
    );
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

    assert_eq!(host.request("room:leave", json!({})).await["ok"], false);
    assert_eq!(host.request("room:stand", json!({})).await["ok"], false);
    assert_eq!(host.request("room:addBot", json!({})).await["ok"], false);
    // 5. Play a raise -> fold showdown
    assert_eq!(
        host.request("game:action", json!({ "type": "raise", "raiseTo": 60 }))
            .await["ok"],
        true
    );
    let action = guest_reconnected.wait_state(|s| s["presentingSeat"] == 0).await;
    assert!(action["actingSeat"].is_null() && action["turnDeadline"].is_null());
    let _ = guest_reconnected.wait_state(|s| s["actingSeat"] == 1).await;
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
    assert_eq!(
        host.request("auth:me", json!({})).await["data"]["globalChips"],
        10020
    );
    assert_eq!(
        guest_reconnected.request("auth:me", json!({})).await["data"]["globalChips"],
        9980
    );
    let board = host.request("auth:leaderboard", json!({"page": 0})).await;
    assert_eq!(board["data"]["myRank"], 1);
    assert_eq!(board["data"]["entries"][0]["chips"], 10020);
    assert_eq!(board["data"]["entries"][1]["chips"], 10000);
    assert_eq!(board["data"]["entries"][2]["chips"], 9980);
    let visitor = host.request("auth:player", json!({"accountId":board["data"]["entries"][2]["accountId"]})).await;
    assert_eq!(visitor["data"]["accountId"], profile["accountId"]);
    assert_eq!(visitor["data"]["rank"], 3);
    assert_eq!(visitor["data"]["chips"], 9980);
    assert!(visitor["data"].get("email").is_none());
    assert_eq!(state.room_count().await, 0);
}

#[tokio::test]
async fn e2e_ws_solo_human_with_bots_plays_automatically() {
    let (ws_url, _state) = start_test_server().await;
    let mut host = TestClient::connect(&ws_url).await;
    host.register_login("host@example.org").await;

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
        host.request("game:action", json!({ "type": "fold" })).await["ok"],
        true
    );
    let settled = host.wait_state(|s| s["street"] == "showdown").await;
    assert!(settled["showdownResults"].is_array());
}

#[tokio::test]
async fn account_lifecycle_and_isolation() {
    let (url, _) = start_test_server().await;
    let mut client = TestClient::connect(&url).await;
    let mut fields =
        json!({"email":"bad-address","password":"unique-pass","confirmPassword":"unique-pass"});
    assert_eq!(
        client.request("room:create", json!({})).await["error"],
        "请先登录"
    );
    assert_eq!(
        client.request("auth:register", fields.clone()).await["ok"],
        false
    );
    fields["email"] = json!(" Alice@Example.org ");
    fields["confirmPassword"] = json!("different");
    assert_eq!(
        client.request("auth:register", fields.clone()).await["ok"],
        false
    );
    fields["confirmPassword"] = fields["password"].clone();
    fields["playerName"] = json!("  初见  ");
    fields["avatarId"] = json!("A00龙");
    assert_eq!(
        client.request("auth:register", fields.clone()).await["ok"],
        true
    );
    fields["email"] = json!("alice@example.org");
    assert_eq!(
        client.request("auth:register", fields.clone()).await["ok"],
        false
    );
    assert_eq!(
        client
            .request(
                "auth:login",
                json!({"email":fields["email"],"password":"incorrect"})
            )
            .await["ok"],
        false
    );
    let logged_in = client.request("auth:login", fields.clone()).await;
    let account = &logged_in["data"];
    assert_eq!(account["playerName"], "初见");
    assert_eq!(account["avatarId"], "A00龙");
    assert_eq!(account["email"], "alice@example.org");
    assert!(!logged_in.to_string().contains("unique-pass"));
    let badge = "A15四海一家";
    for invalid in ["A00", "A40龙", "A06龙", "A00龙虎123", "A00一二三四五", "A00🀄"] {
        let rejected = client
            .request(
                "auth:profile",
                json!({"playerName":"玩家甲","characterId":2,"avatarId":invalid}),
            )
            .await;
        assert_eq!(rejected["ok"], false);
    }
    for invalid in [12_u64, 0x100041, 0x164e00, 0x1_0015_4e00] {
        let rejected = client
            .request(
                "auth:profile",
                json!({"playerName":"玩家甲","characterId":2,"avatarId":invalid}),
            )
            .await;
        assert_eq!(rejected["ok"], false);
    }
    let profile = client
        .request(
            "auth:profile",
            json!({
                "playerName":"玩家甲","characterId":2,"avatarId":badge,
                "globalChips":99999,"handsPlayed":50
            }),
        )
        .await;
    assert_eq!(profile["data"]["globalChips"], 10000);
    assert_eq!(profile["data"]["handsPlayed"], 0);
    assert_eq!(client.request("auth:logout", json!({})).await["ok"], true);
    assert_eq!(client.request("auth:me", json!({})).await["ok"], false);
    assert_eq!(
        client
            .request("auth:resume", json!({"token":account["token"]}))
            .await["ok"],
        false
    );
    let second = client.register_login("bob@example.org").await;
    assert_ne!(second["accountId"], account["accountId"]);
    assert_ne!(second["playerName"], "玩家甲");
    assert_eq!(second["globalChips"], 10000);
    let mut another = TestClient::connect(&url).await;
    let again = another.request("auth:login", fields).await;
    assert_eq!(again["data"]["accountId"], account["accountId"]);
    assert_eq!(again["data"]["playerName"], "玩家甲");
    assert_eq!(again["data"]["avatarId"], badge);
    assert_eq!(again["data"]["characterId"], 2);
    assert_eq!(again["data"]["globalChips"], 10000);
}

/// Only runs against the in-process server with an isolated, in-memory database.
#[tokio::test(flavor = "multi_thread", worker_threads = 4)]
#[ignore = "local concurrency soak, run with cargo test --release --test e2e_ws -- --ignored"]
async fn simultaneous_tables() {
    run_concurrent_tables(false).await;
}

#[tokio::test(flavor = "multi_thread", worker_threads = 4)]
#[ignore = "local 24-table pacing and ledger soak"]
async fn mixed_pace_soak() {
    run_concurrent_tables(true).await;
}

async fn run_concurrent_tables(mixed: bool) {
    const TABLES: usize = 24;
    let hands: usize = std::env::var("HJXPJ_SOAK_HANDS")
        .ok()
        .and_then(|v| v.parse().ok())
        .unwrap_or(12);
    assert!(hands >= 2 && hands % 2 == 0);
    let (url, state) = test_server_with_pacing(mixed, Some(500)).await;
    state.set_fast_creation_enabled(mixed);
    let barrier = std::sync::Arc::new(tokio::sync::Barrier::new(TABLES + 1));
    let mut tasks = tokio::task::JoinSet::new();
    for n in 0..TABLES {
        let mut a = TestClient::connect(&url).await;
        let mut b = TestClient::connect(&url).await;
        a.register_login(&format!("host{n}@example.org")).await;
        b.register_login(&format!("guest{n}@example.org")).await;
        let mut create = json!({
            "playerName":"A","avatarId":0,"config":{"maxPlayers":2,
            "initialChips":1000,"smallBlind":10,"bigBlind":20,"ante":0,"turnSeconds":30},"bots":0
        });
        let fast = mixed && n % 2 == 1;
        if fast {
            create["capabilities"] = json!(["fastPaceV1"]);
            create["config"]["paceMode"] = json!("fast");
        }
        let room = a.request("room:create", create).await;
        assert_eq!(room["ok"], true);
        let code = room["data"]["roomCode"].clone();
        let mut join = json!({"roomCode":code,"playerName":"B","avatarId":1});
        if fast {
            join["capabilities"] = json!(["fastPaceV1"]);
        }
        assert_eq!(b.request("room:join", join).await["ok"], true);
        let gate = barrier.clone();
        tasks.spawn(async move {
            gate.wait().await;
            // Start once and let the room advance after each result window.
            assert_eq!(a.request("room:start", json!({})).await["ok"], true);
            for hand in 1..=hands {
                let before = a
                    .wait_state(|s| s["handNumber"] == hand && s["street"] == "preflop")
                    .await;
                let actor = if before["actingSeat"] == 0 {
                    &mut a
                } else {
                    &mut b
                };
                let mut fold = json!({"type":"fold"});
                if fast {
                    fold["turnId"] = before["turnId"].clone();
                }
                assert_eq!(actor.request("game:action", fold).await["ok"], true);
                if mixed {
                    let shown = b
                        .wait_state(|s| s["handNumber"] == hand && s["presentingSeat"].is_number())
                        .await;
                    let mode = if fast {
                        poker_core::PaceMode::Fast
                    } else {
                        poker_core::PaceMode::Normal
                    };
                    assert_eq!(shown["config"]["paceMode"], json!(mode));
                    assert_eq!(shown["presentationDurationMs"], mode.presentation_ms(false));
                    assert!(shown["actingSeat"].is_null() && shown["turnDeadline"].is_null());
                }
                let after = b
                    .wait_state(|s| s["handNumber"] == hand && s["street"] == "showdown")
                    .await;
                assert_eq!(after["roomCode"], code);
                assert_eq!(
                    after["seats"][0]["chips"].as_i64().unwrap()
                        + after["seats"][1]["chips"].as_i64().unwrap(),
                    2000
                );
            }
            for c in [&mut a, &mut b] {
                assert_eq!(c.request("room:leave", json!({})).await["ok"], true);
                let mut profile = Value::Null;
                for _ in 0..30 {
                    profile = c.request("auth:me", json!({})).await;
                    if profile["ok"] == true {
                        break;
                    }
                    tokio::time::sleep(Duration::from_millis(20)).await;
                }
                assert_eq!(profile["data"]["handsPlayed"], hands);
                assert_eq!(profile["data"]["globalChips"], 10000);
            }
        });
    }
    assert_eq!(state.room_count().await, TABLES);
    let start = tokio::time::Instant::now();
    barrier.wait().await;
    while let Some(task) = tasks.join_next().await {
        task.unwrap();
    }
    assert_eq!(state.room_count().await, 0);
    println!(
        "mixed={mixed} tables={TABLES} hands/table={hands} elapsed={:?}, all balances reconciled",
        start.elapsed()
    );
}

#[tokio::test]
async fn recovery_rotates_code_and_invalidates_sessions() {
    let (url, _) = start_test_server().await;
    let mut a = TestClient::connect(&url).await;
    let data = json!({"playerName":"恢复","email":"recover@example.org","password":"testing1","confirmPassword":"testing1"});
    let reg = a.request("auth:register", data.clone()).await;
    let code = &reg["data"]["recoveryCode"];
    assert_eq!(code.as_str().unwrap().len(), 22);
    let account = a.request("auth:login", data.clone()).await;
    let mut b = TestClient::connect(&url).await;
    let mut reset = json!({"email":data["email"],"password":"testing2","confirmPassword":"testing2","recoveryCode":"wrong"});
    assert_eq!(b.request("auth:reset", reset.clone()).await["ok"], false);
    reset["recoveryCode"] = code.clone();
    let result = b.request("auth:reset", reset.clone()).await;
    assert_eq!(result["ok"], true);
    assert_ne!(&result["data"]["recoveryCode"], code);
    assert_eq!(b.request("auth:reset", reset.clone()).await["ok"], false);
    assert_eq!(
        b.request("auth:resume", json!({"token":account["data"]["token"]}))
            .await["ok"],
        false
    );
    assert_eq!(b.request("auth:login", data).await["ok"], false);
    let next = b.request("auth:login", reset).await;
    assert_eq!(next["data"]["accountId"], account["data"]["accountId"]);
    assert_eq!(next["data"]["globalChips"], 10000);
    assert!(next["data"].get("recoveryCode").is_none());
}

#[tokio::test]
async fn buy_in_rebuy_stand_and_practice_are_isolated() {
    let (url, state) = start_test_server().await;
    let mut a = TestClient::connect(&url).await;
    a.register_login("buy@example.org").await;
    let mut create = json!({"playerName":"A","avatarId":0,"config":{"maxPlayers":3,"initialChips":11000,"smallBlind":10,"bigBlind":20,"ante":0,"turnSeconds":30},"bots":0});
    assert_eq!(a.request("room:create", create.clone()).await["ok"], false);
    assert_eq!(state.room_count().await, 0);
    create["config"]["initialChips"] = json!(2000);
    let room = a.request("room:create", create.clone()).await;
    assert_eq!(room["data"]["snapshot"]["practice"], false);
    assert_eq!(
        a.request("auth:me", json!({})).await["data"]["globalChips"],
        8000
    );
    let mut other = TestClient::connect(&url).await;
    let quote = json!({"roomCode":room["data"]["roomCode"]});
    assert_eq!(
        other
            .request(
                "auth:login",
                json!({"email":"buy@example.org","password":"secret123"})
            )
            .await["data"]["globalChips"],
        8000
    );
    assert_eq!(
        other.request("room:quote", quote).await["data"]["initialChips"],
        2000
    );
    assert_eq!(
        a.request("room:buyChips", json!({"amount":8001})).await["ok"],
        false
    );
    assert_eq!(
        a.request("room:buyChips", json!({"amount":8000})).await["ok"],
        true
    );
    assert_eq!(
        other.request("room:create", create.clone()).await["ok"],
        false
    );
    assert_eq!(a.request("room:stand", json!({})).await["ok"], true);
    assert_eq!(
        a.request("auth:me", json!({})).await["data"]["globalChips"],
        10000
    );
    assert_eq!(
        a.request("room:sit", json!({"seatIndex":1,"buyInAmount":500}))
            .await["ok"],
        true
    );
    assert_eq!(
        a.request("auth:me", json!({})).await["data"]["globalChips"],
        9500
    );
    assert_eq!(a.request("room:leave", json!({})).await["ok"], true);
    create["bots"] = json!(1);
    assert_eq!(
        a.request("room:create", create).await["data"]["snapshot"]["practice"],
        true
    );
    assert_eq!(
        a.request("room:buyChips", json!({"amount":10000})).await["ok"],
        true
    );
    assert_eq!(
        a.request("auth:me", json!({})).await["data"]["globalChips"],
        10000
    );
}

#[tokio::test]
async fn public_directory_and_locked_rooms() {
    let (url, _) = start_test_server().await;
    let mut host = TestClient::connect(&url).await;
    let mut guest = TestClient::connect(&url).await;
    assert_eq!(guest.request("room:list", json!({})).await["ok"], false);
    host.register_login("owner@example.org").await;
    guest.register_login("visitor@example.org").await;
    for bots in [0, 2] {
        let created = host.request("room:create", json!({
            "playerName":"Owner","bots":bots,"password":"桌友123"
        })).await;
        assert_eq!(created["ok"], true, "{created}");
        let code = &created["data"]["roomCode"];
        let list = guest.request("room:list", json!({})).await;
        let row = &list["data"]["rooms"][0];
        assert_eq!(row["roomCode"], *code);
        assert_eq!(row["hasPassword"], true);
        assert_eq!(row["bots"], bots);
        assert_eq!(row["occupied"], bots + 1);
        let quote = guest.request("room:quote", json!({"roomCode":code})).await;
        assert_eq!(quote["data"], *row);
        for response in [&created, &list, &quote] {
            assert!(!response.to_string().contains("桌友123"));
        }
        let mut join = json!({"roomCode":code,"playerName":"Guest"});
        for password in [Value::Null, json!("wrong")] {
            join["password"] = password;
            assert_eq!(guest.request("room:join", join.clone()).await["error"], "房间密码错误");
        }
        join["password"] = json!("桌友123");
        assert_eq!(guest.request("room:join", join).await["ok"], true);
        let mixed = guest.request("room:list", json!({})).await;
        assert_eq!(mixed["data"]["rooms"][0]["occupied"], bots + 2);
        for client in [&mut guest, &mut host] {
            assert_eq!(client.request("room:leave", json!({})).await["ok"], true);
        }
        assert_eq!(guest.request("room:list", json!({})).await["data"]["rooms"], json!([]));
    }
}

#[tokio::test]
async fn quick_play_fills_each_table_and_deals() {
    let (url, _) = start_test_server().await;
    for seats in [2, 4, 6, 9] {
        let mut host = TestClient::connect(&url).await;
        host.register_login(&format!("quick{seats}@example.org")).await;
        let ack = host.request("room:create", json!({
            "playerName": "练习",
            "avatarId": 0,
            "characterId": 0,
            "config": {
                "maxPlayers": seats, "initialChips": 2000, "smallBlind": 10,
                "bigBlind": 20, "ante": 0, "turnSeconds": 30, "nextHandSeconds": 5
            },
            "bots": seats - 1, "botLevel": "hard", "botStyle": "aggressive"
        })).await;
        assert_eq!(ack["ok"], true, "{ack}");
        let players = ack["data"]["snapshot"]["seats"].as_array().unwrap();
        assert_eq!(players.len(), seats);
        let bots: Vec<_> = players.iter().filter(|p| p["isBot"] == true).collect();
        assert_eq!(bots.len(), seats - 1);
        for bot in bots {
            assert_eq!(bot["bot"]["level"], "hard");
            assert_eq!(bot["bot"]["style"], "aggressive");
        }
        assert_eq!(host.request("room:start", json!({})).await["ok"], true);
        host.wait_state(|s| s["street"] == "preflop").await;
    }
}

#[tokio::test]
async fn mixed_table_rebinds_live_socket_without_rebuy_or_lost_bets() {
    let (url, _) = start_test_server().await;
    let mut host = TestClient::connect(&url).await;
    let mut guest = TestClient::connect(&url).await;
    host.register_login("mixhost@example.org").await;
    guest.register_login("mixguest@example.org").await;
    let created = host.request("room:create", json!({
        "playerName":"Host","bots":1,"password":"mixed",
        "config":{"maxPlayers":4,"initialChips":1000,"smallBlind":10,"bigBlind":20,"ante":0,"turnSeconds":0}
    })).await;
    let code = &created["data"]["roomCode"];
    let bot = &created["data"]["snapshot"]["seats"][2]["id"];
    let joined = guest
        .request(
            "room:join",
            json!({
                "roomCode":code,"playerName":"Guest","password":"mixed"
            }),
        )
        .await;
    assert_eq!(joined["ok"], true, "{joined}");
    assert_eq!(host.request("room:start", json!({})).await["ok"], true);
    let start = host.wait_state(|s| s["street"] == "preflop").await;
    assert_eq!(start["actingSeat"], 0);
    assert_eq!(guest.request("room:stand", json!({})).await["ok"], false);
    assert_eq!(guest.request("room:leave", json!({})).await["ok"], false);
    assert_eq!(
        host.request("room:removeBot", json!({"playerId":bot}))
            .await["ok"],
        false
    );
    let mut replacement = TestClient::connect(&url).await;
    let login = replacement
        .request(
            "auth:login",
            json!({
                "email":"mixguest@example.org","password":"secret123"
            }),
        )
        .await;
    assert_eq!(login["ok"], true);
    let restored = replacement
        .request(
            "room:reconnect",
            json!({
                "roomCode":code,"reconnectToken":joined["data"]["reconnectToken"]
            }),
        )
        .await;
    let snap = &restored["data"]["snapshot"];
    assert_eq!(snap["seats"][1]["cards"].as_array().unwrap().len(), 2);
    assert_eq!(snap["totalPot"], 30);
    assert_eq!(guest.request("room:leave", json!({})).await["ok"], false);
    assert_eq!(
        guest.request("room:buyChips", json!({"amount":100})).await["ok"],
        false
    );
    drop(guest);
    assert_eq!(
        host.request("game:action", json!({"type":"fold","turnId":0}))
            .await["ok"],
        false
    );
    assert_eq!(
        host.request(
            "game:action",
            json!({"type":"fold","turnId":start["turnId"]})
        )
        .await["ok"],
        true
    );
    let next = replacement.wait_state(|s| s["actingSeat"] == 1).await;
    assert_eq!(next["seats"][1]["connected"], true);
    assert_eq!(
        replacement
            .request(
                "game:action",
                json!({"type":"fold","turnId":next["turnId"]})
            )
            .await["ok"],
        true
    );
    let end = host.wait_state(|s| s["street"] == "showdown").await;
    assert_eq!(
        end["seats"]
            .as_array()
            .unwrap()
            .iter()
            .filter_map(|s| s["chips"].as_i64())
            .sum::<i64>(),
        3000
    );
    for client in [&mut host, &mut replacement] {
        assert_eq!(client.request("room:leave", json!({})).await["ok"], true);
        let profile = client.request("auth:me", json!({})).await;
        assert_eq!(profile["data"]["globalChips"], 10000);
        assert_eq!(profile["data"]["handsPlayed"], 1);
    }
}

#[tokio::test]
async fn reconnect_survives_lost_rotation_reply_and_still_revokes_old_token() {
    let (url, _) = start_test_server().await;
    let mut first = TestClient::connect(&url).await;
    let account = first.register_login("rotation@example.org").await;
    let old = json!({"token":account["token"]});
    drop(first);
    let mut interrupted = TestClient::connect(&url).await;
    let unused = interrupted.request("auth:prepareResume", old.clone()).await;
    drop(interrupted);
    let mut retry = TestClient::connect(&url).await;
    let next = retry.request("auth:prepareResume", old.clone()).await;
    assert_ne!(unused["data"]["nextToken"], next["data"]["nextToken"]);
    assert_eq!(retry.request("auth:resume", old.clone()).await["ok"], true);
    drop(retry);
    let mut recovered = TestClient::connect(&url).await;
    assert_eq!(recovered.request("auth:resume", old).await["ok"], false);
    assert_eq!(
        recovered
            .request("auth:resume", json!({"token":unused["data"]["nextToken"]}))
            .await["ok"],
        false
    );
    let result = recovered
        .request("auth:resume", json!({"token":next["data"]["nextToken"]}))
        .await;
    assert_eq!(result["data"]["accountId"], account["accountId"]);
}

#[tokio::test]
async fn lost_create_and_join_replies_recover_only_the_original_seats() {
    let (url, state) = start_test_server().await;
    let mut host = TestClient::connect(&url).await;
    let mut guest = TestClient::connect(&url).await;
    let a = host.register_login("entryhost@example.org").await;
    let b = guest.register_login("entryguest@example.org").await;
    let key = "a".repeat(64);
    let room = host
        .request(
            "room:create",
            json!({
                "playerName":"Host", "entryKey":key,"password":"private"
            }),
        )
        .await;
    let code = &room["data"]["roomCode"];
    assert_eq!(
        guest
            .request("room:recoverEntry", json!({"entryKey":key}))
            .await["ok"],
        false
    );
    let second_key = "b".repeat(64);
    let joined = guest
        .request(
            "room:join",
            json!({
                "roomCode":code, "playerName":"Guest", "entryKey":second_key,"password":"private"
            }),
        )
        .await;
    drop(host);
    drop(guest);
    let mut clients = Vec::new();
    for (profile, entry, original) in [(a, key, &room), (b, second_key, &joined)] {
        let mut client = TestClient::connect(&url).await;
        assert_eq!(
            client
                .request("auth:resume", json!({"token":profile["token"]}))
                .await["ok"],
            true
        );
        let recovered = client
            .request("room:recoverEntry", json!({"entryKey":entry}))
            .await;
        assert_eq!(recovered["ok"], true, "{recovered}");
        assert_eq!(recovered["data"]["playerId"], original["data"]["playerId"]);
        let balance = client.request("auth:me", json!({})).await;
        let buy_in = room["data"]["snapshot"]["config"]["initialChips"]
            .as_i64()
            .unwrap();
        assert_eq!(balance["data"]["globalChips"], 10000 - buy_in);
        clients.push(client);
    }
    assert_eq!(state.room_count().await, 1);
    for mut c in clients {
        assert_eq!(c.request("room:leave", json!({})).await["ok"], true);
    }
    assert_eq!(state.room_count().await, 0);
}

#[tokio::test]
async fn heartbeat_repairs_only_missing_personalized_state_and_leave_is_observable() {
    let (url, _) = start_test_server().await;
    let mut player = TestClient::connect(&url).await;
    player.register_login("sync@example.org").await;
    let created = player.request("room:create", json!({
        "playerName":"Owner","bots":1,"config":{
            "maxPlayers":2,"initialChips":1000,"smallBlind":10,"bigBlind":20,
            "ante":0,"turnSeconds":0
        }
    })).await;
    let first = &created["data"]["snapshot"];
    let room = player.request("room:current", json!({})).await;
    assert_eq!(room["data"]["roomCode"], first["roomCode"]);
    assert_eq!(player.request("room:start", json!({})).await["ok"], true);
    let dealt = player.wait_state(|s| s["handNumber"] == 1).await;
    assert!(dealt["stateVersion"].as_u64() > first["stateVersion"].as_u64());
    player.last_state = None;
    for version in [&first["stateVersion"], &dealt["stateVersion"]] {
        player.ws.send(Message::Text(json!({
            "type":"ping","ts":10,"payload":{"stateVersion":version}
        }).to_string().into())).await.unwrap();
        if version == &first["stateVersion"] {
            let repaired = player.wait_state(|s| s["stateVersion"] == dealt["stateVersion"]).await;
            assert_eq!(repaired, dealt);
            assert!(repaired["seats"][1]["cards"].is_null());
            player.last_state = None;
        } else {
            // Ordered WebSocket fence: a rejected action produces no broadcast.
            assert_eq!(player.request("game:action", json!({"turnId":0,"type":"fold"})).await["ok"], false);
            assert!(player.last_state.is_none());
        }
    }
    assert_eq!(player.request("room:leave", json!({})).await["ok"], true);
    let probe = player.request("room:current", json!({})).await;
    assert_eq!(probe["data"], json!({"roomCode":null}));
}

#[path = "e2e_ws/pace.rs"]
mod pace;

#[cfg(unix)]
#[path = "e2e_ws/rollback.rs"]
mod rollback;

#[path = "e2e_ws/expiry.rs"]
mod expiry;
