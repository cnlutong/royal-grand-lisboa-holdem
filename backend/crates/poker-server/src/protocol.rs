use poker_core::RoomSnapshot;
use serde::{Deserialize, Serialize};
use serde_json::Value;

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ClientEnvelope {
    #[serde(default)]
    pub req_id: Option<u64>,
    #[serde(rename = "type")]
    pub msg_type: String,
    #[serde(default)]
    pub payload: Value,
    #[serde(default)]
    pub ts: Option<u64>,
}

#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct AckEnvelope {
    pub req_id: u64,
    pub ok: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub data: Option<Value>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub error: Option<String>,
}

#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct StatePushEnvelope {
    #[serde(rename = "type")]
    pub msg_type: &'static str,
    pub payload: RoomSnapshot,
}

#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct PongEnvelope {
    #[serde(rename = "type")]
    pub msg_type: &'static str,
    pub ts: u64,
}

impl AckEnvelope {
    pub fn ok(req_id: u64, data: Option<Value>) -> String {
        serde_json::to_string(&Self {
            req_id,
            ok: true,
            data,
            error: None,
        })
        .unwrap_or_else(|_| r#"{"ok":false,"error":"serialize error"}"#.to_string())
    }

    pub fn err(req_id: u64, error: impl Into<String>) -> String {
        serde_json::to_string(&Self {
            req_id,
            ok: false,
            data: None,
            error: Some(error.into()),
        })
        .unwrap_or_else(|_| r#"{"ok":false,"error":"serialize error"}"#.to_string())
    }
}

impl StatePushEnvelope {
    pub fn encode(snapshot: RoomSnapshot) -> String {
        serde_json::to_string(&Self {
            msg_type: "room:state",
            payload: snapshot,
        })
        .unwrap_or_default()
    }
}

impl PongEnvelope {
    pub fn encode(ts: u64) -> String {
        serde_json::to_string(&Self {
            msg_type: "pong",
            ts,
        })
        .unwrap_or_default()
    }
}
