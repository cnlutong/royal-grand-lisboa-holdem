//! E1. Run with --features public-equity --lib public_equity.
//! This offline adapter is compiled only in tests. No opponent model or room RNG.
use super::*;
use crate::{parse_card, score_hand};
use serde::Serialize;
use std::sync::{mpsc, Arc};
use std::time::{Duration, Instant};

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
struct Shown {
    player_id: String,
    cards: [Card; 2],
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
struct PublicRunout {
    room_code: String,
    hand_number: u64,
    street: Street,
    locked: bool,
    community_cards: Vec<Card>,
    shown: Vec<Shown>,
    pots: Vec<PotView>,
}

impl PublicRunout {
    fn capture(room: &PokerRoom) -> Option<Self> {
        // Only the engine can grant this state. A null actor or a single shove is insufficient.
        let locked = room.is_runout_in_progress && room.revealed_all;
        if !locked
            || room.acting_seat.is_some()
            || room.pending_action.is_some()
            || room.get_active_ids().len() > 1
            || !matches!(
                (room.street, room.community_cards.len()),
                (Street::Flop, 3) | (Street::Turn, 4) | (Street::River, 5)
            )
        {
            return None;
        }
        let mut shown = Vec::new();
        // Non-player view, never the requester's personalized snapshot.
        let public = room.get_snapshot_for("");
        for seat in public.seats.into_iter().flatten() {
            if matches!(seat.status, PlayerStatus::Active | PlayerStatus::Allin)
                || seat.has_shown_cards
            {
                shown.push(Shown {
                    player_id: seat.id,
                    cards: seat.cards?.try_into().ok()?,
                });
            }
        }
        let pots: Vec<_> = public
            .pots
            .into_iter()
            .filter(|p| p.amount > 0 && p.eligible_player_ids.len() > 1)
            .collect();
        if pots.is_empty() {
            return None;
        }
        Some(Self {
            room_code: public.room_code,
            hand_number: public.hand_number,
            street: public.street,
            locked,
            community_cards: public.community_cards,
            shown,
            pots,
        })
    }
}

#[derive(Debug, Clone, PartialEq)]
struct Equity {
    key: PublicRunout,
    shares: Vec<Vec<f64>>,
    combinations: usize,
}

fn enumerate(key: PublicRunout, deadline: Instant) -> Option<Equity> {
    if !key.locked || key.pots.is_empty() || key.shown.len() > 9 {
        return None;
    }
    let mut deck = create_deck();
    for card in key
        .community_cards
        .iter()
        .chain(key.shown.iter().flat_map(|s| &s.cards))
    {
        // Reject duplicates, malformed cards and inconsistent rank/suit/id.
        let index = deck.iter().position(|c| c == card)?;
        deck.swap_remove(index);
    }
    let indices: Vec<Vec<_>> = key
        .pots
        .iter()
        .map(|p| {
            let ids = &p.eligible_player_ids;
            if ids.len() < 2 || ids.iter().collect::<HashSet<_>>().len() != ids.len() {
                return None;
            }
            ids.iter()
                .map(|id| key.shown.iter().position(|s| s.player_id == *id))
                .collect::<Option<Vec<_>>>()
        })
        .collect::<Option<Vec<_>>>()?;
    let mut shares: Vec<_> = indices.iter().map(|p| vec![0.0; p.len()]).collect();
    let mut combinations = 0;
    let mut hands: Vec<_> = key
        .shown
        .iter()
        .map(|s| {
            let mut cards = Vec::with_capacity(7);
            cards.extend_from_slice(&s.cards);
            cards.extend_from_slice(&key.community_cards);
            cards
        })
        .collect();
    let mut tally = |extra: &[&Card]| -> Option<()> {
        if Instant::now() >= deadline {
            return None;
        }
        let mut scores = [0; 9];
        for (i, cards) in hands.iter_mut().enumerate() {
            let len = cards.len();
            cards.extend(extra.iter().map(|c| (*c).clone()));
            scores[i] = score_hand(cards);
            cards.truncate(len);
        }
        for (ids, pool) in indices.iter().zip(&mut shares) {
            let best = ids.iter().map(|&idx| scores[idx]).max()?;
            let n = ids.iter().filter(|&&idx| scores[idx] == best).count() as f64;
            for (&idx, total) in ids.iter().zip(pool) {
                if scores[idx] == best {
                    *total += 1.0 / n;
                }
            }
        }
        combinations += 1;
        Some(())
    };
    match (key.street, key.community_cards.len()) {
        (Street::Flop, 3) => {
            for (i, a) in deck.iter().enumerate() {
                for b in &deck[..i] {
                    tally(&[a, b])?;
                }
            }
        }
        (Street::Turn, 4) => {
            for river in &deck {
                tally(&[river])?;
            }
        }
        (Street::River, 5) => tally(&[])?,
        _ => return None,
    }
    if combinations == 0 || Instant::now() >= deadline {
        return None;
    }
    for share in shares.iter_mut().flatten() {
        *share /= combinations as f64;
    }
    Some(Equity {
        key,
        shares,
        combinations,
    })
}

// One shared result per public table state, one worker with at most one waiting
// job. The actor never blocks on a sender, receiver or calculation.
struct Desk {
    submit: mpsc::SyncSender<(PublicRunout, Instant)>,
    receive: mpsc::Receiver<(Equity, Instant)>,
    current: Option<PublicRunout>,
    result: Option<Arc<Equity>>,
}

impl Desk {
    fn new() -> Self {
        let (submit, jobs) = mpsc::sync_channel(1);
        let (publish, receive) = mpsc::sync_channel(1);
        std::thread::spawn(move || {
            for (key, deadline) in jobs {
                if let Some(value) = enumerate(key, deadline) {
                    if publish.send((value, deadline)).is_err() {
                        break;
                    }
                }
            }
        });
        Self {
            submit,
            receive,
            current: None,
            result: None,
        }
    }

