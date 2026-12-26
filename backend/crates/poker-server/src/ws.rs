use std::sync::Arc;
use std::time::Duration;
use tokio::time::timeout;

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
use crate::room_actor::{BoundSession, JoinQuote, RoomCommand};
use crate::state::AppState;

struct ConnContext {
    room_code: String,
    player_id: String,
}

fn parse_join(
    payload: serde_json::Value,
) -> Result<(JoinRoomPayload, JoinQuote), serde_json::Error> {
    use serde::Deserialize;
    // A malformed or null quote must not silently fall back to legacy admission.
    let quote = JoinQuote {
        practice: payload
            .get("expectedPractice")
            .map(bool::deserialize)
            .transpose()?,
        initial_chips: payload
            .get("expectedInitialChips")
            .map(i64::deserialize)
            .transpose()?,
    };
    Ok((serde_json::from_value(payload)?, quote))
}

pub async fn handle_socket(socket: WebSocket, state: Arc<AppState>) {
    let conn_id = state.alloc_conn_id();
    let (mut ws_sender, mut ws_receiver) = socket.split();
    let (out_tx, mut out_rx) = mpsc::channel::<String>(32);

    let writer = tokio::spawn(async move {
        while let Some(text) = out_rx.recv().await {
            if !matches!(
                timeout(
                    Duration::from_secs(8),
                    ws_sender.send(Message::Text(text.into()))
                )
                .await,
                Ok(Ok(()))
            ) {
                break;
            }
        }
    });

    let mut login = None;
    let mut prepared = None;
    let mut ctx: Option<ConnContext> = None;

    let mut window = tokio::time::Instant::now();
    let mut frames = 0;
    let mut auth_attempts = std::collections::VecDeque::new();
    loop {
        let msg = tokio::select! {
            _ = out_tx.closed() => break,
            next = timeout(Duration::from_secs(45), ws_receiver.next()) => {
                let Ok(Some(Ok(message))) = next else {break};
                message
            }
        };
        if login
            .as_ref()
            .is_some_and(|user| !state.accounts.valid(user))
        {
            break;
        }
        if window.elapsed() >= Duration::from_secs(1) {
            window = tokio::time::Instant::now();
            frames = 0;
        }
        frames += 1;
        if frames > 60 || out_tx.capacity() == 0 {
            break;
        }
        match msg {
            Message::Text(text) => {
                let parsed: Result<ClientEnvelope, _> = serde_json::from_str(&text);
                let Ok(env) = parsed else {
                    continue;
                };

                if env.msg_type == "ping" {
                    let ts = env.ts.unwrap_or(0);
                    let _ = out_tx.try_send(PongEnvelope::encode(ts));
                    if let (Some(bound), Some(version)) =
                        (&ctx, env.payload["stateVersion"].as_u64())
                    {
                        let Some(room) = state.get_room(&bound.room_code).await else {
                            break;
                        };
                        if room
                            .from_connection(
                                conn_id,
                                RoomCommand::Sync {
                                    player_id: bound.player_id.clone(),
                                    version,
                                },
                            )
                            .is_err()
                        {
                            break;
                        }
                    }
                    continue;
                }

                let req_id = env.req_id;
                if env.msg_type.starts_with("auth:") {
                    let Some(id) = req_id else { continue };
                    if matches!(
                        env.msg_type.as_str(),
                        "auth:login" | "auth:register" | "auth:reset" | "auth:delete"
                    ) {
                        let now = tokio::time::Instant::now();
                        auth_attempts.retain(|t| now.duration_since(*t) < Duration::from_secs(60));
                        if auth_attempts.len() >= 10 {
                            let _ =
                                out_tx.try_send(AckEnvelope::err(id, "操作过于频繁，请稍后再试"));
                            continue;
                        }
                        auth_attempts.push_back(now);
                    }
                    let result = if ctx.is_some()
                        && !matches!(
                            env.msg_type.as_str(),
                            "auth:me" | "auth:profile" | "auth:player"
                        ) {
                        Err("请先离开房间")
                    } else {
                        state
                            .accounts
                            .request(&mut login, env.msg_type, env.payload, &mut prepared)
                            .await
                    };
                    let _ = out_tx.try_send(match result {
                        Ok(data) => AckEnvelope::ok(id, Some(data)),
                        Err(error) => AckEnvelope::err(id, error),
                    });
                    continue;
                }
                let Some(user) = &login else {
                    if let Some(id) = req_id {
                        let _ = out_tx.try_send(AckEnvelope::err(id, "请先登录"));
                    }
                    continue;
                };
                let reply_text = dispatch_envelope(
                    user.id,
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
                    let _ = out_tx.try_send(resp);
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
    writer.abort();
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
    account_id: i64,
    state: &Arc<AppState>,
    conn_id: u64,
    out_tx: &mpsc::Sender<String>,
    ctx: &mut Option<ConnContext>,
    msg_type: String,
    payload: serde_json::Value,
    req_id: Option<u64>,
) -> Option<String> {
    if ctx.is_some()
        && matches!(
            msg_type.as_str(),
            "room:create" | "room:join" | "room:reconnect" | "room:recoverEntry"
        )
    {
        return req_id.map(|id| AckEnvelope::err(id, "请先离开当前房间"));
    }
    // Serde also accepts structs encoded as positional arrays. Entry terms
    // and action authorization are checked by name, so require JSON objects.
    let valid_shape = match msg_type.as_str() {
        "room:create" => {
            payload.is_object() && payload.get("config").is_none_or(|cfg| cfg.is_object())
        }
        "room:join" | "game:action" => payload.is_object(),
        _ => true,
    };
    if !valid_shape {
        return req_id.map(|id| AckEnvelope::err(id, "参数格式错误，请使用对象"));
    }
    // Every entry attempt declares its own capabilities. In particular a recovered
    // entry must not inherit support from the socket which originally bought in.
    let supports = |feature: &str| {
        payload["capabilities"]
            .as_array()
            .is_some_and(|caps| caps.iter().any(|value| value == feature))
    };
    let fast = supports("fastPaceV1");
    let style_access = crate::room_actor::StyleAccess {
        capable: supports("characterStyleV1"),
        enabled: state.character_creation_enabled(),
    };
    let unsupported = |mode| mode == poker_core::PaceMode::Fast && !fast;
    let update = || req_id.map(|id| AckEnvelope::err(id, "此桌为极速模式，请更新后加入"));
    let entry = payload
        .get("entryKey")
        .and_then(|v| v.as_str())
        .map(str::to_owned);
    match msg_type.as_str() {
        "room:create" => {
            let parsed: Result<CreateRoomPayload, _> = serde_json::from_value(payload);
            let payload = match parsed {
                Ok(p) => p,
                Err(e) => {
                    return req_id.map(|id| AckEnvelope::err(id, format!("参数格式错误: {e}")))
                }
            };

            if unsupported(payload.config.pace_mode) {
                return update();
            }
            if payload.bots.unwrap_or_default() > 0 {
                if let Err(error) = style_access.check(payload.bot_style.as_ref(), false) {
                    return req_id.map(|id| AckEnvelope::err(id, error));
                }
            } else if payload.bot_style.as_ref().is_some_and(|s| s == "character") {
                return req_id.map(|id| AckEnvelope::err(id, "角色牌风仅适用于练习桌"));
            }
            let room = match state.create_room(payload.config).await {
                Ok(r) => r,
                Err(e) => return req_id.map(|id| AckEnvelope::err(id, e)),
            };

            let (tx, rx) = oneshot::channel();
            if let Err(e) = room.send(RoomCommand::InitHost {
                payload,
                session: BoundSession {
                    account_id,
                    conn_id,
                    tx: out_tx.clone(),
                },
                reply: tx,
            }) {
                return req_id.map(|id| AckEnvelope::err(id, e));
            }

            match rx.await {
                Ok(Ok(data)) => {
                    state
                        .remember_entry(account_id, entry.as_deref(), &data)
                        .await;
                    *ctx = Some(ConnContext {
                        room_code: data.room_code.clone(),
                        player_id: data.player_id.clone(),
                    });
                    req_id.map(|id| AckEnvelope::ok(id, serde_json::to_value(data).ok()))
                }
                Ok(Err(e)) => {
                    state.remove_room(&room.room_code).await;
                    req_id.map(|id| AckEnvelope::err(id, e))
                }
                Err(_) => req_id.map(|id| AckEnvelope::err(id, "创建房间失败")),
            }
        }

        "voice:token" => {
            let id = req_id?;
            let Some(bound) = ctx.as_ref() else {
                return Some(AckEnvelope::err(id, "未加入房间"));
            };
            let Some(room) = state.get_room(&bound.room_code).await else {
                return Some(AckEnvelope::err(id, "房间不存在"));
            };
            let (reply, rx) = oneshot::channel();
            let cmd = RoomCommand::VoiceTicket { player_id: bound.player_id.clone(), reply };
            if let Err(e) = room.from_connection(conn_id, cmd) {
                return Some(AckEnvelope::err(id, e));
            }
            Some(match rx.await {
                Ok(Ok(data)) => AckEnvelope::ok(id, Some(data)),
                Ok(Err(e)) => AckEnvelope::err(id, e),
                Err(_) => AckEnvelope::err(id, "连接已变更"),
            })
        }
        "room:current" => req_id.map(|id| {
            let code = ctx.as_ref().map(|bound| &bound.room_code);
            AckEnvelope::ok(id, Some(json!({"roomCode":code})))
        }),
        "room:list" => {
            let rooms = state.list_rooms().await;
            req_id.map(|id| {
                AckEnvelope::ok(
                    id,
                    Some(json!({
                        "rooms":rooms, "supportsPassword":true,
                        "capabilities":state.creation_capabilities(),
                    })),
                )
            })
        }
        "room:quote" => {
            let code = payload["roomCode"].as_str().unwrap_or("");
            let summary = state
                .get_room(code)
                .await
                .and_then(|room| room.summary.borrow().clone());
            req_id.map(|id| match summary {
                Some(data) => AckEnvelope::ok(id, Some(json!(data))),
                None => AckEnvelope::err(id, "房间号不存在或已关闭"),
            })
        }
        "room:join" => {
            let (payload, quote) = match parse_join(payload) {
                Ok(p) => p,
                Err(e) => {
                    return req_id.map(|id| AckEnvelope::err(id, format!("参数格式错误: {e}")))
                }
            };
            let Some(room) = state.get_room(&payload.room_code).await else {
                return req_id.map(|id| AckEnvelope::err(id, "房间号不存在或已关闭"));
            };

            if unsupported(room.pace_mode) {
                return update();
            }
            if payload
                .expected_pace_mode
                .is_some_and(|mode| mode != room.pace_mode)
            {
                return req_id.map(|id| AckEnvelope::err(id, "牌桌节奏已变化，请重新确认"));
            }
            let (tx, rx) = oneshot::channel();
            let session = BoundSession {
                account_id,
                conn_id,
                tx: out_tx.clone(),
            };
            let command = if let Some(reconnect_token) = payload.reconnect_token.clone() {
                RoomCommand::Reconnect {
                    reconnect_token,
                    quote,
                    session,
                    reply: tx,
                }
            } else {
                RoomCommand::Join {
                    payload,
                    quote,
                    session,
                    reply: tx,
                }
            };
            if let Err(e) = room.send(command) {
                return req_id.map(|id| AckEnvelope::err(id, e));
            }

            match rx.await {
                Ok(Ok(data)) => {
                    state
                        .remember_entry(account_id, entry.as_deref(), &data)
                        .await;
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

        "room:reconnect" | "room:recoverEntry" => {
            let payload: ReconnectPayload = if msg_type == "room:recoverEntry" {
                let Some(session) = state
                    .recover_entry(account_id, entry.as_deref().unwrap_or(""))
                    .await
                else {
                    return req_id.map(|id| AckEnvelope::err(id, "未找到入桌记录"));
                };
                session
            } else {
                match serde_json::from_value(payload) {
                    Ok(p) => p,
                    Err(e) => {
                        return req_id.map(|id| AckEnvelope::err(id, format!("参数格式错误: {e}")))
                    }
                }
            };
            let Some(room) = state.get_room(&payload.room_code).await else {
                return req_id.map(|id| AckEnvelope::err(id, "房间不存在"));
            };

            if unsupported(room.pace_mode) {
                return update();
            }
            let (tx, rx) = oneshot::channel();
            if let Err(e) = room.send(RoomCommand::Reconnect {
                reconnect_token: payload.reconnect_token,
                quote: JoinQuote::default(),
                session: BoundSession {
                    account_id,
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
            let Some(bound) = ctx.as_ref() else {
                return reply_action(req_id, ActionResult::ok());
            };
            if let Some(room) = state.get_room(&bound.room_code).await {
                let (tx, rx) = oneshot::channel();
                let _ = room.send(RoomCommand::Leave {
                    player_id: bound.player_id.clone(),
                    conn_id,
                    reply: tx,
                });
                if let Ok((res, empty)) = rx.await {
                    if empty {
                        state.remove_room(&bound.room_code).await;
                    }
                    if res.ok {
                        *ctx = None;
                    }
                    return reply_action(req_id, res);
                }
            }
            *ctx = None;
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

            let turn_id = payload.get("turnId").and_then(|id| id.as_u64());
            // Only old normal-table clients can omit the turn id.
            if other == "game:action"
                && turn_id.is_none()
                && (room.pace_mode == poker_core::PaceMode::Fast || payload.get("turnId").is_some())
            {
                return reply_action(req_id, ActionResult::err("本次行动已过期，请查看最新牌局"));
            }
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
                    Err(e) => {
                        return reply_action(req_id, ActionResult::err(format!("参数错误: {e}")))
                    }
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
                    Err(e) => {
                        return reply_action(req_id, ActionResult::err(format!("参数错误: {e}")))
                    }
                },
                "room:setCharacter" => match serde_json::from_value::<SetCharacterPayload>(payload)
                {
                    Ok(p) => RoomCommand::SetCharacter {
                        player_id,
                        payload: p,
                        reply: tx,
                    },
                    Err(e) => {
                        return reply_action(req_id, ActionResult::err(format!("参数错误: {e}")))
                    }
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
                    if let Err(error) = style_access.check(p.style.as_ref(), false) {
                        return reply_action(req_id, ActionResult::err(error));
                    }
                    RoomCommand::AddBot {
                        player_id,
                        payload: p,
                        reply: tx,
                    }
                }
                "room:configureBot" => match serde_json::from_value::<ConfigureBotPayload>(payload)
                {
                    Ok(p) => RoomCommand::ConfigureBot {
                        access: style_access,
                        player_id,
                        payload: p,
                        reply: tx,
                    },
                    Err(e) => {
                        return reply_action(req_id, ActionResult::err(format!("参数错误: {e}")))
                    }
                },
                "room:removeBot" => match serde_json::from_value::<RemoveBotPayload>(payload) {
                    Ok(p) => RoomCommand::RemoveBot {
                        player_id,
                        payload: p,
                        reply: tx,
                    },
                    Err(e) => {
                        return reply_action(req_id, ActionResult::err(format!("参数错误: {e}")))
                    }
                },
                "room:showCards" => RoomCommand::ShowCards {
                    player_id,
                    reply: tx,
                },
                "game:action" => match serde_json::from_value::<PlayerActionPayload>(payload) {
                    Ok(p) => RoomCommand::GameAction {
                        turn_id,
                        player_id,
                        payload: p,
                        reply: tx,
                    },
                    Err(e) => {
                        return reply_action(req_id, ActionResult::err(format!("参数错误: {e}")))
                    }
                },
                _ => return reply_action(req_id, ActionResult::err(format!("未知指令: {other}"))),
            };

            if let Err(e) = room.from_connection(conn_id, cmd) {
                return reply_action(req_id, ActionResult::err(e));
            }
            match rx.await {
                Ok(res) => reply_action(req_id, res),
                Err(_) => reply_action(req_id, ActionResult::err("房间无响应")),
            }
        }
    }
}
