use super::*;

const UPDATE: &str = "此桌为极速模式，请更新后加入";

fn fast_create() -> Value {
    json!({
        "playerName":"A","capabilities":["fastPaceV1"],
        "config":{"paceMode":"fast","initialChips":1000,"maxPlayers":2,
                  "smallBlind":10,"bigBlind":20,"ante":0,"turnSeconds":0,
                  "presentationDurationMs":1}
    })
}

async fn chips(c: &mut TestClient) -> i64 {
    for _ in 0..30 {
        let reply = c.request("auth:me", json!({})).await;
        if reply["ok"] == true {
            return reply["data"]["globalChips"].as_i64().unwrap();
        }
        tokio::time::sleep(Duration::from_millis(20)).await;
    }
    panic!("account read timed out")
}

#[tokio::test]
async fn malformed_pace_is_rejected_before_creation_or_reservation() {
    let (url, state) = test_server_with_pacing(true, None).await;
    state.set_fast_creation_enabled(true);
    let mut host = TestClient::connect(&url).await;
    host.register_login("owner@example.org").await;
    for invalid in [
        json!({"normal":null}),
        json!({"fast":null}),
        json!(["normal"]),
        json!(true),
        Value::Null,
        json!("Normal"),
    ] {
        let mut create = fast_create();
        create["config"]["paceMode"] = invalid.clone();
        let reply = host.request("room:create", create).await;
        let rooms = state.room_count().await;
        let balance = chips(&mut host).await;
        assert_eq!(
            (reply["ok"].as_bool(), rooms, balance),
            (Some(false), 0, 10000),
            "paceMode={invalid}"
        );
        assert!(host.request("room:current", json!({})).await["data"]["roomCode"].is_null());
    }
}

#[tokio::test]
async fn positional_arrays_are_not_room_or_action_requests() {
    let (url, state) = test_server_with_pacing(true, None).await;
    let mut host = TestClient::connect(&url).await;
    let mut guest = TestClient::connect(&url).await;
    host.register_login("owner@example.org").await;
    guest.register_login("guest@example.org").await;
    for payload in [
        json!([null, "A"]),
        json!({"playerName":"A","config":["normal",2,1000,10,20,0,30,5]}),
    ] {
        assert_eq!(host.request("room:create", payload).await["ok"], false);
        assert_eq!(state.room_count().await, 0);
        assert_eq!(chips(&mut host).await, 10000);
    }

    // The original object-shaped requests still work without capability or turn fields.
    let created = host.request("room:create", json!({"playerName":"A"})).await;
    let code = &created["data"]["roomCode"];
    let positional = json!(["normal", null, code, "B"]);
    assert_eq!(guest.request("room:join", positional).await["ok"], false);
    assert_eq!(chips(&mut guest).await, 10000);
    let join = json!({"roomCode":code, "playerName":"B"});
    assert_eq!(guest.request("room:join", join).await["ok"], true);
    assert_eq!(host.request("room:start", json!({})).await["ok"], true);
    host.wait_state(|s| s["actingSeat"] == 0).await;
    assert_eq!(
        host.request("game:action", json!(["allin", null])).await["ok"],
        false
    );
    assert_eq!(
        host.request("game:action", json!({"type":"fold"})).await["ok"],
        true
    );
    guest.wait_state(|s| s["street"] == "showdown").await;
    assert_eq!(host.request("room:leave", json!({})).await["ok"], true);
    assert_eq!(guest.request("room:leave", json!({})).await["ok"], true);
    assert_eq!(state.room_count().await, 0);
}

