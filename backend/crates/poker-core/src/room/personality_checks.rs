use super::*;
use serde_json::json;

fn game(seed: u64, mode: PaceMode, style: &str) -> PokerRoom {
    let mut room = PokerRoom::new(
        "654321".into(),
        RoomConfig {
            pace_mode: mode,
            max_players: 9,
            ..Default::default()
        },
        Default::default(),
    )
    .with_seed(seed);
    let host = room.add_player(
        AddPlayerParams {
            name: "P0".into(),
            avatar_id: Default::default(),
            character_id: Some(3),
            seat_index: Some(0),
            buy_in_amount: None,
            is_host: true,
            bot: None,
        },
        0,
    );
    for seat in 1..=8 {
        room.add_bot(&host.id, Some(seat), None, Some(&json!(style)), 0)
            .unwrap();
    }
    assert!(room.start_game(&host.id, 0).ok);
    room
}

#[test]
fn unchanged_deal_whenever_the_bot_style_or_decision_stream_changes() {
    for seed in 0..10 {
        let mut a = game(seed, PaceMode::Normal, "random");
        let mut b = game(seed, PaceMode::Fast, "character");
        for hand in 1..=3 {
            assert_eq!(a.hand_number, hand);
            assert_eq!(b.hand_number, hand);
            assert_eq!(a.deck, b.deck);
            for (x, y) in a.seats.iter().zip(&b.seats) {
                assert_eq!(
                    a.get_player(x.as_ref().unwrap()).unwrap().cards,
                    b.get_player(y.as_ref().unwrap()).unwrap().cards
                );
            }
            // Replay identical folds without executing bot decisions.
            while let Some(seat) = a.acting_seat {
                assert_eq!(b.acting_seat, Some(seat));
                for room in [&mut a, &mut b] {
                    let id = room.seats[seat].clone().unwrap();
                    let now = room.turn_deadline.unwrap() - 30_000;
                    assert!(
                        room.handle_action(
                            &id,
                            PlayerActionPayload {
                                action_type: PlayerActionType::Fold,
                                raise_to: None
                            },
                            now
                        )
                        .ok
                    );
                    assert!(room.tick(room.next_wakeup_ms().unwrap()));
                }
            }
            assert_eq!(a.street, Street::Showdown);
            let _: u64 = b.bot_rng.gen();
            for room in [&mut a, &mut b] {
                assert!(room.tick(room.next_wakeup_ms().unwrap()));
            }
        }
    }
}

#[test]
fn hidden_cards_and_pace_do_not_change_real_decisions_or_raw_legality() {
    let mut room = game(1128, PaceMode::Fast, "character");
    let mut actions = [0; 5];
    let mut examined = 0;
    let mut now = 0;
    let mut settled = 0;
    let mut roles = HashSet::new();
    for _ in 0..20_000 {
        let players: Vec<_> = room.players_by_id.values().collect();
        let held: i64 = players
            .iter()
            .map(|p| {
                assert!(p.chips >= 0 && p.pending_rebuy >= 0);
                p.chips
                    + p.pending_rebuy
                    + if room.street == Street::Showdown {
                        0
                    } else {
                        p.total_bet_this_hand
                    }
            })
            .sum();
        assert_eq!(held, players.iter().map(|p| p.total_buy_in).sum::<i64>());
        if room.street == Street::Showdown {
            settled += 1;
            if settled == 50 {
                break;
            }
            if room.get_player(&room.host_id).unwrap().chips == 0 {
                assert!(room.buy_chips(&room.host_id.clone(), 2000, now).ok);
            }
        }
        if let Some(seat) = room.acting_seat {
            let actor = room.seats[seat].clone().unwrap();
            let player = room.get_player(&actor).unwrap();
            let payload = if player.bot.is_some() {
                roles.insert(player.character_id);
                let mut other = room.clone();
                other.config.pace_mode = PaceMode::Normal;
                // Permute all hidden cards, including folds and future streets.
                for (id, p) in &mut other.players_by_id {
                    if id != &actor && !p.has_shown_cards {
                        for card in &mut p.cards {
                            std::mem::swap(card, other.deck.last_mut().unwrap());
                            other.deck.rotate_right(1);
                        }
                    }
                }
                other.deck.reverse();
                let (decision, price) = room.bot_decision(&actor).unwrap();
                assert_eq!(other.bot_decision(&actor), Some((decision.clone(), price)));
                examined += 1;
                actions[decision.action_type as usize] += 1;
                decision
            } else {
                let call = room.current_highest_bet > player.bet_this_street;
                PlayerActionPayload {
                    action_type: if call {
                        PlayerActionType::Call
                    } else {
                        PlayerActionType::Check
                    },
                    raise_to: None,
                }
            };
            // Apply the original proposal, never the run_bot_turn fallback.
            let accepted = room.handle_action(&actor, payload, now);
            assert!(accepted.ok, "raw action rejected: {:?}", accepted.error);
        } else {
            now = room.next_wakeup_ms().expect("table stalled");
            assert!(room.tick(now));
        }
    }
    assert_eq!(settled, 50);
    assert!(roles.len() >= 6 && examined > 300);
    println!("9 seats, {settled} hands, {examined} hidden-card counterfactuals, fold/check/call/raise/allin = {actions:?}; illegal=0, negative=0, ledger_delta=0");
}
