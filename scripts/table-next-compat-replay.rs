//! Copied into each temporary poker-core tests directory by table-next-compat.py.
//! The actual WS service always uses its normal shuffle.
use poker_core::*;
use serde_json::{json, Value};

const HERO: usize = 3;

fn join(room: &mut PokerRoom, index: usize, now: u64) -> InternalPlayer {
    room.add_player(
        AddPlayerParams {
            name: format!("P{index}"),
            seat_index: Some(index),
            is_host: index == 0,
            avatar_id: Default::default(),
            character_id: Some(0),
            buy_in_amount: None,
            bot: None,
        },
        now,
    )
}

fn replay(count: usize) -> Value {
    let cfg = RoomConfig {
        max_players: count,
        initial_chips: 1000,
        next_hand_seconds: 15,
        ..Default::default()
    };
    let mut room =
        PokerRoom::new("123456".to_owned(), cfg, PokerRoomOptions::default()).with_seed(51112634);
    let mut now = 100_000;
    let mut seats: Vec<_> = (0..count).map(|i| join(&mut room, i, now)).collect();
    assert!(room.leave_room(&seats[HERO].id, now + 10).ok);
    assert!(room
        .reconnect_player(&seats[HERO].reconnect_token, now + 20)
        .is_none());
    seats[HERO] = join(&mut room, HERO, now + 30);
    now += 100;
    let hero = &seats[HERO];
    assert_eq!(hero.seat_index, Some(HERO));
    assert!(room.start_game(&seats[0].id, now).ok);
    let before = room.get_snapshot_for(&hero.id);
    assert_eq!(before.acting_seat, Some(HERO));
    assert_eq!(before.turn_deadline, Some(now + 30_000));
    assert!(room.disconnect_at(&hero.id, now + 450));
    now += 1_500;
    assert_eq!(
        room.reconnect_player(&hero.reconnect_token, now)
            .unwrap()
            .id,
        hero.id
    );
    assert_eq!(room.get_snapshot_for(&hero.id), before);
    let cards: Vec<_> = seats
        .iter()
        .map(|p| {
            let snap = room.get_snapshot_for(&p.id);
            for seat in snap.seats.iter().flatten() {
                assert_eq!(seat.cards.is_some(), seat.id == p.id);
            }
            let cards = room.get_player(&p.id).unwrap().cards.clone();
            assert_eq!(cards.len(), 2);
            cards
        })
        .collect();
    let mut turns = vec![];
    for step in 0..(count - 1) {
        let index = (HERO + step) % count;
        let snap = room.get_snapshot_for(&hero.id);
        assert_eq!(snap.acting_seat, Some(index));
        assert_eq!(snap.turn_duration_ms, Some(30_000));
        turns.push((index, snap.turn_id, snap.turn_deadline));
        now += 1_100;
        assert!(
            room.handle_action(
                &seats[index].id,
                PlayerActionPayload {
                    action_type: PlayerActionType::Fold,
                    raise_to: None,
                },
                now
            )
            .ok
        );
        let shown = room.get_snapshot_for(&hero.id);
        assert_eq!(shown.presenting_seat, Some(index));
        assert_eq!(shown.presentation_duration_ms, Some(2_000));
        now += 2_000;
        assert!(!room.tick(now - 1));
        assert!(room.tick(now));
    }
    assert_eq!(room.street, Street::Showdown);
    let chips: Vec<_> = seats
        .iter()
        .map(|p| room.get_player(&p.id).unwrap().chips)
        .collect();
    assert_eq!(chips[1], 990);
    assert_eq!(chips[2], 1_010);
    assert_eq!(chips.iter().sum::<i64>(), count as i64 * 1_000);
    for p in &seats {
        assert!(room.leave_room(&p.id, now + 50).ok);
    }
    assert_eq!(room.get_human_count(), 0);
    json!({"seats": count, "cards": cards, "turns": turns, "chips": chips})
}

#[test]
fn seeded_exit_reentry() {
    let records = [6, 9].map(|count| {
        let first = replay(count);
        assert_eq!(first, replay(count));
        println!("seed=51112634 seats={count} exit/reentry, reconnect, folds and settlement x2");
        first
    });
    std::fs::write(
        std::env::var_os("COMPAT_REPLAY").unwrap(),
        serde_json::to_vec(&records).unwrap(),
    )
    .unwrap();
}