#[tokio::test]
async fn cash_table_turn_duration_matrix() {
    let (url, state) = test_server_with_pacing(true, None).await;
    state.set_fast_creation_enabled(true);
    let mut tasks = tokio::task::JoinSet::new();
    for mode in ["normal", "fast"] {
        let url = url.clone();
        tasks.spawn(async move {
            let mut host = TestClient::connect(&url).await;
            let mut guest = TestClient::connect(&url).await;
            host.register_login(&format!("{mode}-host@example.org"))
                .await;
            guest
                .register_login(&format!("{mode}-guest@example.org"))
                .await;
            for seconds in [0, 20, 30, 45, 60] {
                let effective = if seconds == 0 { 30 } else { seconds };
                let mut create = fast_create();
                create["config"]["turnSeconds"] = json!(seconds);
                create["config"]["paceMode"] = json!(mode);
                let room = host.request("room:create", create).await;
                let code = &room["data"]["roomCode"];
                assert_eq!(room["data"]["snapshot"]["practice"], false);
                assert_eq!(room["data"]["snapshot"]["config"]["turnSeconds"], effective);
                let join = json!({"roomCode":code, "playerName":"B",
                    "capabilities":["fastPaceV1"], "expectedPaceMode":mode});
                assert_eq!(guest.request("room:join", join).await["ok"], true);
                assert_eq!(host.request("room:start", json!({})).await["ok"], true);
                let dealt = host
                    .wait_state(|s| s["roomCode"] == *code && s["actingSeat"] == 0)
                    .await;
                assert_eq!(dealt["turnDurationMs"], effective * 1000);
                assert!(dealt["turnDeadline"].is_number());
                let malformed = json!({"type":{"allin":null},"turnId":dealt["turnId"]});
                assert_eq!(host.request("game:action", malformed).await["ok"], false);
                let fold = json!({"type":"fold","turnId":dealt["turnId"]});
                assert_eq!(host.request("game:action", fold).await["ok"], true);
                guest
                    .wait_state(|s| s["roomCode"] == *code && s["street"] == "showdown")
                    .await;
                for player in [&mut host, &mut guest] {
                    assert_eq!(player.request("room:leave", json!({})).await["ok"], true);
                }
                println!("{mode} turnSeconds={seconds} effective={effective}");
            }
            assert_eq!(chips(&mut host).await, 9950);
            assert_eq!(chips(&mut guest).await, 10050);
        });
    }
    while let Some(task) = tasks.join_next().await {
        task.unwrap();
    }
    assert_eq!(state.room_count().await, 0);
}

#[tokio::test]
async fn stale_buy_in_quote_never_reserves_a_seat_or_debits_the_wallet() {
    const STALE: &str = "牌桌类型或初始筹码已变化，请重新确认";
    for practice in [false, true] {
        let (url, _) = start_test_server().await;
        let mut host = TestClient::connect(&url).await;
        host.register_login("owner@example.org").await;
        let mut guest = TestClient::connect(&url).await;
        guest.register_login("guest@example.org").await;
        let config = poker_core::RoomConfig {
            initial_chips: 1000,
            ..Default::default()
        };
        let created = host
            .request(
                "room:create",
                json!({"playerName":"A","bots":u8::from(practice),"config":config}),
            )
            .await;
        assert_eq!(created["ok"], true);
        let code = &created["data"]["roomCode"];
        let quote = guest.request("room:quote", json!({"roomCode":code})).await;
        assert_eq!(quote["data"]["practice"], practice);
        assert_eq!(quote["data"]["initialChips"], 1000);

        let key = "c".repeat(64);
        let mut join = json!({"roomCode":code,"playerName":"B","entryKey":key,
            "expectedPaceMode":"normal","expectedPractice":practice,"expectedInitialChips":1000});
        for (field, invalid, stale) in [
            ("expectedPaceMode", json!({"normal":null}), false),
            ("expectedPaceMode", Value::Null, false),
            ("expectedPractice", json!(!practice), true),
            ("expectedInitialChips", json!(900), true),
            ("expectedPractice", json!("false"), false),
            ("expectedInitialChips", json!("1000"), false),
            ("expectedInitialChips", Value::Null, false),
        ] {
            let mut request = join.clone();
            request[field] = invalid;
            let response = guest.request("room:join", request).await;
            assert_eq!(response["ok"], false, "accepted invalid {field}");
            if stale {
                assert_eq!(response["error"], STALE);
            }
            assert!(guest.request("room:current", json!({})).await["data"]["roomCode"].is_null());
            assert_eq!(
                guest.request("room:quote", json!({"roomCode":code})).await["data"],
                quote["data"]
            );
            assert_eq!(chips(&mut guest).await, 10000);
        }
        assert_eq!(
            guest
                .request("room:recoverEntry", json!({"entryKey":key}))
                .await["ok"],
            false
        );
        let joined = guest.request("room:join", join.clone()).await;
        assert_eq!(joined["ok"], true);
        assert!(joined["data"]["snapshot"]["mySeatIndex"].is_number());
        assert_eq!(chips(&mut guest).await, if practice { 10000 } else { 9000 });

        // A stale quote on the legacy credential route cannot replace a live connection.
        let mut replacement = TestClient::connect(&url).await;
        assert_eq!(
            replacement
                .request(
                    "auth:login",
                    json!({"email":"guest@example.org","password":"secret123"})
                )
                .await["ok"],
            true
        );
        join["reconnectToken"] = joined["data"]["reconnectToken"].clone();
        let mut malformed = join.clone();
        malformed["expectedPaceMode"] = Value::Null;
        assert_eq!(
            replacement.request("room:join", malformed).await["ok"],
            false
        );
        join["expectedPractice"] = json!(!practice);
        assert_eq!(replacement.request("room:join", join).await["error"], STALE);
        assert_eq!(guest.request("room:leave", json!({})).await["ok"], true);
        assert_eq!(chips(&mut guest).await, 10000);
    }
}

