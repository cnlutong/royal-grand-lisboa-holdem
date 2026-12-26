use std::collections::HashMap;
use std::time::Duration;

use blake2::{digest::Mac, Blake2sMac256};
use poker_core::{
    system_time_ms, ActionResult, AddBotPayload, AddPlayerParams, BuyChipsPayload,
    ConfigureBotPayload, CreateRoomPayload, JoinRoomData, JoinRoomPayload, PlayerActionPayload,
    PokerRoom, PokerRoomOptions, RemoveBotPayload, SetCharacterPayload, SitDownPayload,
};
use tokio::sync::{mpsc, oneshot, watch};

use crate::accounts::wallet::TableFunds;
use crate::protocol::StatePushEnvelope;
use poker_core::Street;

const IDLE_TIMEOUT: Duration = Duration::from_secs(600);

#[derive(Clone, PartialEq, serde::Serialize)]
#[serde(rename_all = "camelCase")]
pub struct RoomSummary {
    pub room_code: String,
    pace_mode: poker_core::PaceMode,
    practice: bool,
    initial_chips: i64,
    max_players: usize,
    occupied: usize,
    bots: usize,
    has_password: bool,
}

// The random key and verifier live only for this table's lifetime.
struct RoomPassword {
    key: [u8; 32],
    tag: [u8; 32],
}
impl RoomPassword {
    fn new(password: &str) -> Self {
        let key: [u8; 32] = rand::random();
        let tag = Blake2sMac256::new((&key).into())
            .chain_update(password)
            .finalize()
            .into_bytes()
            .into();
        Self { key, tag }
    }
    fn matches(&self, password: &str) -> bool {
        Blake2sMac256::new((&self.key).into())
            .chain_update(password)
            .verify_slice(&self.tag)
            .is_ok()
    }
}

pub type ClientTx = mpsc::Sender<String>;

#[derive(Clone)]
pub struct RoomHandle {
    pub room_code: String,
    pub(crate) pace_mode: poker_core::PaceMode,
    pub summary: watch::Receiver<Option<RoomSummary>>,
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

#[derive(Clone, Copy)]
pub struct StyleAccess {
    pub(crate) capable: bool,
    pub(crate) enabled: bool,
}

impl StyleAccess {
    pub(crate) fn check(
        self,
        choice: Option<&serde_json::Value>,
        bound: bool,
    ) -> Result<(), &'static str> {
        let selecting = choice.is_some_and(|value| value == "character");
        if (selecting || bound) && !self.capable {
            return Err("角色牌风需要更新客户端后调整");
        }
        if selecting && !bound && !self.enabled {
            return Err("角色牌风暂不可用，请选择其他牌风");
        }
        if !selecting
            && choice.is_some_and(|value| {
                value
                    .as_str()
                    .and_then(poker_core::BotStylePick::parse_str)
                    .is_none()
            })
        {
            return Err("未知机器人牌风");
        }
        Ok(())
    }
}

/// Terms the player saw in the lobby. Older clients omit these fields.
#[derive(Default)]
pub struct JoinQuote {
    pub(crate) practice: Option<bool>,
    pub(crate) initial_chips: Option<i64>,
}

impl JoinQuote {
    fn stale(&self, room: &PokerRoom) -> bool {
        self.practice.is_some_and(|p| p != room.practice)
            || self
                .initial_chips
                .is_some_and(|n| n != room.config.initial_chips)
    }
}

