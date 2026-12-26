use std::collections::{HashMap, HashSet};
use std::time::{SystemTime, UNIX_EPOCH};

use rand::Rng;
use rand::SeedableRng;
use rand_chacha::ChaCha20Rng;
use uuid::Uuid;

use crate::bot::{
    create_bot_style, create_character_style, decide_bot_action, mark_bot_hand_start, profile_of,
    update_bot_mood, BotDecisionInput, BotMoodEvent, BotStyle, BOT_NAMES,
};
use crate::cards::{create_deck, shuffle_deck};
use crate::evaluator::evaluate_best_hand;
use crate::pot::{calculate_pots, PlayerContribution};
use crate::types::{
    ActionLogEntry, ActionLogTone, ActionResult, BotLevel, BotStylePick, BotStyleSource, Card,
    EvaluatedHand, HandWinnerInfo, LastAction, LastActionType, PaceMode, PlayerActionPayload,
    PlayerActionType, PlayerStatus, PotView, PresentationCue, RoomConfig, RoomSnapshot,
    SeatPlayerView, SpectatorView, Street, WinnerEntry,
};

const DEFAULT_RUNOUT_STEP_MS: u64 = 2200;
// Deliberately independent of the presentation window in either mode.
const BOT_OVERLAP_CREDIT_MS: u64 = 2000;

#[derive(Debug, Clone, Copy)]
struct PresentedAction {
    cue: Option<PresentationCue>,
    seat: usize,
    duration_ms: u64,
    due: u64,
}
const MAX_ACTION_LOG: usize = 30;
const OFFLINE_TURN_MS: u64 = 30_000;
pub const CHARACTER_COUNT: u8 = BOT_NAMES.len() as u8;


pub fn system_time_ms() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_millis() as u64
}

#[derive(Debug, Clone)]
pub struct InternalPlayer {
    pub id: String,
    pub name: String,
    pub avatar_id: crate::AvatarId,
    pub character_id: u8,
    pub reconnect_token: String,
    pub seat_index: Option<usize>,
    pub chips: i64,
    pub total_buy_in: i64,
    pub pending_rebuy: i64,
    pub bet_this_street: i64,
    pub total_bet_this_hand: i64,
    pub status: PlayerStatus,
    pub connected: bool,
    pub cards: Vec<Card>,
    pub last_action: Option<LastAction>,
    pub has_shown_cards: bool,
    pub bot: Option<BotStyle>,
}

#[derive(Debug, Clone)]
pub struct AddPlayerParams {
    pub name: String,
    pub avatar_id: crate::AvatarId,
    pub character_id: Option<i64>,
    pub seat_index: Option<usize>,
    pub buy_in_amount: Option<i64>,
    pub is_host: bool,
    pub bot: Option<BotStyle>,
}

#[derive(Debug, Clone, Copy)]
pub struct PokerRoomOptions {
    /// Broadcast the completed action before advancing the turn or street.
    pub pace_actions: bool,
    pub runout_step_ms: u64,
    /// Optional millisecond override for accelerated simulations.
    pub next_hand_delay_ms: Option<u64>,
    /// Optional fixed bot thinking delay (ms) for deterministic / fast tests
    pub fixed_bot_think_ms: Option<u64>,
}

impl Default for PokerRoomOptions {
    fn default() -> Self {
        Self {
            pace_actions: true,
            runout_step_ms: DEFAULT_RUNOUT_STEP_MS,
            next_hand_delay_ms: None,
            fixed_bot_think_ms: None,
        }
    }
}

#[derive(Debug, Clone, Copy)]
struct TurnTimerState {
    deadline_ms: u64,
    expected_hand: u64,
    seat_index: usize,
}

#[derive(Debug, Clone, Copy)]
struct BotTimerState {
    fire_at_ms: u64,
    expected_hand: u64,
    seat_index: usize,
}

fn clamp_character(id: Option<i64>) -> u8 {
    match id {
        Some(n) if n >= 0 && n < CHARACTER_COUNT as i64 => n as u8,
        _ => 0,
    }
}

fn clean_bot_level(val: Option<&serde_json::Value>) -> BotLevel {
    val.and_then(|v| v.as_str())
        .and_then(BotLevel::parse_str)
        .unwrap_or(BotLevel::Normal)
}

fn style_for_bot(
    character_id: u8,
    level: BotLevel,
    style: Option<&serde_json::Value>,
    rng: &mut ChaCha20Rng,
) -> Result<BotStyle, String> {
    let pick = match style.and_then(|v| v.as_str()) {
        Some("character") => {
            return create_character_style(level, character_id, rng)
                .ok_or_else(|| "此角色不可用于机器人".into());
        }
        Some(value) => BotStylePick::parse_str(value).ok_or("未知机器人牌风")?,
        None => BotStylePick::Random,
    };
    Ok(create_bot_style(level, pick, rng))
}

fn sanitize_config(raw: RoomConfig) -> RoomConfig {
    let max_players = raw.max_players.clamp(2, 9);
    let initial_chips = if raw.initial_chips == 0 {
        2000
    } else {
        raw.initial_chips.clamp(100, 10_000_000)
    };
    let small_blind = if raw.small_blind == 0 {
        10
    } else {
        raw.small_blind.clamp(1, initial_chips / 2)
    };
    let big_blind_raw = if raw.big_blind == 0 {
        small_blind * 2
    } else {
        raw.big_blind
    };
    let big_blind = big_blind_raw.clamp(small_blind * 2, initial_chips);
    let ante = raw.ante.clamp(0, big_blind);
    let turn_seconds = raw.turn_seconds.min(120);

    RoomConfig {
        pace_mode: raw.pace_mode,
        max_players,
        initial_chips,
        small_blind,
        big_blind,
        ante,
        turn_seconds,
        next_hand_seconds: raw.next_hand_seconds.clamp(3, 15),
    }
}

#[derive(Clone)]
pub struct PokerRoom {
    pub practice: bool,
    pub room_code: String,
    pub config: RoomConfig,
    pub host_id: String,
    pub hand_number: u64,
    pub street: Street,
    pub dealer_seat: Option<usize>,
    pub sb_seat: Option<usize>,
    pub bb_seat: Option<usize>,
    pub acting_seat: Option<usize>,
    pub turn_id: u64,
    pub turn_deadline: Option<u64>,
    pub turn_duration_ms: Option<u64>,
    pub community_cards: Vec<Card>,
    pub current_highest_bet: i64,
    pub min_raise_increment: i64,
    pub showdown_results: Option<Vec<HandWinnerInfo>>,
    pub next_hand_at: Option<u64>,
    pub action_log: Vec<ActionLogEntry>,

    players_by_id: HashMap<String, InternalPlayer>,
    player_order: Vec<String>,
    token_to_player_id: HashMap<String, String>,
    seats: Vec<Option<String>>,
    deck: Vec<Card>,
    acted_player_ids: HashSet<String>,
    full_raise_lockout_ids: HashSet<String>,
    revealed_all: bool,
    is_runout_in_progress: bool,
    hand_winner_ids: HashSet<String>,
    paused_for_no_humans: bool,
    log_seq: u64,

    turn_timer: Option<TurnTimerState>,
    bot_timer: Option<BotTimerState>,
    pending_action: Option<PresentedAction>,
    raised_on_street: bool,
    runout_timer_ms: Option<u64>,
    next_hand_timer_ms: Option<u64>,

    options: PokerRoomOptions,
    rng: ChaCha20Rng,
    bot_rng: ChaCha20Rng,
}

impl PokerRoom {
    pub fn new(room_code: String, config: RoomConfig, options: PokerRoomOptions) -> Self {
        let cfg = sanitize_config(config);
        let seats = vec![None; cfg.max_players];
        Self {
            practice: true,
            room_code,
            config: cfg,
            host_id: String::new(),
            hand_number: 0,
            street: Street::Waiting,
            dealer_seat: None,
            sb_seat: None,
            bb_seat: None,
            acting_seat: None,
            turn_id: 0,
            turn_deadline: None,
            turn_duration_ms: None,
            community_cards: Vec::new(),
            current_highest_bet: 0,
            min_raise_increment: 0,
            showdown_results: None,
            next_hand_at: None,
            action_log: Vec::new(),
            players_by_id: HashMap::new(),
            player_order: Vec::new(),
            token_to_player_id: HashMap::new(),
            seats,
            deck: Vec::new(),
            acted_player_ids: HashSet::new(),
            full_raise_lockout_ids: HashSet::new(),
            revealed_all: false,
            is_runout_in_progress: false,
            hand_winner_ids: HashSet::new(),
            paused_for_no_humans: false,
            log_seq: 0,
            turn_timer: None,
            bot_timer: None,
            pending_action: None,
            raised_on_street: false,
            runout_timer_ms: None,
            next_hand_timer_ms: None,
            options,
            rng: ChaCha20Rng::from_entropy(),
            bot_rng: ChaCha20Rng::from_entropy(),
        }
    }

    pub fn with_seed(mut self, seed: u64) -> Self {
        self.rng = ChaCha20Rng::seed_from_u64(seed);
        // Keep the original synthetic deal stream. Bot decisions, timing and
        // mood draws must never change subsequent deals.
        self.bot_rng = self.rng.clone();
        self.bot_rng.set_stream(1);
        self
    }

    pub fn get_player(&self, player_id: &str) -> Option<&InternalPlayer> {
        self.players_by_id.get(player_id)
    }

