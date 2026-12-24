use std::collections::HashMap;
use std::time::Duration;

use poker_core::{
    system_time_ms, ActionResult, AddBotPayload, AddPlayerParams, BuyChipsPayload,
    ConfigureBotPayload, CreateRoomPayload, JoinRoomData, JoinRoomPayload, PlayerActionPayload,
    PokerRoom, PokerRoomOptions, RemoveBotPayload, SetCharacterPayload, SitDownPayload,
};
use tokio::sync::{mpsc, oneshot};

use crate::accounts::wallet::TableFunds;
use crate::protocol::StatePushEnvelope;
use poker_core::Street;

pub type ClientTx = mpsc::Sender<String>;

#[derive(Clone)]
pub struct RoomHandle {
    pub room_code: String,
    tx: mpsc::UnboundedSender<(Option<u64>, RoomCommand)>,
}

impl RoomHandle {
    pub fn from_connection(&self, conn_id: u64, cmd: RoomCommand) -> Result<(), String> {
        self.tx
            .send((Some(conn_id), cmd))
            .map_err(|_| "房间已关闭".to_string())
    }

    pub fn send(&self, cmd: RoomCommand) -> Result<(), String> {
        self.tx
            .send((None, cmd))
            .map_err(|_| "房间已关闭".to_string())
    }
}

pub struct BoundSession {
    pub account_id: i64,
    pub conn_id: u64,
    pub tx: ClientTx,
}