#[tokio::test]
async fn fast_capability_before_reservation_and_before_takeover() {
    let (url, state) = test_server_with_pacing(true, None).await;
    state.set_fast_creation_enabled(true);
    let mut host = TestClient::connect(&url).await;
    host.register_login("owner@example.org").await;
    let mut guest = TestClient::connect(&url).await;
    let guest_profile = guest.register_login("guest@example.org").await;
    let mut invalid = fast_create();
    invalid["config"]["paceMode"] = json!("turbo");
    assert_eq!(host.request("room:create", invalid).await["ok"], false);
    for caps in [Value::Null, json!("fastPaceV1"), json!(["fast"]), json!([])] {
        let mut old = fast_create();
        old["capabilities"] = caps;
        assert_eq!(host.request("room:create", old).await["error"], UPDATE);
    }
    assert_eq!(state.room_count().await, 0);
    assert_eq!(chips(&mut host).await, 10000);
    let key = "a".repeat(64);
    let mut create = fast_create();
    create["entryKey"] = json!(key);
    let created = host.request("room:create", create).await;
    let code = created["data"]["roomCode"].clone();
    assert_eq!(created["ok"], true);
    let config = &created["data"]["snapshot"]["config"];
    assert_eq!(config["paceMode"], "fast");
    assert_eq!(config["turnSeconds"], 30);
    assert_eq!(config["nextHandSeconds"], 5);
    assert!(config.get("presentationDurationMs").is_none());
    let list = guest.request("room:list", json!({})).await;
    let row = &list["data"]["rooms"][0];
    assert!(list["data"]["capabilities"]
        .as_array()
        .unwrap()
        .contains(&json!("fastPaceV1")));
    assert_eq!(row["paceMode"], "fast");
    assert_eq!(
        *row,
        guest.request("room:quote", json!({"roomCode":code})).await["data"]
    );
    let mut join = json!({"roomCode":code,"playerName":"B","entryKey":"b".repeat(64)});
    assert_eq!(
        guest.request("room:join", join.clone()).await["error"],
        UPDATE
    );
    assert_eq!(chips(&mut guest).await, 10000);
    assert_eq!(
        guest.request("voice:token", json!({})).await["error"],
        "未加入房间"
    );
    join["capabilities"] = json!(["fastPaceV1"]);
    join["expectedPaceMode"] = json!("normal");
    assert_eq!(
        guest.request("room:join", join.clone()).await["error"],
        "牌桌节奏已变化，请重新确认"
    );
    assert_eq!(chips(&mut guest).await, 10000);
    assert!(guest.request("room:current", json!({})).await["data"]["roomCode"].is_null());
    join["expectedPaceMode"] = json!("fast");
    for (field, wrong) in [
        ("expectedPractice", json!(true)),
        ("expectedInitialChips", json!(2000)),
    ] {
        let mut stale = join.clone();
        stale[field] = wrong;
        assert_eq!(
            guest.request("room:join", stale).await["error"],
            "牌桌类型或初始筹码已变化，请重新确认"
        );
        assert_eq!(chips(&mut guest).await, 10000);
    }
    // A client that only understands pace quotes can still join.
    let joined = guest.request("room:join", join.clone()).await;
    assert_eq!(joined["ok"], true);
    let mut replacement = TestClient::connect(&url).await;
    assert_eq!(
        replacement
            .request(
                "auth:login",
                json!({"email":"owner@example.org","password":"secret123"})
            )
            .await["ok"],
        true
    );
    let mut reconnect = json!({"playerName":"A","roomCode":code,"reconnectToken":created["data"]["reconnectToken"]});
    for (kind, attempt) in [
        ("room:recoverEntry", json!({"entryKey":key})),
        ("room:join", reconnect.clone()),
        ("room:reconnect", reconnect.clone()),
    ] {
        assert_eq!(replacement.request(kind, attempt).await["error"], UPDATE);
        assert!(replacement.request("room:current", json!({})).await["data"]["roomCode"].is_null());
        assert_eq!(
            replacement.request("voice:token", json!({})).await["error"],
            "未加入房间"
        );
    }
    // A denied replacement left the original socket in control.
    assert_eq!(host.request("room:start", json!({})).await["ok"], true);
    let before = host.wait_state(|s| s["actingSeat"] == 0).await;
    assert_eq!(before["turnDurationMs"], 30_000);
    state.set_fast_creation_enabled(false);
    assert!(!state.creation_capabilities().contains(&"fastPaceV1"));
    let disabled = replacement.request("room:create", fast_create()).await;
    assert_eq!(disabled["ok"], false);
    assert_eq!(state.room_count().await, 1);

    // Lost create and join replies both restore original seats without a second debit.
    let mut other = TestClient::connect(&url).await;
    assert_eq!(
        other
            .request("auth:resume", json!({"token":guest_profile["token"]}))
            .await["ok"],
        true
    );
    for (client, entry, original) in [
        (&mut replacement, key, &created),
        (&mut other, "b".repeat(64), &joined),
    ] {
        let recovered = client
            .request(
                "room:recoverEntry",
                json!({"entryKey":entry,"capabilities":["fastPaceV1"]}),
            )
            .await;
        assert_eq!(recovered["ok"], true);
        assert_eq!(recovered["data"]["playerId"], original["data"]["playerId"]);
        let snapshot = &recovered["data"]["snapshot"];
        assert_eq!(snapshot["config"]["paceMode"], "fast");
        assert_eq!(snapshot["turnDeadline"], before["turnDeadline"]);
        assert_eq!(chips(client).await, 9000);
    }
    reconnect["capabilities"] = json!(["fastPaceV1"]);
    for route in ["room:join", "room:reconnect"] {
        let mut next = TestClient::connect(&url).await;
        assert_eq!(
            next.request(
                "auth:login",
                json!({"email":"owner@example.org","password":"secret123"})
            )
            .await["ok"],
            true
        );
        let rebound = next.request(route, reconnect.clone()).await;
        assert_eq!(
            rebound["data"]["snapshot"]["turnDeadline"],
            before["turnDeadline"]
        );
        replacement = next;
    }
    for bad in [
        json!({"type":"fold","turnId":0}),
        json!({"type":"fold"}),
        json!({"type":"fold","turnId":"x"}),
    ] {
        assert_eq!(replacement.request("game:action", bad).await["ok"], false);
    }
    let fold = json!({"type":"fold","turnId":before["turnId"]});
    assert_eq!(
        replacement.request("game:action", fold.clone()).await["ok"],
        true
    );
    assert_eq!(replacement.request("game:action", fold).await["ok"], false);
    let shown = other.wait_state(|s| s["presentingSeat"] == 0).await;
    assert_eq!(shown["presentationCue"], "fold");
    assert_eq!(
        shown["presentationDurationMs"],
        poker_core::PaceMode::Fast.presentation_ms(false)
    );
    other.wait_state(|s| s["street"] == "showdown").await;
    for client in [&mut replacement, &mut other] {
        assert_eq!(client.request("room:leave", json!({})).await["ok"], true);
    }
    assert_eq!(state.room_count().await, 0);
    assert_eq!(chips(&mut replacement).await, 9990);
    assert_eq!(chips(&mut other).await, 10010);
    let old = replacement
        .request("room:create", json!({"playerName":"A","bots":1}))
        .await;
    assert_eq!(old["data"]["snapshot"]["config"]["paceMode"], "normal");
    assert_eq!(
        replacement.request("room:leave", json!({})).await["ok"],
        true
    );
    assert_eq!(state.room_count().await, 0);
}

