//! Offline paired trials. No room, network or wallet interfaces feed the decision harness.
use poker_core::*;
use rand::SeedableRng;
use rand_chacha::ChaCha20Rng;
use std::time::Instant;

const SEEDS: [u64; 5] = [1903, 3121, 4621, 5653, 9001];

fn rng(seed: u64) -> ChaCha20Rng {
    ChaCha20Rng::seed_from_u64(seed)
}
fn cards(ids: &str) -> Vec<Card> {
    ids.split_ascii_whitespace()
        .map(|id| parse_card(id).unwrap())
        .collect()
}

struct Spot {
    class: &'static str,
    hand: Vec<Card>,
    board: Vec<Card>,
    opponents: usize,
    button: bool,
    pot: i64,
    call: i64,
}

fn cases() -> Vec<Spot> {
    let mut spots = vec![];
    let mut push = |class, hand, board, opponents, button, pot, call| {
        let hand = cards(hand);
        let board = cards(board);
        let mut ids = std::collections::HashSet::new();
        assert!(hand.iter().chain(&board).all(|c| ids.insert(c.id.clone())));
        spots.push(Spot {
            class,
            hand,
            board,
            opponents,
            button,
            pot,
            call,
        });
    };
    for hand in [
        "As Ks", "9d 9c", "Qh Ts", "8c 7c", "3h 2s", "Ad 4s", "Kc Jc", "Js Td", "7d 5d", "As Qh",
    ] {
        push("late", hand, "", 2, true, 30, 20);
        push("late", hand, "", 3, true, 50, 20);
        push("early", hand, "", 4, false, 30, 20);
        push("facing", hand, "", 3, false, 90, 60);
    }
    for (hand, board, opponents) in [
        ("Jd Jh", "2c 5d Jc", 2),
        ("Ah Kh", "Qh 5h 2h", 1),
        ("8s 7s", "6h 9c Td", 2),
        ("Qc Qd", "2s 4h 7d", 1),
        ("Ac Kc", "As Kd 3h", 1),
        ("4d 4s", "4c 7h 9d", 2),
        ("9s 9c", "Kh 8d 3s", 2),
        ("Jc 9c", "As 7c 2c", 2),
        ("Th 8d", "Ad 8c 3c", 2),
        ("Qd Td", "Js Tc Ah", 2),
        ("9d 9h", "Qd Ts 2h", 2),
        ("Jd Td", "9h 8s 2c", 2),
        ("Ks Qs", "Jd 6s 2c", 1),
        ("As 8s", "Kd Js 5c", 1),
        ("Ah Qs", "Ks 7d 2d", 1),
        ("7d 6d", "Ks 9h 2d", 1),
        ("4s 3d", "Jd 8h 2h", 2),
        ("8h 7d", "Ad Tc 4c", 2),
        ("6d 2c", "Kh 9d Jh", 1),
        ("As 7s", "Kd Qd 8h", 2),
        ("Jd Jh", "2c 5d Jc 3s", 2),
        ("Ah Kh", "Qh 5h 2h 4d", 1),
        ("8s 7s", "6h 9c Td 2c", 2),
        ("Ac Kc", "As Kd 3h 6d", 1),
    ] {
        let eq = estimate_equity(
            &cards(hand),
            &cards(board),
            opponents,
            &mut rng(7349051),
            200000,
        );
        let turn = board.split_ascii_whitespace().count() == 4;
        let class = if eq >= 0.8 {
            if turn {
                "turn"
            } else {
                "strong"
            }
        } else if (0.4..=0.6).contains(&eq) {
            "middle"
        } else if eq < 0.3 {
            "weak"
        } else {
            panic!("fixture equity outside the registered bands");
        };
        for button in [true, false] {
            push(
                class,
                hand,
                board,
                opponents,
                button,
                if turn { 360 } else { 240 },
                if turn { 120 } else { 0 },
            );
        }
    }
    spots
}

impl Spot {
    fn input<'a>(&'a self, style: &'a BotStyle) -> BotDecisionInput<'a> {
        BotDecisionInput {
            hole_cards: &self.hand,
            board: &self.board,
            street: match self.board.len() {
                0 => Street::Preflop,
                3 => Street::Flop,
                4 => Street::Turn,
                _ => unreachable!(),
            },
            opponents: self.opponents,
            pot: self.pot,
            to_call: self.call,
            chips: 2400,
            bet_this_street: 0,
            current_highest_bet: self.call,
            min_raise_to: self.call
                + 20.max(if self.board.is_empty() {
                    self.call - 20
                } else {
                    self.call
                }),
            big_blind: 20,
            small_blind: 10,
            style,
            in_position: self.button,
        }
    }
}

