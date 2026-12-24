use std::collections::HashSet;

use poker_core::*;
use rand::SeedableRng;
use rand_chacha::ChaCha20Rng;

fn cards(s: &str) -> Vec<Card> {
    s.split_whitespace()
        .map(|tok| parse_card(tok).unwrap())
        .collect()
}

fn base_config() -> RoomConfig {
    RoomConfig {
        max_players: 6,
        initial_chips: 1000,
        small_blind: 10,
        big_blind: 20,
        ante: 0,
        turn_seconds: 0,
        ..RoomConfig::default()
    }
}

#[test]
fn evaluator_royal_vs_straight_flush() {
    let royal = evaluate_best_hand(&cards("As Ks Qs Js Ts 2d 3c")).unwrap();
    let sf = evaluate_best_hand(&cards("9h 8h 7h 6h 5h As Kc")).unwrap();
    assert_eq!(royal.category, HandCategory::RoyalFlush);
    assert_eq!(royal.detail_name, "皇家同花顺");
    assert_eq!(sf.category, HandCategory::StraightFlush);
    assert!(royal.score > sf.score);
}

#[test]
fn evaluator_wheel_straight_and_order() {
    let wheel = evaluate_best_hand(&cards("As 2d 3c 4h 5s Kd Qc")).unwrap();
    let six_high = evaluate_best_hand(&cards("2s 3d 4c 5h 6s As Kc")).unwrap();
    assert_eq!(wheel.category, HandCategory::Straight);
    assert!(wheel.detail_name.contains("5高"));
    assert!(six_high.score > wheel.score);

    let ordered = [
        evaluate_best_hand(&cards("As Ad Ac Ah Ks 2d 3c")).unwrap(),
        evaluate_best_hand(&cards("Ks Kd Kc Qh Qs 2d 3c")).unwrap(),
        evaluate_best_hand(&cards("As Qs 9s 5s 2s Kd Qc")).unwrap(),
        evaluate_best_hand(&cards("Ts Jd Qc Kh As 2d 3c")).unwrap(),
        evaluate_best_hand(&cards("Qs Qd Qc 9s 4h 2d 3c")).unwrap(),
        evaluate_best_hand(&cards("Ks Kd 7c 7s Ah 2d 3c")).unwrap(),
        evaluate_best_hand(&cards("As Ad Ks 9c 4h 2d 3c")).unwrap(),
        evaluate_best_hand(&cards("As Qd Jc 9s 5h 2d 3c")).unwrap(),
    ];
    for w in ordered.windows(2) {
        assert!(w[0].score > w[1].score);
    }
}

#[test]
fn evaluator_kickers_chop_and_seven_card_two_pair() {
    let pair_ak = evaluate_best_hand(&cards("As Kd 9c 4h 2s Ac 7d")).unwrap();
    let pair_aq = evaluate_best_hand(&cards("As Qd 9c 4h 2s Ac 7d")).unwrap();
    assert!(pair_ak.score > pair_aq.score);

    let chop1 = evaluate_best_hand(&cards("2c 3d As Ks Qs Js Ts")).unwrap();
    let chop2 = evaluate_best_hand(&cards("4h 5c As Ks Qs Js Ts")).unwrap();
    assert_eq!(chop1.score, chop2.score);

    let aa_on_board = evaluate_best_hand(&cards("As Ad Kh Kd Qs Qc 2d")).unwrap();
    assert_eq!(aa_on_board.category, HandCategory::TwoPair);
    assert_eq!(aa_on_board.tiebreakers, vec![14, 13, 12]);
}

#[test]
fn side_pots_multi_way_allin() {
    let pots = calculate_pots(&[
        PlayerContribution {
            player_id: "p1".into(),
            total_bet: 100,
            folded: false,
        },
        PlayerContribution {
            player_id: "p2".into(),
            total_bet: 300,
            folded: false,
        },
        PlayerContribution {
            player_id: "p3".into(),
            total_bet: 600,
            folded: false,
        },
        PlayerContribution {
            player_id: "p4".into(),
            total_bet: 600,
            folded: false,
        },
        PlayerContribution {
            player_id: "p5".into(),
            total_bet: 150,
            folded: true,
        },
    ]);
    assert_eq!(pots.len(), 3);
    assert_eq!(pots[0].label, "主池");
    assert_eq!(pots[0].amount, 500);
    assert_eq!(pots[0].eligible_player_ids, vec!["p1", "p2", "p3", "p4"]);
    assert_eq!(pots[1].label, "边池 1");
    assert_eq!(pots[1].amount, 650);
    assert_eq!(pots[1].eligible_player_ids, vec!["p2", "p3", "p4"]);
    assert_eq!(pots[2].label, "边池 2");
    assert_eq!(pots[2].amount, 600);
    assert_eq!(pots[2].eligible_player_ids, vec!["p3", "p4"]);
}