    pub fn seat_counts(&self) -> (usize, usize) {
        let occupied = self.seats.iter().flatten();
        let bots = occupied
            .clone()
            .filter(|id| self.get_player(id).is_some_and(|p| p.bot.is_some()))
            .count();
        (occupied.count(), bots)
    }

    /// Humans in the room; bots alone don't keep a room alive.
    pub fn get_human_count(&self) -> usize {
        self.players_by_id
            .values()
            .filter(|p| p.bot.is_none())
            .count()
    }

    pub fn has_connected_human(&self) -> bool {
        self.players_by_id
            .values()
            .any(|p| p.bot.is_none() && p.connected)
    }

    pub fn all_human_ids(&self) -> Vec<String> {
        self.players_by_id
            .values()
            .filter(|p| p.bot.is_none())
            .map(|p| p.id.clone())
            .collect()
    }

    /// Earliest scheduled timer wakeup timestamp (epoch ms), if any.
    pub fn next_wakeup_ms(&self) -> Option<u64> {
        [
            self.turn_timer.map(|t| t.deadline_ms),
            self.bot_timer.map(|t| t.fire_at_ms),
            self.pending_action.map(|action| action.due),
            self.runout_timer_ms,
            self.next_hand_timer_ms,
        ]
        .into_iter()
        .flatten()
        .min()
    }

    /// Advance all timers due at or before `now_ms`. Returns true if state changed and should be broadcast.
    pub fn tick(&mut self, now_ms: u64) -> bool {
        let mut changed = false;

        if let Some(action) = self.pending_action {
            if now_ms >= action.due {
                self.pending_action = None;
                self.advance_after_action(action.seat, now_ms);
                changed = true;
            }
        }

        // 1. Runout step
        if let Some(due) = self.runout_timer_ms {
            if now_ms >= due {
                self.runout_timer_ms = None;
                self.step_all_in_runout(now_ms);
                changed = true;
            }
        }

        // 2. Next hand auto-deal
        if let Some(due) = self.next_hand_timer_ms {
            if now_ms >= due {
                self.next_hand_timer_ms = None;
                if !self.has_connected_human() || (!self.ready_for_next_hand() && self.waiting_for_reconnect()) {
                    self.paused_for_no_humans = true;
                    self.next_hand_at = None;
                } else {
                    self.start_next_hand(now_ms);
                }
                changed = true;
            }
        }

        // 3. Bot action
        if let Some(bt) = self.bot_timer {
            if now_ms >= bt.fire_at_ms {
                self.bot_timer = None;
                if self.hand_number == bt.expected_hand && self.acting_seat == Some(bt.seat_index) {
                    if let Some(bot_id) = self.seats[bt.seat_index].clone() {
                        if self
                            .players_by_id
                            .get(&bot_id)
                            .map_or(false, |p| p.bot.is_some())
                        {
                            self.run_bot_turn(&bot_id, now_ms);
                            changed = true;
                        }
                    }
                }
            }
        }

        // 4. Turn timeout
        if let Some(tt) = self.turn_timer {
            if now_ms >= tt.deadline_ms {
                self.turn_timer = None;
                if self.hand_number == tt.expected_hand
                    && self.acting_seat == Some(tt.seat_index)
                    && self.street != Street::Waiting
                    && self.street != Street::Showdown
                {
                    if let Some(pid) = self.seats[tt.seat_index].clone() {
                        if let Some(player) = self.players_by_id.get(&pid) {
                            let to_call = (self.current_highest_bet - player.bet_this_street).max(0);
                            let name = player.name.clone();
                            let action_type = if to_call == 0 {
                                PlayerActionType::Check
                            } else {
                                PlayerActionType::Fold
                            };
                            self.add_log(
                                format!(
                                    "{} 思考超时，系统自动{}",
                                    name,
                                    if to_call == 0 { "过牌" } else { "弃牌" }
                                ),
                                ActionLogTone::Danger,
                                now_ms,
                            );
                            let _ = self.handle_action(
                                &pid,
                                PlayerActionPayload {
                                    action_type,
                                    raise_to: None,
                                },
                                now_ms,
                            );
                            changed = true;
                        }
                    }
                }
            }
        }

        changed
    }

    fn clear_timers(&mut self) {
        self.turn_timer = None;
        self.bot_timer = None;
        self.pending_action = None;
        self.runout_timer_ms = None;
        self.next_hand_timer_ms = None;
        self.turn_deadline = None;
        self.turn_duration_ms = None;
    }

    fn clear_turn_timer(&mut self) {
        self.bot_timer = None;
        self.turn_timer = None;
        self.turn_deadline = None;
        self.turn_duration_ms = None;
    }

    fn add_log(&mut self, text: impl Into<String>, tone: ActionLogTone, now_ms: u64) {
        self.log_seq += 1;
        self.action_log.insert(
            0,
            ActionLogEntry {
                id: format!("{now_ms}-{}", self.log_seq),
                text: text.into(),
                timestamp: now_ms,
                tone,
            },
        );
        if self.action_log.len() > MAX_ACTION_LOG {
            self.action_log.truncate(MAX_ACTION_LOG);
        }
    }

    pub fn add_player(&mut self, params: AddPlayerParams, now_ms: u64) -> InternalPlayer {
        let trimmed = params.name.trim();
        let clean_name: String = if trimmed.is_empty() {
            "玩家".to_string()
        } else {
            trimmed.chars().take(16).collect()
        };

        let player_id = Uuid::new_v4().to_string();
        let token_bytes: [u8; 16] = self.rng.gen();
        let reconnect_token: String = token_bytes.iter().map(|b| format!("{b:02x}")).collect();

        let target_seat = if let Some(idx) = params.seat_index {
            if idx < self.config.max_players && self.seats[idx].is_none() {
                Some(idx)
            } else {
                self.seats.iter().position(|s| s.is_none())
            }
        } else {
            self.seats.iter().position(|s| s.is_none())
        };

        let buy_in = params
            .buy_in_amount
            .unwrap_or(self.config.initial_chips)
            .clamp(self.config.big_blind, 10_000_000);

        let is_bot = params.bot.is_some();
        let player = InternalPlayer {
            id: player_id.clone(),
            name: clean_name.clone(),
            avatar_id: if params.avatar_id.valid() {
                params.avatar_id
            } else {
                crate::AvatarId::default()
            },
            character_id: clamp_character(params.character_id),
            reconnect_token: reconnect_token.clone(),
            seat_index: target_seat,
            chips: if target_seat.is_some() { buy_in } else { 0 },
            total_buy_in: if target_seat.is_some() { buy_in } else { 0 },
            pending_rebuy: 0,
            bet_this_street: 0,
            total_bet_this_hand: 0,
            status: PlayerStatus::WaitingNextHand,
            connected: true,
            cards: Vec::new(),
            last_action: None,
            has_shown_cards: false,
            bot: params.bot,
        };

        self.players_by_id.insert(player_id.clone(), player.clone());
        self.player_order.push(player_id.clone());
        if !is_bot {
            self.token_to_player_id
                .insert(reconnect_token, player_id.clone());
        }

        if !is_bot && (params.is_host || self.host_id.is_empty()) {
            self.host_id = player_id.clone();
        }

        if let Some(seat) = target_seat {
            self.seats[seat] = Some(player_id);
            self.add_log(
                format!("{clean_name} 携带 {buy_in} 筹码入座 {} 号位", seat + 1),
                ActionLogTone::Gold,
                now_ms,
            );
        } else {
            self.add_log(
                format!("{clean_name} 加入房间观战"),
                ActionLogTone::Normal,
                now_ms,
            );
        }

        self.resume_if_ready(now_ms);
        player
    }

    fn resume_if_ready(&mut self, now_ms: u64) {
        if self.paused_for_no_humans && self.has_connected_human()
            && (self.ready_for_next_hand() || !self.waiting_for_reconnect())
        {
            self.paused_for_no_humans = false;
            self.schedule_next_hand(now_ms);
        }
    }

    fn waiting_for_reconnect(&self) -> bool {
        self.players_by_id.values().any(|p| {
            !p.connected && p.seat_index.is_some() && (p.chips > 0 || p.pending_rebuy > 0)
        })
    }

    fn ready_for_next_hand(&self) -> bool {
        self.players_by_id.values().filter(|p| {
            p.seat_index.is_some() && p.connected &&
                (p.chips > 0 || p.pending_rebuy > 0 || p.bot.is_some())
        }).take(2).count() == 2
    }

    pub fn reconnect_player(
        &mut self,
        reconnect_token: &str,
        now_ms: u64,
    ) -> Option<InternalPlayer> {
        let player_id = self.token_to_player_id.get(reconnect_token)?.clone();
        // A reconnect and the timer wake can be ready on the same actor poll.
        // Resolve an expired turn before building the reconnect snapshot. Only
        // an early return to an untimed seat cancels its disconnect grace.
        if let Some(timer) = self.turn_timer {
            if self.seats[timer.seat_index].as_ref() == Some(&player_id) {
                if now_ms >= timer.deadline_ms {
                    self.tick(now_ms);
                } else if self.config.turn_seconds == 0 {
                    self.clear_turn_timer();
                }
            }
        }
        let player = self.players_by_id.get_mut(&player_id)?;
        player.connected = true;
        let cloned = player.clone();
        self.resume_if_ready(now_ms);
        Some(cloned)
    }