// Inspect the return value before any room-level fallback could repair it.
fn decide(input: &BotDecisionInput<'_>, seed: u64) -> (PlayerActionPayload, u128) {
    use PlayerActionType::*;
    let mut random = rng(seed);
    let start = Instant::now();
    let action = decide_bot_action(input, &mut random);
    let ns = start.elapsed().as_nanos();
    let highest = input.current_highest_bet;
    let maximum = input.bet_this_street + input.chips;
    let can_raise = input.min_raise_to > highest && maximum > highest;
    assert!(
        match action.action_type {
            Fold => true,
            Call => input.to_call > 0,
            Check => input.to_call == 0,
            Raise =>
                can_raise
                    && action.raise_to.is_some_and(|t| t > highest
                        && t <= maximum
                        && (t >= input.min_raise_to || t == maximum)),
            Allin => can_raise || input.to_call >= input.chips,
        },
        "illegal raw decision {action:?}"
    );
    assert!(action.action_type == Raise || action.raise_to.is_none());
    (action, ns)
}

fn paired(smoke: bool) {
    let spots = cases();
    assert_eq!(spots.len(), 88);
    let counts = [
        "late", "early", "facing", "strong", "middle", "turn", "weak",
    ];
    println!("level,seed,id,group,spot,player,action,amount,tilted,ns");
    for level in [BotLevel::Normal, BotLevel::Easy, BotLevel::Hard] {
        let n = if smoke { 12 } else { 120 };
        for group in counts {
            let entries: Vec<_> = spots
                .iter()
                .enumerate()
                .filter(|(_, s)| s.class == group)
                .collect();
            assert!(!entries.is_empty());
            for (bucket, seed) in SEEDS.into_iter().enumerate() {
                for id in 0..n * if group == "middle" { 4 } else { 1 } {
                    let (spot, scenario) = entries[(id + bucket * n) % entries.len()];
                    let salt = seed * 1_000_000 + spot as u64 * 1000 + id as u64;
                    // Rotate the reference's position to balance thermal and scheduling noise.
                    for k in 0..8 {
                        let role = ((k + id) % 8) as u8;
                        let mut style_rng = rng(salt ^ 0xaa00_0000_0000);
                        let mut style = if role == 7 {
                            create_bot_style(level, BotStylePick::Random, &mut style_rng)
                        } else {
                            create_character_style(level, role, &mut style_rng).unwrap()
                        };
                        let (action, ns) = decide(&scenario.input(&style), salt);
                        let tilted = if (role == 1 || role == 4)
                            && id < n
                            && matches!(group, "late" | "strong" | "middle" | "weak")
                        {
                            mark_bot_hand_start(&mut style, 3600);
                            update_bot_mood(&mut style, 2400, 20, &mut style_rng);
                            format!("{:?}", decide(&scenario.input(&style), salt).0.action_type)
                        } else {
                            String::new()
                        };
                        println!(
                            "{level:?},{seed},{id},{group},{spot},{role},{:?},{},{tilted},{ns}",
                            action.action_type,
                            action.raise_to.unwrap_or(0)
                        );
                    }
                }
            }
        }
        // Additional edge cases outside the unconstrained opportunity sample.
        // No right to reopen a short all-in, calls consuming the entire stack,
        // zero-price checks, and a healthy but low-SPR stack.
        let mut edge_count = 0;
        for seed in SEEDS {
            for id in 0..7 {
                let style = create_character_style(level, id, &mut rng(seed)).unwrap();
                for spot in &spots {
                    for (stack, locked) in [(15, true), (55, true), (120, false)] {
                        let mut input = spot.input(&style);
                        input.chips = stack;
                        if locked {
                            input.min_raise_to = input.current_highest_bet;
                        }
                        decide(&input, seed);
                        edge_count += 1;
                    }
                }
            }
        }
        eprintln!("paired {level:?} done, {edge_count} additional raw decisions legal");
    }
}

fn main() {
    paired(std::env::args().any(|a| a == "--smoke"));
}