#[tokio::test]
async fn mixed_actors_expose_separate_confirmation_windows() {
    let (url, state) = test_server_with_pacing(true, None).await;
    state.set_fast_creation_enabled(true);
    let mut players = Vec::new();
    for mode in ["fast", "normal"] {
        let mut p = TestClient::connect(&url).await;
        p.register_login(&format!("{mode}@example.org")).await;
        let mut args = fast_create();
        args["bots"] = json!(1);
        args["config"]["paceMode"] = json!(mode);
        if mode == "normal" {
            args.as_object_mut().unwrap().remove("capabilities");
        }
        let created = p.request("room:create", args).await;
        let config = &created["data"]["snapshot"]["config"];
        assert_eq!(config["turnSeconds"], 0);
        assert_eq!(config["paceMode"], mode);
        assert_eq!(p.request("room:start", json!({})).await["ok"], true);
        let first = p.wait_state(|s| s["actingSeat"] == 0).await;
        assert!(first["turnDeadline"].is_null());
        players.push((p, first["turnId"].clone()));
    }
    let start = tokio::time::Instant::now();
    for (p, turn) in &mut players {
        assert_eq!(
            p.request("game:action", json!({"type":"call","turnId":turn}))
                .await["ok"],
            true
        );
    }
    for ((p, _), mode) in players
        .iter_mut()
        .zip([poker_core::PaceMode::Fast, poker_core::PaceMode::Normal])
    {
        let shown = p.wait_state(|s| s["presentingSeat"] == 0).await;
        assert_eq!(shown["presentationDurationMs"], mode.presentation_ms(false));
        assert!(shown["actingSeat"].is_null());
        assert!(shown["turnDeadline"].is_null());
        assert_eq!(shown["totalPot"], 40);
        let turn = p.wait_state(|s| s["actingSeat"] == 1).await;
        let elapsed = start.elapsed().as_millis();
        println!("{mode:?} loopback submit → next snapshot = {elapsed}ms");
        assert_eq!(turn["turnId"], 2);
        assert!(turn["presentingSeat"].is_null());
        assert_eq!(p.request("room:leave", json!({})).await["ok"], true);
    }
    assert_eq!(state.room_count().await, 0);
}

