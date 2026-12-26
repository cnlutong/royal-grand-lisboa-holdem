use poker_core::*;
use serde_json::{json, Value};

fn contract() -> Value {
    serde_json::from_str(include_str!(
        "../../../../client-godot/tests/fixtures/pace_contract.json"
    ))
    .unwrap()
}

#[test]
fn legacy_config_and_strict_pace_contract() {
    let contract = contract();
    for (request, mode, interval) in [("legacy", "normal", 5), ("create", "fast", 3)] {
        let wire = contract[request]["payload"].clone();
        let create: CreateRoomPayload = serde_json::from_value(wire.clone()).unwrap();
        let room = PokerRoom::new("654321".into(), create.config, Default::default());
        let serialized = serde_json::to_value(room.get_snapshot_for("")).unwrap();
        assert_eq!(serialized["config"]["paceMode"], mode);
        assert_eq!(serialized["config"]["nextHandSeconds"], interval);
        let mut bad = wire;
        for invalid in [
            json!("turbo"),
            json!("Normal"),
            Value::Null,
            json!(1),
            json!(false),
            json!({}),
            json!({"normal":null}),
            json!({"fast":null}),
            json!(["fast"]),
        ] {
            bad["config"]["paceMode"] = invalid.clone();
            assert!(serde_json::from_value::<CreateRoomPayload>(bad.clone()).is_err());
            let join = json!({"roomCode":"654321","playerName":"B","expectedPaceMode":invalid});
            assert!(serde_json::from_value::<JoinRoomPayload>(join).is_err());
        }
    }
    let mut join = json!({"roomCode":"654321","playerName":"B"});
    let legacy: JoinRoomPayload = serde_json::from_value(join.clone()).unwrap();
    assert_eq!(legacy.expected_pace_mode, None);
    for mode in MODES {
        join["expectedPaceMode"] = json!(mode);
        let explicit: JoinRoomPayload = serde_json::from_value(join.clone()).unwrap();
        assert_eq!(explicit.expected_pace_mode, Some(mode));
    }
}

#[test]
fn action_requires_a_string_even_for_unit_variants() {
    for kind in ["fold", "check", "call", "raise", "allin"] {
        let valid = json!({"type":kind});
        let action: PlayerActionPayload = serde_json::from_value(valid.clone()).unwrap();
        assert_eq!(json!(action), valid);
        let malformed = json!({"type":{(kind):null}});
        assert!(serde_json::from_value::<PlayerActionPayload>(malformed).is_err());
    }
}

const MODES: [PaceMode; 2] = [PaceMode::Normal, PaceMode::Fast];

fn windows(mode: PaceMode) -> (u64, u64) {
    match mode {
        PaceMode::Normal => (2000, 3000),
        PaceMode::Fast if cfg!(feature = "pace-trial-b") => (1500, 2100),
        PaceMode::Fast => (1200, 1800),
    }
}

fn human(room: &mut PokerRoom, seat: usize, chips: i64) -> String {
    room.add_player(
        AddPlayerParams {
            name: format!("P{seat}"),
            avatar_id: Default::default(),
            character_id: None,
            seat_index: Some(seat),
            buy_in_amount: Some(chips),
            is_host: seat == 0,
            bot: None,
        },
        0,
    )
    .id
}

fn table(mode: PaceMode, buys: &[i64], seconds: u64, next: u64) -> (PokerRoom, Vec<String>) {
    let mut room = PokerRoom::new(
        "654321".into(),
        RoomConfig {
            pace_mode: mode,
            max_players: buys.len(),
            turn_seconds: seconds,
            next_hand_seconds: next,
            ..Default::default()
        },
        Default::default(),
    )
    .with_seed(471);
    let ids: Vec<_> = buys
        .iter()
        .enumerate()
        .map(|(seat, buy)| human(&mut room, seat, *buy))
        .collect();
    assert!(room.start_game(&ids[0], 0).ok);
    (room, ids)
}

fn action(action_type: PlayerActionType, raise_to: Option<i64>) -> PlayerActionPayload {
    PlayerActionPayload {
        action_type,
        raise_to,
    }
}

