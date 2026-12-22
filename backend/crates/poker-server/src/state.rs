use std::collections::HashMap;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::Arc;

use poker_core::{PokerRoomOptions, RoomConfig};
use rand::Rng;
use tokio::sync::{oneshot, RwLock};

use crate::room_actor::{spawn_room_actor, RoomCommand, RoomHandle};

pub struct AppState {
    pub port: u16,
    pub room_options: PokerRoomOptions,
    rooms: RwLock<HashMap<String, RoomHandle>>,
    next_conn_id: AtomicU64,
}

impl AppState {
    pub fn new(port: u16, room_options: PokerRoomOptions) -> Arc<Self> {
        Arc::new(Self {
            port,
            room_options,
            rooms: RwLock::new(HashMap::new()),
            next_conn_id: AtomicU64::new(1),
        })
    }

    pub fn alloc_conn_id(&self) -> u64 {
        self.next_conn_id.fetch_add(1, Ordering::Relaxed)
    }

    pub async fn create_room(&self, config: RoomConfig) -> Result<RoomHandle, String> {
        let mut rooms = self.rooms.write().await;
        let code = Self::generate_unique_code(&rooms)?;
        let handle = spawn_room_actor(code.clone(), config, self.room_options);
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

    pub async fn cleanup_empty_rooms(&self) {
        let snapshot: Vec<(String, RoomHandle)> = {
            let rooms = self.rooms.read().await;
            rooms
                .iter()
                .map(|(k, v)| (k.clone(), v.clone()))
                .collect()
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
