use crate::cards::rank_to_label;
use crate::types::{Card, EvaluatedHand, HandCategory};

fn encode_score(category: HandCategory, tiebreakers: &[u8]) -> u32 {
    let mut score = category as u32;
    for i in 0..5 {
        let tb = tiebreakers.get(i).copied().unwrap_or(0) as u32;
        score = score * 15 + tb;
    }
    score
}

fn get_straight_high_rank(sorted_desc_ranks: &[u8; 5]) -> Option<u8> {
    if sorted_desc_ranks[0] - sorted_desc_ranks[4] == 4 {
        return Some(sorted_desc_ranks[0]);
    }
    // Wheel straight: A-5-4-3-2
    if sorted_desc_ranks == &[14, 5, 4, 3, 2] {
        return Some(5);
    }
    None
}

fn build_detail_name(category: HandCategory, tiebreakers: &[u8]) -> String {
    let r = |idx: usize| -> String {
        tiebreakers
            .get(idx)
            .copied()
            .map(rank_to_label)
            .unwrap_or_default()
    };
    match category {
        HandCategory::RoyalFlush => "皇家同花顺".to_string(),
        HandCategory::StraightFlush => format!("同花顺 · {}高", r(0)),
        HandCategory::FourOfAKind => format!("四条 · 四张{}", r(0)),
        HandCategory::FullHouse => format!("葫芦 · {}带{}", r(0), r(1)),
        HandCategory::Flush => format!("同花 · {}高", r(0)),
        HandCategory::Straight => format!("顺子 · {}高", r(0)),
        HandCategory::ThreeOfAKind => format!("三条 · 三张{}", r(0)),
        HandCategory::TwoPair => format!("两对 · {}与{}", r(0), r(1)),
        HandCategory::OnePair => format!("一对 · 一对{}", r(0)),
        HandCategory::HighCard => format!("高牌 · {}", r(0)),
    }
}

/// Evaluate an exact 5-card poker hand.
pub fn evaluate_five_cards(cards: &[Card]) -> Result<EvaluatedHand, String> {
    if cards.len() != 5 {
        return Err(format!(
            "evaluate_five_cards requires 5 cards, got {}",
            cards.len()
        ));
    }

    let mut sorted = cards.to_vec();
    sorted.sort_by(|a, b| b.rank.cmp(&a.rank));
    let is_flush = sorted.iter().all(|c| c.suit == sorted[0].suit);

    let mut counts = [0u8; 15];
    for c in &sorted {
        counts[c.rank as usize] += 1;
    }

    let mut groups: Vec<(u8, u8)> = Vec::with_capacity(5);
    for r in (2..=14u8).rev() {
        let cnt = counts[r as usize];
        if cnt > 0 {
            groups.push((r, cnt));
        }
    }
    groups.sort_by(|a, b| b.1.cmp(&a.1).then_with(|| b.0.cmp(&a.0)));

    let ranks = [
        sorted[0].rank,
        sorted[1].rank,
        sorted[2].rank,
        sorted[3].rank,
        sorted[4].rank,
    ];
    let is_distinct = groups.len() == 5;
    let straight_high = if is_distinct {
        get_straight_high_rank(&ranks)
    } else {
        None
    };

    let (category, tiebreakers): (HandCategory, Vec<u8>) =
        if let (true, Some(sh)) = (is_flush, straight_high) {
            let cat = if sh == 14 {
                HandCategory::RoyalFlush
            } else {
                HandCategory::StraightFlush
            };
            (cat, vec![sh])
        } else if groups[0].1 == 4 {
            (HandCategory::FourOfAKind, vec![groups[0].0, groups[1].0])
        } else if groups[0].1 == 3 && groups[1].1 == 2 {
            (HandCategory::FullHouse, vec![groups[0].0, groups[1].0])
        } else if is_flush {
            (HandCategory::Flush, ranks.to_vec())
        } else if let Some(sh) = straight_high {
            (HandCategory::Straight, vec![sh])
        } else if groups[0].1 == 3 {
            (
                HandCategory::ThreeOfAKind,
                vec![groups[0].0, groups[1].0, groups[2].0],
            )
        } else if groups[0].1 == 2 && groups[1].1 == 2 {
            (
                HandCategory::TwoPair,
                vec![groups[0].0, groups[1].0, groups[2].0],
            )
        } else if groups[0].1 == 2 {
            (
                HandCategory::OnePair,
                vec![groups[0].0, groups[1].0, groups[2].0, groups[3].0],
            )
        } else {
            (HandCategory::HighCard, ranks.to_vec())
        };

    let mut ordered_cards = sorted;
    ordered_cards.sort_by(|a, b| {
        let ca = counts[a.rank as usize];
        let cb = counts[b.rank as usize];
        cb.cmp(&ca).then_with(|| b.rank.cmp(&a.rank))
    });

    Ok(EvaluatedHand {
        category,
        category_name: category.name_zh().to_string(),
        detail_name: build_detail_name(category, &tiebreakers),
        score: encode_score(category, &tiebreakers),
        tiebreakers,
        best_five_ids: ordered_cards.into_iter().map(|c| c.id).collect(),
    })
}

