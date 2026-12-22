use std::collections::HashMap;
use std::time::Duration;

use poker_core::{
    system_time_ms, ActionResult, AddBotPayload, AddPlayerParams, BuyChipsPayload,
    ConfigureBotPayload, CreateRoomPayload, JoinRoomData, JoinRoomPayload, PlayerActionPayload,
    PokerRoom, PokerRoomOptions, RemoveBotPayload, SetCharacterPayload, SitDownPayload,
};
use tokio::sync::{mpsc, oneshot};

use crate::protocol::StatePushEnvelope;

pub type ClientTx = mpsc::UnboundedSender<String>;

#[derive(Clone)]
pub struct RoomHandle {
    pub room_code: String,
    tx: mpsc::UnboundedSender<RoomCommand>,
}

impl RoomHandle {
    pub fn send(&self, cmd: RoomCommand) -> Result<(), String> {
        self.tx
            .send(cmd)
            .map_err(|_| "房间已关闭".to_string())
    }
}

pub struct BoundSession {
    pub conn_id: u64,
    pub tx: ClientTx,
}

pub enum RoomCommand {
    InitHost {
        payload: CreateRoomPayload,
        session: BoundSession,
        reply: oneshot::Sender<Result<JoinRoomData, String>>,
    },
    Join {
        payload: JoinRoomPayload,
        session: BoundSession,
        reply: oneshot::Sender<Result<JoinRoomData, String>>,
    },
    Reconnect {
        reconnect_token: String,
        session: BoundSession,
        reply: oneshot::Sender<Result<JoinRoomData, String>>,
    },
    StartGame {
        player_id: String,
        reply: oneshot::Sender<ActionResult>,
    },
    SitDown {
        player_id: String,
        payload: SitDownPayload,
        reply: oneshot::Sender<ActionResult>,
    },
    StandUp {
        player_id: String,
        reply: oneshot::Sender<ActionResult>,
    },
    BuyChips {
        player_id: String,
        payload: BuyChipsPayload,
        reply: oneshot::Sender<ActionResult>,
    },
    SetCharacter {
        player_id: String,
        payload: SetCharacterPayload,
        reply: oneshot::Sender<ActionResult>,
    },
    AddBot {
        player_id: String,
        payload: AddBotPayload,
        reply: oneshot::Sender<ActionResult>,
    },
    ConfigureBot {
        player_id: String,
        payload: ConfigureBotPayload,
        reply: oneshot::Sender<ActionResult>,
    },
    RemoveBot {
        player_id: String,
        payload: RemoveBotPayload,
        reply: oneshot::Sender<ActionResult>,
    },
    ShowCards {
        player_id: String,
        reply: oneshot::Sender<ActionResult>,
    },
    GameAction {
        player_id: String,
        payload: PlayerActionPayload,
        reply: oneshot::Sender<ActionResult>,
    },
    Leave {
        player_id: String,
        conn_id: u64,
        reply: oneshot::Sender<(ActionResult, bool)>, // (result, room_now_empty)
    },
    Disconnect {
        player_id: String,
        conn_id: u64,
    },
    CheckEmpty {
        reply: oneshot::Sender<bool>,
    },
    Shutdown,
}