    /// Picks an empty seat that spreads players evenly around the table ring
    /// (maximizing minimum circular distance, then total distance, to occupied seats).
    fn find_balanced_empty_seat(&self) -> Option<usize> {
        let n = self.seats.len();
        let occupied: Vec<usize> = self
            .seats
            .iter()
            .enumerate()
            .filter_map(|(i, s)| s.as_ref().map(|_| i))
            .collect();
        if occupied.is_empty() {
            return (n > 0).then_some(0);
        }
        let mut best: Option<(usize, usize, usize)> = None; // (min_dist, sum_dist, seat_idx)
        for i in 0..n {
            if self.seats[i].is_some() {
                continue;
            }
            let mut min_d = usize::MAX;
            let mut sum_d = 0usize;
            for &occ in &occupied {
                let diff = i.abs_diff(occ);
                let cd = diff.min(n - diff);
                if cd < min_d {
                    min_d = cd;
                }
                sum_d += cd;
            }
            match best {
                None => best = Some((min_d, sum_d, i)),
                Some((bm, bs, _)) if (min_d, sum_d) > (bm, bs) => {
                    best = Some((min_d, sum_d, i));
                }
                _ => {}
            }
        }
        best.map(|(_, _, idx)| idx)
    }

    pub fn add_bot(
        &mut self,
        requester_id: &str,
        seat_index: Option<usize>,
        level: Option<&serde_json::Value>,
        style: Option<&serde_json::Value>,
        now_ms: u64,
    ) -> Result<String, String> {
        if requester_id != self.host_id {
            return Err("只有房主可以添加机器人".to_string());
        }
        let seat = match seat_index {
            Some(idx) if idx < self.config.max_players => Some(idx),
            Some(_) => None,
            None => self.find_balanced_empty_seat(),
        };
        let seat = match seat {
            Some(s) if self.seats[s].is_none() => s,
            _ => {
                return Err(if seat_index.is_none() {
                    "座位已满".to_string()
                } else {
                    "该座位已被占用".to_string()
                });
            }
        };

        let taken: HashSet<&str> = self
            .players_by_id
            .values()
            .map(|p| p.name.as_str())
            .collect();
        let avatar_id = crate::AvatarId::Legacy(self.bot_rng.gen_range(0..crate::AVATAR_COUNT));
        // Fill distinct roles first. Larger tables may reuse a role.
        let available: Vec<u8> = (0..CHARACTER_COUNT)
            .filter(|id| !self.players_by_id.values().any(|p| p.character_id == *id))
            .collect();
        let character_id = if available.is_empty() {
            self.bot_rng.gen_range(0..CHARACTER_COUNT)
        } else {
            available[self.bot_rng.gen_range(0..available.len())]
        } as i64;
        let role = BOT_NAMES[character_id as usize];
        let mut name = role.to_owned();
        let mut suffix = 2;
        while taken.contains(name.as_str()) {
            name = format!("{role}·{suffix}");
            suffix += 1;
        }
        let bot_style = style_for_bot(
            character_id as u8,
            clean_bot_level(level),
            style,
            &mut self.bot_rng,
        )?;

        let bot = self.add_player(
            AddPlayerParams {
                name,
                avatar_id,
                character_id: Some(character_id),
                seat_index: Some(seat),
                buy_in_amount: Some(self.config.initial_chips),
                is_host: false,
                bot: Some(bot_style),
            },
            now_ms,
        );
        Ok(bot.id)
    }

    pub fn configure_bot(
        &mut self,
        requester_id: &str,
        bot_id: &str,
        level: Option<&serde_json::Value>,
        style: Option<&serde_json::Value>,
        now_ms: u64,
    ) -> ActionResult {
        if requester_id != self.host_id {
            return ActionResult::err("只有房主可以调整机器人");
        }
        let Some(bot) = self.players_by_id.get(bot_id) else {
            return ActionResult::err("该玩家不是机器人");
        };
        let Some(previous) = bot.bot.as_ref() else {
            return ActionResult::err("该玩家不是机器人");
        };
        let level = level.map_or(previous.level, |v| clean_bot_level(Some(v)));
        // A difficulty-only change retains personality, mood and individual variation.
        let new_style = if style.is_none()
            || (previous.source == BotStyleSource::Character
                && style.and_then(|s| s.as_str()) == Some("character"))
        {
            let mut retained = previous.clone();
            retained.set_level(level);
            retained
        } else {
            match style_for_bot(bot.character_id, level, style, &mut self.bot_rng) {
                Ok(selected) => selected,
                Err(error) => return ActionResult::err(error),
            }
        };
        let log_text = {
            let bot_mut = self.players_by_id.get_mut(bot_id).unwrap();
            let msg = format!(
                "{} 调整为 {}·{}",
                bot_mut.name,
                new_style.level.label_zh(),
                if new_style.source == BotStyleSource::Character {
                    "角色牌风"
                } else {
                    new_style.style_id.label_zh()
                }
            );
            bot_mut.bot = Some(new_style);
            msg
        };
        self.add_log(log_text, ActionLogTone::Gold, now_ms);
        ActionResult::ok()
    }

    pub fn remove_bot(
        &mut self,
        requester_id: &str,
        bot_id: &str,
        now_ms: u64,
    ) -> ActionResult {
        if requester_id != self.host_id {
            return ActionResult::err("只有房主可以移除机器人");
        }
        if !self
            .players_by_id
            .get(bot_id)
            .map_or(false, |p| p.bot.is_some())
        {
            return ActionResult::err("该玩家不是机器人");
        }
        self.leave_room(bot_id, now_ms)
    }

    pub fn set_player_disconnected(&mut self, player_id: &str) -> bool {
        self.disconnect_at(player_id, system_time_ms())
    }

    pub fn disconnect_at(&mut self, player_id: &str, now_ms: u64) -> bool {
        let Some(p) = self.players_by_id.get_mut(player_id) else { return false };
        if !p.connected { return false; }
        p.connected = false;
        if let Some(seat) = p.seat_index {
            if self.acting_seat == Some(seat) && self.turn_timer.is_none() {
                self.arm_turn_timer(seat, now_ms, OFFLINE_TURN_MS);
            }
        }
        true
    }

    pub fn leave_room(&mut self, player_id: &str, now_ms: u64) -> ActionResult {
        let Some(player_snapshot) = self.players_by_id.get(player_id).cloned() else {
            return ActionResult::err("玩家不在房间内");
        };

        if let Some(seat_idx) = player_snapshot.seat_index {
            if self.street != Street::Waiting
                && self.street != Street::Showdown
                && player_snapshot.status == PlayerStatus::Active
            {
                if self.acting_seat == Some(seat_idx) {
                    let _ = self.handle_action(
                        player_id,
                        PlayerActionPayload {
                            action_type: PlayerActionType::Fold,
                            raise_to: None,
                        },
                        now_ms,
                    );
                } else if let Some(p) = self.players_by_id.get_mut(player_id) {
                    p.status = PlayerStatus::Folded;
                    let pname = p.name.clone();
                    self.add_log(format!("{pname} 离开房间并弃牌"), ActionLogTone::Normal, now_ms);
                }
            }
            self.seats[seat_idx] = None;
        }

        self.players_by_id.remove(player_id);
        self.player_order.retain(|id| id != player_id);
        self.token_to_player_id
            .remove(&player_snapshot.reconnect_token);
        self.add_log(
            format!("{} 离开了房间", player_snapshot.name),
            ActionLogTone::Normal,
            now_ms,
        );

        if self.host_id == player_id {
            let next_host = self
                .player_order
                .iter()
                .filter_map(|id| self.players_by_id.get(id))
                .find(|p| p.bot.is_none() && p.connected)
                .or_else(|| {
                    self.player_order
                        .iter()
                        .filter_map(|id| self.players_by_id.get(id))
                        .find(|p| p.bot.is_none())
                })
                .map(|p| (p.id.clone(), p.name.clone()));

            if let Some((new_id, new_name)) = next_host {
                self.host_id = new_id;
                self.add_log(format!("{new_name} 成为新房主"), ActionLogTone::Gold, now_ms);
            } else {
                self.host_id.clear();
            }
        }

        if self.get_human_count() == 0 {
            self.clear_timers();
            return ActionResult::ok();
        }

        if self.street != Street::Waiting && self.street != Street::Showdown {
            self.check_post_removal_progress(now_ms);
        }
        self.resume_if_ready(now_ms);

        ActionResult::ok()
    }

    pub fn sit_down(
        &mut self,
        player_id: &str,
        seat_index: usize,
        buy_in_amount: Option<i64>,
        now_ms: u64,
    ) -> ActionResult {
        if !self.players_by_id.contains_key(player_id) {
            return ActionResult::err("玩家不存在");
        }
        if seat_index >= self.config.max_players {
            return ActionResult::err("座位号无效");
        }
        if self.seats[seat_index].is_some() {
            return ActionResult::err("该座位已被占用");
        }
        if self.players_by_id[player_id].seat_index.is_some() {
            return ActionResult::err("您已经在座位上了");
        }

        let buy_in = buy_in_amount
            .unwrap_or(self.config.initial_chips)
            .clamp(self.config.big_blind, 10_000_000);

        let name = {
            let p = self.players_by_id.get_mut(player_id).unwrap();
            p.seat_index = Some(seat_index);
            p.chips = buy_in;
            p.total_buy_in += buy_in;
            p.pending_rebuy = 0;
            p.bet_this_street = 0;
            p.total_bet_this_hand = 0;
            p.cards.clear();
            p.status = PlayerStatus::WaitingNextHand;
            p.name.clone()
        };
        self.seats[seat_index] = Some(player_id.to_string());
        self.add_log(
            format!("{name} 携带 {buy_in} 筹码入座 {} 号位", seat_index + 1),
            ActionLogTone::Gold,
            now_ms,
        );
        self.resume_if_ready(now_ms);
        ActionResult::ok()
    }