/// Evaluate the best 5-card Texas Hold'em hand from 5..=7 cards.
/// For 2 hole cards preflop, returns a lightweight preflop hint.
pub fn evaluate_best_hand(cards: &[Card]) -> Result<EvaluatedHand, String> {
    if cards.len() < 5 {
        if cards.len() == 2 {
            let mut sorted = cards.to_vec();
            sorted.sort_by(|a, b| b.rank.cmp(&a.rank));
            if sorted[0].rank == sorted[1].rank {
                let tiebreakers = vec![sorted[0].rank];
                return Ok(EvaluatedHand {
                    category: HandCategory::OnePair,
                    category_name: "口袋对子".to_string(),
                    detail_name: format!("口袋对子 · 一对{}", rank_to_label(sorted[0].rank)),
                    score: encode_score(HandCategory::OnePair, &tiebreakers),
                    tiebreakers,
                    best_five_ids: sorted.into_iter().map(|c| c.id).collect(),
                });
            }
            let suited = sorted[0].suit == sorted[1].suit;
            let tiebreakers = vec![sorted[0].rank, sorted[1].rank];
            return Ok(EvaluatedHand {
                category: HandCategory::HighCard,
                category_name: "高牌".to_string(),
                detail_name: format!(
                    "{}{}{}",
                    rank_to_label(sorted[0].rank),
                    rank_to_label(sorted[1].rank),
                    if suited { "同花" } else { "杂色" }
                ),
                score: encode_score(HandCategory::HighCard, &tiebreakers),
                tiebreakers,
                best_five_ids: sorted.into_iter().map(|c| c.id).collect(),
            });
        }
        return Err(format!(
            "Need 2 or >= 5 cards to evaluate, got {}",
            cards.len()
        ));
    }

    if cards.len() == 5 {
        return evaluate_five_cards(cards);
    }

    let n = cards.len();
    let mut best: Option<EvaluatedHand> = None;
    for a in 0..(n - 4) {
        for b in (a + 1)..(n - 3) {
            for c in (b + 1)..(n - 2) {
                for d in (c + 1)..(n - 1) {
                    for e in (d + 1)..n {
                        let five = [
                            cards[a].clone(),
                            cards[b].clone(),
                            cards[c].clone(),
                            cards[d].clone(),
                            cards[e].clone(),
                        ];
                        let candidate = evaluate_five_cards(&five)?;
                        if best.as_ref().map_or(true, |cur| candidate.score > cur.score) {
                            best = Some(candidate);
                        }
                    }
                }
            }
        }
    }

    best.ok_or_else(|| "Failed to evaluate hand".to_string())
}
