//! Binary-level rollback exercise. Only test-owned loopback children receive signals.
use super::*;
use std::os::unix::fs::DirBuilderExt;
use std::path::{Path, PathBuf};
use std::process::{Child, Command, Stdio};
use tokio::io::{AsyncReadExt, AsyncWriteExt};

struct Sandbox(PathBuf);
impl Sandbox {
    fn new() -> Self {
        let dir = std::env::temp_dir().join(format!("dp-rollback-{}", uuid::Uuid::new_v4()));
        std::fs::DirBuilder::new().mode(0o700).create(&dir).unwrap();
        Self(dir)
    }
}
impl Drop for Sandbox {
    fn drop(&mut self) {
        let _ = std::fs::remove_dir_all(&self.0);
    }
}

struct Server {
    child: Child,
    address: std::net::SocketAddr,
}
impl Server {
    async fn start(binary: &Path, database: &Path) -> Self {
        let address = std::net::TcpListener::bind("127.0.0.1:0")
            .unwrap()
            .local_addr()
            .unwrap();
        let child = Command::new(binary)
            .env_clear()
            .env("PLAYER_DB", database)
            .env("BIND_ADDR", "127.0.0.1")
            .env("PORT", address.port().to_string())
            .env("LAN_BEACON", "0")
            .env("HJXPJ_FAST_PACE", "1")
            .env("HJXPJ_CHARACTER_STYLE", "1")
            .stdout(Stdio::null())
            .spawn()
            .unwrap();
        let mut server = Self { child, address };
        for _ in 0..200 {
            assert!(
                server.child.try_wait().unwrap().is_none(),
                "test server exited"
            );
            if tokio::net::TcpStream::connect(address).await.is_ok() {
                assert!(server.child.try_wait().unwrap().is_none());
                return server;
            }
            tokio::time::sleep(Duration::from_millis(20)).await;
        }
        panic!("test server startup exceeded timeout")
    }

    async fn client(&self) -> TestClient {
        TestClient::connect(&format!("ws://{}/ws", self.address)).await
    }

    async fn stop_gate(&mut self, signal: &str, probe: &mut TestClient, feature: &str) {
        assert!(self.child.try_wait().unwrap().is_none());
        assert!(Command::new("/bin/kill")
            .arg(signal)
            .arg(self.child.id().to_string())
            .status()
            .unwrap()
            .success());
        for _ in 0..25 {
            let list = probe.request("room:list", json!({})).await;
            if !list["data"]["capabilities"]
                .as_array()
                .unwrap()
                .contains(&json!(feature))
            {
                return;
            }
            tokio::time::sleep(Duration::from_millis(30)).await;
        }
        panic!("creation gate not disabled")
    }

    async fn assert_drained(&self) {
        let mut socket = tokio::net::TcpStream::connect(self.address).await.unwrap();
        socket
            .write_all(
                b"GET /api/server-info HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n",
            )
            .await
            .unwrap();
        let mut response = String::new();
        tokio::time::timeout(Duration::from_secs(3), socket.read_to_string(&mut response))
            .await
            .unwrap()
            .unwrap();
        let data: Value = serde_json::from_str(response.split_once("\r\n\r\n").unwrap().1).unwrap();
        assert_eq!(data["activeRooms"], 0);
    }
}
impl Drop for Server {
    fn drop(&mut self) {
        let _ = self.child.kill();
        let _ = self.child.wait();
    }
}

async fn checked_balance(client: &mut TestClient, expected: i64) {
    let profile = client.request("auth:me", json!({})).await;
    assert_eq!(profile["data"]["globalChips"], expected);
    assert_eq!(profile["data"]["handsPlayed"], 1);
}