#[test]
fn fast_scorer_matches_evaluator_exactly() {
    let mut rng = ChaCha20Rng::seed_from_u64(42);
    let deck = create_deck();
    for i in 0..4000usize {
        let shuffled = shuffle_deck(&deck, |max| {
            use rand::Rng;
            rng.gen_range(0..max)
        });
        let hand = &shuffled[0..(5 + (i % 3))];
        assert_eq!(score_hand(hand), evaluate_best_hand(hand).unwrap().score);
    }

    for sample in [
        "Ah 2c 3d 4s 5h Kc Kd",
        "Ah 2h 3h 4h 5h Kc Kd",
        "Ah Kh Qh Jh Th 9h 2c",
        "9h 9c 9d 4s 4h 4c 2c",
        "9h 9c 4d 4s 2h 2c Ac",
        "9h 9c 9d 9s Kh Kc Kd",
    ] {
        let h = cards(sample);
        assert_eq!(score_hand(&h), evaluate_best_hand(&h).unwrap().score);
    }
}

#[test]
fn bot_equity_and_style_differences() {
    let mut rng = ChaCha20Rng::seed_from_u64(777);
    let aces = estimate_equity(&cards("As Ah"), &[], 1, &mut rng, 2400);
    let junk = estimate_equity(&cards("7c 2d"), &[], 1, &mut rng, 2400);
    assert!(aces > 0.75);
    assert!(junk < 0.40);
    assert_eq!(
        estimate_equity(&cards("Ah Kh"), &cards("2h 7h 9h Jc 3d"), 3, &mut rng, 2400),
        1.0
    );

    let mut style = create_bot_style(BotLevel::Hard, BotStylePick::Solid, &mut rng);
    style.bluff = 0.0;
    let fold_act = decide_bot_action(
        &BotDecisionInput {
            hole_cards: &cards("7h 2c"),
            board: &cards("Ac Kd Qs"),
            street: Street::Flop,
            opponents: 1,
            pot: 300,
            to_call: 200,
            chips: 900,
            bet_this_street: 0,
            current_highest_bet: 200,
            min_raise_to: 400,
            big_blind: 20,
            small_blind: 10,
            style: &style,
            in_position: false,
        },
        &mut rng,
    );
    assert_eq!(fold_act.action_type, PlayerActionType::Fold);

    for _ in 0..20 {
        let free = decide_bot_action(
            &BotDecisionInput {
                hole_cards: &cards("7h 2c"),
                board: &cards("Ac Kd Qs"),
                street: Street::Flop,
                opponents: 1,
                pot: 100,
                to_call: 0,
                chips: 900,
                bet_this_street: 0,
                current_highest_bet: 0,
                min_raise_to: 20,
                big_blind: 20,
                small_blind: 10,
                style: &style,
                in_position: false,
            },
            &mut rng,
        );
        assert_ne!(free.action_type, PlayerActionType::Fold);
    }

    // Rock vs Station fold rate
    let count_folds = |pick: BotStylePick, rng: &mut ChaCha20Rng| -> usize {
        let mut folds = 0;
        for _ in 0..120 {
            let st = create_bot_style(BotLevel::Normal, pick, rng);
            let act = decide_bot_action(
                &BotDecisionInput {
                    hole_cards: &cards("Qh 8c"),
                    board: &cards("Kd 7s 2c"),
                    street: Street::Flop,
                    opponents: 1,
                    pot: 200,
                    to_call: 100,
                    chips: 2000,
                    bet_this_street: 0,
                    current_highest_bet: 100,
                    min_raise_to: 200,
                    big_blind: 20,
                    small_blind: 10,
                    style: &st,
                    in_position: false,
                },
                rng,
            );
            if act.action_type == PlayerActionType::Fold {
                folds += 1;
            }
        }
        folds
    };
    let rock_folds = count_folds(BotStylePick::Rock, &mut rng);
    let station_folds = count_folds(BotStylePick::Station, &mut rng);
    assert!(station_folds < rock_folds / 3);
}

