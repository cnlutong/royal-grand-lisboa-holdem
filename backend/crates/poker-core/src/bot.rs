use rand::Rng;

use crate::cards::create_deck;
use crate::types::{
    BotLevel, BotProfile, BotStyleId, BotStylePick, Card, PlayerActionPayload, PlayerActionType,
    Street,
};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum BotQuirk {
    Suited,
    Pairs,
    HeroCall,
    Scared,
    Bully,
    Limper,
    Trapper,
    BigBets,
    SmallBets,
}

pub const BOT_QUIRKS: [BotQuirk; 9] = [
    BotQuirk::Suited,
    BotQuirk::Pairs,
    BotQuirk::HeroCall,
    BotQuirk::Scared,
    BotQuirk::Bully,
    BotQuirk::Limper,
    BotQuirk::Trapper,
    BotQuirk::BigBets,
    BotQuirk::SmallBets,
];

pub const BOT_NAMES: [&str; 16] = [
    "阿彪", "肥仔强", "九叔", "大眼仔", "烂命华", "铁头", "黑仔", "豹哥", "金牙炳", "花衫明",
    "刀疤东", "靓仔辉", "老鬼", "十三妹", "细佬", "阿积",
];

#[derive(Debug, Clone, Default)]
pub struct BotMood {
    pub loose: f64,
    pub heat: f64,
    pub tilt: f64,
    pub start_chips: Option<i64>,
}