#[tokio::test]
async fn binary_rollback() {
    let sandbox = Sandbox::new();
    let database = sandbox.0.join("players.sqlite3");
    let mut server = Server::start(Path::new(env!("CARGO_BIN_EXE_poker-server")), &database).await;
    let mut host = server.client().await;
    let mut guest = server.client().await;
    let mut probe = server.client().await;
    let mut practice = server.client().await;
    let owner = host.register_login("owner@example.org").await;
    guest.register_login("guest@example.org").await;
    probe.register_login("probe@example.org").await;
    practice.register_login("bot@example.org").await;
    let caps = json!(["fastPaceV1", "characterStyleV1"]);
    let create = json!({"playerName":"A","capabilities":caps,"config":{
        "paceMode":"fast","initialChips":1000,"maxPlayers":2,
        "smallBlind":10,"bigBlind":20,"ante":0,"turnSeconds":30
    }});
    let bots = json!({"playerName":"C","capabilities":caps,"bots":1,"botStyle":"character"});
    let created = host.request("room:create", create.clone()).await;
    let code = &created["data"]["roomCode"];
    assert_eq!(created["ok"], true);
    assert_eq!(
        guest
            .request(
                "room:join",
                json!({"roomCode":code,"playerName":"B","capabilities":caps})
            )
            .await["ok"],
        true
    );
    assert_eq!(host.request("room:start", json!({})).await["ok"], true);
    let dealt = host.wait_state(|s| s["actingSeat"] == 0).await;
    server.stop_gate("-USR1", &mut probe, "fastPaceV1").await;
    assert_eq!(probe.request("room:create", create).await["ok"], false);
    assert_eq!(
        practice.request("room:create", bots.clone()).await["ok"],
        true
    );
    server
        .stop_gate("-USR2", &mut probe, "characterStyleV1")
        .await;
    assert_eq!(probe.request("room:create", bots).await["ok"], false);
    assert_eq!(practice.request("room:start", json!({})).await["ok"], true);
    let running = practice.wait_state(|s| s["street"] == "preflop").await;
    assert!(running["seats"]
        .as_array()
        .unwrap()
        .iter()
        .any(|s| s["bot"]["styleSource"] == "character"));
    assert_eq!(practice.request("room:leave", json!({})).await["ok"], true);
    let old_style = probe
        .request(
            "room:create",
            json!({"playerName":"P","bots":1,"botStyle":"random"}),
        )
        .await;
    assert_eq!(
        old_style["data"]["snapshot"]["config"]["paceMode"],
        "normal"
    );
    assert_eq!(probe.request("room:leave", json!({})).await["ok"], true);

    drop(host);
    let mut resumed = server.client().await;
    assert_eq!(
        resumed
            .request("auth:resume", json!({"token":owner["token"]}))
            .await["ok"],
        true
    );
    let restored = resumed
        .request(
            "room:reconnect",
            json!({"roomCode":code,"capabilities":caps,
        "reconnectToken":created["data"]["reconnectToken"]}),
        )
        .await;
    let snapshot = &restored["data"]["snapshot"];
    assert_eq!(snapshot["turnDeadline"], dealt["turnDeadline"]);
    assert_eq!(snapshot["config"]["paceMode"], "fast");
    assert_eq!(
        resumed
            .request(
                "game:action",
                json!({"type":"fold","turnId":dealt["turnId"]})
            )
            .await["ok"],
        true
    );
    let shown = guest.wait_state(|s| s["presentingSeat"] == 0).await;
    assert_eq!(
        shown["presentationDurationMs"],
        poker_core::PaceMode::Fast.presentation_ms(false)
    );
    guest.wait_state(|s| s["street"] == "showdown").await;
    for (client, amount) in [(&mut resumed, 9990), (&mut guest, 10010)] {
        assert_eq!(client.request("room:leave", json!({})).await["ok"], true);
        checked_balance(client, amount).await;
    }
    server.assert_drained().await;
    println!("USR1 + USR2: new settings rejected independently, original fast table reconnected and settled, activeRooms=0, balances=9990+10010");
    drop(server);
    let Some(previous) = std::env::var_os("HJXPJ_ROLLBACK_BINARY") else {
        println!("Compatibility binary not supplied, historical restart untested");
        return;
    };
    let backup = sandbox.0.join("before-rollback.sqlite3");
    std::fs::copy(&database, &backup).unwrap();
    let old = Server::start(Path::new(&previous), &database).await;
    for (account, amount) in [("owner", 9990), ("guest", 10010)] {
        let mut c = old.client().await;
        assert_eq!(
            c.request(
                "auth:login",
                json!({"email":format!("{account}@example.org"),"password":"secret123"})
            )
            .await["ok"],
            true
        );
        checked_balance(&mut c, amount).await;
        let lobby = c.request("room:list", json!({})).await;
        assert!(lobby["data"]["capabilities"].is_null());
        let normal = c
            .request(
                "room:create",
                json!({"playerName":"P","bots":1,"botStyle":"random"}),
            )
            .await;
        assert_eq!(normal["ok"], true);
        assert!(normal["data"]["snapshot"]["config"]["paceMode"].is_null());
        assert_eq!(c.request("room:leave", json!({})).await["ok"], true);
    }
    old.assert_drained().await;
    println!("Compatibility binary restarted on drained temporary SQLite after backup: balances=9990+10010, hands=1+1, legacy random creation passed, activeRooms=0");
}