#[test]
fn bot_mood_tilt_and_cooldown() {
    let mut rng = ChaCha20Rng::seed_from_u64(99);
    let mut bot = create_bot_style(BotLevel::Normal, BotStylePick::Solid, &mut rng);
    bot.tilt_prone = 1.0;
    mark_bot_hand_start(&mut bot, 2000);
    assert_eq!(
        update_bot_mood(&mut bot, 600, 20, &mut rng),
        Some(BotMoodEvent::Tilted)
    );
    assert!(bot.mood.tilt >= 0.45);

    let mut calmed = false;
    for _ in 0..8 {
        mark_bot_hand_start(&mut bot, 600);
        if update_bot_mood(&mut bot, 600, 20, &mut rng) == Some(BotMoodEvent::Calmed) {
            calmed = true;
        }
    }
    assert!(calmed);
    assert!(bot.mood.tilt < 0.2);
}

#[test]
fn room_heads_up_fold_and_privacy() {
    let mut room = PokerRoom::new(
        "123456".into(),
        base_config(),
        PokerRoomOptions {
            pace_actions: false,
            runout_step_ms: 10,
            next_hand_delay_ms: None,
            fixed_bot_think_ms: Some(0),
        },
    )
    .with_seed(1);

    let p1 = room.add_player(
        AddPlayerParams {
            name: "Alice".into(),
            avatar_id: poker_core::AvatarId::Legacy(0),
            character_id: Some(7),
            seat_index: None,
            buy_in_amount: None,
            is_host: true,
            bot: None,
        },
        1000,
    );
    let p2 = room.add_player(
        AddPlayerParams {
            name: "Bob".into(),
            avatar_id: poker_core::AvatarId::Legacy(1),
            character_id: Some(99),
            seat_index: None,
            buy_in_amount: None,
            is_host: false,
            bot: None,
        },
        1000,
    );

    assert!(room.start_game(&p1.id, 1000).ok);
    let snap1 = room.get_snapshot_for(&p1.id);
    assert_eq!(snap1.street, Street::Preflop);
    assert_eq!(snap1.dealer_seat, Some(0));
    assert_eq!(snap1.sb_seat, Some(0));
    assert_eq!(snap1.bb_seat, Some(1));
    assert_eq!(snap1.acting_seat, Some(0));
    assert_eq!(snap1.seats[0].as_ref().unwrap().character_id, 0);
    assert_eq!(snap1.seats[1].as_ref().unwrap().character_id, 0);
    assert_eq!(snap1.seats[0].as_ref().unwrap().cards.as_ref().unwrap().len(), 2);
    assert!(snap1.seats[1].as_ref().unwrap().cards.is_none());

    assert!(
        room.handle_action(
            &p1.id,
            PlayerActionPayload {
                action_type: PlayerActionType::Raise,
                raise_to: Some(60)
            },
            1100
        )
        .ok
    );
    assert!(
        room.handle_action(
            &p2.id,
            PlayerActionPayload {
                action_type: PlayerActionType::Fold,
                raise_to: None
            },
            1200
        )
        .ok
    );

    let end_snap = room.get_snapshot_for(&p1.id);
    assert_eq!(end_snap.street, Street::Showdown);
    assert_eq!(end_snap.seats[0].as_ref().unwrap().chips, 1020);
    assert_eq!(end_snap.seats[1].as_ref().unwrap().chips, 980);
    assert!(end_snap.seats[0].as_ref().unwrap().can_show_cards);
    assert_eq!(end_snap.next_hand_at, Some(6200));
    assert!(!room.tick(6199));
    assert!(room.tick(6200));
    assert_eq!(room.hand_number, 2);
}

#[test]
fn next_hand_interval_is_compatible_and_bounded() {
    let mut legacy = serde_json::to_value(base_config()).unwrap();
    legacy.as_object_mut().unwrap().remove("nextHandSeconds");
    let config: RoomConfig = serde_json::from_value(legacy).unwrap();
    assert_eq!(config.next_hand_seconds, 5);
    for (input, expected) in [(0, 3), (3, 3), (5, 5), (8, 8), (10, 10), (15, 15), (u64::MAX, 15)] {
        let cfg = RoomConfig { next_hand_seconds: input, ..config };
        let room = PokerRoom::new("654321".into(), cfg, PokerRoomOptions::default());
        assert_eq!(room.config.next_hand_seconds, expected);
    }
}

