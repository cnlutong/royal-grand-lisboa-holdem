mod accounts;
pub mod lan;
pub mod protocol;
pub mod room_actor;
pub mod state;
mod voice;
pub mod ws;

use std::sync::Arc;
use std::time::Duration;

use axum::extract::{State, WebSocketUpgrade};
use axum::response::IntoResponse;
use axum::routing::get;
use axum::{Json, Router};
use serde_json::json;

use crate::state::AppState;

pub fn build_router(state: Arc<AppState>) -> Router {
    Router::new()
        .route("/api/health", get(health_handler))
        .route("/api/server-info", get(server_info_handler))
        .route("/ws", get(ws_handler))
        .with_state(state)
}

async fn health_handler() -> impl IntoResponse {
    Json(json!({ "ok": true, "engine": "rust-poker-server", "protocol": 2 }))
}

async fn server_info_handler(State(state): State<Arc<AppState>>) -> impl IntoResponse {
    let rooms = state.room_count().await;
    Json(json!({
        "port": state.port,
        "wsPath": "/ws",
        "activeRooms": rooms,
    }))
}

async fn ws_handler(ws: WebSocketUpgrade, State(state): State<Arc<AppState>>) -> impl IntoResponse {
    ws.max_message_size(16 * 1024)
        .max_frame_size(16 * 1024)
        .on_upgrade(move |socket| ws::handle_socket(socket, state))
}

pub fn spawn_room_cleanup(state: Arc<AppState>) {
    tokio::spawn(async move {
        let mut interval = tokio::time::interval(Duration::from_secs(60));
        loop {
            interval.tick().await;
            state.cleanup_empty_rooms().await;
        }
    });
}