    pub fn stand_up(&mut self, player_id: &str, now_ms: u64) -> ActionResult {
        let Some(snap) = self.players_by_id.get(player_id).cloned() else {
            return ActionResult::err("玩家不存在");
        };
        let Some(seat_idx) = snap.seat_index else {
            return ActionResult::err("当前已在观战席");
        };

        let in_active_hand = self.street != Street::Waiting
            && self.street != Street::Showdown
            && matches!(snap.status, PlayerStatus::Active | PlayerStatus::Allin);

        if in_active_hand && snap.status == PlayerStatus::Allin {
            return ActionResult::err("已全下的玩家需等待本局结算后离座");
        }

        if in_active_hand && snap.status == PlayerStatus::Active {
            if self.acting_seat == Some(seat_idx) {
                let _ = self.handle_action(
                    player_id,
                    PlayerActionPayload {
                        action_type: PlayerActionType::Fold,
                        raise_to: None,
                    },
                    now_ms,
                );
            } else if let Some(p) = self.players_by_id.get_mut(player_id) {
                p.status = PlayerStatus::Folded;
            }
        }

        self.seats[seat_idx] = None;
        if let Some(p) = self.players_by_id.get_mut(player_id) {
            p.seat_index = None;
            p.cards.clear();
            p.bet_this_street = 0;
            p.total_bet_this_hand = 0;
            p.status = PlayerStatus::WaitingNextHand;
        }
        self.add_log(format!("{} 起身观战", snap.name), ActionLogTone::Normal, now_ms);

        if self.street != Street::Waiting && self.street != Street::Showdown {
            self.check_post_removal_progress(now_ms);
        }

        ActionResult::ok()
    }

    pub fn buy_chips(&mut self, player_id: &str, amount: i64, now_ms: u64) -> ActionResult {
        let Some(snap) = self.players_by_id.get(player_id).cloned() else {
            return ActionResult::err("玩家不存在");
        };
        if snap.seat_index.is_none() {
            return ActionResult::err("请先选择空座位入座");
        }
        if amount < self.config.big_blind {
            return ActionResult::err(format!(
                "单次购买筹码不能少于大盲注 ({})",
                self.config.big_blind
            ));
        }
        if amount > 10_000_000 {
            return ActionResult::err("单次购买筹码过多");
        }

        let immediate = matches!(self.street, Street::Waiting | Street::Showdown)
            || matches!(
                snap.status,
                PlayerStatus::WaitingNextHand | PlayerStatus::Busted
            );

        let p = self.players_by_id.get_mut(player_id).unwrap();
        p.total_buy_in += amount;
        let pname = p.name.clone();
        if immediate {
            p.chips += amount;
            if p.status == PlayerStatus::Busted {
                p.status = PlayerStatus::WaitingNextHand;
            }
            self.add_log(
                format!("{pname} 购买了 {amount} 筹码（已到账）"),
                ActionLogTone::Gold,
                now_ms,
            );
        } else {
            p.pending_rebuy += amount;
            self.add_log(
                format!("{pname} 预约购买 {amount} 筹码（下局生效）"),
                ActionLogTone::Gold,
                now_ms,
            );
        }
        self.resume_if_ready(now_ms);
        ActionResult::ok()
    }

    pub fn set_character(&mut self, player_id: &str, character_id: i64) -> ActionResult {
        let Some(p) = self.players_by_id.get_mut(player_id) else {
            return ActionResult::err("玩家不存在");
        };
        p.character_id = clamp_character(Some(character_id));
        ActionResult::ok()
    }

    pub fn start_game(&mut self, player_id: &str, now_ms: u64) -> ActionResult {
        if player_id != self.host_id {
            return ActionResult::err("只有房主可以开始游戏");
        }
        if !matches!(self.street, Street::Waiting | Street::Showdown) {
            return ActionResult::err("牌局正在进行中");
        }
        // A host restart must not skip the public result window.
        if self.street == Street::Showdown && self.next_hand_at.is_some_and(|due| now_ms < due) {
            return ActionResult::err("本手结算中，请等待下一手");
        }
        if !self.ready_for_next_hand() || !self.start_next_hand(now_ms) {
            return ActionResult::err("至少需要 2 名在线且持有筹码的入座玩家才能开局");
        }
        ActionResult::ok()
    }

    pub fn show_cards(&mut self, player_id: &str, now_ms: u64) -> ActionResult {
        let Some(p) = self.players_by_id.get_mut(player_id) else {
            return ActionResult::err("玩家不存在");
        };
        if self.street != Street::Showdown {
            return ActionResult::err("仅在结算阶段可亮牌");
        }
        if p.cards.len() != 2 {
            return ActionResult::err("当前没有可亮出的底牌");
        }
        p.has_shown_cards = true;
        let pname = p.name.clone();
        self.add_log(format!("{pname} 主动亮出了底牌"), ActionLogTone::Gold, now_ms);
        ActionResult::ok()
    }

    pub fn start_next_hand(&mut self, now_ms: u64) -> bool {
        self.clear_timers();
        self.is_runout_in_progress = false;
        self.revealed_all = false;
        self.showdown_results = None;
        self.next_hand_at = None;
        self.hand_winner_ids.clear();
        self.paused_for_no_humans = false;
        self.community_cards.clear();
        self.acted_player_ids.clear();
        self.full_raise_lockout_ids.clear();
        self.current_highest_bet = 0;
        self.raised_on_street = false;
        self.min_raise_increment = self.config.big_blind;

        let seated_ids: Vec<String> = self.seats.iter().filter_map(|s| s.clone()).collect();
        let mut mood_logs: Vec<(String, ActionLogTone)> = Vec::new();
        for pid in seated_ids {
            if let Some(p) = self.players_by_id.get_mut(&pid) {
                if p.pending_rebuy > 0 {
                    p.chips += p.pending_rebuy;
                    p.pending_rebuy = 0;
                }
                p.bet_this_street = 0;
                p.total_bet_this_hand = 0;
                p.cards.clear();
                p.last_action = None;
                p.has_shown_cards = false;

                if let Some(ref mut bot_style) = p.bot {
                    let event = update_bot_mood(
                        bot_style,
                        p.chips,
                        self.config.big_blind,
                        &mut self.bot_rng,
                    );
                    if let Some(ev) =
                        event.filter(|_| bot_style.source != BotStyleSource::Character)
                    {
                        let lines: &[&str] = match ev {
                            BotMoodEvent::Tilted => {
                                &["输红了眼", "有点上头了", "脸色不太好看", "把筹码拍得啪啪响"]
                            }
                            BotMoodEvent::Calmed => &["冷静下来了", "深呼吸，回过神来", "不再赌气了"],
                            BotMoodEvent::Hot => &["手感正热", "越打越来劲", "哼起了小曲"],
                        };
                        let line = lines[self.bot_rng.gen_range(0..lines.len())];
                        let tone = if ev == BotMoodEvent::Tilted {
                            ActionLogTone::Danger
                        } else {
                            ActionLogTone::Normal
                        };
                        mood_logs.push((format!("{} {line}", p.name), tone));
                    }
                    if p.chips <= 0 {
                        p.chips = self.config.initial_chips;
                        p.total_buy_in += self.config.initial_chips;
                        mood_logs.push((
                            format!("{} 补充了 {} 筹码", p.name, self.config.initial_chips),
                            ActionLogTone::Gold,
                        ));
                    }
                    mark_bot_hand_start(bot_style, p.chips);
                }

                p.status = if p.chips > 0 {
                    PlayerStatus::WaitingNextHand
                } else {
                    PlayerStatus::Busted
                };
            }
        }
        for (text, tone) in mood_logs {
            self.add_log(text, tone, now_ms);
        }

        let eligible_seats = self.get_eligible_seat_indices();
        if eligible_seats.len() < 2 {
            self.street = Street::Waiting;
            self.acting_seat = None;
            self.sb_seat = None;
            self.bb_seat = None;
            self.add_log(
                "在线且持有筹码的入座玩家不足 2 人，等待重连、入座或补充筹码",
                ActionLogTone::Normal,
                now_ms,
            );
            return false;
        }

        self.hand_number += 1;

        let dealer = match self.dealer_seat {
            None => eligible_seats[0],
            Some(prev) => Self::find_next_in_list(&eligible_seats, prev),
        };
        self.dealer_seat = Some(dealer);

        let (sb_seat, bb_seat) = if eligible_seats.len() == 2 {
            (dealer, Self::find_next_in_list(&eligible_seats, dealer))
        } else {
            let sb = Self::find_next_in_list(&eligible_seats, dealer);
            let bb = Self::find_next_in_list(&eligible_seats, sb);
            (sb, bb)
        };
        self.sb_seat = Some(sb_seat);
        self.bb_seat = Some(bb_seat);

        let deck = create_deck();
        self.deck = shuffle_deck(&deck, |max| self.rng.gen_range(0..max));

        for &s_idx in &eligible_seats {
            let pid = self.seats[s_idx].as_ref().unwrap().clone();
            let c1 = self.deck.pop().unwrap();
            let c2 = self.deck.pop().unwrap();
            let p = self.players_by_id.get_mut(&pid).unwrap();
            p.status = PlayerStatus::Active;
            p.cards = vec![c1, c2];
        }

        if self.config.ante > 0 {
            for &s_idx in &eligible_seats {
                let pid = self.seats[s_idx].as_ref().unwrap().clone();
                let p = self.players_by_id.get_mut(&pid).unwrap();
                let ante_paid = p.chips.min(self.config.ante);
                p.chips -= ante_paid;
                p.total_bet_this_hand += ante_paid;
                if p.chips == 0 {
                    p.status = PlayerStatus::Allin;
                }
            }
        }

        let sb_pid = self.seats[sb_seat].as_ref().unwrap().clone();
        let sb_posted = {
            let p = self.players_by_id.get_mut(&sb_pid).unwrap();
            let posted = p.chips.min(self.config.small_blind);
            p.chips -= posted;
            p.bet_this_street += posted;
            p.total_bet_this_hand += posted;
            p.last_action = Some(LastAction {
                action_type: LastActionType::Sb,
                amount: Some(posted),
                hand_id: self.hand_number,
            });
            if p.chips == 0 {
                p.status = PlayerStatus::Allin;
            }
            posted
        };

        let bb_pid = self.seats[bb_seat].as_ref().unwrap().clone();
        let bb_posted = {
            let p = self.players_by_id.get_mut(&bb_pid).unwrap();
            let posted = p.chips.min(self.config.big_blind);
            p.chips -= posted;
            p.bet_this_street += posted;
            p.total_bet_this_hand += posted;
            p.last_action = Some(LastAction {
                action_type: LastActionType::Bb,
                amount: Some(posted),
                hand_id: self.hand_number,
            });
            if p.chips == 0 {
                p.status = PlayerStatus::Allin;
            }
            posted
        };

        self.current_highest_bet = sb_posted.max(bb_posted);
        self.min_raise_increment = self.config.big_blind;
        self.street = Street::Preflop;
        self.add_log(
            format!("第 {} 手牌开始", self.hand_number),
            ActionLogTone::Gold,
            now_ms,
        );

        let first_from = if eligible_seats.len() == 2 {
            dealer as isize - 1
        } else {
            bb_seat as isize
        };
        if let Some(next_seat) = self.find_next_acting_seat(first_from) {
            self.set_acting_seat(next_seat, now_ms);
        } else {
            self.begin_all_in_runout(now_ms);
        }

        true
    }