#[test]
fn room_mid_game_join_and_rebuy() {
    let mut room = PokerRoom::new("654321".into(), base_config(), unpaced_options())
        .with_seed(2);
    let p1 = room.add_player(
        AddPlayerParams {
            name: "Host".into(),
            avatar_id: poker_core::AvatarId::Legacy(0),
            character_id: None,
            seat_index: None,
            buy_in_amount: None,
            is_host: true,
            bot: None,
        },
        1000,
    );
    let _p2 = room.add_player(
        AddPlayerParams {
            name: "P2".into(),
            avatar_id: poker_core::AvatarId::Legacy(1),
            character_id: None,
            seat_index: None,
            buy_in_amount: None,
            is_host: false,
            bot: None,
        },
        1000,
    );
    assert!(room.start_game(&p1.id, 1000).ok);

    let p3 = room.add_player(
        AddPlayerParams {
            name: "LateJoiner".into(),
            avatar_id: poker_core::AvatarId::Legacy(2),
            character_id: None,
            seat_index: None,
            buy_in_amount: Some(2500),
            is_host: false,
            bot: None,
        },
        1100,
    );
    assert_eq!(p3.seat_index, Some(2));
    assert_eq!(p3.status, PlayerStatus::WaitingNextHand);
    assert_eq!(p3.chips, 2500);

    assert!(room.buy_chips(&p1.id, 500, 1100).ok);
    assert_eq!(room.get_player(&p1.id).unwrap().pending_rebuy, 500);
    assert_eq!(room.get_player(&p1.id).unwrap().total_buy_in, 1500);

    assert!(room.buy_chips(&p3.id, 300, 1100).ok);
    assert_eq!(room.get_player(&p3.id).unwrap().chips, 2800);

    assert!(
        room.handle_action(
            &p1.id,
            PlayerActionPayload {
                action_type: PlayerActionType::Fold,
                raise_to: None
            },
            1200
        )
        .ok
    );
    assert!(room.start_next_hand(2000));
    let snap = room.get_snapshot_for(&p3.id);
    assert_eq!(snap.seats[2].as_ref().unwrap().status, PlayerStatus::Active);
    assert_eq!(
        snap.seats[2].as_ref().unwrap().cards.as_ref().unwrap().len(),
        2
    );
    let p1_now = room.get_player(&p1.id).unwrap();
    assert_eq!(p1_now.chips + p1_now.total_bet_this_hand, 1490);
}