#[tokio::test]
async fn personality_upgrade_rebind_and_rollback() {
    let (url, state) = start_test_server().await;
    let mut host = TestClient::connect(&url).await;
    host.register_login("style@example.org").await;
    let caps = json!(["characterStyleV1", "fastPaceV1"]);
    let mut create = json!({"playerName":"A","bots":8,"botStyle":"character","capabilities":caps});
    state.set_character_creation_enabled(false);
    assert_eq!(
        host.request("room:create", create.clone()).await["ok"],
        false
    );
    state.set_character_creation_enabled(true);
    let list = host.request("room:list", json!({})).await;
    assert!(list["data"]["capabilities"]
        .as_array()
        .unwrap()
        .contains(&json!("characterStyleV1")));
    for (bots, capabilities) in [(0, caps.clone()), (1, json!([]))] {
        let mut bad = create.clone();
        bad["bots"] = json!(bots);
        bad["capabilities"] = capabilities;
        assert_eq!(host.request("room:create", bad).await["ok"], false);
        assert_eq!(state.room_count().await, 0);
        assert_eq!(chips(&mut host).await, 10000);
    }

    state.set_fast_creation_enabled(true);
    for mode in ["normal", "fast"] {
        create["config"] = fast_create()["config"].clone();
        create["config"]["maxPlayers"] = json!(9);
        create["config"]["paceMode"] = json!(mode);
        let created = host.request("room:create", create.clone()).await;
        assert_eq!(created["ok"], true);
        let snapshot = &created["data"]["snapshot"];
        assert_eq!(snapshot["config"]["paceMode"], mode);
        let bots = snapshot["seats"].as_array().unwrap();
        assert_eq!(bots.len(), 9);
        assert!(bots[0]["bot"].is_null());
        let mut roles = std::collections::HashSet::new();
        for bot in &bots[1..] {
            let id = bot["characterId"].as_u64().unwrap() as usize;
            roles.insert(id);
            let public = &bot["bot"];
            assert_eq!(public["styleSource"], "character");
            assert_eq!(
                public["style"],
                [
                    "solid",
                    "aggressive",
                    "solid",
                    "aggressive",
                    "solid",
                    "solid",
                    "aggressive"
                ][id]
            );
            assert_eq!(public.as_object().unwrap().len(), 3);
        }
        assert!(roles.len() >= 6 && roles.len() < 8);
        let mut resumed = TestClient::connect(&url).await;
        assert_eq!(
            resumed
                .request(
                    "auth:login",
                    json!({"email":"style@example.org","password":"secret123"})
                )
                .await["ok"],
            true
        );
        let back = resumed
            .request(
                "room:reconnect",
                json!({
                    "roomCode":created["data"]["roomCode"],
                    "reconnectToken":created["data"]["reconnectToken"],
                    "capabilities":caps
                }),
            )
            .await;
        assert_eq!(back["data"]["snapshot"]["seats"], snapshot["seats"]);
        host = resumed;
        let id = &bots[1]["id"];
        let mut edit = json!({"playerId":id,"level":"easy","style":"rock"});
        assert_eq!(
            host.request("room:configureBot", edit.clone()).await["ok"],
            false
        );
        edit["capabilities"] = caps.clone();
        edit.as_object_mut().unwrap().remove("style");
        assert_eq!(
            host.request("room:configureBot", edit.clone()).await["ok"],
            true
        );
        let changed = host
            .wait_state(|s| s["seats"][1]["bot"]["level"] == "easy")
            .await;
        assert_eq!(changed["seats"][1]["bot"]["styleSource"], "character");
        for choice in [
            "solid",
            "aggressive",
            "rock",
            "station",
            "maniac",
            "random",
            "character",
        ] {
            edit["style"] = json!(choice);
            let version = host.last_state.as_ref().unwrap()["stateVersion"]
                .as_u64()
                .unwrap();
            assert_eq!(
                host.request("room:configureBot", edit.clone()).await["ok"],
                true
            );
            let changed = host
                .wait_state(|s| s["stateVersion"].as_u64().unwrap() > version)
                .await;
            let info = &changed["seats"][1]["bot"];
            if matches!(choice, "random" | "character") {
                assert_eq!(info["styleSource"], choice);
            } else {
                assert_eq!(info["styleSource"], "manual");
                assert_eq!(info["style"], choice);
            }
        }
        assert_eq!(
            host.request("room:removeBot", json!({"playerId":id})).await["ok"],
            true
        );
        let mut add = json!({"seatIndex":1,"style":"character","level":"hard"});
        assert_eq!(host.request("room:addBot", add.clone()).await["ok"], false);
        add["capabilities"] = caps.clone();
        assert_eq!(host.request("room:addBot", add.clone()).await["ok"], true);
        let new = host
            .wait_state(|s| s["seats"][1]["bot"]["level"] == "hard")
            .await;
        assert_ne!(new["seats"][1]["id"], *id);
        assert_eq!(new["seats"][1]["bot"]["styleSource"], "character");
        state.set_character_creation_enabled(false);
        assert!(!state.creation_capabilities().contains(&"characterStyleV1"));
        edit["playerId"] = new["seats"][1]["id"].clone();
        edit["level"] = json!("normal");
        assert_eq!(
            host.request("room:configureBot", edit.clone()).await["ok"],
            true
        );
        edit["style"] = json!("random");
        assert_eq!(
            host.request("room:configureBot", edit.clone()).await["ok"],
            true
        );
        edit["style"] = json!("character");
        assert_eq!(host.request("room:configureBot", edit).await["ok"], false);
        assert_eq!(host.request("room:leave", json!({})).await["ok"], true);
        assert_eq!(chips(&mut host).await, 10000);
        state.set_character_creation_enabled(true);
    }
    state.set_character_creation_enabled(false);
    let legacy = host
        .request(
            "room:create",
            json!({"playerName":"A","bots":1,"botStyle":"random"}),
        )
        .await;
    assert_eq!(legacy["ok"], true);
    let bot = legacy["data"]["snapshot"]["seats"]
        .as_array()
        .unwrap()
        .iter()
        .find(|p| p["isBot"] == true)
        .unwrap();
    assert_eq!(bot["bot"]["styleSource"], "random");
    assert_eq!(host.request("room:leave", json!({})).await["ok"], true);
    assert_eq!(state.room_count().await, 0);
}

