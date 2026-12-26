// Deterministic, viewer-filtered synthetic rooms. No server, credentials or fixtures in the app.
use poker_core::*;
use serde_json::{json, Value};

fn replay(count: usize, scenario: &str, mode: &str) -> Vec<Value> {
    let mut config = serde_json::to_value(RoomConfig::default()).unwrap();
    config["maxPlayers"] = json!(count);
    config["paceMode"] = json!(mode);
    config["turnSeconds"] = json!(30);
    let mut room = PokerRoom::new(
        "123456".to_string(),
        serde_json::from_value(config).unwrap(),
        PokerRoomOptions::default(),
    )
    .with_seed(51112634);
    let mut now = 100000;
    let players: Vec<_> = (0..count)
        .map(|i| {
            room.add_player(
                AddPlayerParams {
                    name: BOT_NAMES[i % 7].to_string(),
                    avatar_id: Default::default(),
                    character_id: Some((i % 7) as i64),
                    seat_index: Some(i),
                    buy_in_amount: Some(if scenario == "side" && i == 0 {
                        150
                    } else {
                        2000
                    }),
                    is_host: i == 0,
                    bot: None,
                },
                now,
            )
        })
        .collect();
    let mut frames = vec![];
    let mut actions = 0;
    for _ in 0..128 {
        let mut snap = serde_json::to_string(&room.get_snapshot_for(&players[0].id)).unwrap();
        for (i, p) in players.iter().enumerate() {
            snap = snap.replace(&p.id, &format!("seat-{i}"));
        }
        let data: Value = serde_json::from_str(&snap).unwrap();
        frames.push(json!({"at":now-100000,"snapshot":data}));
        if room.hand_number >= 2 {
            break;
        }
        if room.hand_number == 0 {
            now += 600;
            assert!(room.start_game(&players[0].id, now).ok);
        } else if let Some(i) = room.acting_seat {
            let p = room.get_player(&players[i].id).unwrap();
            let already_bet = p.bet_this_street;
            let action = match scenario {
                "fold" => PlayerActionType::Fold,
                "side" if actions == 0 => PlayerActionType::Allin,
                "cinema" if room.street == Street::Flop && room.current_highest_bet == 0 => {
                    PlayerActionType::Allin
                }
                "cinema" if actions == 0 => PlayerActionType::Raise,
                _ if already_bet < room.current_highest_bet => PlayerActionType::Call,
                _ => PlayerActionType::Check,
            };
            now += if actions == 0 { 2400 } else { 1100 };
            if actions == 0 && matches!(scenario, "cinema" | "side") {
                for seat in &players {
                    assert!(room.buy_chips(&seat.id, 1000, now).ok);
                }
            }
            let result = room.handle_action(
                &players[i].id,
                PlayerActionPayload {
                    action_type: action,
                    raise_to: (action == PlayerActionType::Raise).then_some(300),
                },
                now,
            );
            assert!(result.ok, "{:?}", result.error);
            actions += 1;
        } else {
            now = room.next_wakeup_ms().expect("handoff stalled");
            assert!(!room.tick(now - 1));
            assert!(room.tick(now));
        }
    }
    assert_eq!(room.hand_number, 2);
    assert!(frames.iter().any(|f| f["snapshot"]["street"] == "showdown"));
    if scenario == "side" {
        assert!(frames.iter().any(|f| f["snapshot"]["showdownResults"]
            .as_array()
            .is_some_and(|p| p.len() >= 2)));
    }
    frames
}

#[test]
fn seeded_public_timelines() {
    for (count, scenario) in [(2, "cinema"), (6, "side"), (9, "fold"), (6, "check")] {
        for mode in ["normal", "fast"] {
            let frames = replay(count, scenario, mode);
            let stop = frames.last().unwrap()["at"].as_u64().unwrap();
            println!("{mode} {count} {scenario} {} frames {stop}ms", frames.len());
            if let Some(path) = std::env::var_os("PACE_REPLAY_DIR") {
                std::fs::write(
                    std::path::Path::new(&path).join(format!("{scenario}-{mode}.json")),
                    serde_json::to_vec(&frames).unwrap(),
                )
                .unwrap();
            }
        }
    }
}
