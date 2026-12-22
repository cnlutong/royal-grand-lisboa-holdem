use std::net::SocketAddr;

use poker_core::PokerRoomOptions;
use poker_server::lan::spawn_lan_beacon;
use poker_server::state::AppState;
use poker_server::{build_router, spawn_room_cleanup};
use tokio::net::TcpListener;
use tracing_subscriber::EnvFilter;

#[tokio::main]
async fn main() {
    tracing_subscriber::fmt()
        .with_env_filter(
            EnvFilter::try_from_default_env().unwrap_or_else(|_| EnvFilter::new("info")),
        )
        .init();

    let port: u16 = std::env::var("PORT")
        .ok()
        .and_then(|v| v.parse().ok())
        .unwrap_or(3000);

    let enable_lan_beacon = std::env::args().any(|a| a == "--lan-beacon")
        || std::env::var("LAN_BEACON")
            .map(|v| v == "1" || v.eq_ignore_ascii_case("true"))
            .unwrap_or(true);

    let state = AppState::new(port, PokerRoomOptions::default());
    spawn_room_cleanup(state.clone());

    if enable_lan_beacon {
        let name = std::env::var("SERVER_NAME")
            .unwrap_or_else(|_| "皇家新葡京德普 · 局域网牌桌".to_string());
        spawn_lan_beacon(port, name);
    }

    let app = build_router(state);
    let addr = SocketAddr::from(([0, 0, 0, 0], port));
    let listener = TcpListener::bind(addr)
        .await
        .expect("Failed to bind TCP listener");

    tracing::info!("======================================================");
    tracing::info!("  ♠ ♥  皇家新葡京德普 Rust 权威服务端已启动  ♦ ♣");
    tracing::info!("  WebSocket: ws://0.0.0.0:{port}/ws");
    tracing::info!("  Health:    http://0.0.0.0:{port}/api/health");
    tracing::info!("======================================================");

    axum::serve(listener, app).await.expect("Server error");
}
