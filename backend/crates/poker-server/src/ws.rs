use std::sync::Arc;

use axum::extract::ws::{Message, WebSocket};
use futures_util::{SinkExt, StreamExt};
use poker_core::{
    ActionResult, AddBotPayload, BuyChipsPayload, ConfigureBotPayload, CreateRoomPayload,
    JoinRoomPayload, PlayerActionPayload, ReconnectPayload, RemoveBotPayload, SetCharacterPayload,
    SitDownPayload,
};
use serde_json::json;
use tokio::sync::{mpsc, oneshot};

use crate::protocol::{AckEnvelope, ClientEnvelope, PongEnvelope};
use crate::room_actor::{BoundSession, RoomCommand};
use crate::state::AppState;

struct ConnContext {
    room_code: String,
    player_id: String,
}

pub async fn handle_socket(socket: WebSocket, state: Arc<AppState>) {
    let conn_id = state.alloc_conn_id();
    let (mut ws_sender, mut ws_receiver) = socket.split();
    let (out_tx, mut out_rx) = mpsc::unbounded_channel::<String>();

    let writer = tokio::spawn(async move {
        while let Some(text) = out_rx.recv().await {
            if ws_sender.send(Message::Text(text.into())).await.is_err() {
                break;
            }
        }
    });

    let mut ctx: Option<ConnContext> = None;

    while let Some(Ok(msg)) = ws_receiver.next().await {
        match msg {
            Message::Text(text) => {
                let parsed: Result<ClientEnvelope, _> = serde_json::from_str(&text);
                let Ok(env) = parsed else {
                    continue;
                };

                if env.msg_type == "ping" {
                    let ts = env.ts.unwrap_or(0);
                    let _ = out_tx.send(PongEnvelope::encode(ts));
                    continue;
                }

                let req_id = env.req_id;
                let reply_text = dispatch_envelope(
                    &state,
                    conn_id,
                    &out_tx,
                    &mut ctx,
                    env.msg_type,
                    env.payload,
                    req_id,
                )
                .await;

                if let Some(resp) = reply_text {
                    let _ = out_tx.send(resp);
                }
            }
            Message::Close(_) => break,
            _ => {}
        }
    }

    if let Some(bound) = ctx {
        if let Some(room) = state.get_room(&bound.room_code).await {
            let _ = room.send(RoomCommand::Disconnect {
                player_id: bound.player_id,
                conn_id,
            });
        }
    }

    drop(out_tx);
    let _ = writer.await;
}

fn reply_action(req_id: Option<u64>, res: ActionResult) -> Option<String> {
    let id = req_id?;
    if res.ok {
        Some(AckEnvelope::ok(id, Some(json!({}))))
    } else {
        Some(AckEnvelope::err(
            id,
            res.error.unwrap_or_else(|| "操作失败".to_string()),
        ))
    }
}