#[derive(Debug, Clone)]
pub struct BotStyle {
    pub level: BotLevel,
    pub style_id: BotStyleId,
    pub tightness: f64,
    pub aggression: f64,
    pub bluff: f64,
    pub quirks: Vec<BotQuirk>,
    pub tilt_prone: f64,
    pub tempo: f64,
    pub mood: BotMood,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum BotMoodEvent {
    Tilted,
    Calmed,
    Hot,
}

fn style_preset(style_id: BotStyleId) -> (f64, f64, f64) {
    match style_id {
        BotStyleId::Solid => (0.04, 0.62, 0.07),
        BotStyleId::Aggressive => (-0.03, 0.85, 0.14),
        BotStyleId::Rock => (0.11, 0.28, 0.02),
        BotStyleId::Station => (-0.09, 0.12, 0.02),
        BotStyleId::Maniac => (-0.12, 1.0, 0.32),
    }
}

struct LevelTuning {
    evals: usize,
    noise: f64,
    blunder: f64,
    wobble: f64,
}

fn level_tuning(level: BotLevel) -> LevelTuning {
    match level {
        BotLevel::Easy => LevelTuning {
            evals: 500,
            noise: 0.16,
            blunder: 0.12,
            wobble: 0.06,
        },
        BotLevel::Normal => LevelTuning {
            evals: 2400,
            noise: 0.03,
            blunder: 0.02,
            wobble: 0.04,
        },
        BotLevel::Hard => LevelTuning {
            evals: 5000,
            noise: 0.0,
            blunder: 0.0,
            wobble: 0.025,
        },
    }
}

fn clamp01(n: f64) -> f64 {
    n.clamp(0.0, 1.0)
}

fn wobble<R: Rng + ?Sized>(rng: &mut R) -> f64 {
    (rng.gen::<f64>() + rng.gen::<f64>() + rng.gen::<f64>()) / 1.5 - 1.0
}

pub fn resolve_bot_style<R: Rng + ?Sized>(pick: BotStylePick, rng: &mut R) -> BotStyleId {
    match pick {
        BotStylePick::Random => BotStyleId::ALL[rng.gen_range(0..BotStyleId::ALL.len())],
        BotStylePick::Solid => BotStyleId::Solid,
        BotStylePick::Aggressive => BotStyleId::Aggressive,
        BotStylePick::Rock => BotStyleId::Rock,
        BotStylePick::Station => BotStyleId::Station,
        BotStylePick::Maniac => BotStyleId::Maniac,
    }
}

pub fn create_bot_style<R: Rng + ?Sized>(
    level: BotLevel,
    style_pick: BotStylePick,
    rng: &mut R,
) -> BotStyle {
    let style_id = resolve_bot_style(style_pick, rng);
    let (base_tight, base_agg, base_bluff) = style_preset(style_id);
    let spread = |n: f64, width: f64, rng: &mut R| n + (rng.gen::<f64>() * 2.0 - 1.0) * width;

    let mut quirks = Vec::with_capacity(2);
    let r = rng.gen::<f64>();
    let count = if r < 0.2 {
        0
    } else if r < 0.6 {
        1
    } else {
        2
    };
    while quirks.len() < count {
        let q = BOT_QUIRKS[rng.gen_range(0..BOT_QUIRKS.len())];
        let clash = quirks.contains(&q)
            || (q == BotQuirk::BigBets && quirks.contains(&BotQuirk::SmallBets))
            || (q == BotQuirk::SmallBets && quirks.contains(&BotQuirk::BigBets))
            || (q == BotQuirk::HeroCall && quirks.contains(&BotQuirk::Scared))
            || (q == BotQuirk::Scared && quirks.contains(&BotQuirk::HeroCall));
        if !clash {
            quirks.push(q);
        }
    }

    let level_tilt_mult = match level {
        BotLevel::Hard => 0.5,
        BotLevel::Easy => 1.2,
        BotLevel::Normal => 1.0,
    };

    let tightness = spread(base_tight, 0.03, rng);
    let aggression = clamp01(spread(base_agg, 0.1, rng));
    let bluff = spread(base_bluff, 0.03, rng).max(0.0);
    let tilt_prone = (0.3 + rng.gen::<f64>() * 0.7) * level_tilt_mult;
    let tempo = 0.7 + rng.gen::<f64>() * 0.7;

    BotStyle {
        level,
        style_id,
        tightness,
        aggression,
        bluff,
        quirks,
        tilt_prone,
        tempo,
        mood: BotMood::default(),
    }
}

pub fn update_bot_mood<R: Rng + ?Sized>(
    style: &mut BotStyle,
    chips: i64,
    big_blind: i64,
    rng: &mut R,
) -> Option<BotMoodEvent> {
    let net = style.mood.start_chips.map_or(0, |start| chips - start);
    let was_tilted = style.mood.tilt >= 0.45;

    style.mood.loose = style.mood.loose * 0.7 + wobble(rng) * 0.035;
    style.mood.heat = style.mood.heat * 0.7 + wobble(rng) * 0.1;
    style.mood.tilt *= 0.72;

    let mut event = None;
    let big_pot = 25 * big_blind;
    if net <= -big_pot {
        let ratio = ((-net) as f64 / (60.0 * big_blind as f64)).min(1.0);
        style.mood.tilt = (style.mood.tilt + style.tilt_prone * ratio * 0.9).min(1.0);
        if !was_tilted && style.mood.tilt >= 0.45 {
            event = Some(BotMoodEvent::Tilted);
        }
    } else if net >= big_pot {
        style.mood.tilt *= 0.4;
        style.mood.heat += 0.08;
        if rng.gen::<f64>() < 0.35 {
            event = Some(BotMoodEvent::Hot);
        }
    }
    if event.is_none() && was_tilted && style.mood.tilt < 0.45 {
        event = Some(BotMoodEvent::Calmed);
    }
    style.mood.start_chips = None;
    event
}

pub fn mark_bot_hand_start(style: &mut BotStyle, chips: i64) {
    style.mood.start_chips = Some(chips);
}

pub fn profile_of(style: &BotStyle) -> BotProfile {
    BotProfile {
        level: style.level,
        style: style.style_id,
    }
}

#[inline]
fn encode(category: u32, t0: u32, t1: u32, t2: u32, t3: u32, t4: u32) -> u32 {
    ((((category * 15 + t0) * 15 + t1) * 15 + t2) * 15 + t3) * 15 + t4
}

#[inline]
fn straight_high(mask: u32) -> u32 {
    for high in (6..=14u32).rev() {
        let run = 0b11111u32 << (high - 4);
        if (mask & run) == run {
            return high;
        }
    }
    if (mask & 0b111100) == 0b111100 && (mask & (1 << 14)) != 0 {
        5
    } else {
        0
    }
}

#[inline]
fn top_ranks<const N: usize>(mask: u32) -> [u32; N] {
    let mut out = [0u32; N];
    let mut idx = 0;
    for r in (2..=14u32).rev() {
        if (mask & (1 << r)) != 0 {
            out[idx] = r;
            idx += 1;
            if idx == N {
                break;
            }
        }
    }
    out
}

/// Fast zero-allocation best-hand score for 5..=7 cards, exact match to `evaluate_best_hand(cards).score`.
pub fn score_hand(cards: &[Card]) -> u32 {
    let mut counts = [0u8; 15];
    let mut suit_mask = [0u32; 4];
    let mut suit_count = [0u8; 4];
    let mut rank_mask: u32 = 0;

    for c in cards {
        let r = c.rank as usize;
        counts[r] += 1;
        let bit = 1u32 << r;
        rank_mask |= bit;
        let si = c.suit.index();
        suit_mask[si] |= bit;
        suit_count[si] += 1;
    }

    let mut flush_mask: u32 = 0;
    for si in 0..4 {
        if suit_count[si] >= 5 {
            flush_mask = suit_mask[si];
        }
    }
    if flush_mask != 0 {
        let sf = straight_high(flush_mask);
        if sf != 0 {
            return encode(if sf == 14 { 9 } else { 8 }, sf, 0, 0, 0, 0);
        }
    }

    let mut quad: u32 = 0;
    let mut trips = [0u32; 2];
    let mut trips_len = 0usize;
    let mut pairs = [0u32; 3];
    let mut pairs_len = 0usize;

    for r in (2..=14u32).rev() {
        match counts[r as usize] {
            4 => quad = r,
            3 => {
                if trips_len < 2 {
                    trips[trips_len] = r;
                    trips_len += 1;
                }
            }
            2 => {
                if pairs_len < 3 {
                    pairs[pairs_len] = r;
                    pairs_len += 1;
                }
            }
            _ => {}
        }
    }

    if quad != 0 {
        let k = top_ranks::<1>(rank_mask & !(1 << quad));
        return encode(7, quad, k[0], 0, 0, 0);
    }
    if trips_len > 0 && (trips_len > 1 || pairs_len > 0) {
        let second_trip = if trips_len > 1 { trips[1] } else { 0 };
        let top_pair = if pairs_len > 0 { pairs[0] } else { 0 };
        return encode(6, trips[0], second_trip.max(top_pair), 0, 0, 0);
    }
    if flush_mask != 0 {
        let f = top_ranks::<5>(flush_mask);
        return encode(5, f[0], f[1], f[2], f[3], f[4]);
    }
    let st = straight_high(rank_mask);
    if st != 0 {
        return encode(4, st, 0, 0, 0, 0);
    }
    if trips_len > 0 {
        let k = top_ranks::<2>(rank_mask & !(1 << trips[0]));
        return encode(3, trips[0], k[0], k[1], 0, 0);
    }
    if pairs_len >= 2 {
        let k = top_ranks::<1>(rank_mask & !(1 << pairs[0]) & !(1 << pairs[1]));
        return encode(2, pairs[0], pairs[1], k[0], 0, 0);
    }
    if pairs_len == 1 {
        let k = top_ranks::<3>(rank_mask & !(1 << pairs[0]));
        return encode(1, pairs[0], k[0], k[1], k[2], 0);
    }
    let h = top_ranks::<5>(rank_mask);
    encode(0, h[0], h[1], h[2], h[3], h[4])
}

/// Monte Carlo win probability against `opponents` random hands, ties split.
pub fn estimate_equity<R: Rng + ?Sized>(
    hole_cards: &[Card],
    board: &[Card],
    opponents: usize,
    rng: &mut R,
    eval_budget: usize,
) -> f64 {
    let opp = opponents.clamp(1, 8);
    let mut stub: Vec<Card> = create_deck()
        .into_iter()
        .filter(|c| {
            !hole_cards.iter().any(|h| h.id == c.id) && !board.iter().any(|b| b.id == c.id)
        })
        .collect();

    let sims = (eval_budget / (opp + 1)).max(100);
    let missing_board = 5usize.saturating_sub(board.len());
    let need = missing_board + opp * 2;
    let mut score = 0.0;

    let mut mine_buf: Vec<Card> = Vec::with_capacity(7);
    let mut opp_buf: Vec<Card> = Vec::with_capacity(7);

    for _ in 0..sims {
        for i in 0..need {
            let j = i + rng.gen_range(0..(stub.len() - i));
            stub.swap(i, j);
        }

        mine_buf.clear();
        mine_buf.extend_from_slice(hole_cards);
        mine_buf.extend_from_slice(board);
        mine_buf.extend_from_slice(&stub[0..missing_board]);
        let mine = score_hand(&mine_buf);

        let mut ties = 0usize;
        let mut lost = false;
        for o in 0..opp {
            let at = missing_board + o * 2;
            opp_buf.clear();
            opp_buf.push(stub[at].clone());
            opp_buf.push(stub[at + 1].clone());
            opp_buf.extend_from_slice(board);
            opp_buf.extend_from_slice(&stub[0..missing_board]);
            let theirs = score_hand(&opp_buf);
            if theirs > mine {
                lost = true;
                break;
            }
            if theirs == mine {
                ties += 1;
            }
        }

        if !lost {
            score += if ties > 0 {
                1.0 / (ties as f64 + 1.0)
            } else {
                1.0
            };
        }
    }

    score / sims as f64
}

pub struct BotDecisionInput<'a> {
    pub hole_cards: &'a [Card],
    pub board: &'a [Card],
    pub street: Street,
    pub opponents: usize,
    pub pot: i64,
    pub to_call: i64,
    pub chips: i64,
    pub bet_this_street: i64,
    pub current_highest_bet: i64,
    pub min_raise_to: i64,
    pub big_blind: i64,
    pub small_blind: i64,
    pub style: &'a BotStyle,
    pub in_position: bool,
}