#[test]
fn room_short_allin_lockout_and_multi_pot_showdown() {
    let cfg = RoomConfig { next_hand_seconds: 8, ..base_config() };
    let mut room = PokerRoom::new("999999".into(), cfg, unpaced_options())
        .with_seed(3);
    let p1 = room.add_player(
        AddPlayerParams {
            name: "P1".into(),
            avatar_id: poker_core::AvatarId::Legacy(0),
            character_id: None,
            seat_index: None,
            buy_in_amount: Some(1000),
            is_host: true,
            bot: None,
        },
        1000,
    );
    let p2 = room.add_player(
        AddPlayerParams {
            name: "P2".into(),
            avatar_id: poker_core::AvatarId::Legacy(1),
            character_id: None,
            seat_index: None,
            buy_in_amount: Some(130),
            is_host: false,
            bot: None,
        },
        1000,
    );
    let p3 = room.add_player(
        AddPlayerParams {
            name: "P3".into(),
            avatar_id: poker_core::AvatarId::Legacy(2),
            character_id: None,
            seat_index: None,
            buy_in_amount: Some(1000),
            is_host: false,
            bot: None,
        },
        1000,
    );

    assert!(room.start_game(&p1.id, 1000).ok);
    assert!(
        room.handle_action(
            &p1.id,
            PlayerActionPayload {
                action_type: PlayerActionType::Raise,
                raise_to: Some(100)
            },
            1000
        )
        .ok
    );
    assert!(
        room.handle_action(
            &p2.id,
            PlayerActionPayload {
                action_type: PlayerActionType::Allin,
                raise_to: None
            },
            1000
        )
        .ok
    );
    assert!(
        room.handle_action(
            &p3.id,
            PlayerActionPayload {
                action_type: PlayerActionType::Call,
                raise_to: None
            },
            1000
        )
        .ok
    );

    let snap_p1 = room.get_snapshot_for(&p1.id);
    assert_eq!(snap_p1.acting_seat, Some(0));
    assert_eq!(snap_p1.min_raise_to, 130);
    assert!(
        !room
            .handle_action(
                &p1.id,
                PlayerActionPayload {
                    action_type: PlayerActionType::Raise,
                    raise_to: Some(300)
                },
                1000
            )
            .ok
    );
    assert!(
        room.handle_action(
            &p1.id,
            PlayerActionPayload {
                action_type: PlayerActionType::Call,
                raise_to: None
            },
            1000
        )
        .ok
    );
    assert_eq!(room.street, Street::Flop);

    assert!(
        room.handle_action(
            &p3.id,
            PlayerActionPayload {
                action_type: PlayerActionType::Raise,
                raise_to: Some(200)
            },
            1000
        )
        .ok
    );
    assert!(
        room.handle_action(
            &p1.id,
            PlayerActionPayload {
                action_type: PlayerActionType::Call,
                raise_to: None
            },
            1000
        )
        .ok
    );
    assert_eq!(room.street, Street::Turn);
    assert!(
        room.handle_action(
            &p3.id,
            PlayerActionPayload {
                action_type: PlayerActionType::Check,
                raise_to: None
            },
            1000
        )
        .ok
    );
    assert!(
        room.handle_action(
            &p1.id,
            PlayerActionPayload {
                action_type: PlayerActionType::Check,
                raise_to: None
            },
            1000
        )
        .ok
    );
    assert_eq!(room.street, Street::River);
    assert!(
        room.handle_action(
            &p3.id,
            PlayerActionPayload {
                action_type: PlayerActionType::Check,
                raise_to: None
            },
            1000
        )
        .ok
    );
    assert!(
        room.handle_action(
            &p1.id,
            PlayerActionPayload {
                action_type: PlayerActionType::Check,
                raise_to: None
            },
            1000
        )
        .ok
    );
    assert_eq!(room.street, Street::Showdown);
    assert_eq!(room.showdown_results.as_ref().unwrap().len(), 2);
    assert_eq!(room.next_hand_at, Some(9000));
    let sum = room.get_player(&p1.id).unwrap().chips
        + room.get_player(&p2.id).unwrap().chips
        + room.get_player(&p3.id).unwrap().chips;
    assert_eq!(sum, 2130);
}

#[test]
fn room_plays_50_hands_against_4_bots_with_strict_chip_conservation() {
    let mut room = PokerRoom::new(
        "222222".into(),
        base_config(),
        PokerRoomOptions {
            pace_actions: true,
            runout_step_ms: 10,
            next_hand_delay_ms: Some(20),
            fixed_bot_think_ms: Some(5),
        },
    )
    .with_seed(2026);

    let host = room.add_player(
        AddPlayerParams {
            name: "Host".into(),
            avatar_id: poker_core::AvatarId::Legacy(0),
            character_id: Some(0),
            seat_index: None,
            buy_in_amount: None,
            is_host: true,
            bot: None,
        },
        0,
    );
    for _ in 0..4 {
        assert!(room.add_bot(&host.id, None, None, None, 0).is_ok());
    }
    let roles: HashSet<_> = room.get_snapshot_for(&host.id).seats.into_iter()
        .flatten().map(|seat| seat.character_id).collect();
    assert_eq!(roles.len(), 5);
    assert!(roles.contains(&0));
    assert!(roles.iter().all(|&id| id < poker_core::CHARACTER_COUNT));
    assert!(room.start_game(&host.id, 0).ok);

    let mut now = 0u64;
    let mut steps = 0;
    while room.hand_number < 50 && steps < 20_000 {
        steps += 1;
        let snap = room.get_snapshot_for(&host.id);
        if snap.acting_seat == snap.my_seat_index && snap.acting_seat.is_some() {
            let me = snap.seats[snap.my_seat_index.unwrap()].as_ref().unwrap();
            let to_call = snap.current_highest_bet - me.bet_this_street;
            let res = room.handle_action(
                &host.id,
                PlayerActionPayload {
                    action_type: if to_call > 0 {
                        PlayerActionType::Call
                    } else {
                        PlayerActionType::Check
                    },
                    raise_to: None,
                },
                now,
            );
            assert!(res.ok, "host action failed: {:?}", res.error);
        } else if let Some(wake) = room.next_wakeup_ms() {
            now = wake.max(now + 1);
            room.tick(now);
        } else {
            // Host might be busted; rebuy and resume!
            let me = room.get_player(&host.id).unwrap();
            if me.chips == 0 {
                assert!(room.buy_chips(&host.id, 1000, now).ok);
                assert!(room.start_game(&host.id, now).ok);
            } else {
                break;
            }
        }

        let s = room.get_snapshot_for(&host.id);
        let seated: Vec<&SeatPlayerView> = s.seats.iter().flatten().collect();
        let bought: i64 = seated.iter().map(|p| p.total_buy_in).sum();
        let in_play: i64 = seated
            .iter()
            .map(|p| {
                p.chips
                    + p.pending_rebuy
                    + if s.street == Street::Showdown {
                        0
                    } else {
                        p.total_bet_this_hand
                    }
            })
            .sum();
        assert_eq!(in_play, bought, "chip conservation broken at hand {}", s.hand_number);
    }

    assert!(room.hand_number >= 50, "only reached hand {}", room.hand_number);
}