async fn dispatch_envelope(
    state: &Arc<AppState>,
    conn_id: u64,
    out_tx: &mpsc::UnboundedSender<String>,
    ctx: &mut Option<ConnContext>,
    msg_type: String,
    payload: serde_json::Value,
    req_id: Option<u64>,
) -> Option<String> {
    match msg_type.as_str() {
        "room:create" => {
            let parsed: Result<CreateRoomPayload, _> = serde_json::from_value(payload);
            let payload = match parsed {
                Ok(p) => p,
                Err(e) => {
                    return req_id.map(|id| AckEnvelope::err(id, format!("参数格式错误: {e}")))
                }
            };

            let room = match state.create_room(payload.config).await {
                Ok(r) => r,
                Err(e) => return req_id.map(|id| AckEnvelope::err(id, e)),
            };

            let (tx, rx) = oneshot::channel();
            if let Err(e) = room.send(RoomCommand::InitHost {
                payload,
                session: BoundSession {
                    conn_id,
                    tx: out_tx.clone(),
                },
                reply: tx,
            }) {
                return req_id.map(|id| AckEnvelope::err(id, e));
            }

            match rx.await {
                Ok(Ok(data)) => {
                    *ctx = Some(ConnContext {
                        room_code: data.room_code.clone(),
                        player_id: data.player_id.clone(),
                    });
                    req_id.map(|id| AckEnvelope::ok(id, serde_json::to_value(data).ok()))
                }
                Ok(Err(e)) => req_id.map(|id| AckEnvelope::err(id, e)),
                Err(_) => req_id.map(|id| AckEnvelope::err(id, "创建房间失败")),
            }
        }

        "room:join" => {
            let parsed: Result<JoinRoomPayload, _> = serde_json::from_value(payload);
            let payload = match parsed {
                Ok(p) => p,
                Err(e) => {
                    return req_id.map(|id| AckEnvelope::err(id, format!("参数格式错误: {e}")))
                }
            };
            let Some(room) = state.get_room(&payload.room_code).await else {
                return req_id.map(|id| AckEnvelope::err(id, "房间号不存在或已关闭"));
            };

            let (tx, rx) = oneshot::channel();
            if let Err(e) = room.send(RoomCommand::Join {
                payload,
                session: BoundSession {
                    conn_id,
                    tx: out_tx.clone(),
                },
                reply: tx,
            }) {
                return req_id.map(|id| AckEnvelope::err(id, e));
            }

            match rx.await {
                Ok(Ok(data)) => {
                    *ctx = Some(ConnContext {
                        room_code: data.room_code.clone(),
                        player_id: data.player_id.clone(),
                    });
                    req_id.map(|id| AckEnvelope::ok(id, serde_json::to_value(data).ok()))
                }
                Ok(Err(e)) => req_id.map(|id| AckEnvelope::err(id, e)),
                Err(_) => req_id.map(|id| AckEnvelope::err(id, "加入房间失败")),
            }
        }

        "room:reconnect" => {
            let parsed: Result<ReconnectPayload, _> = serde_json::from_value(payload);
            let payload = match parsed {
                Ok(p) => p,
                Err(e) => {
                    return req_id.map(|id| AckEnvelope::err(id, format!("参数格式错误: {e}")))
                }
            };
            let Some(room) = state.get_room(&payload.room_code).await else {
                return req_id.map(|id| AckEnvelope::err(id, "房间不存在"));
            };

            let (tx, rx) = oneshot::channel();
            if let Err(e) = room.send(RoomCommand::Reconnect {
                reconnect_token: payload.reconnect_token,
                session: BoundSession {
                    conn_id,
                    tx: out_tx.clone(),
                },
                reply: tx,
            }) {
                return req_id.map(|id| AckEnvelope::err(id, e));
            }

            match rx.await {
                Ok(Ok(data)) => {
                    *ctx = Some(ConnContext {
                        room_code: data.room_code.clone(),
                        player_id: data.player_id.clone(),
                    });
                    req_id.map(|id| AckEnvelope::ok(id, serde_json::to_value(data).ok()))
                }
                Ok(Err(e)) => req_id.map(|id| AckEnvelope::err(id, e)),
                Err(_) => req_id.map(|id| AckEnvelope::err(id, "重连失败")),
            }
        }

        "room:leave" => {
            let Some(bound) = ctx.take() else {
                return reply_action(req_id, ActionResult::ok());
            };
            if let Some(room) = state.get_room(&bound.room_code).await {
                let (tx, rx) = oneshot::channel();
                let _ = room.send(RoomCommand::Leave {
                    player_id: bound.player_id,
                    conn_id,
                    reply: tx,
                });
                if let Ok((res, empty)) = rx.await {
                    if empty {
                        state.remove_room(&bound.room_code).await;
                    }
                    return reply_action(req_id, res);
                }
            }
            reply_action(req_id, ActionResult::ok())
        }

        other => {
            let Some(bound) = ctx.as_ref() else {
                return reply_action(req_id, ActionResult::err("未加入房间"));
            };
            let Some(room) = state.get_room(&bound.room_code).await else {
                return reply_action(req_id, ActionResult::err("房间不存在"));
            };
            let player_id = bound.player_id.clone();
            let (tx, rx) = oneshot::channel();

            let cmd = match other {
                "room:start" => RoomCommand::StartGame {
                    player_id,
                    reply: tx,
                },
                "room:sit" => match serde_json::from_value::<SitDownPayload>(payload) {
                    Ok(p) => RoomCommand::SitDown {
                        player_id,
                        payload: p,
                        reply: tx,
                    },
                    Err(e) => return reply_action(req_id, ActionResult::err(format!("参数错误: {e}"))),
                },
                "room:stand" => RoomCommand::StandUp {
                    player_id,
                    reply: tx,
                },
                "room:buyChips" => match serde_json::from_value::<BuyChipsPayload>(payload) {
                    Ok(p) => RoomCommand::BuyChips {
                        player_id,
                        payload: p,
                        reply: tx,
                    },
                    Err(e) => return reply_action(req_id, ActionResult::err(format!("参数错误: {e}"))),
                },
                "room:setCharacter" => match serde_json::from_value::<SetCharacterPayload>(payload)
                {
                    Ok(p) => RoomCommand::SetCharacter {
                        player_id,
                        payload: p,
                        reply: tx,
                    },
                    Err(e) => return reply_action(req_id, ActionResult::err(format!("参数错误: {e}"))),
                },
                "room:addBot" => {
                    let p = if payload.is_null() {
                        AddBotPayload::default()
                    } else {
                        match serde_json::from_value::<AddBotPayload>(payload) {
                            Ok(v) => v,
                            Err(e) => {
                                return reply_action(
                                    req_id,
                                    ActionResult::err(format!("参数错误: {e}")),
                                )
                            }
                        }
                    };
                    RoomCommand::AddBot {
                        player_id,
                        payload: p,
                        reply: tx,
                    }
                }
                "room:configureBot" => match serde_json::from_value::<ConfigureBotPayload>(payload)
                {
                    Ok(p) => RoomCommand::ConfigureBot {
                        player_id,
                        payload: p,
                        reply: tx,
                    },
                    Err(e) => return reply_action(req_id, ActionResult::err(format!("参数错误: {e}"))),
                },
                "room:removeBot" => match serde_json::from_value::<RemoveBotPayload>(payload) {
                    Ok(p) => RoomCommand::RemoveBot {
                        player_id,
                        payload: p,
                        reply: tx,
                    },
                    Err(e) => return reply_action(req_id, ActionResult::err(format!("参数错误: {e}"))),
                },
                "room:showCards" => RoomCommand::ShowCards {
                    player_id,
                    reply: tx,
                },
                "game:action" => match serde_json::from_value::<PlayerActionPayload>(payload) {
                    Ok(p) => RoomCommand::GameAction {
                        player_id,
                        payload: p,
                        reply: tx,
                    },
                    Err(e) => return reply_action(req_id, ActionResult::err(format!("参数错误: {e}"))),
                },
                _ => return reply_action(req_id, ActionResult::err(format!("未知指令: {other}"))),
            };

            if let Err(e) = room.send(cmd) {
                return reply_action(req_id, ActionResult::err(e));
            }
            match rx.await {
                Ok(res) => reply_action(req_id, res),
                Err(_) => reply_action(req_id, ActionResult::err("房间无响应")),
            }
        }
    }
}