    pub fn handle_action(
        &mut self,
        player_id: &str,
        payload: PlayerActionPayload,
        now_ms: u64,
    ) -> ActionResult {
        if matches!(self.street, Street::Waiting | Street::Showdown) || self.is_runout_in_progress
        {
            return ActionResult::err("当前阶段无法操作");
        }
        let Some(acting_seat) = self.acting_seat else {
            return ActionResult::err("当前没有等待行动的座位");
        };
        let Some(snap) = self.players_by_id.get(player_id).cloned() else {
            return ActionResult::err("尚未轮到您行动");
        };
        if snap.seat_index != Some(acting_seat) {
            return ActionResult::err("尚未轮到您行动");
        }
        if snap.status != PlayerStatus::Active {
            return ActionResult::err("当前状态无法行动");
        }

        let to_call = (self.current_highest_bet - snap.bet_this_street).max(0);
        let max_total = snap.bet_this_street + snap.chips;
        let min_raise_to = self.current_highest_bet + self.min_raise_increment;

        let previous_bet = self.current_highest_bet;
        match payload.action_type {
            PlayerActionType::Fold => {
                let p = self.players_by_id.get_mut(player_id).unwrap();
                p.status = PlayerStatus::Folded;
                p.last_action = Some(LastAction {
                    action_type: LastActionType::Fold,
                    amount: None,
                    hand_id: self.hand_number,
                });
                self.acted_player_ids.insert(player_id.to_string());
                self.add_log(format!("{} 弃牌", snap.name), ActionLogTone::Normal, now_ms);
            }

            PlayerActionType::Check => {
                if to_call > 0 {
                    return ActionResult::err(format!("需跟注 {to_call} 才能继续，无法过牌"));
                }
                let p = self.players_by_id.get_mut(player_id).unwrap();
                p.last_action = Some(LastAction {
                    action_type: LastActionType::Check,
                    amount: None,
                    hand_id: self.hand_number,
                });
                self.acted_player_ids.insert(player_id.to_string());
                self.add_log(format!("{} 过牌", snap.name), ActionLogTone::Normal, now_ms);
            }

            PlayerActionType::Call => {
                if to_call <= 0 {
                    return ActionResult::err("当前无需跟注，请选择过牌或加注");
                }
                let paid = snap.chips.min(to_call);
                let p = self.players_by_id.get_mut(player_id).unwrap();
                p.chips -= paid;
                p.bet_this_street += paid;
                p.total_bet_this_hand += paid;
                let bet_after = p.bet_this_street;
                let all_in = p.chips == 0;
                if all_in {
                    p.status = PlayerStatus::Allin;
                    p.last_action = Some(LastAction {
                        action_type: LastActionType::Allin,
                        amount: Some(bet_after),
                        hand_id: self.hand_number,
                    });
                } else {
                    p.last_action = Some(LastAction {
                        action_type: LastActionType::Call,
                        amount: Some(paid),
                        hand_id: self.hand_number,
                    });
                }
                if all_in {
                    self.add_log(
                        format!("{} 跟注全下 {bet_after}", snap.name),
                        ActionLogTone::Danger,
                        now_ms,
                    );
                } else {
                    self.add_log(
                        format!("{} 跟注 {paid}", snap.name),
                        ActionLogTone::Normal,
                        now_ms,
                    );
                }
                self.acted_player_ids.insert(player_id.to_string());
            }

            PlayerActionType::Raise => {
                if self.full_raise_lockout_ids.contains(player_id) {
                    return ActionResult::err("当前仅可跟注或弃牌，不可再加注");
                }
                let requested = payload.raise_to.unwrap_or(0);
                if requested <= self.current_highest_bet {
                    return ActionResult::err("加注总额必须高于当前最高下注");
                }
                if requested > max_total {
                    return ActionResult::err("筹码不足");
                }
                if requested < min_raise_to && requested < max_total {
                    return ActionResult::err(format!("最小加注至 {min_raise_to}"));
                }

                let added = requested - snap.bet_this_street;
                let raise_delta = requested - self.current_highest_bet;
                let is_full_raise = raise_delta >= self.min_raise_increment;

                let all_in = {
                    let p = self.players_by_id.get_mut(player_id).unwrap();
                    p.chips -= added;
                    p.bet_this_street = requested;
                    p.total_bet_this_hand += added;
                    let is_zero = p.chips == 0;
                    if is_zero {
                        p.status = PlayerStatus::Allin;
                        p.last_action = Some(LastAction {
                            action_type: LastActionType::Allin,
                            amount: Some(requested),
                            hand_id: self.hand_number,
                        });
                    } else {
                        p.last_action = Some(LastAction {
                            action_type: LastActionType::Raise,
                            amount: Some(requested),
                            hand_id: self.hand_number,
                        });
                    }
                    is_zero
                };

                if is_full_raise {
                    self.min_raise_increment = raise_delta;
                    self.current_highest_bet = requested;
                    self.acted_player_ids.clear();
                    self.full_raise_lockout_ids.clear();
                    self.acted_player_ids.insert(player_id.to_string());
                } else {
                    self.current_highest_bet = requested;
                    let already_acted: Vec<String> = self
                        .acted_player_ids
                        .iter()
                        .filter(|id| id.as_str() != player_id)
                        .cloned()
                        .collect();
                    for id in already_acted {
                        self.full_raise_lockout_ids.insert(id);
                    }
                    self.acted_player_ids.insert(player_id.to_string());
                }

                if all_in {
                    self.add_log(
                        format!("{} 加注全下至 {requested}", snap.name),
                        ActionLogTone::Danger,
                        now_ms,
                    );
                } else {
                    self.add_log(
                        format!("{} 加注至 {requested}", snap.name),
                        ActionLogTone::Gold,
                        now_ms,
                    );
                }
            }

            PlayerActionType::Allin => {
                if snap.chips <= 0 {
                    return ActionResult::err("没有可用筹码");
                }
                if max_total > self.current_highest_bet
                    && self.full_raise_lockout_ids.contains(player_id)
                {
                    return ActionResult::err("当前不可再加注，仅可跟注全下");
                }

                let added = snap.chips;
                let new_total = max_total;
                let is_raise = new_total > self.current_highest_bet;

                {
                    let p = self.players_by_id.get_mut(player_id).unwrap();
                    p.chips = 0;
                    p.bet_this_street = new_total;
                    p.total_bet_this_hand += added;
                    p.status = PlayerStatus::Allin;
                    p.last_action = Some(LastAction {
                        action_type: LastActionType::Allin,
                        amount: Some(new_total),
                        hand_id: self.hand_number,
                    });
                }

                if is_raise {
                    let raise_delta = new_total - self.current_highest_bet;
                    let is_full_raise = raise_delta >= self.min_raise_increment;
                    self.current_highest_bet = new_total;
                    if is_full_raise {
                        self.min_raise_increment = raise_delta;
                        self.acted_player_ids.clear();
                        self.full_raise_lockout_ids.clear();
                        self.acted_player_ids.insert(player_id.to_string());
                    } else {
                        let already_acted: Vec<String> = self
                            .acted_player_ids
                            .iter()
                            .filter(|id| id.as_str() != player_id)
                            .cloned()
                            .collect();
                        for id in already_acted {
                            self.full_raise_lockout_ids.insert(id);
                        }
                        self.acted_player_ids.insert(player_id.to_string());
                    }
                    self.add_log(
                        format!("{} 全下 {new_total}", snap.name),
                        ActionLogTone::Danger,
                        now_ms,
                    );
                } else {
                    self.acted_player_ids.insert(player_id.to_string());
                    self.add_log(
                        format!("{} 跟注全下 {new_total}", snap.name),
                        ActionLogTone::Danger,
                        now_ms,
                    );
                }
            }
        }

        if self.options.pace_actions {
            // Use the effective action (a call can put the player all-in).
            // Leave room for the longest table line and a short fade.
            let action = self.players_by_id[player_id].last_action.as_ref().unwrap();
            let big_raise = action.action_type == LastActionType::Raise
                && action.amount.unwrap_or(0) >= 15 * self.config.big_blind;
            let duration_ms = self
                .config
                .pace_mode
                .presentation_ms(big_raise || action.action_type == LastActionType::Allin);
            let cue = (self.config.pace_mode == PaceMode::Fast).then(|| {
                if action.action_type == LastActionType::Allin {
                    return PresentationCue::Allin;
                }
                match payload.action_type {
                    PlayerActionType::Fold => PresentationCue::Fold,
                    PlayerActionType::Check => PresentationCue::Check,
                    PlayerActionType::Call => PresentationCue::Call,
                    PlayerActionType::Allin => PresentationCue::Allin,
                    PlayerActionType::Raise if previous_bet == 0 => PresentationCue::Bet,
                    PlayerActionType::Raise if self.raised_on_street => PresentationCue::Reraise,
                    PlayerActionType::Raise => PresentationCue::Raise,
                }
            });
            self.raised_on_street |= previous_bet > 0 && self.current_highest_bet > previous_bet;
            self.clear_turn_timer();
            self.acting_seat = None;
            self.pending_action = Some(PresentedAction {
                cue,
                seat: acting_seat,
                duration_ms,
                due: now_ms + duration_ms,
            });
        } else {
            self.advance_after_action(acting_seat, now_ms);
        }
        ActionResult::ok()
    }

