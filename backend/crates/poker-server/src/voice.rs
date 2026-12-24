use axum::http::Uri;
use livekit_token::{AccessToken, VideoGrants};
use serde_json::{json, Value};
use std::{
    env,
    sync::{
        atomic::{AtomicU64, Ordering},
        Arc,
    },
    time::Duration,
};

pub struct VoiceConfig {
    url: String,
    key: String,
    secret: String,
}

impl VoiceConfig {
    pub fn load() -> Option<Arc<Self>> {
        let read = |key| {
            env::var(key)
                .ok()
                .map(|s| s.trim().to_owned())
                .filter(|s| !s.is_empty())
        };
        let values = (
            read("LIVEKIT_URL"),
            read("LIVEKIT_API_KEY"),
            read("LIVEKIT_API_SECRET"),
        );
        match values {
            (None, None, None) => None,
            (Some(url), Some(key), Some(secret)) => {
                if !Self::valid_endpoint(&url, &key, &secret) {
                    tracing::warn!("牌桌语音已禁用，请检查 LiveKit 地址与凭证。非本机地址须用 wss 和非开发凭证");
                    return None;
                }
                Some(Arc::new(Self { url, key, secret }))
            }
            _ => {
                tracing::warn!("牌桌语音已禁用，LiveKit 环境变量配置不完整");
                None
            }
        }
    }

    fn valid_endpoint(url: &str, key: &str, secret: &str) -> bool {
        let Ok(uri) = url.parse::<Uri>() else {
            return false;
        };
        let Some(authority) = uri.authority() else {
            return false;
        };
        let host = authority.host();
        if host.is_empty()
            || authority.as_str().contains('@')
            || uri.query().is_some()
            || url.contains('#')
            || authority.as_str().strip_prefix(host).is_none_or(|suffix| {
                !suffix.is_empty() && !matches!(authority.port_u16(), Some(1..))
            })
        {
            return false;
        }
        let local = matches!(host, "localhost" | "127.0.0.1" | "[::1]");
        match uri.scheme_str() {
            Some("ws") => local,
            Some("wss") => local || (key != "devkey" && secret != "secret"),
            _ => false,
        }
    }
}

pub struct Voice {
    config: Arc<VoiceConfig>,
    room: uuid::Uuid,
    epoch: AtomicU64,
}

impl Voice {
    pub fn new(config: Arc<VoiceConfig>) -> Self {
        Self {
            config,
            room: uuid::Uuid::new_v4(),
            epoch: AtomicU64::new(1),
        }
    }

    pub fn epoch(&self) -> u64 {
        self.epoch.load(Ordering::Relaxed)
    }

    // Existing JWTs can outlive a seat. Move remaining clients to a fresh
    // channel so a departed client cannot follow using a cached grant.
    pub fn rotate(&self) {
        self.epoch.fetch_add(1, Ordering::Relaxed);
    }

    pub fn ticket(&self, player: &str) -> Result<Value, String> {
        let epoch = self.epoch();
        let token = AccessToken::with_api_key(&self.config.key, &self.config.secret)
            .with_identity(player)
            .with_ttl(Duration::from_secs(60))
            .with_grants(VideoGrants {
                room: format!("{}-{epoch}", self.room),
                room_join: true,
                can_subscribe: Some(true),
                can_publish: Some(true),
                can_publish_sources: vec!["microphone".into()],
                can_publish_data: Some(false),
                ..Default::default()
            })
            .to_jwt()
            .map_err(|_| "语音凭证生成失败".to_owned())?;
        Ok(json!({"url":self.config.url,"token":token,"epoch":epoch}))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn restrict_development_endpoints_and_credentials_to_loopback() {
        let valid = |url| VoiceConfig::valid_endpoint(url, "key", "test-secret");
        assert!(valid("wss://voice.example.org:443"));
        assert!(valid("ws://[::1]:7880"));
        assert!(VoiceConfig::valid_endpoint(
            "ws://127.0.0.1:17880",
            "devkey",
            "secret"
        ));
        for url in [
            "ws://voice.example.org",
            "ws://localhost.example.org",
            "https://voice.example.org",
            "wss://user@voice.example.org",
            "wss://voice.example.org?token=x",
            "wss://voice.example.org:99999",
            "wss://voice.example.org:0",
            "wss://voice.example.org#fragment",
            "wss://",
        ] {
            assert!(!valid(url), "{url}");
        }
        assert!(!VoiceConfig::valid_endpoint(
            "wss://voice.example.org",
            "devkey",
            "secret"
        ));
    }

    #[test]
    fn microphone_only_and_channel_changes_after_departure() {
        let v = Voice::new(Arc::new(VoiceConfig {
            url: "ws://localhost".into(),
            key: "devkey".into(),
            secret: "secret".into(),
        }));
        let grant = || {
            livekit_token::TokenVerifier::with_api_key(&v.config.key, &v.config.secret)
                .verify(v.ticket("p").unwrap()["token"].as_str().unwrap())
                .unwrap()
                .video
        };
        let g = grant();
        assert_eq!(g.can_publish_sources, ["microphone"]);
        assert_eq!(g.can_publish_data, Some(false));
        assert!(g.room_join && !g.room_admin);
        assert_eq!(g.can_publish, Some(true));
        assert_eq!(g.can_subscribe, Some(true));
        v.rotate();
        assert_ne!(g.room, grant().room);
    }
}