    fn accept(&mut self, value: Equity, deadline: Instant) {
        if self.current.as_ref() == Some(&value.key) && Instant::now() < deadline {
            self.result = Some(Arc::new(value));
        }
    }

    fn poll(&mut self, key: Option<PublicRunout>) -> Option<Arc<Equity>> {
        if key != self.current {
            self.result = None;
            self.current = key;
            if let Some(k) = self.current.as_ref() {
                let _ = self
                    .submit
                    .try_send((k.clone(), Instant::now() + Duration::from_millis(100)));
            }
        }
        while let Ok((result, deadline)) = self.receive.try_recv() {
            self.accept(result, deadline);
        }
        self.result.clone()
    }
}

fn future() -> Instant {
    Instant::now() + Duration::from_secs(2)
}

fn flop() -> PokerRoom {
    let mut room =
        PokerRoom::new("654321".into(), RoomConfig::default(), Default::default()).with_seed(108);
    let ids: Vec<_> = [50, 100, 100, 100]
        .into_iter()
        .enumerate()
        .map(|(i, chips)| {
            room.add_player(
                AddPlayerParams {
                    name: format!("P{i}"),
                    avatar_id: Default::default(),
                    character_id: None,
                    seat_index: Some(i),
                    buy_in_amount: Some(chips),
                    is_host: i == 0,
                    bot: None,
                },
                0,
            )
            .id
        })
        .collect();
    assert!(room.start_game(&ids[0], 0).ok);
    let mut now = 0;
    for (seat, action_type) in [
        (3, PlayerActionType::Fold),
        (0, PlayerActionType::Allin),
        (1, PlayerActionType::Allin),
        (2, PlayerActionType::Call),
    ] {
        assert!(PublicRunout::capture(&room).is_none());
        assert!(
            room.handle_action(
                &ids[seat],
                PlayerActionPayload {
                    action_type,
                    raise_to: None
                },
                now + 1
            )
            .ok
        );
        assert!(PublicRunout::capture(&room).is_none());
        now = room.next_wakeup_ms().unwrap();
        assert!(room.tick(now));
    }
    assert!(room.is_runout_in_progress);
    assert!(PublicRunout::capture(&room).is_none()); // no preflop approximation
    assert!(room.tick(room.next_wakeup_ms().unwrap()));
    room
}

fn cards(ids: &str) -> Vec<Card> {
    ids.split_whitespace()
        .map(|id| parse_card(id).unwrap())
        .collect()
}

#[test]
fn public_equity_exact_split_locked_win_and_rejections() {
    let mut key = PublicRunout::capture(&flop()).unwrap();
    key.community_cards = cards("As Ks Qs");
    key.shown[0].cards = cards("Js Ts").try_into().unwrap();
    key.shown[1].cards = cards("2h 3h").try_into().unwrap();
    key.shown[2].cards = cards("4h 5h").try_into().unwrap();
    let won = enumerate(key.clone(), future()).unwrap();
    assert_eq!(won.shares[0], [1., 0., 0.]);
    key.street = Street::River;
    key.community_cards = cards("Ah Kh Qh Jh Th");
    let tied = enumerate(key.clone(), future()).unwrap();
    assert_eq!(tied.shares[0], [1.0 / 3.0; 3]);
    assert_eq!(tied.shares[1], [0.5, 0.5]);
    key.pots[0].eligible_player_ids.pop();
    key.pots.truncate(1);
    assert_eq!(
        enumerate(key.clone(), future()).unwrap().shares[0],
        [0.5, 0.5]
    );
    key.pots[0].eligible_player_ids.pop();
    assert!(enumerate(key.clone(), future()).is_none());
    key.pots[0].eligible_player_ids.push("missing".into());
    assert!(enumerate(key, future()).is_none());

    let mut room = flop();
    room.revealed_all = false;
    assert!(PublicRunout::capture(&room).is_none());
    room.revealed_all = true;
    room.acting_seat = Some(1);
    assert!(PublicRunout::capture(&room).is_none());
    room.acting_seat = None;
    let first = room.seats[0].clone().unwrap();
    room.players_by_id.get_mut(&first).unwrap().cards.pop();
    assert!(PublicRunout::capture(&room).is_none());
}

#[test]
fn public_equity_no_private_cards_or_rng_and_export() {
    let mut room = flop();
    let mut unchanged = room.clone();
    let mut modified = room.clone();
    let first = PublicRunout::capture(&room).unwrap();
    let folded = modified.seats[3].clone().unwrap();
    std::mem::swap(
        &mut modified.players_by_id.get_mut(&folded).unwrap().cards[0],
        &mut modified.deck[0],
    );
    modified.deck.reverse();
    let second = PublicRunout::capture(&modified).unwrap();
    assert_eq!(first, second);
    assert_eq!(first.shown.len(), 3);
    assert_eq!(first.pots.len(), 2);
    assert_eq!(first.pots[0].amount, 150);
    assert_eq!(first.pots[1].amount, 100);
    assert!(!first.pots[1]
        .eligible_player_ids
        .contains(&first.shown[0].player_id));
    let start = Instant::now();
    let result = enumerate(first.clone(), future()).unwrap();
    println!(
        "E1 flop: {} combinations, {:?} for three players and two pools",
        result.combinations,
        start.elapsed()
    );
    assert_eq!(result.combinations, 43 * 42 / 2);
    assert_eq!(result, enumerate(second, future()).unwrap());
    for pool in &result.shares {
        assert!((pool.iter().sum::<f64>() - 1.0).abs() < 1e-10);
    }
    if let Ok(path) = std::env::var("E1_FIXTURE") {
        let mut export = first.clone();
        for (index, shown) in export.shown.iter_mut().enumerate() {
            for pot in &mut export.pots {
                for id in &mut pot.eligible_player_ids {
                    if *id == shown.player_id {
                        *id = format!("P{index}");
                    }
                }
            }
            shown.player_id = format!("P{index}");
        }
        let mut value = serde_json::to_value(export).unwrap();
        for (i, shares) in result.shares.iter().enumerate() {
            value["pots"][i]["shares"] = serde_json::json!(shares);
        }
        std::fs::write(path, serde_json::to_string_pretty(&value).unwrap() + "\n").unwrap();
    }
    for _ in 0..3 {
        for r in [&mut room, &mut unchanged] {
            assert!(r.tick(r.next_wakeup_ms().unwrap()));
        }
        assert_eq!(room.community_cards, unchanged.community_cards);
        assert_eq!(room.showdown_results, unchanged.showdown_results);
    }
    assert!(PublicRunout::capture(&room).is_none());
}

#[test]
fn public_equity_worker_cache_stale_hand_and_expiry() {
    let mut desk = Desk::new();
    let mut r = flop();
    let flop = PublicRunout::capture(&r).unwrap();
    assert!(enumerate(flop.clone(), Instant::now()).is_none());
    let old = enumerate(flop.clone(), future()).unwrap();
    desk.poll(Some(flop.clone()));
    let cutoff = future();
    let a = loop {
        if let Some(a) = desk.poll(Some(flop.clone())) {
            break a;
        }
        assert!(Instant::now() < cutoff);
        std::thread::yield_now();
    };
    let b = desk.poll(Some(flop.clone())).unwrap();
    assert!(Arc::ptr_eq(&a, &b));
    assert!(r.tick(r.next_wakeup_ms().unwrap()));
    let turn = PublicRunout::capture(&r).unwrap();
    let new = enumerate(turn.clone(), future()).unwrap();
    assert_eq!(new.combinations, 42);
    desk.poll(Some(turn.clone()));
    desk.accept(new.clone(), future());
    desk.accept(old, future());
    assert_eq!(desk.result.as_deref(), Some(&new));
    for variant in ["room", "hand", "cards", "eligible"] {
        let mut stale = turn.clone();
        match variant {
            "room" => stale.room_code = "000000".into(),
            "hand" => stale.hand_number += 1,
            "cards" => stale.community_cards.swap(0, 1),
            _ => stale.pots[0].eligible_player_ids.swap(0, 1),
        }
        desk.current = Some(stale);
        desk.result = None;
        desk.accept(new.clone(), future());
        assert!(desk.result.is_none());
    }
    desk.current = Some(turn);
    desk.accept(new.clone(), Instant::now());
    assert!(desk.result.is_none());
    desk.poll(None);
    desk.accept(new, future());
    assert!(desk.result.is_none());
}