fn present(
    room: &mut PokerRoom,
    ids: &[String],
    now: u64,
    payload: PlayerActionPayload,
    cue: PresentationCue,
    duration: u64,
) -> u64 {
    let actor = room.acting_seat.unwrap();
    let turn = room.turn_id;
    let result = room.handle_action(&ids[actor], payload, now);
    assert!(result.ok, "{:?}", result.error);
    let s = room.get_snapshot_for(&ids[0]);
    assert_eq!(s.turn_id, turn);
    assert_eq!(s.presenting_seat, Some(actor));
    assert_eq!(s.presentation_duration_ms, Some(duration));
    assert_eq!(
        s.presentation_cue,
        (s.config.pace_mode == PaceMode::Fast).then_some(cue)
    );
    assert_eq!(
        (s.acting_seat, s.turn_deadline, s.turn_duration_ms),
        (None, None, None)
    );
    assert!(
        !room
            .handle_action(&ids[actor], action(PlayerActionType::Fold, None), now + 1)
            .ok
    );
    let due = now + duration;
    assert_eq!(room.next_wakeup_ms(), Some(due));
    assert!(!room.tick(due - 1));
    due
}

#[test]
fn threshold_and_late_ticks_start_full_turns() {
    for mode in MODES {
        let (ordinary, big) = windows(mode);
        for bb in [14, 15, 16] {
            for late in [0, 1, 150] {
                let (mut room, ids) = table(mode, &[1000, 1000], 30, 5);
                let due = present(
                    &mut room,
                    &ids,
                    500,
                    action(PlayerActionType::Raise, Some(20 * bb)),
                    PresentationCue::Raise,
                    if bb >= 15 { big } else { ordinary },
                );
                let s = room.get_snapshot_for(&ids[1]);
                assert_eq!(s.total_pot, 20 * bb + 20);
                assert_eq!(s.current_highest_bet, 20 * bb);
                assert_eq!(
                    s.seats[0]
                        .as_ref()
                        .unwrap()
                        .last_action
                        .as_ref()
                        .unwrap()
                        .amount,
                    Some(20 * bb)
                );
                assert!(s.seats[0].as_ref().unwrap().cards.is_none());
                assert!(room.tick(due + late));
                assert!(!room.tick(due + late + 1));
                assert_eq!(room.turn_id, s.turn_id + 1);
                assert_eq!(room.acting_seat, Some(1));
                assert_eq!(room.turn_deadline, Some(due + late + 30_000));
                assert!(room.get_snapshot_for("").presentation_cue.is_none());
            }
        }
    }
}

#[test]
fn actual_allin_runout_and_side_pots() {
    for late in [0, 1, 150] {
        allin_runout(late);
    }
}

fn allin_runout(late: u64) {
    let mut histories = Vec::new();
    for mode in MODES {
        let (_, big) = windows(mode);
        let (mut room, ids) = table(mode, &[50, 100, 100], 20, 8);
        let mut now = 0;
        for payload in [
            action(PlayerActionType::Allin, None),
            action(PlayerActionType::Raise, Some(100)),
            action(PlayerActionType::Call, None),
        ] {
            assert_eq!(room.turn_deadline, Some(now + 20_000));
            now = present(
                &mut room,
                &ids,
                now + 1,
                payload,
                PresentationCue::Allin,
                big,
            );
            now += late;
            assert!(room.tick(now));
            assert!(!room.tick(now + 1));
        }
        let mut trace = Vec::new();
        for street in [Street::Preflop, Street::Flop, Street::Turn, Street::River] {
            assert_eq!(room.street, street);
            assert_eq!(room.acting_seat, None);
            assert_eq!(room.next_wakeup_ms(), Some(now + 2200));
            assert_eq!(room.next_hand_at, None);
            trace.push(room.community_cards.clone());
            assert!(!room.tick(now + 2199));
            now += 2200 + late;
            assert!(room.tick(now));
            assert!(!room.tick(now + 1));
        }
        assert_eq!(room.street, Street::Showdown);
        assert_eq!(room.next_hand_at, Some(now + 8000));
        let pots = room.showdown_results.unwrap();
        assert_eq!(
            pots.iter().map(|p| p.pot_amount).collect::<Vec<_>>(),
            [150, 100]
        );
        assert!(pots[1].winners.iter().all(|w| w.seat_index != 0));
        let awards: Vec<_> = pots
            .iter()
            .flat_map(|p| p.winners.iter())
            .map(|w| (w.seat_index, w.amount))
            .collect();
        assert_eq!(awards.iter().map(|w| w.1).sum::<i64>(), 250);
        histories.push((trace, awards));
    }
    assert_eq!(histories[0], histories[1]);
}

