use std::time::Duration;

use serde::Serialize;
use tokio::net::UdpSocket;

pub const LAN_BEACON_PORT: u16 = 41234;

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct LanBeaconPacket<'a> {
    service: &'a str,
    name: &'a str,
    port: u16,
    ws_path: &'a str,
}

/// Periodically broadcasts a UDP discovery beacon so Godot mobile clients
/// on the same Wi-Fi can discover a self-hosted LAN Rust server automatically.
pub fn spawn_lan_beacon(port: u16, server_name: String) {
    tokio::spawn(async move {
        let Ok(socket) = UdpSocket::bind("0.0.0.0:0").await else {
            tracing::warn!("LAN beacon: failed to bind UDP socket");
            return;
        };
        if socket.set_broadcast(true).is_err() {
            tracing::warn!("LAN beacon: failed to enable SO_BROADCAST");
            return;
        }
        let payload = serde_json::to_vec(&LanBeaconPacket {
            service: "royal-grand-lisboa-holdem",
            name: &server_name,
            port,
            ws_path: "/ws",
        })
        .unwrap_or_default();

        let dest = format!("255.255.255.255:{LAN_BEACON_PORT}");
        tracing::info!("LAN UDP discovery beacon active -> {dest} (server port {port})");
        loop {
            let _ = socket.send_to(&payload, &dest).await;
            tokio::time::sleep(Duration::from_secs(2)).await;
        }
    });
}