#[test]
fn room_turn_timeout_and_host_migration() {
    let mut cfg = base_config();
    cfg.turn_seconds = 10;
    let mut room = PokerRoom::new("333333".into(), cfg, unpaced_options()).with_seed(9);
    let p1 = room.add_player(
        AddPlayerParams {
            name: "Host".into(),
            avatar_id: poker_core::AvatarId::Legacy(0),
            character_id: None,
            seat_index: None,
            buy_in_amount: None,
            is_host: true,
            bot: None,
        },
        1000,
    );
    let p2 = room.add_player(
        AddPlayerParams {
            name: "Guest".into(),
            avatar_id: poker_core::AvatarId::Legacy(1),
            character_id: None,
            seat_index: None,
            buy_in_amount: None,
            is_host: false,
            bot: None,
        },
        1000,
    );
    assert!(room.start_game(&p1.id, 1000).ok);
    // p1 is SB/Dealer facing 10 to call; let timer expire at 11_000
    assert_eq!(room.next_wakeup_ms(), Some(11_000));
    assert!(room.tick(11_000));
    // Auto-folded -> showdown, p2 wins
    assert_eq!(room.street, Street::Showdown);
    assert_eq!(room.get_player(&p2.id).unwrap().chips, 1010);

    // Host leaves -> Guest becomes host
    let bot_id = room.add_bot(&p1.id, None, None, None, 11_100).unwrap();
    let names: HashSet<String> = room
        .get_snapshot_for(&p1.id)
        .seats
        .into_iter()
        .flatten()
        .map(|s| s.id)
        .collect();
    assert!(names.contains(&bot_id));
    assert!(room.leave_room(&p1.id, 11_200).ok);
    assert_eq!(room.host_id, p2.id);
}

#[test]
fn disconnected_player_skips_new_hands_and_blinds_until_reconnected() {
    let mut room = PokerRoom::new("654321".into(), base_config(), PokerRoomOptions::default());
    let players: Vec<_> = (0..3)
        .map(|i| room.add_player(AddPlayerParams {
            name: format!("P{i}"),
            avatar_id: poker_core::AvatarId::Legacy(0),
            character_id: None,
            seat_index: Some(i),
            buy_in_amount: None,
            is_host: i == 0,
            bot: None,
        }, 0))
        .collect();
    let away = &players[1];
    room.set_player_disconnected(&away.id);
    assert!(room.start_game(&players[0].id, 1000).ok);
    let unchanged = room.get_player(&away.id).unwrap();
    assert!(unchanged.cards.is_empty());
    assert_eq!(unchanged.chips, 1000);
    room.reconnect_player(&away.reconnect_token, 1100).unwrap();
    assert!(room.get_player(&away.id).unwrap().cards.is_empty());
    assert!(room.start_next_hand(2000));
    assert_eq!(room.get_player(&away.id).unwrap().cards.len(), 2);
}

fn unpaced_options() -> PokerRoomOptions {
    PokerRoomOptions {
        pace_actions: false,
        ..Default::default()
    }
}