#[test]
fn timeout_reconnect_and_result_windows() {
    for mode in MODES {
        let (ordinary, _) = windows(mode);
        for seconds in [0, 20, 30, 45, 60] {
            for next in [0, 3, 5, 8, 10, 15, 16] {
                let (mut room, ids) = table(mode, &[2000; 2], seconds, next);
                let token = room.get_player(&ids[0]).unwrap().reconnect_token.clone();
                assert!(room.disconnect_at(&ids[0], 100));
                let deadline = if seconds == 0 { 30100 } else { seconds * 1000 };
                assert_eq!(room.turn_deadline, Some(deadline));
                room.reconnect_player(&token, 300).unwrap();
                assert_eq!(room.turn_deadline, (seconds > 0).then_some(deadline));
                let timeout = if seconds == 0 {
                    assert!(room.disconnect_at(&ids[0], 400));
                    30400
                } else {
                    deadline
                };
                assert!(!room.tick(timeout - 1));
                assert!(room.tick(timeout));
                assert!(!room.tick(timeout + 1));
                let s = room.get_snapshot_for("");
                assert_eq!(s.presentation_duration_ms, Some(ordinary));
                assert_eq!(s.seats[0].as_ref().unwrap().status, PlayerStatus::Folded);
                if seconds == 0 {
                    room.reconnect_player(&token, timeout + 2).unwrap();
                }
                assert!(room.tick(timeout + ordinary));
                let due = timeout + ordinary + 1000 * next.clamp(3, 15);
                assert_eq!(room.next_hand_at, Some(due));
                assert!(!room.tick(due - 1));
                assert!(room.tick(due));
                assert_eq!(room.hand_number, 2);
            }
        }
    }
}

#[test]
fn reconnect_and_timeout_in_either_order_produce_the_same_snapshot() {
    for mode in MODES {
        let (ordinary, _) = windows(mode);
        for seconds in [0, 30] {
            for free_check in [false, true] {
                let (mut original, ids) = table(mode, &[2000; 2], seconds, 5);
                let mut opened = 0;
                if free_check {
                    opened = present(
                        &mut original,
                        &ids,
                        1,
                        action(PlayerActionType::Call, None),
                        PresentationCue::Call,
                        ordinary,
                    );
                    assert!(original.tick(opened));
                }
                let seat = original.acting_seat.unwrap();
                let id = &ids[seat];
                let token = original.get_player(id).unwrap().reconnect_token.clone();
                assert!(original.disconnect_at(id, opened + 100));
                let due = opened + if seconds == 0 { 30100 } else { 30000 };
                assert_eq!(original.turn_deadline, Some(due));
                for at in [due - 1, due, due + 1, due + 150] {
                    let mut timer_first = original.clone();
                    let mut reconnect_first = original.clone();
                    assert_eq!(timer_first.tick(at), at >= due);
                    timer_first.reconnect_player(&token, at).unwrap();
                    let player = reconnect_first.reconnect_player(&token, at).unwrap();
                    assert!(player.connected);
                    // The reconnect ACK uses this snapshot, before the next timer poll.
                    let snap = reconnect_first.get_snapshot_for(id);
                    assert!(
                        snap == timer_first.get_snapshot_for(id),
                        "{mode:?} seconds={seconds} free_check={free_check} at={at} due={due}"
                    );
                    assert_eq!(snap.turn_id, original.turn_id);
                    assert!(!reconnect_first.tick(at));
                    if at < due {
                        assert_eq!(snap.acting_seat, Some(seat));
                        assert_eq!(snap.turn_deadline, (seconds != 0).then_some(due));
                        assert_eq!(reconnect_first.tick(due), seconds != 0);
                        continue;
                    }
                    let expected = if free_check {
                        LastActionType::Check
                    } else {
                        LastActionType::Fold
                    };
                    assert_eq!(player.last_action.unwrap().action_type, expected);
                    assert_eq!(snap.presenting_seat, Some(seat));
                    assert_eq!((snap.acting_seat, snap.turn_deadline), (None, None));
                    assert_eq!(reconnect_first.next_wakeup_ms(), Some(at + ordinary));
                    reconnect_first.reconnect_player(&token, at + 1).unwrap();
                    assert!(!reconnect_first.tick(at + ordinary - 1));
                    assert!(reconnect_first.get_snapshot_for(id) == snap);
                    assert!(reconnect_first.tick(at + ordinary));
                    assert!(!reconnect_first.tick(at + ordinary + 1));
                    assert_eq!(
                        reconnect_first.street,
                        if free_check {
                            Street::Flop
                        } else {
                            Street::Showdown
                        }
                    );
                }
            }
        }
    }
}

