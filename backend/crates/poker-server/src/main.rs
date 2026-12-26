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

    let path = std::env::var("PLAYER_DB").unwrap_or_else(|_| "players.sqlite3".into());
    let host: std::net::IpAddr = std::env::var("BIND_ADDR")
        .unwrap_or_else(|_| "127.0.0.1".into())
        .parse()
        .expect("BIND_ADDR 必须为 IP 地址");
    let state = AppState::with_database(port, PokerRoomOptions::default(), &path);
    #[cfg(unix)]
    install_creation_stops(state.clone()).expect("Failed to install table creation stop signals");
    spawn_room_cleanup(state.clone());

    if enable_lan_beacon && !host.is_loopback() {
        let name = std::env::var("SERVER_NAME")
            .unwrap_or_else(|_| "皇家新葡京德扑 · 局域网牌桌".to_string());
        spawn_lan_beacon(port, name);
    }

    let app = build_router(state);
    let addr = SocketAddr::new(host, port);
    let listener = TcpListener::bind(addr)
        .await
        .expect("Failed to bind TCP listener");

    tracing::info!("======================================================");
    tracing::info!("  ♠ ♥  皇家新葡京德扑 Rust 权威服务端已启动  ♦ ♣");
    tracing::info!("  WebSocket: ws://{addr}/ws");
    tracing::info!("  Health:    http://{addr}/api/health");
    tracing::info!("======================================================");

    axum::serve(listener, app).await.expect("Server error");
}

// One-way local rollback. No network administration endpoint and no mutation
// of live rooms. Only a fresh process with explicit opt-in can enable creation.
#[cfg(unix)]
fn install_creation_stops(state: std::sync::Arc<AppState>) -> std::io::Result<()> {
    use tokio::signal::unix::{signal, SignalKind};
    let mut fast = signal(SignalKind::user_defined1())?;
    let mut character = signal(SignalKind::user_defined2())?;
    tokio::spawn(async move {
        loop {
            tokio::select! {
                Some(()) = fast.recv() => {
                    state.set_fast_creation_enabled(false);
                    tracing::info!("已停止新建极速桌，已有牌桌不变");
                }
                Some(()) = character.recv() => {
                    state.set_character_creation_enabled(false);
                    tracing::info!("已停止新增角色牌风，已有机器人不变");
                }
                else => break,
            }
        }
    });
    Ok(())
}
