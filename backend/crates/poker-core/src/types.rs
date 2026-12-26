use serde::{Deserialize, Deserializer, Serialize, Serializer};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Suit {
    Spades,
    Hearts,
    Diamonds,
    Clubs,
}

impl Suit {
    pub const ALL: [Suit; 4] = [Suit::Spades, Suit::Hearts, Suit::Diamonds, Suit::Clubs];

    pub fn index(self) -> usize {
        match self {
            Suit::Spades => 0,
            Suit::Hearts => 1,
            Suit::Diamonds => 2,
            Suit::Clubs => 3,
        }
    }

    pub fn char(self) -> char {
        match self {
            Suit::Spades => 's',
            Suit::Hearts => 'h',
            Suit::Diamonds => 'd',
            Suit::Clubs => 'c',
        }
    }

    pub fn symbol(self) -> &'static str {
        match self {
            Suit::Spades => "♠",
            Suit::Hearts => "♥",
            Suit::Diamonds => "♦",
            Suit::Clubs => "♣",
        }
    }
}

/// 2..=14 (11=J, 12=Q, 13=K, 14=A)
pub type Rank = u8;

#[derive(Debug, Clone, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Card {
    pub suit: Suit,
    pub rank: Rank,
    pub id: String,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
#[repr(u8)]
pub enum HandCategory {
    HighCard = 0,
    OnePair = 1,
    TwoPair = 2,
    ThreeOfAKind = 3,
    Straight = 4,
    Flush = 5,
    FullHouse = 6,
    FourOfAKind = 7,
    StraightFlush = 8,
    RoyalFlush = 9,
}

impl HandCategory {
    pub fn name_zh(self) -> &'static str {
        match self {
            HandCategory::HighCard => "高牌",
            HandCategory::OnePair => "一对",
            HandCategory::TwoPair => "两对",
            HandCategory::ThreeOfAKind => "三条",
            HandCategory::Straight => "顺子",
            HandCategory::Flush => "同花",
            HandCategory::FullHouse => "葫芦",
            HandCategory::FourOfAKind => "四条",
            HandCategory::StraightFlush => "同花顺",
            HandCategory::RoyalFlush => "皇家同花顺",
        }
    }

    pub fn from_u8(v: u8) -> Option<Self> {
        match v {
            0 => Some(Self::HighCard),
            1 => Some(Self::OnePair),
            2 => Some(Self::TwoPair),
            3 => Some(Self::ThreeOfAKind),
            4 => Some(Self::Straight),
            5 => Some(Self::Flush),
            6 => Some(Self::FullHouse),
            7 => Some(Self::FourOfAKind),
            8 => Some(Self::StraightFlush),
            9 => Some(Self::RoyalFlush),
            _ => None,
        }
    }
}

impl Serialize for HandCategory {
    fn serialize<S: Serializer>(&self, serializer: S) -> Result<S::Ok, S::Error> {
        serializer.serialize_u8(*self as u8)
    }
}