#[test]
fn twelve_actions_and_cues() {
    for late in [0, 1, 150] {
        twelve_action_timeline(late);
    }
}

fn twelve_action_timeline(late: u64) {
    use PlayerActionType::*;
    use PresentationCue as Cue;
    for mode in MODES {
        let (ordinary, big) = windows(mode);
        let (mut room, ids) = table(mode, &[2000; 2], 30, 5);
        let mut now = 0;
        let mut windows_ms = 0;
        for (i, (kind, to, cue)) in [
            (Raise, Some(300), Cue::Raise),
            (Raise, Some(580), Cue::Reraise),
            (Call, None, Cue::Call),
            (Raise, Some(40), Cue::Bet),
            (Raise, Some(80), Cue::Raise),
            (Raise, Some(120), Cue::Reraise),
            (Call, None, Cue::Call),
            (Check, None, Cue::Check),
            (Check, None, Cue::Check),
            (Check, None, Cue::Check),
            (Raise, Some(20), Cue::Bet),
            (Fold, None, Cue::Fold),
        ]
        .into_iter()
        .enumerate()
        {
            let duration = if i < 2 { big } else { ordinary };
            assert_eq!(room.turn_deadline, Some(now + 30_000));
            now = present(&mut room, &ids, now + 500, action(kind, to), cue, duration);
            windows_ms += duration;
            now += late;
            assert!(room.tick(now));
            assert!(!room.tick(now + 1));
        }
        assert_eq!(room.street, Street::Showdown);
        assert_eq!(windows_ms, 10 * ordinary + 2 * big);
        assert_eq!(now, windows_ms + 6000 + 12 * late);
        if late == 0 {
            println!(
                "{mode:?} windows={windows_ms}ms synthetic_decisions=6000ms hand_to_showdown={now}ms"
            );
        }
    }
}

#[test]
fn bot_wait_is_independent_of_the_preceding_window() {
    for first in [true, false] {
        for seed in 0..64 {
            let mut delays = Vec::new();
            for mode in MODES {
                let mut room = PokerRoom::new(
                    "654321".into(),
                    RoomConfig {
                        pace_mode: mode,
                        ..Default::default()
                    },
                    Default::default(),
                )
                .with_seed(seed);
                let host = human(&mut room, 0, 2000);
                if first {
                    human(&mut room, 1, 2000);
                    human(&mut room, 2, 2000);
                }
                let bot = room
                    .add_bot(&host, Some(if first { 3 } else { 1 }), None, None, 0)
                    .unwrap();
                assert!(room.start_game(&host, 0).ok);
                let opened = if first {
                    0
                } else {
                    let due = present(
                        &mut room,
                        std::slice::from_ref(&host),
                        0,
                        action(PlayerActionType::Raise, Some(500)),
                        PresentationCue::Raise,
                        windows(mode).1,
                    );
                    assert!(room.tick(due));
                    due
                };
                assert_eq!(room.acting_seat, room.get_player(&bot).unwrap().seat_index);
                let delay = room.next_wakeup_ms().unwrap() - opened;
                assert!(delay >= if first { 2200 } else { 350 });
                assert!(!room.tick(opened + delay - 1));
                assert!(room.tick(opened + delay));
                assert_eq!(
                    room.get_snapshot_for("").presenting_seat,
                    room.get_player(&bot).unwrap().seat_index
                );
                assert!(!room.tick(opened + delay));
                delays.push(delay);
            }
            assert_eq!(delays[0], delays[1]);
        }
    }
}