pub enum RoomCommand {
    VoiceTicket {
        player_id: String,
        reply: oneshot::Sender<Result<serde_json::Value, String>>,
    },
    Sync {
        player_id: String,
        version: u64,
    },
    InitHost {
        payload: CreateRoomPayload,
        session: BoundSession,
        reply: oneshot::Sender<Result<JoinRoomData, String>>,
    },
    Join {
        payload: JoinRoomPayload,
        quote: JoinQuote,
        session: BoundSession,
        reply: oneshot::Sender<Result<JoinRoomData, String>>,
    },
    Reconnect {
        reconnect_token: String,
        quote: JoinQuote,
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
        access: StyleAccess,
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
        turn_id: Option<u64>,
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
    voice: Option<crate::voice::Voice>,
) -> RoomHandle {
    let (tx, mut rx) = mpsc::unbounded_channel();
    let (publish, summary) = watch::channel(None);
    let code_clone = room_code.clone();

    tokio::spawn(async move {
        let mut password: Option<RoomPassword> = None;
        let mut failed_attempts = HashMap::<i64, (tokio::time::Instant, u8)>::new();
        let mut room = PokerRoom::new(code_clone, config, options);
        // Keep ownership while a mobile client is disconnected.
        let mut owners: HashMap<String, i64> = HashMap::new();
        let mut funds: Option<TableFunds> = None;
        let mut settled = 0;
        let mut offline = HashMap::<String, tokio::time::Instant>::new();
        let mut counted_hand = 0;
        let mut empty_since = tokio::time::Instant::now();
        let mut conns: HashMap<String, BoundSession> = HashMap::new();

        // One revision per public state change, shared by all personalized views.
        let mut version = 1u64;
        let mut granted = std::collections::HashSet::<String>::new();
        let revoke = |granted: &mut std::collections::HashSet<String>, id: &str| {
            if granted.remove(id) {
                if let Some(v) = &voice { v.rotate(); }
                granted.clear();
            }
        };
        let snapshot =
            |room: &PokerRoom, viewer: &str, owners: &HashMap<String, i64>, revision: u64| {
                let mut view = room.get_snapshot_for(viewer);
                view.state_version = revision;
                view.voice_epoch = voice.as_ref().map(|v| v.epoch());
                for seat in view.seats.iter_mut().flatten() {
                    seat.account_id = owners.get(&seat.id).map(i64::to_string);
                }
                view
            };

        let broadcast = |room: &PokerRoom,
                         conns: &HashMap<String, BoundSession>,
                         owners: &HashMap<String, i64>,
                         acknowledged: Option<u64>,
                         revision: u64| {
            for (player_id, bound) in conns {
                // A successful entry ack already contains this viewer's full snapshot.
                if acknowledged == Some(bound.conn_id) {
                    continue;
                }
                if let Ok(slot) = bound.tx.try_reserve() {
                    slot.send(StatePushEnvelope::encode(snapshot(
                        room, player_id, owners, revision,
                    )));
                }
            }
        };

        let update_summary = |room: &PokerRoom, has_password: bool| {
            let current = (room.get_human_count() > 0).then(|| {
                let (occupied, bots) = room.seat_counts();
                RoomSummary {
                    room_code: room.room_code.clone(),
                    pace_mode: room.config.pace_mode,
                    practice: room.practice,
                    initial_chips: room.config.initial_chips,
                    max_players: room.config.max_players,
                    occupied,
                    bots,
                    has_password,
                }
            });
            publish.send_if_modified(|previous| {
                if *previous == current {
                    return false;
                }
                *previous = current;
                true
            });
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

            let mut acknowledged = None;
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
                        RoomCommand::VoiceTicket { player_id, reply } => {
                            let allowed = conns.get(&player_id).is_some_and(|s| Some(s.conn_id) == source)
                                && room.get_player(&player_id).is_some_and(|p| p.seat_index.is_some() && p.connected);
                            let result = match &voice {
                                Some(v) if allowed => v.ticket(&player_id),
                                Some(_) => Err("请先入座".into()),
                                None => Err("本桌未开启语音".into()),
                            };
                            if result.is_ok() { granted.insert(player_id); }
                            let _ = reply.send(result);
                            continue;
                        }
                        RoomCommand::Sync { player_id, version: seen } => {
                            if seen != version {
                                if let Some(bound) = conns.get(&player_id).filter(|b| Some(b.conn_id) == source) {
                                    if let Ok(slot) = bound.tx.try_reserve() {
                                        slot.send(StatePushEnvelope::encode(snapshot(&room, &player_id, &owners, version)));
                                    }
                                }
                            }
                            continue;
                        }
                        RoomCommand::InitHost { payload, session, reply } => {
                            let secret = payload.password.as_deref().unwrap_or("").trim();
                            if secret.chars().count() > 32 {
                                let _ = reply.send(Err("房间密码最多 32 个字符".into()));
                                continue;
                            }
                            password = (!secret.is_empty()).then(|| RoomPassword::new(secret));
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
                                if let Err(error) = room.add_bot(
                                    &host.id,
                                    None,
                                    payload.bot_level.as_ref(),
                                    payload.bot_style.as_ref(),
                                    now,
                                ) {
                                    let _ = reply.send(Err(error));
                                    return;
                                }
                            }
                            owners.insert(host.id.clone(),session.account_id);
                            conns.insert(host.id.clone(), session);
                            update_summary(&room, password.is_some());
                            let snap = snapshot(&room, &host.id, &owners, version);
                            let _ = reply.send(Ok(JoinRoomData {
                                room_code: room.room_code.clone(),
                                player_id: host.id,
                                reconnect_token: host.reconnect_token,
                                snapshot: snap,
                            }));
                        }

                        // Check the actual room before either reserving chips or replacing a socket.
                        RoomCommand::Join { quote, reply, .. }
                        | RoomCommand::Reconnect { quote, reply, .. } if quote.stale(&room) => {
                            let _ = reply.send(Err("牌桌类型或初始筹码已变化，请重新确认".into()));
                            continue;
                        }
                        RoomCommand::Join { payload, session, reply, .. } => {
                            if owners.is_empty() {
                                let _ = reply.send(Err("房间已关闭".into()));
                                continue;
                            }
                            if let Some(lock) = &password {
                                failed_attempts.retain(|_, (start, _)| start.elapsed() < Duration::from_secs(30));
                                let attempts = failed_attempts.entry(session.account_id)
                                    .or_insert_with(|| (tokio::time::Instant::now(), 0));
                                if attempts.1 >= 5 {
                                    let _ = reply.send(Err("密码错误次数过多，请稍后再试".into()));
                                    continue;
                                }
                                let secret = payload.password.as_deref().unwrap_or("").trim();
                                if secret.len() > 128 || !lock.matches(secret) {
                                    attempts.1 += 1;
                                    let _ = reply.send(Err("房间密码错误".into()));
                                    continue;
                                }
                                failed_attempts.remove(&session.account_id);
                            }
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
                            acknowledged = Some(session.conn_id);
                            conns.insert(player.id.clone(), session);
                            update_summary(&room, password.is_some());
                            let snap = snapshot(&room, &player.id, &owners, version + 1);
                            let _ = reply.send(Ok(JoinRoomData {
                                room_code: room.room_code.clone(),
                                player_id: player.id,
                                reconnect_token: player.reconnect_token,
                                snapshot: snap,
                            }));
                            should_broadcast = true;
                        }

                        RoomCommand::Reconnect { reconnect_token, session, reply, .. } => {
                            let owned = owners.iter().any(|(pid,id)| *id == session.account_id &&
                                room.get_player(pid).is_some_and(|p| p.reconnect_token == reconnect_token));
                            if !owned {
                                let _ = reply.send(Err("重连凭证已失效".into()));
                                continue;
                            }
                            if let Some(existing) = room.reconnect_player(&reconnect_token, now) {
                                offline.remove(&existing.id);
                                acknowledged = Some(session.conn_id);
                                if let Some(previous) = conns.insert(existing.id.clone(), session) {
                                    revoke(&mut granted, &existing.id);
                                    let _ = previous.tx.try_send(r#"{"type":"room:replaced"}"#.into());
                                }
                                let snap = snapshot(&room, &existing.id, &owners, version + 1);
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
                            if playing(&room,&player_id) {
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
                                revoke(&mut granted, &player_id);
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

                        RoomCommand::ConfigureBot { player_id, payload, access, reply } => {
                            // Inspect the current binding inside the actor. A legacy host
                            // cannot silently turn another client's binding into a preset.
                            let bound = room.get_player(&payload.player_id)
                                .and_then(|p| p.bot.as_ref())
                                .is_some_and(|bot| bot.source == poker_core::BotStyleSource::Character);
                            if let Err(error) = access.check(payload.style.as_ref(), bound) {
                                let _ = reply.send(ActionResult::err(error));
                                continue;
                            }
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
                            if playing(&room, &payload.player_id) {
                                let _ = reply.send(ActionResult::err("本手结算后才可移除机器人"));
                                continue;
                            }
                            let res = room.remove_bot(&player_id, &payload.player_id, now);
                            should_broadcast = res.ok;
                            let _ = reply.send(res);
                        }

                        RoomCommand::ShowCards { player_id, reply } => {
                            let res = room.show_cards(&player_id, now);
                            should_broadcast = res.ok;
                            let _ = reply.send(res);
                        }

                        RoomCommand::GameAction { player_id, payload, turn_id, reply } => {
                            if turn_id.is_some_and(|id| id != room.turn_id) || room.turn_deadline.is_some_and(|due| now >= due) {
                                let _ = reply.send(ActionResult::err("本次行动已过期，请查看最新牌局"));
                                continue;
                            }
                            let res = room.handle_action(&player_id, payload, now);
                            should_broadcast = res.ok;
                            let _ = reply.send(res);
                        }

                        RoomCommand::Leave { player_id, conn_id, reply } => {
                            if !conns.get(&player_id).is_some_and(|b| b.conn_id == conn_id) {
                                let _ = reply.send((ActionResult::err("连接已变更"),false));
                                continue;
                            }
                            if (funds.is_some() || owners.len() > 1) && playing(&room,&player_id) {
                                let _=reply.send((ActionResult::err("本手结算后才可离桌"),false));
                                continue;
                            }
                            if let Some(wallet)=&funds {
                                if let Err(e)=wallet.release(owners[&player_id]){
                                    let _=reply.send((ActionResult::err(e),false));
                                    continue;
                                }
                            }
                            revoke(&mut granted, &player_id);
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
                                revoke(&mut granted, &player_id);
                                conns.remove(&player_id);
                                if conns.is_empty() { empty_since = tokio::time::Instant::now(); }
                                if room.disconnect_at(&player_id, now) {
                                    should_broadcast = true;
                                }
                            }
                        }

                        RoomCommand::CheckEmpty { reply } => {
                            let stale: Vec<_> = offline.iter()
                                .filter(|(pid, since)| since.elapsed() >= IDLE_TIMEOUT && !playing(&room, pid))
                                .map(|(pid, _)| pid.clone())
                                .collect();
                            for pid in stale {
                                if let Some(wallet)=&funds {
                                    if wallet.release(owners[&pid]).is_err(){continue}
                                }
                                offline.remove(&pid);
                                owners.remove(&pid);
                                room.leave_room(&pid,now);
                                should_broadcast=true;
                            }
                            // A full table can take longer than the idle timeout to check down.
                            // Keep the actor and reservations until the last player can be
                            // released above, including retries after a failed wallet release.
                            let expired = conns.is_empty() && owners.is_empty()
                                && empty_since.elapsed() >= IDLE_TIMEOUT;
                            let _ = reply.send(expired);
                            if expired {break;}
                        }

                        RoomCommand::Shutdown => break,
                    }

                    if !should_broadcast {continue;}
                    if acknowledged.is_none() {
                        update_summary(&room, password.is_some());
                    }
                }
                _ = sleep_fut => {
                    let now = system_time_ms();
                    // Timer events never add or remove seats.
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
            version += 1;
            broadcast(&room, &conns, &owners, acknowledged, version);
        }
    });

    RoomHandle {
        pace_mode: config.pace_mode,
        room_code,
        tx,
        summary,
    }
}

fn playing(room: &PokerRoom, pid: &str) -> bool {
    !matches!(room.street, Street::Waiting | Street::Showdown)
        && room.get_player(pid).is_some_and(|p| !p.cards.is_empty())
}