    fn check_post_removal_progress(&mut self, now_ms: u64) {
        // The pending advance re-evaluates contenders and seats at expiry.
        if self.pending_action.is_some() {
            return;
        }
        if self.get_contender_ids().len() <= 1 {
            self.resolve_by_fold(now_ms);
            return;
        }
        if let Some(acting) = self.acting_seat {
            if self.seats[acting].is_none() {
                if let Some(next) = self.find_next_acting_seat(acting as isize) {
                    self.set_acting_seat(next, now_ms);
                } else {
                    self.finish_betting_round(now_ms);
                }
            }
        }
    }

    fn advance_after_action(&mut self, last_seat: usize, now_ms: u64) {
        if self.get_contender_ids().len() <= 1 {
            self.resolve_by_fold(now_ms);
            return;
        }
        if let Some(next_seat) = self.find_next_acting_seat(last_seat as isize) {
            self.set_acting_seat(next_seat, now_ms);
            return;
        }
        self.finish_betting_round(now_ms);
    }

    fn finish_betting_round(&mut self, now_ms: u64) {
        self.clear_turn_timer();
        self.acting_seat = None;

        if self.street == Street::River {
            self.resolve_showdown(now_ms);
            return;
        }

        if self.get_active_ids().len() <= 1 {
            self.begin_all_in_runout(now_ms);
            return;
        }

        self.advance_street_and_set_actor(now_ms);
    }

    fn advance_street_and_set_actor(&mut self, now_ms: u64) {
        let seated_ids: Vec<String> = self.seats.iter().filter_map(|s| s.clone()).collect();
        for pid in seated_ids {
            if let Some(p) = self.players_by_id.get_mut(&pid) {
                p.bet_this_street = 0;
                if p.status == PlayerStatus::Active {
                    p.last_action = None;
                }
            }
        }
        self.current_highest_bet = 0;
        self.raised_on_street = false;
        self.min_raise_increment = self.config.big_blind;
        self.acted_player_ids.clear();
        self.full_raise_lockout_ids.clear();

        match self.street {
            Street::Preflop => {
                self.street = Street::Flop;
                self.deck.pop(); // burn
                for _ in 0..3 {
                    if let Some(c) = self.deck.pop() {
                        self.community_cards.push(c);
                    }
                }
            }
            Street::Flop => {
                self.street = Street::Turn;
                self.deck.pop(); // burn
                if let Some(c) = self.deck.pop() {
                    self.community_cards.push(c);
                }
            }
            Street::Turn => {
                self.street = Street::River;
                self.deck.pop(); // burn
                if let Some(c) = self.deck.pop() {
                    self.community_cards.push(c);
                }
            }
            _ => {}
        }

        let from = self.dealer_seat.map_or(-1, |d| d as isize);
        if let Some(first_postflop) = self.find_next_acting_seat(from) {
            self.set_acting_seat(first_postflop, now_ms);
        } else {
            self.begin_all_in_runout(now_ms);
        }
    }

    fn begin_all_in_runout(&mut self, now_ms: u64) {
        self.clear_turn_timer();
        self.acting_seat = None;
        self.is_runout_in_progress = true;
        self.revealed_all = true;
        self.return_uncalled_bet_if_any();

        let seated_ids: Vec<String> = self.seats.iter().filter_map(|s| s.clone()).collect();
        for pid in seated_ids {
            if let Some(p) = self.players_by_id.get_mut(&pid) {
                p.bet_this_street = 0;
            }
        }
        self.current_highest_bet = 0;

        if self.street == Street::River {
            self.is_runout_in_progress = false;
            self.resolve_showdown(now_ms);
        } else {
            self.runout_timer_ms = Some(now_ms + self.options.runout_step_ms);
        }
    }

    fn step_all_in_runout(&mut self, now_ms: u64) {
        if self.street == Street::River {
            self.is_runout_in_progress = false;
            self.resolve_showdown(now_ms);
            return;
        }
        match self.street {
            Street::Preflop => {
                self.street = Street::Flop;
                self.deck.pop();
                for _ in 0..3 {
                    if let Some(c) = self.deck.pop() {
                        self.community_cards.push(c);
                    }
                }
            }
            Street::Flop => {
                self.street = Street::Turn;
                self.deck.pop();
                if let Some(c) = self.deck.pop() {
                    self.community_cards.push(c);
                }
            }
            Street::Turn => {
                self.street = Street::River;
                self.deck.pop();
                if let Some(c) = self.deck.pop() {
                    self.community_cards.push(c);
                }
            }
            _ => {}
        }
        self.runout_timer_ms = Some(now_ms + self.options.runout_step_ms);
    }

    fn return_uncalled_bet_if_any(&mut self) {
        if self.get_contender_ids().is_empty() {
            return;
        }
        let mut contributors: Vec<(String, i64, bool)> = self
            .seats
            .iter()
            .filter_map(|s| s.as_ref())
            .filter_map(|pid| self.players_by_id.get(pid))
            .filter(|p| p.total_bet_this_hand > 0)
            .map(|p| (p.id.clone(), p.total_bet_this_hand, p.status == PlayerStatus::Folded))
            .collect();

        if contributors.len() < 2 {
            return;
        }

        contributors.sort_by(|a, b| b.1.cmp(&a.1));
        let (highest_id, highest_bet, highest_folded) = &contributors[0];
        let second_bet = contributors[1].1;

        if *highest_bet > second_bet && !highest_folded {
            let excess = highest_bet - second_bet;
            if let Some(p) = self.players_by_id.get_mut(highest_id) {
                p.total_bet_this_hand -= excess;
                p.chips += excess;
                if p.status == PlayerStatus::Allin && p.chips > 0 {
                    p.status = PlayerStatus::Active;
                }
            }
        }
    }

    fn resolve_by_fold(&mut self, now_ms: u64) {
        self.clear_turn_timer();
        self.acting_seat = None;
        self.return_uncalled_bet_if_any();

        let contenders = self.get_contender_ids();
        let total_pot = self.get_total_pot_amount();

        let seated_ids: Vec<String> = self.seats.iter().filter_map(|s| s.clone()).collect();
        for pid in seated_ids {
            if let Some(p) = self.players_by_id.get_mut(&pid) {
                p.bet_this_street = 0;
            }
        }
        self.current_highest_bet = 0;
        self.street = Street::Showdown;

        if let (Some(winner_id), true) = (contenders.first(), total_pot > 0) {
            let (w_name, w_seat) = {
                let w = self.players_by_id.get_mut(winner_id).unwrap();
                w.chips += total_pot;
                (w.name.clone(), w.seat_index.unwrap_or(0))
            };
            self.hand_winner_ids.insert(winner_id.clone());
            self.showdown_results = Some(vec![HandWinnerInfo {
                pot_label: "主池".to_string(),
                pot_amount: total_pot,
                winners: vec![WinnerEntry {
                    player_id: winner_id.clone(),
                    player_name: w_name.clone(),
                    seat_index: w_seat,
                    amount: total_pot,
                    hand: None,
                    odd_chip: None,
                }],
            }]);
            self.add_log(format!("{w_name} 赢得底池 {total_pot}"), ActionLogTone::Win, now_ms);
        } else {
            self.showdown_results = Some(Vec::new());
        }

        self.schedule_next_hand(now_ms);
    }

