use std::collections::HashMap;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::Arc;

use poker_core::{JoinRoomData, PokerRoomOptions, ReconnectPayload, RoomConfig};
use rand::Rng;
use tokio::sync::{oneshot, RwLock};
use tokio::time::{Duration, Instant};

use crate::room_actor::{spawn_room_actor, RoomCommand, RoomHandle};

pub struct AppState {
    pub(crate) accounts: Arc<crate::accounts::Accounts>,
    voice: Option<Arc<crate::voice::VoiceConfig>>,
    pub port: u16,
    pub room_options: PokerRoomOptions,
    rooms: RwLock<HashMap<String, RoomHandle>>,
    // Keep only the latest unconfirmed entry per account. The actor rechecks ownership.
    entries: RwLock<HashMap<i64, (String, Instant, ReconnectPayload)>>,
    next_conn_id: AtomicU64,
    fast_creation: AtomicBool,
    character_creation: AtomicBool,
}

impl AppState {
    pub fn new(port: u16, room_options: PokerRoomOptions) -> Arc<Self> {
        Self::with_database(port, room_options, ":memory:")
    }

    pub fn with_database(port: u16, room_options: PokerRoomOptions, path: &str) -> Arc<Self> {
        Arc::new(Self {
            voice: crate::voice::VoiceConfig::load(),
            accounts: crate::accounts::Accounts::open(path).expect("无法打开玩家数据库"),
            port,
            room_options,
            rooms: RwLock::new(HashMap::new()),
            entries: RwLock::new(HashMap::new()),
            next_conn_id: AtomicU64::new(1),
            fast_creation: AtomicBool::new(std::env::var("HJXPJ_FAST_PACE").as_deref() == Ok("1")),
            character_creation: AtomicBool::new(
                std::env::var("HJXPJ_CHARACTER_STYLE").as_deref() == Ok("1"),
            ),
        })
    }

    pub fn alloc_conn_id(&self) -> u64 {
        self.next_conn_id.fetch_add(1, Ordering::Relaxed)
    }

    // Creation gates never change admission, timing or recovery for existing rooms.
    pub fn set_fast_creation_enabled(&self, enabled: bool) {
        self.fast_creation.store(enabled, Ordering::Release);
    }

    pub fn set_character_creation_enabled(&self, enabled: bool) {
        self.character_creation.store(enabled, Ordering::Release);
    }

    pub(crate) fn character_creation_enabled(&self) -> bool {
        self.character_creation.load(Ordering::Acquire)
    }

    pub fn creation_capabilities(&self) -> Vec<&'static str> {
        let mut capabilities = Vec::new();
        if self.fast_creation.load(Ordering::Acquire) {
            capabilities.push("fastPaceV1");
        }
        if self.character_creation_enabled() {
            capabilities.push("characterStyleV1");
        }
        capabilities
    }

    pub async fn create_room(&self, config: RoomConfig) -> Result<RoomHandle, String> {
        let mut rooms = self.rooms.write().await;
        if config.pace_mode == poker_core::PaceMode::Fast
            && !self.fast_creation.load(Ordering::Acquire)
        {
            return Err("极速模式暂不可用，请选择正常模式".into());
        }
        if rooms.len() >= 512 {
            return Err("牌桌已满，请稍后再试".into());
        }
        let code = Self::generate_unique_code(&rooms)?;
        let handle = spawn_room_actor(
            code.clone(),
            config,
            self.room_options,
            self.accounts.clone(),
            self.voice.clone().map(crate::voice::Voice::new),
        );
        rooms.insert(code, handle.clone());
        Ok(handle)
    }

    pub async fn get_room(&self, room_code: &str) -> Option<RoomHandle> {
        let rooms = self.rooms.read().await;
        rooms.get(room_code.trim()).cloned()
    }

    pub async fn remove_room(&self, room_code: &str) {
        let mut rooms = self.rooms.write().await;
        if let Some(handle) = rooms.remove(room_code.trim()) {
            let _ = handle.send(RoomCommand::Shutdown);
        }
    }

    pub async fn remember_entry(&self, account: i64, key: Option<&str>, data: &JoinRoomData) {
        let Some(key) = key.filter(|s| s.len() == 64 && s.bytes().all(|c| c.is_ascii_hexdigit()))
        else {
            return;
        };
        let session = ReconnectPayload {
            room_code: data.room_code.clone(),
            reconnect_token: data.reconnect_token.clone(),
        };
        self.entries.write().await.insert(
            account,
            (
                key.into(),
                Instant::now() + Duration::from_secs(600),
                session,
            ),
        );
    }

    pub async fn recover_entry(&self, account: i64, key: &str) -> Option<ReconnectPayload> {
        let entries = self.entries.read().await;
        let (expected, expiry, session) = entries.get(&account)?;
        (key == expected && Instant::now() < *expiry).then(|| session.clone())
    }

    pub async fn cleanup_empty_rooms(&self) {
        self.entries
            .write()
            .await
            .retain(|_, (_, expiry, _)| *expiry > Instant::now());
        let snapshot: Vec<(String, RoomHandle)> = {
            let rooms = self.rooms.read().await;
            rooms.iter().map(|(k, v)| (k.clone(), v.clone())).collect()
        };

        for (code, handle) in snapshot {
            let (tx, rx) = oneshot::channel();
            if handle.send(RoomCommand::CheckEmpty { reply: tx }).is_err() {
                self.remove_room(&code).await;
                continue;
            }
            if matches!(rx.await, Ok(true)) {
                self.remove_room(&code).await;
            }
        }
    }

    pub async fn list_rooms(&self) -> Vec<crate::room_actor::RoomSummary> {
        let mut rooms: Vec<_> = self
            .rooms
            .read()
            .await
            .values()
            .filter(|handle| handle.summary.has_changed().is_ok())
            .filter_map(|handle| handle.summary.borrow().clone())
            .collect();
        rooms.sort_unstable_by(|a, b| a.room_code.cmp(&b.room_code));
        rooms
    }

    pub async fn room_count(&self) -> usize {
        self.rooms.read().await.len()
    }

    fn generate_unique_code(rooms: &HashMap<String, RoomHandle>) -> Result<String, String> {
        let mut rng = rand::thread_rng();
        for _ in 0..50 {
            let code = format!("{:06}", rng.gen_range(100_000..1_000_000u32));
            if !rooms.contains_key(&code) {
                return Ok(code);
            }
        }
        Err("生成唯一房间号失败".to_string())
    }
}
