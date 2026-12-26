use super::*;
use poker_server::room_actor::{BoundSession, JoinQuote, RoomCommand};
use tokio::sync::{mpsc, oneshot};

// Advance only the monotonic idle clock. The turn itself is still open.
// Send through the actor queue so a sweep is also a disconnect barrier.
#[tokio::test]
async fn idle_cleanup_waits_for_settlement_and_releases_stacks_once() {
    let (url, state) = test_server_with_pacing(false, None).await;
    state.set_fast_creation_enabled(true);
    let mut a = TestClient::connect(&url).await;
    let mut b = TestClient::connect(&url).await;
    let host = a.register_login("sweep-a@example.org").await;
    let guest = b.register_login("sweep-b@example.org").await;
    let session = |account: &Value, conn_id| BoundSession {
        account_id: account["accountId"].as_str().unwrap().parse().unwrap(),
        conn_id,
        tx: mpsc::channel(8).0,
    };
    for (i, mode) in ["normal", "fast"].into_iter().enumerate() {
        let config = serde_json::from_value(json!({"paceMode":mode, "maxPlayers":2,
            "initialChips":1000,"smallBlind":10,"bigBlind":20,"ante":0,"turnSeconds":30}))
        .unwrap();
        let room = state.create_room(config).await.unwrap();
        let (reply, rx) = oneshot::channel();
        room.send(RoomCommand::InitHost {
            payload: serde_json::from_value(json!({"playerName":"A"})).unwrap(),
            session: session(&host, 1),
            reply,
        })
        .unwrap();
        let owner = rx.await.unwrap().unwrap();
        let (reply, rx) = oneshot::channel();
        room.send(RoomCommand::Join {
            payload: serde_json::from_value(json!({"playerName":"B","roomCode":room.room_code}))
                .unwrap(),
            session: session(&guest, 2),
            quote: JoinQuote::default(),
            reply,
        })
        .unwrap();
        let other = rx.await.unwrap().unwrap();
        let (reply, rx) = oneshot::channel();
        room.send(RoomCommand::StartGame {
            player_id: owner.player_id.clone(),
            reply,
        })
        .unwrap();
        assert!(rx.await.unwrap().ok);
        for (conn_id, player_id) in [(1, &owner.player_id), (2, &other.player_id)] {
            room.send(RoomCommand::Disconnect {
                player_id: player_id.clone(),
                conn_id,
            })
            .unwrap();
        }
        state.cleanup_empty_rooms().await;
        tokio::time::pause();
        tokio::time::advance(Duration::from_secs(630)).await;
        state.cleanup_empty_rooms().await;
        tokio::time::resume();
        assert_eq!(
            state.room_count().await,
            1,
            "{mode} hand must survive idle sweep"
        );

        let (reply, rx) = oneshot::channel();
        room.send(RoomCommand::Reconnect {
            reconnect_token: owner.reconnect_token,
            quote: JoinQuote::default(),
            session: session(&host, 3),
            reply,
        })
        .unwrap();
        let resumed = rx.await.unwrap().unwrap().snapshot;
        assert_eq!(resumed.hand_number, 1);
        assert_eq!(resumed.acting_seat, Some(0));
        state.cleanup_empty_rooms().await;
        let (reply, rx) = oneshot::channel();
        room.from_connection(
            3,
            RoomCommand::GameAction {
                player_id: owner.player_id.clone(),
                payload: serde_json::from_value(json!({"type":"fold"})).unwrap(),
                turn_id: Some(resumed.turn_id),
                reply,
            },
        )
        .unwrap();
        assert!(rx.await.unwrap().ok);
        room.send(RoomCommand::Disconnect {
            player_id: owner.player_id,
            conn_id: 3,
        })
        .unwrap();
        state.cleanup_empty_rooms().await;
        assert_eq!(state.room_count().await, 1);
        tokio::time::pause();
        tokio::time::advance(Duration::from_secs(601)).await;
        state.cleanup_empty_rooms().await;
        state.cleanup_empty_rooms().await;
        tokio::time::resume();
        assert_eq!(state.room_count().await, 0);
        // Idle sockets expired with the sweep clock. Verify from fresh sessions.
        for (seat, delta) in [("a", -10), ("b", 10)] {
            let mut client = TestClient::connect(&url).await;
            let me = client
                .request(
                    "auth:login",
                    json!({
                        "email":format!("sweep-{seat}@example.org"),"password":"secret123"
                    }),
                )
                .await;
            assert_eq!(me["ok"], true);
            assert_eq!(me["data"]["handsPlayed"], i + 1);
            assert_eq!(me["data"]["globalChips"], 10000 + delta * (i + 1) as i64);
        }
    }
}