    fn resolve_showdown(&mut self, now_ms: u64) {
        self.clear_turn_timer();
        self.acting_seat = None;
        self.revealed_all = true;
        self.return_uncalled_bet_if_any();

        let seated_ids: Vec<String> = self.seats.iter().filter_map(|s| s.clone()).collect();
        for pid in seated_ids {
            if let Some(p) = self.players_by_id.get_mut(&pid) {
                p.bet_this_street = 0;
            }
        }
        self.current_highest_bet = 0;
        self.street = Street::Showdown;

        let pots = self.build_pots();
        let mut eval_map: HashMap<String, EvaluatedHand> = HashMap::new();
        for pid in self.get_contender_ids() {
            if let Some(p) = self.players_by_id.get(&pid) {
                if p.cards.len() == 2 && self.community_cards.len() == 5 {
                    let mut combined = p.cards.clone();
                    combined.extend_from_slice(&self.community_cards);
                    if let Ok(hand) = evaluate_best_hand(&combined) {
                        eval_map.insert(pid, hand);
                    }
                }
            }
        }

        let mut results: Vec<HandWinnerInfo> = Vec::new();
        for pot in pots {
            let eligible: Vec<String> = pot
                .eligible_player_ids
                .iter()
                .filter(|id| {
                    self.players_by_id
                        .get(id.as_str())
                        .map_or(false, |p| p.status != PlayerStatus::Folded)
                })
                .cloned()
                .collect();

            if eligible.is_empty() {
                continue;
            }

            let mut best_score: Option<u32> = None;
            let mut winner_ids: Vec<String> = Vec::new();
            for pid in &eligible {
                let score = eval_map.get(pid).map_or(0, |h| h.score);
                match best_score {
                    None => {
                        best_score = Some(score);
                        winner_ids = vec![pid.clone()];
                    }
                    Some(best) if score > best => {
                        best_score = Some(score);
                        winner_ids = vec![pid.clone()];
                    }
                    Some(best) if score == best => {
                        winner_ids.push(pid.clone());
                    }
                    _ => {}
                }
            }

            let ordered = self.sort_player_ids_clockwise_from_dealer(&winner_ids);
            let n = ordered.len() as i64;
            let base_share = pot.amount / n;
            let remainder = (pot.amount % n) as usize;

            let mut entries: Vec<WinnerEntry> = Vec::with_capacity(ordered.len());
            for (idx, wid) in ordered.into_iter().enumerate() {
                let extra = if idx < remainder { 1 } else { 0 };
                let won = base_share + extra;
                let (w_name, w_seat) = {
                    let w = self.players_by_id.get_mut(&wid).unwrap();
                    w.chips += won;
                    (w.name.clone(), w.seat_index.unwrap_or(0))
                };
                self.hand_winner_ids.insert(wid.clone());
                let hand = eval_map.get(&wid).cloned();
                entries.push(WinnerEntry {
                    player_id: wid,
                    player_name: w_name,
                    seat_index: w_seat,
                    amount: won,
                    hand,
                    odd_chip: Some(extra > 0),
                });
            }

            let summary = entries
                .iter()
                .map(|w| {
                    let detail = w
                        .hand
                        .as_ref()
                        .map_or("", |h| h.detail_name.as_str());
                    format!("{}({detail}) +{}", w.player_name, w.amount)
                })
                .collect::<Vec<_>>()
                .join("、");
            self.add_log(
                format!("{} {}：{summary}", pot.label, pot.amount),
                ActionLogTone::Win,
                now_ms,
            );

            results.push(HandWinnerInfo {
                pot_label: pot.label,
                pot_amount: pot.amount,
                winners: entries,
            });
        }

        self.showdown_results = Some(results);
        self.schedule_next_hand(now_ms);
    }

    fn schedule_next_hand(&mut self, now_ms: u64) {
        let delay_ms = self.options.next_hand_delay_ms.unwrap_or(self.config.next_hand_seconds * 1000);
        let fire_at = now_ms + delay_ms;
        self.next_hand_at = Some(fire_at);
        self.next_hand_timer_ms = Some(fire_at);
    }

    fn arm_turn_timer(&mut self, seat_index: usize, now_ms: u64, duration_ms: u64) {
        let deadline = now_ms + duration_ms;
        self.turn_duration_ms = Some(duration_ms);
        self.turn_deadline = Some(deadline);
        self.turn_timer = Some(TurnTimerState {
            deadline_ms: deadline,
            expected_hand: self.hand_number,
            seat_index,
        });
    }

    fn set_acting_seat(&mut self, seat_index: usize, now_ms: u64) {
        self.clear_turn_timer();
        self.acting_seat = Some(seat_index);

        self.turn_id += 1;
        if self.config.turn_seconds > 0 {
            self.arm_turn_timer(seat_index, now_ms, self.config.turn_seconds * 1000);
        } else if self.seats[seat_index].as_ref().is_some_and(|id| !self.players_by_id[id].connected) {
            self.arm_turn_timer(seat_index, now_ms, OFFLINE_TURN_MS);
        }

        if let Some(pid) = self.seats[seat_index].clone() {
            if let Some(bot_tempo) = self
                .players_by_id
                .get(&pid)
                .and_then(|p| p.bot.as_ref())
                .map(|b| b.tempo)
            {
                let bet_this_street = self.players_by_id[&pid].bet_this_street;
                let new_street =
                    self.acted_player_ids.is_empty() && self.street != Street::Preflop;
                let to_call = (self.current_highest_bet - bet_this_street).max(0);
                let pot = self.get_total_pot_amount().max(self.config.big_blind);
                let pressure = to_call as f64 / pot as f64;

                let mut delay = match self.options.fixed_bot_think_ms {
                    Some(ms) => ms,
                    None => {
                        let mut ms = (800.0 + self.bot_rng.gen::<f64>() * 1400.0) * bot_tempo;
                        if new_street {
                            ms += 900.0;
                        }
                        if pressure > 0.4 {
                            ms += 600.0 + self.bot_rng.gen::<f64>() * 1400.0 * pressure.min(1.5);
                        }
                        if self.bot_rng.gen::<f64>() < 0.06 {
                            ms += 2000.0 + self.bot_rng.gen::<f64>() * 2500.0;
                        }
                        // Most thinking overlaps the preceding performance.
                        // Leave the opening dealer shot time to finish.
                        if self.options.pace_actions {
                            if self.acted_player_ids.is_empty() {
                                ms = ms.max(2200.0);
                            } else {
                                ms = (ms - BOT_OVERLAP_CREDIT_MS as f64).max(350.0);
                            }
                        }
                        ms.round() as u64
                    }
                };

                if let Some(turn_ms) = self.turn_duration_ms {
                    delay = delay.min(turn_ms.saturating_sub(800));
                }

                self.bot_timer = Some(BotTimerState {
                    fire_at_ms: now_ms + delay,
                    expected_hand: self.hand_number,
                    seat_index,
                });
            }
        }
    }

    fn bot_decision(&mut self, bot_id: &str) -> Option<(PlayerActionPayload, i64)> {
        let bot = self.players_by_id.get(bot_id)?;
        let style = bot.bot.as_ref()?;

        let to_call = (self.current_highest_bet - bot.bet_this_street).max(0);
        let opponents = self.get_contender_ids().len().saturating_sub(1);
        let min_raise_to = if self.full_raise_lockout_ids.contains(bot_id) {
            self.current_highest_bet
        } else {
            self.current_highest_bet + self.min_raise_increment
        };
        let in_position = self.is_last_to_act(bot);

        let payload = decide_bot_action(
            &BotDecisionInput {
                hole_cards: &bot.cards,
                board: &self.community_cards,
                street: self.street,
                opponents,
                pot: self.get_total_pot_amount(),
                to_call,
                chips: bot.chips,
                bet_this_street: bot.bet_this_street,
                current_highest_bet: self.current_highest_bet,
                min_raise_to,
                big_blind: self.config.big_blind,
                small_blind: self.config.small_blind,
                style,
                in_position,
            },
            &mut self.bot_rng,
        );

        Some((payload, to_call))
    }

    fn run_bot_turn(&mut self, bot_id: &str, now_ms: u64) {
        let Some((payload, to_call)) = self.bot_decision(bot_id) else {
            return;
        };
        let res = self.handle_action(bot_id, payload, now_ms);
        if !res.ok {
            let fallback = self.handle_action(
                bot_id,
                PlayerActionPayload {
                    action_type: if to_call == 0 {
                        PlayerActionType::Check
                    } else {
                        PlayerActionType::Call
                    },
                    raise_to: None,
                },
                now_ms,
            );
            if !fallback.ok {
                let _ = self.handle_action(
                    bot_id,
                    PlayerActionPayload {
                        action_type: PlayerActionType::Fold,
                        raise_to: None,
                    },
                    now_ms,
                );
            }
        }
    }

    fn is_last_to_act(&self, player: &InternalPlayer) -> bool {
        let dealer = self.dealer_seat.unwrap_or(0) as isize;
        let total = self.seats.len() as isize;
        let dist = |seat: usize| (((seat as isize - dealer - 1) % total) + total) % total;
        let mine = dist(player.seat_index.unwrap_or(0));
        self.get_active_ids().into_iter().all(|id| {
            id == player.id
                || self
                    .players_by_id
                    .get(&id)
                    .and_then(|p| p.seat_index)
                    .map_or(true, |s| dist(s) < mine)
        })
    }