#[test]
fn action_presentation_precedes_turn_street_and_settlement() {
    let cfg = RoomConfig {
        turn_seconds: 10,
        next_hand_seconds: 3,
        ..base_config()
    };
    let mut room = PokerRoom::new("654321".into(), cfg, PokerRoomOptions::default());
    let ids: Vec<_> = (0..2)
        .map(|i| {
            room.add_player(
                AddPlayerParams {
                    name: format!("P{i}"),
                    avatar_id: poker_core::AvatarId::Legacy(i),
                    character_id: None,
                    seat_index: None,
                    buy_in_amount: None,
                    is_host: i == 0,
                    bot: None,
                },
                0,
            ).id
        })
        .collect();
    assert!(room.start_game(&ids[0], 0).ok);
    let play = |action_type| PlayerActionPayload { action_type, raise_to: None };
    assert!(room.handle_action(&ids[0], play(PlayerActionType::Call), 500).ok);
    let snap = room.get_snapshot_for(&ids[1]);
    assert_eq!(snap.presenting_seat, Some(0));
    assert_eq!((snap.acting_seat, snap.turn_deadline), (None, None));
    assert!(!room.handle_action(&ids[1], play(PlayerActionType::Check), 600).ok);
    assert_eq!(snap.presentation_duration_ms, Some(2000));
    assert!(!room.tick(2499));
    assert!(room.tick(2500));
    assert_eq!(room.turn_deadline, Some(12500));
    assert_eq!(room.get_snapshot_for(&ids[1]).presentation_duration_ms, None);
    assert!(room.handle_action(&ids[1], play(PlayerActionType::Check), 2600).ok);
    assert!(!room.tick(4599));
    assert_eq!(room.street, Street::Preflop);
    assert!(room.tick(4600));
    assert_eq!(room.street, Street::Flop);
    let raise = |amount| PlayerActionPayload {
        action_type: PlayerActionType::Raise,
        raise_to: Some(amount),
    };
    assert!(room.handle_action(&ids[1], raise(100), 4700).ok);
    assert!(!room.tick(6699));
    assert!(room.tick(6700));
    assert!(room.handle_action(&ids[0], raise(300), 6800).ok);
    assert_eq!(room.get_snapshot_for(&ids[1]).presentation_duration_ms, Some(3000));
    assert!(!room.tick(9799));
    assert!(room.tick(9800));
    assert!(room.handle_action(&ids[1], play(PlayerActionType::Allin), 9900).ok);
    assert!(!room.tick(12899));
    assert!(room.tick(12900));
    assert!(room.handle_action(&ids[0], play(PlayerActionType::Fold), 13000).ok);
    assert!(room.next_hand_at.is_none());
    assert!(!room.tick(14999));
    assert!(room.tick(15000));
    assert_eq!(room.street, Street::Showdown);
    assert_eq!(room.next_hand_at, Some(18000));
    assert!(!room.start_game(&ids[0], 15100).ok);
    assert!(!room.tick(17999));
    assert!(room.tick(18000));
    assert_eq!(room.hand_number, 2);
}

fn network_player(room: &mut PokerRoom, seat: usize, now: u64) -> InternalPlayer {
    room.add_player(
        AddPlayerParams {
            name: format!("P{seat}"),
            avatar_id: poker_core::AvatarId::Legacy(0),
            character_id: None,
            seat_index: Some(seat),
            buy_in_amount: None,
            is_host: seat == 0,
            bot: None,
        },
        now,
    )
}

#[test]
fn untimed_disconnect_has_grace_then_folds_and_replacement_resumes() {
    let mut room = PokerRoom::new("654321".into(), base_config(), unpaced_options());
    let host = network_player(&mut room, 0, 0);
    let guest = network_player(&mut room, 1, 0);
    assert!(room.start_game(&host.id, 100).ok);
    assert_eq!(room.acting_seat, Some(0));
    assert!(room.disconnect_at(&host.id, 200));
    assert_eq!(room.turn_deadline, Some(30200));
    room.reconnect_player(&host.reconnect_token, 1000).unwrap();
    assert_eq!(room.turn_deadline, None);
    assert!(!room.tick(30200));
    assert!(room.disconnect_at(&host.id, 31000));
    assert!(room.tick(61000));
    assert_eq!(room.street, Street::Showdown);
    let due = room.next_hand_at.unwrap();
    assert!(room.tick(due));
    assert_eq!(room.next_hand_at, None);
    let newcomer = network_player(&mut room, 2, due + 10);
    assert!(room.tick(room.next_hand_at.unwrap()));
    assert_eq!(room.hand_number, 2);
    for id in [guest.id, newcomer.id] {
        assert_eq!(room.get_player(&id).unwrap().cards.len(), 2);
    }
    assert!(room.get_player(&host.id).unwrap().cards.is_empty());
}