impl<'de> Deserialize<'de> for HandCategory {
    fn deserialize<D: Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
        let v = u8::deserialize(deserializer)?;
        HandCategory::from_u8(v)
            .ok_or_else(|| serde::de::Error::custom(format!("invalid HandCategory: {v}")))
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct EvaluatedHand {
    pub category: HandCategory,
    pub category_name: String,
    pub detail_name: String,
    pub score: u32,
    pub tiebreakers: Vec<u8>,
    pub best_five_ids: Vec<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Street {
    Waiting,
    Preflop,
    Flop,
    Turn,
    River,
    Showdown,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum PlayerStatus {
    Active,
    Folded,
    Allin,
    WaitingNextHand,
    Busted,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum PlayerActionType {
    Fold,
    Check,
    Call,
    Raise,
    Allin,
}

// Serde's externally tagged enums also accept {"allin": null}. Only a
// string in the action field is an explicit choice on the wire.
impl<'de> Deserialize<'de> for PlayerActionType {
    fn deserialize<D: Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
        match String::deserialize(deserializer)?.as_str() {
            "fold" => Ok(Self::Fold),
            "check" => Ok(Self::Check),
            "call" => Ok(Self::Call),
            "raise" => Ok(Self::Raise),
            "allin" => Ok(Self::Allin),
            _ => Err(serde::de::Error::custom("未知行动类型")),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum LastActionType {
    Fold,
    Check,
    Call,
    Raise,
    Allin,
    Sb,
    Bb,
    Ante,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct LastAction {
    #[serde(rename = "type")]
    pub action_type: LastActionType,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub amount: Option<i64>,
    pub hand_id: u64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum BotLevel {
    Easy,
    Normal,
    Hard,
}

impl BotLevel {
    pub fn label_zh(self) -> &'static str {
        match self {
            BotLevel::Easy => "新手",
            BotLevel::Normal => "普通",
            BotLevel::Hard => "高手",
        }
    }

    pub fn parse_str(s: &str) -> Option<Self> {
        match s {
            "easy" => Some(Self::Easy),
            "normal" => Some(Self::Normal),
            "hard" => Some(Self::Hard),
            _ => None,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum BotStyleId {
    Solid,
    Aggressive,
    Rock,
    Station,
    Maniac,
}

impl BotStyleId {
    pub const ALL: [BotStyleId; 5] = [
        BotStyleId::Solid,
        BotStyleId::Aggressive,
        BotStyleId::Rock,
        BotStyleId::Station,
        BotStyleId::Maniac,
    ];

    pub fn label_zh(self) -> &'static str {
        match self {
            BotStyleId::Solid => "稳健",
            BotStyleId::Aggressive => "激进",
            BotStyleId::Rock => "保守",
            BotStyleId::Station => "跟注站",
            BotStyleId::Maniac => "疯子",
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum BotStylePick {
    Random,
    Solid,
    Aggressive,
    Rock,
    Station,
    Maniac,
}

impl BotStylePick {
    pub fn parse_str(s: &str) -> Option<Self> {
        match s {
            "random" => Some(Self::Random),
            "solid" => Some(Self::Solid),
            "aggressive" => Some(Self::Aggressive),
            "rock" => Some(Self::Rock),
            "station" => Some(Self::Station),
            "maniac" => Some(Self::Maniac),
            _ => None,
        }
    }
}

#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum BotStyleSource {
    #[default]
    Random,
    Manual,
    Character,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct BotProfile {
    pub level: BotLevel,
    pub style: BotStyleId,
    #[serde(default)]
    pub style_source: BotStyleSource,
}

#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum PaceMode {
    #[default]
    Normal,
    Fast,
}

impl<'de> Deserialize<'de> for PaceMode {
    fn deserialize<D: Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
        match String::deserialize(deserializer)?.as_str() {
            "normal" => Ok(Self::Normal),
            "fast" => Ok(Self::Fast),
            _ => Err(serde::de::Error::custom("未知牌桌节奏")),
        }
    }
}

impl PaceMode {
    // Missing is a legacy join. An explicit null must not waive the quoted mode.
    fn expected<'de, D: Deserializer<'de>>(deserializer: D) -> Result<Option<Self>, D::Error> {
        Self::deserialize(deserializer).map(Some)
    }

    pub fn presentation_ms(self, critical: bool) -> u64 {
        let (ordinary, big) = match self {
            Self::Normal => (2000, 3000),
            Self::Fast if cfg!(feature = "pace-trial-b") => (1500, 2100),
            Self::Fast => (1200, 1800),
        };
        if critical {
            big
        } else {
            ordinary
        }
    }
}

/// Actual voice cue, independent of how the action was entered.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum PresentationCue {
    Fold,
    Check,
    Call,
    Bet,
    Raise,
    Reraise,
    Allin,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct RoomConfig {
    #[serde(default)]
    pub pace_mode: PaceMode,
    pub max_players: usize,
    pub initial_chips: i64,
    pub small_blind: i64,
    pub big_blind: i64,
    pub ante: i64,
    pub turn_seconds: u64,
    #[serde(default = "default_next_hand_seconds")]
    pub next_hand_seconds: u64,
}

fn default_next_hand_seconds() -> u64 {
    5
}

impl Default for RoomConfig {
    fn default() -> Self {
        Self {
            pace_mode: PaceMode::Normal,
            max_players: 9,
            initial_chips: 2000,
            small_blind: 10,
            big_blind: 20,
            ante: 0,
            turn_seconds: 30,
            next_hand_seconds: default_next_hand_seconds(),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SeatPlayerView {
    #[serde(skip_serializing_if = "Option::is_none")]
    pub account_id: Option<String>,
    pub id: String,
    pub seat_index: usize,
    pub name: String,
    pub avatar_id: AvatarId,
    pub character_id: u8,
    pub chips: i64,
    pub total_buy_in: i64,
    pub pending_rebuy: i64,
    pub bet_this_street: i64,
    pub total_bet_this_hand: i64,
    pub status: PlayerStatus,
    pub connected: bool,
    pub is_host: bool,
    pub has_cards: bool,
    pub cards: Option<Vec<Card>>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub last_action: Option<LastAction>,
    pub evaluated_hand: Option<EvaluatedHand>,
    pub can_show_cards: bool,
    pub has_shown_cards: bool,
    pub is_bot: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub bot: Option<BotProfile>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PotView {
    pub amount: i64,
    pub eligible_player_ids: Vec<String>,
    pub label: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct WinnerEntry {
    pub player_id: String,
    pub player_name: String,
    pub seat_index: usize,
    pub amount: i64,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub hand: Option<EvaluatedHand>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub odd_chip: Option<bool>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct HandWinnerInfo {
    pub pot_label: String,
    pub pot_amount: i64,
    pub winners: Vec<WinnerEntry>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum ActionLogTone {
    Normal,
    Gold,
    Danger,
    Win,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ActionLogEntry {
    pub id: String,
    pub text: String,
    pub timestamp: u64,
    pub tone: ActionLogTone,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SpectatorView {
    pub id: String,
    pub name: String,
    pub avatar_id: AvatarId,
    pub character_id: u8,
    pub connected: bool,
    pub is_host: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct RoomSnapshot {
    #[serde(default)]
    pub state_version: u64,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub voice_epoch: Option<u64>,
    #[serde(default)]
    pub practice: bool,
    pub room_code: String,
    pub hand_number: u64,
    pub street: Street,
    pub config: RoomConfig,
    pub host_id: String,
    pub dealer_seat: Option<usize>,
    pub sb_seat: Option<usize>,
    pub bb_seat: Option<usize>,
    #[serde(default)]
    pub presenting_seat: Option<usize>,
    #[serde(default)]
    pub presentation_duration_ms: Option<u64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub presentation_cue: Option<PresentationCue>,
    pub acting_seat: Option<usize>,
    #[serde(default)]
    pub turn_id: u64,
    pub turn_deadline: Option<u64>,
    pub turn_duration_ms: Option<u64>,
    pub community_cards: Vec<Card>,
    pub pots: Vec<PotView>,
    pub total_pot: i64,
    pub current_highest_bet: i64,
    pub min_raise_to: i64,
    pub min_raise_increment: i64,
    pub seats: Vec<Option<SeatPlayerView>>,
    pub spectators: Vec<SpectatorView>,
    pub my_player_id: String,
    pub my_seat_index: Option<usize>,
    pub my_evaluated_hand: Option<EvaluatedHand>,
    pub showdown_results: Option<Vec<HandWinnerInfo>>,
    pub next_hand_at: Option<u64>,
    pub action_log: Vec<ActionLogEntry>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PlayerActionPayload {
    #[serde(rename = "type")]
    pub action_type: PlayerActionType,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub raise_to: Option<i64>,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct CreateRoomPayload {
    #[serde(default, skip_serializing)]
    pub password: Option<String>,
    pub player_name: String,
    #[serde(default)]
    pub avatar_id: AvatarId,
    #[serde(default)]
    pub character_id: Option<i64>,
    #[serde(default)]
    pub config: RoomConfig,
    #[serde(default)]
    pub bots: Option<i64>,
    #[serde(default)]
    pub bot_level: Option<serde_json::Value>,
    #[serde(default)]
    pub bot_style: Option<serde_json::Value>,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct JoinRoomPayload {
    #[serde(default, deserialize_with = "PaceMode::expected")]
    pub expected_pace_mode: Option<PaceMode>,
    #[serde(default, skip_serializing)]
    pub password: Option<String>,
    pub room_code: String,
    pub player_name: String,
    #[serde(default)]
    pub avatar_id: AvatarId,
    #[serde(default)]
    pub character_id: Option<i64>,
    #[serde(default)]
    pub seat_index: Option<usize>,
    #[serde(default)]
    pub buy_in_amount: Option<i64>,
    #[serde(default)]
    pub reconnect_token: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ReconnectPayload {
    pub room_code: String,
    pub reconnect_token: String,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SitDownPayload {
    pub seat_index: usize,
    #[serde(default)]
    pub buy_in_amount: Option<i64>,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct BuyChipsPayload {
    pub amount: i64,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SetCharacterPayload {
    pub character_id: i64,
}

#[derive(Debug, Clone, Default, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct AddBotPayload {
    #[serde(default)]
    pub seat_index: Option<usize>,
    #[serde(default)]
    pub level: Option<serde_json::Value>,
    #[serde(default)]
    pub style: Option<serde_json::Value>,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ConfigureBotPayload {
    pub player_id: String,
    #[serde(default)]
    pub level: Option<serde_json::Value>,
    #[serde(default)]
    pub style: Option<serde_json::Value>,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct RemoveBotPayload {
    pub player_id: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct JoinRoomData {
    pub room_code: String,
    pub player_id: String,
    pub reconnect_token: String,
    pub snapshot: RoomSnapshot,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ActionResult {
    pub ok: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub error: Option<String>,
}

impl ActionResult {
    pub fn ok() -> Self {
        Self {
            ok: true,
            error: None,
        }
    }

    pub fn err(msg: impl Into<String>) -> Self {
        Self {
            ok: false,
            error: Some(msg.into()),
        }
    }
}


pub const AVATAR_COUNT: u32 = 12;

/// Numeric IDs are built-ins or original single-character badges.
/// New IDs use A, one font digit, one effect digit, then 1–4 Han characters.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(untagged)]
pub enum AvatarId {
    Legacy(u32),
    Custom(String),
}

impl Default for AvatarId {
    fn default() -> Self {
        Self::Legacy(0)
    }
}

impl AvatarId {
    pub fn valid(&self) -> bool {
        let han = |code: u32| matches!(code, 0x3400..=0x4dbf | 0x4e00..=0x9fff);
        match self {
            Self::Legacy(id) => {
                *id < AVATAR_COUNT || (matches!(id >> 16, 0x10..=0x15) && han(id & 0xffff))
            }
            Self::Custom(value) => {
                matches!(value.as_bytes(), [b'A', b'0'..=b'3', b'0'..=b'5', ..])
                    && (6..=15).contains(&value.len())
                    && value[3..].chars().all(|c| han(c as u32))
            }
        }
    }
}