#[tokio::test(flavor = "multi_thread", worker_threads = 4)]
#[ignore = "local 6+9 players plus two spectators, real paced windows"]
async fn six_and_nine_players() {
    let (url, state) = test_server_with_pacing(true, None).await;
    state.set_fast_creation_enabled(true);
    let mut tasks = tokio::task::JoinSet::new();
    for (seats, mode) in [
        (6, poker_core::PaceMode::Normal),
        (9, poker_core::PaceMode::Fast),
    ] {
        let url = url.clone();
        tasks.spawn(async move {
            let mut players=Vec::new();
            for index in 0..=seats{
                let mut c=TestClient::connect(&url).await;
                c.register_login(&format!("p{seats}-{index}@example.org")).await;
                players.push(c);
            }
            let mut spectator=players.pop().unwrap();
            let mut create=fast_create();
            create["config"]["maxPlayers"]=json!(seats);
            create["config"]["paceMode"]=json!(mode);
            let room=players[0].request("room:create",create).await;
            assert_eq!(room["ok"],true);
            let code=&room["data"]["roomCode"];
            let join=json!({"roomCode":code,"playerName":"P","capabilities":["fastPaceV1"],"expectedPaceMode":mode});
            for (i,p) in players.iter_mut().enumerate().skip(1){
                let ack=p.request("room:join",join.clone()).await;
                assert_eq!(ack["data"]["snapshot"]["mySeatIndex"],i);
            }
            let observer=spectator.request("room:join",join).await;
            assert_eq!(observer["ok"],true);
            assert!(observer["data"]["snapshot"]["mySeatIndex"].is_null());
            assert_eq!(chips(&mut spectator).await,10000);
            assert_eq!(players[0].request("room:start",json!({})).await["ok"],true);
            for (i,p) in players.iter_mut().enumerate(){
                let dealt=p.wait_state(|s|s["street"]=="preflop").await;
                for (j,seat) in dealt["seats"].as_array().unwrap().iter().enumerate(){
                    assert_eq!(seat["cards"].is_array(),i==j);
                }
            }
            let mut before=spectator.wait_state(|s|s["street"]=="preflop").await;
            let started=tokio::time::Instant::now();
            let unauthorized=json!({"type":"fold","turnId":before["turnId"]});
            assert_eq!(spectator.request("game:action",unauthorized).await["ok"],false);
            assert_eq!(spectator.request("room:sit",json!({"seatIndex":0})).await["ok"],false);
            for i in 0..seats {
                let idx=before["actingSeat"].as_u64().unwrap() as usize;
                let turn=&before["turnId"];
                let action=if i==0 {json!({"type":"raise","raiseTo":300,"turnId":turn})} else {json!({"type":"fold","turnId":turn})};
                assert_eq!(players[idx].request("game:action",action).await["ok"],true);
                let shown=spectator.wait_state(|s|s["presentingSeat"]==idx && s["turnId"]==*turn).await;
                assert!(shown["actingSeat"].is_null() && shown["turnDeadline"].is_null());
                assert_eq!(shown["presentationDurationMs"],mode.presentation_ms(i==0));
                assert!(shown["seats"].as_array().unwrap().iter().all(|p|p["cards"].is_null()));
                before=spectator.wait_state(|s|s["actingSeat"].is_number() || s["street"]=="showdown").await;
                if i+1<seats {
                    assert_eq!(before["turnDurationMs"],30000);
                }
            }
            assert_eq!(before["street"],"showdown");
            assert!(before["seats"].as_array().unwrap().iter().all(|p|p["cards"].is_null()));
            assert_eq!(spectator.request("room:leave",json!({})).await["ok"],true);
            let mut total=0;
            for p in &mut players {
                assert_eq!(p.request("room:leave",json!({})).await["ok"],true);
                total+=chips(p).await;
            }
            assert_eq!(total,10000*seats as i64);
            println!("{mode:?}, {seats} seats + 1 observer; first raise to 15BB then folds through exit {:?}, total {total}",started.elapsed());
        });
    }
    while let Some(task) = tasks.join_next().await {
        task.unwrap();
    }
    assert_eq!(state.room_count().await, 0);
}