#[test]
fn disconnect_before_turn_and_timed_reconnect_preserve_deadlines() {
    for seconds in [0, 20] {
        let cfg = RoomConfig {
            turn_seconds: seconds,
            ..base_config()
        };
        let mut room = PokerRoom::new("123456".into(), cfg, unpaced_options());
        let host = network_player(&mut room, 0, 0);
        let guest = network_player(&mut room, 1, 0);
        assert!(room.start_game(&host.id, 0).ok);
        room.disconnect_at(&guest.id, 50);
        assert!(
            room.handle_action(
                &host.id,
                PlayerActionPayload {
                    action_type: PlayerActionType::Call,
                    raise_to: None
                },
                100
            )
            .ok
        );
        assert_eq!(room.acting_seat, Some(1));
        assert_eq!(
            room.turn_deadline,
            Some(if seconds == 0 { 30100 } else { 20100 })
        );
        room.reconnect_player(&guest.reconnect_token, 1000).unwrap();
        assert_eq!(
            room.turn_deadline,
            if seconds == 0 { None } else { Some(20100) }
        );
    }
}

#[test]
fn mixed_table_recovers_across_fifty_hands_with_bots_and_two_humans() {
    let mut room = PokerRoom::new(
        "744123".into(),
        base_config(),
        PokerRoomOptions {
            pace_actions: true,
            runout_step_ms: 10,
            fixed_bot_think_ms: Some(5),
            next_hand_delay_ms: Some(100),
        },
    )
    .with_seed(65432);
    let humans = [
        network_player(&mut room, 0, 0),
        network_player(&mut room, 1, 0),
    ];
    for _ in 0..3 {
        room.add_bot(&humans[0].id, None, None, None, 0).unwrap();
    }
    assert!(room.start_game(&humans[0].id, 0).ok);
    let mut now = 0;
    let mut restored = 0;
    let mut completed = 0;
    for _ in 0..20_000 {
        let s = room.get_snapshot_for(&humans[0].id);
        let mut bought = 0;
        let mut held = 0;
        for player in s.seats.iter().flatten() {
            bought += player.total_buy_in;
            held += player.chips + player.pending_rebuy;
            if s.street != Street::Showdown {
                held += player.total_bet_this_hand;
            }
        }
        assert_eq!(held, bought, "hand {}", s.hand_number);
        if s.street == Street::Showdown {
            completed += 1;
            if completed == 50 {
                break;
            }
            for human in &humans {
                if room.get_player(&human.id).unwrap().chips == 0 {
                    assert!(room.buy_chips(&human.id, 1000, now).ok);
                }
            }
        }
        if let Some(i @ 0..=1) = s.acting_seat {
            let human = &humans[i];
            let before = room.get_player(&human.id).unwrap().clone();
            assert!(room.disconnect_at(&human.id, now));
            now += 500;
            let after = room.reconnect_player(&human.reconnect_token, now).unwrap();
            restored += 1;
            assert_eq!(before.cards, after.cards);
            assert_eq!(before.chips, after.chips);
            assert_eq!(room.turn_id, s.turn_id);
            let action_type = if s.current_highest_bet > before.bet_this_street {
                PlayerActionType::Call
            } else {
                PlayerActionType::Check
            };
            assert!(
                room.handle_action(
                    &human.id,
                    PlayerActionPayload {
                        action_type,
                        raise_to: None
                    },
                    now
                )
                .ok
            );
        } else {
            now = room.next_wakeup_ms().expect("mixed game stalled");
            room.tick(now);
        }
    }
    assert_eq!(completed, 50);
    assert!(restored >= 50);
}

#[test]
fn expired_seat_returns_paused_table_to_waiting() {
    let mut room = PokerRoom::new("654321".into(), base_config(), unpaced_options());
    let host = network_player(&mut room, 0, 0);
    let guest = network_player(&mut room, 1, 0);
    assert!(room.start_game(&host.id, 0).ok);
    room.disconnect_at(&guest.id, 10);
    assert!(
        room.handle_action(
            &host.id,
            PlayerActionPayload {
                action_type: PlayerActionType::Fold,
                raise_to: None
            },
            20
        )
        .ok
    );
    let due = room.next_hand_at.unwrap();
    assert!(room.tick(due));
    assert_eq!(room.next_hand_at, None);
    assert!(!room.start_game(&host.id, due + 1).ok);
    assert_eq!(room.street, Street::Showdown);
    assert!(room.leave_room(&guest.id, due + 600000).ok);
    assert!(room.tick(room.next_hand_at.unwrap()));
    assert_eq!(room.street, Street::Waiting);
}