pub fn spawn_room_actor(
    room_code: String,
    config: poker_core::RoomConfig,
    options: PokerRoomOptions,
) -> RoomHandle {
    let (tx, mut rx) = mpsc::unbounded_channel::<RoomCommand>();
    let code_clone = room_code.clone();

    tokio::spawn(async move {
        let mut room = PokerRoom::new(code_clone, config, options);
        let mut conns: HashMap<String, BoundSession> = HashMap::new();

        let broadcast = |room: &PokerRoom, conns: &HashMap<String, BoundSession>| {
            for (player_id, bound) in conns {
                let snap = room.get_snapshot_for(player_id);
                let _ = bound.tx.send(StatePushEnvelope::encode(snap));
            }
        };

        loop {
            let next_wake = room.next_wakeup_ms();
            let sleep_fut = async {
                match next_wake {
                    Some(target_ms) => {
                        let now = system_time_ms();
                        let wait_ms = target_ms.saturating_sub(now);
                        tokio::time::sleep(Duration::from_millis(wait_ms)).await;
                    }
                    None => std::future::pending::<()>().await,
                }
            };

            tokio::select! {
                cmd = rx.recv() => {
                    let Some(cmd) = cmd else { break };
                    let now = system_time_ms();
                    let mut should_broadcast = false;

                    match cmd {
                        RoomCommand::InitHost { payload, session, reply } => {
                            let host = room.add_player(
                                AddPlayerParams {
                                    name: payload.player_name,
                                    avatar_id: payload.avatar_id,
                                    character_id: payload.character_id,
                                    seat_index: Some(0),
                                    buy_in_amount: Some(room.config.initial_chips),
                                    is_host: true,
                                    bot: None,
                                },
                                now,
                            );
                            let bot_count = payload
                                .bots
                                .unwrap_or(0)
                                .clamp(0, (room.config.max_players.saturating_sub(1)) as i64)
                                as usize;
                            for _ in 0..bot_count {
                                let _ = room.add_bot(
                                    &host.id,
                                    None,
                                    payload.bot_level.as_ref(),
                                    payload.bot_style.as_ref(),
                                    now,
                                );
                            }
                            conns.insert(host.id.clone(), session);
                            let snap = room.get_snapshot_for(&host.id);
                            let _ = reply.send(Ok(JoinRoomData {
                                room_code: room.room_code.clone(),
                                player_id: host.id,
                                reconnect_token: host.reconnect_token,
                                snapshot: snap,
                            }));
                        }

                        RoomCommand::Join { payload, session, reply } => {
                            if let Some(ref token) = payload.reconnect_token {
                                if let Some(existing) = room.reconnect_player(token, now) {
                                    conns.insert(existing.id.clone(), session);
                                    let snap = room.get_snapshot_for(&existing.id);
                                    let _ = reply.send(Ok(JoinRoomData {
                                        room_code: room.room_code.clone(),
                                        player_id: existing.id,
                                        reconnect_token: existing.reconnect_token,
                                        snapshot: snap,
                                    }));
                                    should_broadcast = true;
                                } else {
                                    let player = room.add_player(
                                        AddPlayerParams {
                                            name: payload.player_name,
                                            avatar_id: payload.avatar_id,
                                            character_id: payload.character_id,
                                            seat_index: payload.seat_index,
                                            buy_in_amount: payload.buy_in_amount,
                                            is_host: false,
                                            bot: None,
                                        },
                                        now,
                                    );
                                    conns.insert(player.id.clone(), session);
                                    let snap = room.get_snapshot_for(&player.id);
                                    let _ = reply.send(Ok(JoinRoomData {
                                        room_code: room.room_code.clone(),
                                        player_id: player.id,
                                        reconnect_token: player.reconnect_token,
                                        snapshot: snap,
                                    }));
                                    should_broadcast = true;
                                }
                            } else {
                                let player = room.add_player(
                                    AddPlayerParams {
                                        name: payload.player_name,
                                        avatar_id: payload.avatar_id,
                                        character_id: payload.character_id,
                                        seat_index: payload.seat_index,
                                        buy_in_amount: payload.buy_in_amount,
                                        is_host: false,
                                        bot: None,
                                    },
                                    now,
                                );
                                conns.insert(player.id.clone(), session);
                                let snap = room.get_snapshot_for(&player.id);
                                let _ = reply.send(Ok(JoinRoomData {
                                    room_code: room.room_code.clone(),
                                    player_id: player.id,
                                    reconnect_token: player.reconnect_token,
                                    snapshot: snap,
                                }));
                                should_broadcast = true;
                            }
                        }

                        RoomCommand::Reconnect { reconnect_token, session, reply } => {
                            if let Some(existing) = room.reconnect_player(&reconnect_token, now) {
                                conns.insert(existing.id.clone(), session);
                                let snap = room.get_snapshot_for(&existing.id);
                                let _ = reply.send(Ok(JoinRoomData {
                                    room_code: room.room_code.clone(),
                                    player_id: existing.id,
                                    reconnect_token: existing.reconnect_token,
                                    snapshot: snap,
                                }));
                                should_broadcast = true;
                            } else {
                                let _ = reply.send(Err("重连凭证已失效".to_string()));
                            }
                        }

                        RoomCommand::StartGame { player_id, reply } => {
                            let res = room.start_game(&player_id, now);
                            should_broadcast = res.ok;
                            let _ = reply.send(res);
                        }

                        RoomCommand::SitDown { player_id, payload, reply } => {
                            let res = room.sit_down(&player_id, payload.seat_index, payload.buy_in_amount, now);
                            should_broadcast = res.ok;
                            let _ = reply.send(res);
                        }

                        RoomCommand::StandUp { player_id, reply } => {
                            let res = room.stand_up(&player_id, now);
                            should_broadcast = res.ok;
                            let _ = reply.send(res);
                        }

                        RoomCommand::BuyChips { player_id, payload, reply } => {
                            let res = room.buy_chips(&player_id, payload.amount, now);
                            should_broadcast = res.ok;
                            let _ = reply.send(res);
                        }

                        RoomCommand::SetCharacter { player_id, payload, reply } => {
                            let res = room.set_character(&player_id, payload.character_id);
                            should_broadcast = res.ok;
                            let _ = reply.send(res);
                        }

                        RoomCommand::AddBot { player_id, payload, reply } => {
                            let res = match room.add_bot(
                                &player_id,
                                payload.seat_index,
                                payload.level.as_ref(),
                                payload.style.as_ref(),
                                now,
                            ) {
                                Ok(_) => ActionResult::ok(),
                                Err(e) => ActionResult::err(e),
                            };
                            should_broadcast = res.ok;
                            let _ = reply.send(res);
                        }

                        RoomCommand::ConfigureBot { player_id, payload, reply } => {
                            let res = room.configure_bot(
                                &player_id,
                                &payload.player_id,
                                payload.level.as_ref(),
                                payload.style.as_ref(),
                                now,
                            );
                            should_broadcast = res.ok;
                            let _ = reply.send(res);
                        }

                        RoomCommand::RemoveBot { player_id, payload, reply } => {
                            let res = room.remove_bot(&player_id, &payload.player_id, now);
                            should_broadcast = res.ok;
                            let _ = reply.send(res);
                        }

                        RoomCommand::ShowCards { player_id, reply } => {
                            let res = room.show_cards(&player_id, now);
                            should_broadcast = res.ok;
                            let _ = reply.send(res);
                        }

                        RoomCommand::GameAction { player_id, payload, reply } => {
                            let res = room.handle_action(&player_id, payload, now);
                            should_broadcast = res.ok;
                            let _ = reply.send(res);
                        }

                        RoomCommand::Leave { player_id, conn_id, reply } => {
                            if conns.get(&player_id).map_or(false, |b| b.conn_id == conn_id) {
                                conns.remove(&player_id);
                            }
                            let res = room.leave_room(&player_id, now);
                            let empty = room.get_human_count() == 0;
                            should_broadcast = !empty;
                            let _ = reply.send((res, empty));
                            if empty {
                                break;
                            }
                        }

                        RoomCommand::Disconnect { player_id, conn_id } => {
                            if conns.get(&player_id).map_or(false, |b| b.conn_id == conn_id) {
                                conns.remove(&player_id);
                                if room.set_player_disconnected(&player_id) {
                                    should_broadcast = true;
                                }
                            }
                        }

                        RoomCommand::CheckEmpty { reply } => {
                            let _ = reply.send(room.get_human_count() == 0);
                        }

                        RoomCommand::Shutdown => break,
                    }

                    if should_broadcast {
                        broadcast(&room, &conns);
                    }
                }
                _ = sleep_fut => {
                    let now = system_time_ms();
                    if room.tick(now) {
                        broadcast(&room, &conns);
                    }
                }
            }
        }
    });

    RoomHandle { room_code, tx }
}
