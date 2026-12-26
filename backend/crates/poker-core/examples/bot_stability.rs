//! Exercise real room ticks without network, saved sessions or a ledger database.
//! Only aggregate public actions and conservation checks leave the process.
use poker_core::*;
use rand::SeedableRng;
use rand_chacha::ChaCha20Rng;
use serde_json::json;

const SEED: u64 = 590741;

fn play(mode: PaceMode) -> serde_json::Value {
    let config = RoomConfig {
        pace_mode: mode,
        max_players: 8,
        ..Default::default()
    };
    let mut room = PokerRoom::new("LOCAL".to_owned(), config, Default::default()).with_seed(SEED);
    room.practice = true;
    let mut rng = ChaCha20Rng::seed_from_u64(232781);
    let mut host = String::new();
    for seat in 0usize..8 {
        let role = seat.saturating_sub(1);
        let style = if seat == 0 {
            None
        } else {
            Some(create_character_style(BotLevel::Normal, role as u8, &mut rng).unwrap())
        };
        let player = room.add_player(
            AddPlayerParams {
                name: format!("P{seat}"),
                avatar_id: Default::default(),
                character_id: Some(role as i64),
                seat_index: Some(seat),
                buy_in_amount: None,
                is_host: seat == 0,
                bot: style,
            },
            0,
        );
        if seat == 0 {
            host = player.id;
        }
    }
    let mut now = 0;
    assert!(room.start_game(&host, now).ok);
    let mut counts = [[0u64; 5]; 7];
    let mut peak_tilt = [0.0f64; 7];
    let mut hands = 0;
    let mut turns = 0;
    let mut trace = vec![];
    loop {
        let snap = room.get_snapshot_for(&host);
        let mut delta = 0;
        for seat in snap.seats.iter().flatten() {
            assert!(seat.chips >= 0 && seat.pending_rebuy >= 0);
            delta += seat.chips + seat.pending_rebuy - seat.total_buy_in;
            if seat.is_bot {
                let style = room.get_player(&seat.id).unwrap().bot.as_ref().unwrap();
                assert!((0.0..=1.0).contains(&style.mood.tilt));
                let at = usize::from(seat.character_id);
                peak_tilt[at] = peak_tilt[at].max(style.mood.tilt);
            }
        }
        if snap.street == Street::Showdown {
            hands += 1;
            assert_eq!(hands, snap.hand_number);
            assert_eq!(delta, 0, "practice chips must balance on every settlement");
            if hands == 50 {
                break;
            }
            if snap.seats[0].as_ref().unwrap().chips < 100 {
                assert!(room.buy_chips(&host, 2000, now).ok);
            }
        }
        if let Some(idx) = snap.presenting_seat {
            let seat = snap.seats[idx].as_ref().unwrap();
            let action = seat.last_action.as_ref().unwrap();
            let cue = action.action_type;
            if seat.is_bot {
                use LastActionType::*;
                let column = match cue {
                    Fold => 0,
                    Check => 1,
                    Call => 2,
                    Raise => 3,
                    Allin => 4,
                    _ => panic!("blind in presentation"),
                };
                counts[seat.character_id as usize][column] += 1;
            }
            trace.push((snap.hand_number, idx, cue, action.amount, snap.total_pot));
            turns += 1;
        }
        if snap.acting_seat == Some(0) {
            let me = snap.seats[0].as_ref().unwrap();
            let action_type = if snap.current_highest_bet > me.bet_this_street {
                PlayerActionType::Call
            } else {
                PlayerActionType::Check
            };
            assert!(
                room.handle_action(
                    &host,
                    PlayerActionPayload {
                        action_type,
                        raise_to: None
                    },
                    now
                )
                .ok
            );
        } else {
            now = room.next_wakeup_ms().expect("stalled table");
            assert!(room.tick(now));
        }
        assert!(turns < 10000);
    }
    json!({"hands":hands,"turns":turns,"counts":counts,"peakTilt":peak_tilt,"trace":trace})
}

fn main() {
    let mut normal = play(PaceMode::Normal);
    let fast = play(PaceMode::Fast);
    assert_eq!(
        normal, fast,
        "same decisions, amounts, pots and mood with the two pace settings"
    );
    normal.as_object_mut().unwrap().remove("trace");
    let mut decay = vec![];
    for role in 0..7 {
        let mut rng = ChaCha20Rng::seed_from_u64(57754);
        let mut style = create_character_style(BotLevel::Normal, role, &mut rng).unwrap();
        mark_bot_hand_start(&mut style, 2000);
        update_bot_mood(&mut style, 800, 20, &mut rng);
        let mut series = vec![style.mood.tilt];
        for i in 1..=50 {
            let previous = style.mood.tilt;
            mark_bot_hand_start(&mut style, 800);
            update_bot_mood(&mut style, 800, 20, &mut rng);
            assert!(style.mood.tilt < previous);
            if matches!(i, 1 | 5 | 10 | 50) {
                series.push(style.mood.tilt);
            }
        }
        decay.push(series);
    }
    normal["decay"] = json!(decay);
    println!("{normal}");
}