    fn get_eligible_seat_indices(&self) -> Vec<usize> {
        self.seats
            .iter()
            .enumerate()
            .filter_map(|(idx, slot)| {
                let pid = slot.as_ref()?;
                let p = self.players_by_id.get(pid)?;
                (p.chips > 0 && (p.connected || p.bot.is_some())).then_some(idx)
            })
            .collect()
    }

    fn get_active_ids(&self) -> Vec<String> {
        self.seats
            .iter()
            .filter_map(|slot| slot.as_ref())
            .filter(|pid| {
                self.players_by_id
                    .get(pid.as_str())
                    .map_or(false, |p| p.status == PlayerStatus::Active)
            })
            .cloned()
            .collect()
    }

    fn get_contender_ids(&self) -> Vec<String> {
        self.seats
            .iter()
            .filter_map(|slot| slot.as_ref())
            .filter(|pid| {
                self.players_by_id.get(pid.as_str()).map_or(false, |p| {
                    matches!(p.status, PlayerStatus::Active | PlayerStatus::Allin)
                })
            })
            .cloned()
            .collect()
    }

    fn get_total_pot_amount(&self) -> i64 {
        self.seats
            .iter()
            .filter_map(|s| s.as_ref())
            .filter_map(|pid| self.players_by_id.get(pid))
            .map(|p| p.total_bet_this_hand)
            .sum()
    }

    fn build_pots(&self) -> Vec<PotView> {
        let with_contrib: Vec<&InternalPlayer> = self
            .seats
            .iter()
            .filter_map(|s| s.as_ref())
            .filter_map(|pid| self.players_by_id.get(pid))
            .filter(|p| p.total_bet_this_hand > 0)
            .collect();

        let total_amount: i64 = with_contrib.iter().map(|p| p.total_bet_this_hand).sum();
        if total_amount <= 0 {
            return Vec::new();
        }

        let contenders = self.get_contender_ids();
        let has_allin_contender = contenders.iter().any(|pid| {
            self.players_by_id
                .get(pid)
                .map_or(false, |p| p.status == PlayerStatus::Allin)
        });

        if !has_allin_contender {
            return vec![PotView {
                label: "主池".to_string(),
                amount: total_amount,
                eligible_player_ids: contenders,
            }];
        }

        let contributions: Vec<PlayerContribution> = with_contrib
            .into_iter()
            .map(|p| PlayerContribution {
                player_id: p.id.clone(),
                total_bet: p.total_bet_this_hand,
                folded: p.status == PlayerStatus::Folded,
            })
            .collect();
        calculate_pots(&contributions)
    }

    fn find_next_in_list(sorted_indices: &[usize], current_seat: usize) -> usize {
        for &idx in sorted_indices {
            if idx > current_seat {
                return idx;
            }
        }
        sorted_indices[0]
    }

    fn find_next_acting_seat(&self, from_seat: isize) -> Option<usize> {
        let active_count = self.get_active_ids().len();
        if active_count == 0 {
            return None;
        }
        let total = self.seats.len() as isize;
        for offset in 1..=total {
            let idx = (((from_seat + offset) % total) + total) % total;
            let idx = idx as usize;
            let Some(pid) = self.seats[idx].as_ref() else {
                continue;
            };
            let Some(p) = self.players_by_id.get(pid) else {
                continue;
            };
            if p.status != PlayerStatus::Active {
                continue;
            }
            let owes_chips = p.bet_this_street < self.current_highest_bet;
            let unacted_and_contest =
                !self.acted_player_ids.contains(&p.id) && active_count >= 2;
            if owes_chips || unacted_and_contest {
                return Some(idx);
            }
        }
        None
    }

    fn sort_player_ids_clockwise_from_dealer(&self, player_ids: &[String]) -> Vec<String> {
        let dealer = self.dealer_seat.unwrap_or(0) as isize;
        let total = self.seats.len() as isize;
        let mut sorted = player_ids.to_vec();
        sorted.sort_by_key(|pid| {
            let seat = self
                .players_by_id
                .get(pid)
                .and_then(|p| p.seat_index)
                .unwrap_or(0) as isize;
            (((seat - dealer - 1) % total) + total) % total
        });
        sorted
    }

    pub fn get_snapshot_for(&self, viewer_id: &str) -> RoomSnapshot {
        let viewer = self.players_by_id.get(viewer_id);
        let pots = self.build_pots();
        let total_pot: i64 = pots.iter().map(|p| p.amount).sum();

        let seats_view: Vec<Option<SeatPlayerView>> = self
            .seats
            .iter()
            .map(|slot| {
                let pid = slot.as_ref()?;
                let p = self.players_by_id.get(pid)?;
                let is_self = p.id == viewer_id;
                let is_revealed = is_self
                    || (self.revealed_all && p.status != PlayerStatus::Folded && p.cards.len() == 2)
                    || p.has_shown_cards;

                let mut evaluated_hand: Option<EvaluatedHand> = None;
                if is_revealed && p.cards.len() == 2 {
                    if self.community_cards.len() >= 3 {
                        let mut combined = p.cards.clone();
                        combined.extend_from_slice(&self.community_cards);
                        evaluated_hand = evaluate_best_hand(&combined).ok();
                    } else if is_self {
                        evaluated_hand = evaluate_best_hand(&p.cards).ok();
                    }
                }

                let can_show_cards = is_self
                    && self.street == Street::Showdown
                    && !self.revealed_all
                    && !p.has_shown_cards
                    && p.cards.len() == 2
                    && self.hand_winner_ids.contains(&p.id);

                Some(SeatPlayerView {
                    account_id: None,
                    id: p.id.clone(),
                    seat_index: p.seat_index.unwrap_or(0),
                    name: p.name.clone(),
                    avatar_id: p.avatar_id.clone(),
                    character_id: p.character_id,
                    chips: p.chips,
                    total_buy_in: p.total_buy_in,
                    pending_rebuy: p.pending_rebuy,
                    bet_this_street: p.bet_this_street,
                    total_bet_this_hand: p.total_bet_this_hand,
                    status: p.status,
                    connected: p.connected,
                    is_host: p.id == self.host_id,
                    has_cards: p.cards.len() == 2 && p.status != PlayerStatus::Folded,
                    cards: if is_revealed && p.cards.len() == 2 {
                        Some(p.cards.clone())
                    } else {
                        None
                    },
                    last_action: p.last_action.clone(),
                    evaluated_hand,
                    can_show_cards,
                    has_shown_cards: p.has_shown_cards,
                    is_bot: p.bot.is_some(),
                    bot: p.bot.as_ref().map(profile_of),
                })
            })
            .collect();

        let spectators: Vec<SpectatorView> = self
            .player_order
            .iter()
            .filter_map(|id| self.players_by_id.get(id))
            .filter(|p| p.seat_index.is_none())
            .map(|p| SpectatorView {
                id: p.id.clone(),
                name: p.name.clone(),
                avatar_id: p.avatar_id.clone(),
                character_id: p.character_id,
                connected: p.connected,
                is_host: p.id == self.host_id,
            })
            .collect();

        let mut my_evaluated_hand = None;
        if let Some(v) = viewer {
            if v.cards.len() == 2 && v.status != PlayerStatus::Folded {
                if self.community_cards.len() >= 3 {
                    let mut combined = v.cards.clone();
                    combined.extend_from_slice(&self.community_cards);
                    my_evaluated_hand = evaluate_best_hand(&combined).ok();
                } else {
                    my_evaluated_hand = evaluate_best_hand(&v.cards).ok();
                }
            }
        }

        let min_raise_to = if viewer.is_some() && !self.full_raise_lockout_ids.contains(viewer_id) {
            self.current_highest_bet + self.min_raise_increment
        } else {
            self.current_highest_bet
        };

        RoomSnapshot {
            state_version: 0,
            voice_epoch: None,
            practice: self.practice,
            room_code: self.room_code.clone(),
            hand_number: self.hand_number,
            street: self.street,
            config: self.config,
            host_id: self.host_id.clone(),
            dealer_seat: self.dealer_seat,
            sb_seat: self.sb_seat,
            bb_seat: self.bb_seat,
            presenting_seat: self.pending_action.map(|action| action.seat),
            presentation_cue: self.pending_action.and_then(|action| action.cue),
            presentation_duration_ms: self.pending_action.map(|action| action.duration_ms),
            acting_seat: self.acting_seat,
            turn_id: self.turn_id,
            turn_deadline: self.turn_deadline,
            turn_duration_ms: self.turn_duration_ms,
            community_cards: self.community_cards.clone(),
            pots,
            total_pot,
            current_highest_bet: self.current_highest_bet,
            min_raise_to,
            min_raise_increment: self.min_raise_increment,
            seats: seats_view,
            spectators,
            my_player_id: viewer_id.to_string(),
            my_seat_index: viewer.and_then(|v| v.seat_index),
            my_evaluated_hand,
            showdown_results: self.showdown_results.clone(),
            next_hand_at: self.next_hand_at,
            action_log: self.action_log.clone(),
        }
    }
}

// E1 stays out of normal builds, snapshots and the room actor's hot path.
#[cfg(all(test, feature = "public-equity"))]
mod public_equity;

#[cfg(test)]
mod personality_checks;