pub enum RoomCommand {
    Quote {
        reply: oneshot::Sender<(bool, i64)>,
    },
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

pub(crate) fn spawn_room_actor(
    room_code: String,
    config: poker_core::RoomConfig,
    options: PokerRoomOptions,
    accounts: std::sync::Arc<crate::accounts::Accounts>,
) -> RoomHandle {
    let (tx, mut rx) = mpsc::unbounded_channel();
    let code_clone = room_code.clone();

    tokio::spawn(async move {
        let mut room = PokerRoom::new(code_clone, config, options);
        // Keep ownership while a mobile client is disconnected.
        let mut owners: HashMap<String, i64> = HashMap::new();
        let mut funds: Option<TableFunds> = None;
        let mut settled = 0;
        let mut offline = HashMap::<String, tokio::time::Instant>::new();
        let mut counted_hand = 0;
        let mut empty_since = tokio::time::Instant::now();
        let mut conns: HashMap<String, BoundSession> = HashMap::new();

        let broadcast = |room: &PokerRoom, conns: &HashMap<String, BoundSession>| {
            for (player_id, bound) in conns {
                let snap = room.get_snapshot_for(player_id);
                let _ = bound.tx.try_send(StatePushEnvelope::encode(snap));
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
                    let Some((source,cmd)) = cmd else { break };
                    // Reconnect replaces the old socket, including any queued actions.
                    if let Some(conn_id) = source {
                        if !conns.values().any(|session| session.conn_id == conn_id) {
                            continue;
                        }
                    }
                    let now = system_time_ms();
                    let mut should_broadcast = false;

                    match cmd {
                        RoomCommand::Quote { reply } => {
                            let _=reply.send((room.practice,room.config.initial_chips));
                        }
                        RoomCommand::InitHost { payload, session, reply } => {
                            room.practice=payload.bots.unwrap_or(0)>0;
                            if !room.practice {
                                if room.config.turn_seconds==0 {room.config.turn_seconds=30;}
                                let wallet=TableFunds::new(accounts.clone(),room.room_code.clone());
                                if let Err(e)=wallet.buy(session.account_id,room.config.initial_chips) {
                                    let _=reply.send(Err(e.into()));
                                    break;
                                }
                                funds=Some(wallet);
                            }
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
                            owners.insert(host.id.clone(),session.account_id);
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
                            if owners.len() >= 24 {
                                let _ = reply.send(Err("房间人数已达上限".into()));
                                continue;
                            }
                            if owners.values().any(|id| *id == session.account_id) {
                                let _ = reply.send(Err("该账号已在房间中，请重连".into()));
                                continue;
                            }
                            let mut candidate=room.clone();
                            let player = candidate.add_player(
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
                            if let Some(wallet)=&funds {
                                if player.seat_index.is_some() {
                                    if let Err(e)=wallet.buy(session.account_id,player.chips) {
                                        let _=reply.send(Err(e.into()));
                                        continue;
                                    }
                                }
                            }
                            room=candidate;
                            owners.insert(player.id.clone(), session.account_id);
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

                        RoomCommand::Reconnect { reconnect_token, session, reply } => {
                            let owned = owners.iter().any(|(pid,id)| *id == session.account_id &&
                                room.get_player(pid).is_some_and(|p| p.reconnect_token == reconnect_token));
                            if !owned {
                                let _ = reply.send(Err("重连凭证已失效".into()));
                                continue;
                            }
                            if let Some(existing) = room.reconnect_player(&reconnect_token, now) {
                                offline.remove(&existing.id);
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
                            let mut candidate=room.clone();
                            let res = candidate.sit_down(&player_id, payload.seat_index, payload.buy_in_amount, now);
                            if res.ok {
                                if let Some(wallet)=&funds {
                                    if let Err(e)=wallet.buy(owners[&player_id],candidate.get_player(&player_id).unwrap().chips) {
                                        let _=reply.send(ActionResult::err(e));
                                        continue;
                                    }
                                }
                                room=candidate;
                            }
                            should_broadcast = res.ok;
                            let _ = reply.send(res);
                        }

                        RoomCommand::StandUp { player_id, reply } => {
                            if funds.is_some() && playing(&room,&player_id) {
                                let _=reply.send(ActionResult::err("本手结算后才可离座"));
                                continue;
                            }
                            let mut candidate=room.clone();
                            let res = candidate.stand_up(&player_id, now);
                            if res.ok {
                                if let Some(wallet)=&funds {
                                    if let Err(e)=wallet.release(owners[&player_id]) {
                                        let _=reply.send(ActionResult::err(e));
                                        continue;
                                    }
                                }
                                room=candidate;
                            }
                            should_broadcast = res.ok;
                            let _ = reply.send(res);
                        }

                        RoomCommand::BuyChips { player_id, payload, reply } => {
                            let mut candidate=room.clone();
                            let res = candidate.buy_chips(&player_id, payload.amount, now);
                            if res.ok {
                                if let Some(wallet)=&funds {
                                    if let Err(e)=wallet.buy(owners[&player_id],payload.amount) {
                                        let _=reply.send(ActionResult::err(e));
                                        continue;
                                    }
                                }
                                room=candidate;
                            }
                            should_broadcast = res.ok;
                            let _ = reply.send(res);
                        }

                        RoomCommand::SetCharacter { player_id, payload, reply } => {
                            let res = room.set_character(&player_id, payload.character_id);
                            should_broadcast = res.ok;
                            let _ = reply.send(res);
                        }

                        RoomCommand::AddBot { player_id, payload, reply } => {
                            if funds.is_some(){
                                let _=reply.send(ActionResult::err("真人结算桌不能添加机器人"));
                                continue;
                            }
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
                            if !conns.get(&player_id).is_some_and(|b| b.conn_id == conn_id) {
                                let _ = reply.send((ActionResult::err("连接已变更"),false));
                                continue;
                            }
                            if let Some(wallet)=&funds {
                                if playing(&room,&player_id) {
                                    let _=reply.send((ActionResult::err("本手结算后才可离桌"),false));
                                    continue;
                                }
                                if let Err(e)=wallet.release(owners[&player_id]){
                                    let _=reply.send((ActionResult::err(e),false));
                                    continue;
                                }
                            }
                            conns.remove(&player_id);
                            if conns.is_empty() { empty_since = tokio::time::Instant::now(); }
                            owners.remove(&player_id);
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
                                offline.insert(player_id.clone(),tokio::time::Instant::now());
                                conns.remove(&player_id);
                                if conns.is_empty() { empty_since = tokio::time::Instant::now(); }
                                if room.set_player_disconnected(&player_id) {
                                    should_broadcast = true;
                                }
                            }
                        }

                        RoomCommand::CheckEmpty { reply } => {
                            let stale:Vec<_>=offline.iter().filter(|(pid,t)|t.elapsed()>=Duration::from_secs(600) && !playing(&room,pid)).map(|(pid,_)|pid.clone()).collect();
                            for pid in stale {
                                if let Some(wallet)=&funds {
                                    if wallet.release(owners[&pid]).is_err(){continue}
                                }
                                offline.remove(&pid);
                                owners.remove(&pid);
                                room.leave_room(&pid,now);
                                should_broadcast=true;
                            }
                            let expired = conns.is_empty() && empty_since.elapsed() >= Duration::from_secs(600);
                            let _ = reply.send(expired);
                            if expired {break;}
                        }

                        RoomCommand::Shutdown => break,
                    }

                    if !should_broadcast {continue;}
                }
                _ = sleep_fut => {
                    let now = system_time_ms();
                    if !room.tick(now) {continue;}
                }
            }
            if let Some(wallet) = &funds {
                if room.street == Street::Showdown && room.hand_number > settled {
                    let balances: Vec<_> = owners
                        .iter()
                        .filter_map(|(pid, id)| {
                            let p = room.get_player(pid)?;
                            p.seat_index.map(|_| (*id, p.chips + p.pending_rebuy))
                        })
                        .collect();
                    if let Err(e) = wallet.settle(&balances) {
                        tracing::error!("牌桌 {} 结算失败，撤销未提交的手牌 {e}", room.room_code);
                        break;
                    }
                    settled = room.hand_number;
                }
            }
            if room.hand_number > counted_hand {
                counted_hand = room.hand_number;
                let players = owners
                    .iter()
                    .filter_map(|(pid, id)| {
                        room.get_player(pid)
                            .filter(|p| !p.cards.is_empty())
                            .map(|_| *id)
                    })
                    .collect();
                accounts.record_hand(players).await;
            }
            broadcast(&room, &conns);
        }
    });

    RoomHandle { room_code, tx }
}

fn playing(room: &PokerRoom, pid: &str) -> bool {
    !matches!(room.street, Street::Waiting | Street::Showdown)
        && room.get_player(pid).is_some_and(|p| !p.cards.is_empty())
}
