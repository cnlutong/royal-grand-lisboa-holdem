use std::collections::BTreeSet;

use crate::types::PotView;

#[derive(Debug, Clone)]
pub struct PlayerContribution {
    pub player_id: String,
    pub total_bet: i64,
    pub folded: bool,
}

/// Calculates Main Pot and Side Pots accurately.
/// Folded players still contribute their chips to pots they put money into,
/// though they are not eligible to win them.
/// Consecutive pot layers with identical eligible player sets are merged cleanly.
pub fn calculate_pots(contributions: &[PlayerContribution]) -> Vec<PotView> {
    let positive_levels: BTreeSet<i64> = contributions
        .iter()
        .filter(|c| c.total_bet > 0)
        .map(|c| c.total_bet)
        .collect();

    if positive_levels.is_empty() {
        return Vec::new();
    }

    struct RawSlice {
        amount: i64,
        eligible_player_ids: Vec<String>,
    }

    let mut raw_slices: Vec<RawSlice> = Vec::new();
    let mut prev_level: i64 = 0;

    for level in positive_levels {
        let slice_height = level - prev_level;
        let mut slice_amount: i64 = 0;
        let mut eligible: Vec<String> = Vec::new();

        for c in contributions {
            if c.total_bet > prev_level {
                slice_amount += (c.total_bet - prev_level).min(slice_height);
                if !c.folded && c.total_bet >= level {
                    eligible.push(c.player_id.clone());
                }
            }
        }

        if slice_amount > 0 {
            let merge = raw_slices
                .last()
                .map_or(false, |prev| prev.eligible_player_ids == eligible);
            if merge {
                if let Some(prev) = raw_slices.last_mut() {
                    prev.amount += slice_amount;
                }
            } else {
                raw_slices.push(RawSlice {
                    amount: slice_amount,
                    eligible_player_ids: eligible,
                });
            }
        }

        prev_level = level;
    }

    raw_slices
        .into_iter()
        .enumerate()
        .map(|(idx, slice)| PotView {
            amount: slice.amount,
            eligible_player_ids: slice.eligible_player_ids,
            label: if idx == 0 {
                "主池".to_string()
            } else {
                format!("边池 {idx}")
            },
        })
        .collect()
}