fn round_to(value: f64, unit: i64) -> i64 {
    let u = unit.max(1) as f64;
    ((value / u).round() as i64 * unit.max(1)).max(unit.max(1))
}

fn hole_shape(hole: &[Card]) -> (bool, bool, bool) {
    if hole.len() < 2 {
        return (false, false, false);
    }
    let gap = hole[0].rank.abs_diff(hole[1].rank);
    (
        gap == 0,
        hole[0].suit == hole[1].suit,
        gap == 1 || gap == 2 || gap == 12,
    )
}

pub fn decide_bot_action<R: Rng + ?Sized>(
    input: &BotDecisionInput<'_>,
    rng: &mut R,
) -> PlayerActionPayload {
    let to_call = input.to_call;
    let chips = input.chips;
    let style = input.style;
    let current_highest_bet = input.current_highest_bet;
    let min_raise_to = input.min_raise_to;
    let big_blind = input.big_blind;
    let small_blind = input.small_blind;

    let tuning = level_tuning(style.level);
    let hard = style.level == BotLevel::Hard;
    let easy = style.level == BotLevel::Easy;
    let max_total = input.bet_this_street + chips;
    let can_raise = min_raise_to > current_highest_bet && max_total > current_highest_bet;
    let pot = input.pot.max(big_blind) as f64;
    let preflop = input.street == Street::Preflop;
    let river = input.street == Street::River;
    let has = |q: BotQuirk| style.quirks.contains(&q);
    let habit = if hard { 0.6 } else { 1.0 };

    let mood = &style.mood;
    let wob = tuning.wobble;
    let tightness = style.tightness - mood.loose - mood.tilt * 0.08 + wobble(rng) * wob;
    let heads_up_bully = if has(BotQuirk::Bully) && input.opponents == 1 {
        0.2 * habit
    } else {
        0.0
    };
    let aggression = clamp01(
        style.aggression
            + mood.heat
            + mood.tilt * 0.3
            + heads_up_bully
            + wobble(rng) * wob * 2.0,
    );
    let bluff = (style.bluff * (1.0 + mood.tilt * 1.5) + mood.tilt * 0.05 + heads_up_bully * 0.3)
        .max(0.0);

    let mut equity = estimate_equity(
        input.hole_cards,
        input.board,
        input.opponents,
        rng,
        tuning.evals,
    );
    equity = clamp01(equity + (rng.gen::<f64>() * 2.0 - 1.0) * tuning.noise);
    if hard && to_call > 0 {
        equity -= ((to_call as f64 / pot) * 0.1).min(0.12);
    }

    let fair = 1.0 / (input.opponents.max(1) as f64 + 1.0);
    let mut edge = (equity - fair) / (1.0 - fair);
    if preflop {
        let (is_pair, suited, connected) = hole_shape(input.hole_cards);
        if has(BotQuirk::Suited) && (suited || connected) {
            edge += 0.07 * habit;
        }
        if has(BotQuirk::Pairs) && is_pair {
            edge += 0.12 * habit;
        }
    }

    let raise_to = |target: f64, rng: &mut R| -> PlayerActionPayload {
        let unit = if !hard && target > (big_blind * 8) as f64 && rng.gen::<f64>() < 0.5 {
            big_blind * 5
        } else {
            small_blind
        };
        let to = round_to(target, unit).max(min_raise_to);
        if to as f64 >= max_total as f64 * 0.8 {
            return PlayerActionPayload {
                action_type: PlayerActionType::Allin,
                raise_to: None,
            };
        }
        PlayerActionPayload {
            action_type: PlayerActionType::Raise,
            raise_to: Some(to),
        }
    };

    let bet_size = |bluffing: bool, rng: &mut R| -> f64 {
        let mut sizing = 1.0;
        if has(BotQuirk::BigBets) {
            sizing *= 1.0 + 0.3 * habit;
        }
        if has(BotQuirk::SmallBets) {
            sizing *= 1.0 - 0.3 * habit;
        }
        if style.style_id == BotStyleId::Maniac {
            sizing *= 1.3;
        }
        sizing *= 1.0 + mood.tilt * 0.4;
        if preflop {
            let base = if current_highest_bet <= big_blind {
                let extra_opp = if hard {
                    input.opponents.saturating_sub(2) as f64 * 0.3
                } else {
                    0.0
                };
                big_blind as f64 * (2.5 + rng.gen::<f64>() + extra_opp)
            } else {
                current_highest_bet as f64 * (2.6 + rng.gen::<f64>() * 0.6)
            };
            let adjusted = if easy {
                base * (0.6 + rng.gen::<f64>() * 1.2)
            } else {
                base
            };
            return adjusted * (1.0 + (sizing - 1.0) * 0.5);
        }
        let frac = if easy {
            0.25 + rng.gen::<f64>() * 1.25
        } else if hard {
            if bluffing {
                0.45 + rng.gen::<f64>() * 0.15
            } else if edge > 0.7 {
                0.75 + rng.gen::<f64>() * 0.35
            } else {
                0.5 + rng.gen::<f64>() * 0.2
            }
        } else if edge > 0.6 {
            0.7 + rng.gen::<f64>() * 0.4
        } else {
            0.45 + rng.gen::<f64>() * 0.3
        };
        current_highest_bet as f64 + ((pot + to_call as f64) * frac * sizing).max(big_blind as f64)
    };

    let blunder = tuning.blunder + mood.tilt * 0.04;
    if blunder > 0.0 && rng.gen::<f64>() < blunder {
        if to_call <= 0 {
            return if can_raise && rng.gen::<f64>() < 0.5 {
                let sz = bet_size(false, rng);
                raise_to(sz, rng)
            } else {
                PlayerActionPayload {
                    action_type: PlayerActionType::Check,
                    raise_to: None,
                }
            };
        }
        return if rng.gen::<f64>() < 0.6 {
            PlayerActionPayload {
                action_type: if to_call >= chips {
                    PlayerActionType::Allin
                } else {
                    PlayerActionType::Call
                },
                raise_to: None,
            }
        } else {
            PlayerActionPayload {
                action_type: PlayerActionType::Fold,
                raise_to: None,
            }
        };
    }

    let spr = chips as f64 / pot;
    if hard && !preflop && spr < 1.2 && edge > 0.35 + tightness {
        return PlayerActionPayload {
            action_type: if max_total > current_highest_bet && (can_raise || to_call >= chips) {
                PlayerActionType::Allin
            } else {
                PlayerActionType::Call
            },
            raise_to: None,
        };
    }

    if to_call <= 0 {
        if can_raise {
            let monster = edge > 0.8;
            let slow_play = (if hard { 0.3 } else { 0.1 })
                + if has(BotQuirk::Trapper) {
                    0.35 * habit
                } else {
                    0.0
                };
            if monster && !preflop && !river && rng.gen::<f64>() < slow_play {
                return PlayerActionPayload {
                    action_type: PlayerActionType::Check,
                    raise_to: None,
                };
            }
            if edge > 0.3 + tightness && rng.gen::<f64>() < 0.5 + aggression * 0.5 {
                let sz = bet_size(false, rng);
                return raise_to(sz, rng);
            }
            if edge > 0.1 && rng.gen::<f64>() < aggression * 0.55 {
                let sz = bet_size(false, rng);
                return raise_to(sz, rng);
            }
            let bluff_chance = bluff * if hard && input.in_position { 3.0 } else { 2.0 };
            if !preflop && input.opponents <= 2 && rng.gen::<f64>() < bluff_chance {
                let sz = bet_size(true, rng);
                return raise_to(sz, rng);
            }
        }
        return PlayerActionPayload {
            action_type: PlayerActionType::Check,
            raise_to: None,
        };
    }

    let price = to_call as f64 / (pot + to_call as f64);
    let commitment = (to_call as f64 / chips.max(1) as f64).min(1.0);
    let mut needed = if easy {
        price + tightness - 0.04
    } else {
        price + tightness + commitment * 0.08 + if preflop { 0.0 } else { 0.04 }
    };
    if has(BotQuirk::HeroCall) && river {
        needed -= 0.08 * habit;
    }
    if has(BotQuirk::Scared) && to_call as f64 > pot * 0.6 {
        needed += 0.07 * habit;
    }

    let playable = !preflop
        || edge
            > tightness + if to_call > big_blind { 0.12 } else { 0.03 }
                - if easy { 0.1 } else { 0.0 };

    if equity < needed || !playable {
        if !preflop && price < 0.25 && edge > 0.0 && rng.gen::<f64>() < bluff {
            return PlayerActionPayload {
                action_type: PlayerActionType::Call,
                raise_to: None,
            };
        }
        if hard
            && can_raise
            && !preflop
            && input.in_position
            && input.opponents == 1
            && rng.gen::<f64>() < bluff * 0.8
        {
            let sz = bet_size(true, rng) + to_call as f64;
            return raise_to(sz, rng);
        }
        return PlayerActionPayload {
            action_type: PlayerActionType::Fold,
            raise_to: None,
        };
    }

    let open_limp = preflop && current_highest_bet <= big_blind && to_call > 0;
    let limps = has(BotQuirk::Limper) && preflop && !hard;
    let raise_bar = 0.42 + tightness - if hard && open_limp { 0.3 } else { 0.0 };
    let raise_chance = (0.3 + aggression * 0.6 + if hard && open_limp { 0.4 } else { 0.0 })
        * if limps { 0.45 } else { 1.0 };

    if can_raise && edge > raise_bar && rng.gen::<f64>() < raise_chance {
        let sz = bet_size(false, rng);
        return raise_to(sz, rng);
    }
    if hard && open_limp && edge < 0.2 && rng.gen::<f64>() < 0.6 {
        return PlayerActionPayload {
            action_type: PlayerActionType::Fold,
            raise_to: None,
        };
    }
    if to_call >= chips {
        return PlayerActionPayload {
            action_type: PlayerActionType::Allin,
            raise_to: None,
        };
    }
    PlayerActionPayload {
        action_type: PlayerActionType::Call,
        raise_to: None,
    }
}
