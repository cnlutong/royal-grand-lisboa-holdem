pub(crate) mod wallet;
use std::sync::{Arc, Mutex};

use argon2::{
    password_hash::{PasswordHash, PasswordHasher, PasswordVerifier, SaltString},
    Argon2,
};
use blake2::{Blake2s256, Digest};
use email_address::{EmailAddress, Options};
use rand::rngs::OsRng;
use rusqlite::{params, Connection, OptionalExtension};
use serde_json::{json, Value};
use tokio::sync::Semaphore;

const UNAVAILABLE: &str = "账号服务暂不可用";
const INVALID: &str = "邮箱或密码错误";
type Result<T> = std::result::Result<T, &'static str>;

const SESSION_SECONDS: i64 = 90 * 86400;

fn session_key(raw: &str) -> String {
    format!("{:x}", Blake2s256::digest(raw.as_bytes()))
}

// SQLite keeps the existing integer IDs and stores the nonnumeric A-prefixed IDs as text.
fn read_avatar(row: &rusqlite::Row<'_>, index: usize) -> rusqlite::Result<Value> {
    match row.get_ref(index)? {
        rusqlite::types::ValueRef::Integer(id) => Ok(json!(id)),
        _ => row.get::<_, String>(index).map(Value::String),
    }
}

fn player_name(data: &Value) -> Result<&str> {
    let name = data["playerName"].as_str().unwrap_or("").trim();
    if name.is_empty() || name.chars().count() > 16 || name.chars().any(char::is_control) {
        return Err("请输入 1 至 16 个字符的用户名");
    }
    Ok(name)
}

fn avatar_value(value: &Value) -> Result<rusqlite::types::Value> {
    use poker_core::AvatarId;
    match serde_json::from_value::<AvatarId>(value.clone())
        .ok()
        .filter(AvatarId::valid)
    {
        Some(AvatarId::Legacy(id)) => Ok(rusqlite::types::Value::Integer(id.into())),
        Some(AvatarId::Custom(text)) => Ok(rusqlite::types::Value::Text(text)),
        None => Err("头像无效"),
    }
}

pub struct Accounts {
    db: Mutex<Connection>,
    workers: Semaphore,
}

pub struct Login {
    pub id: i64,
    token: String,
}

impl Accounts {
    pub fn open(path: &str) -> rusqlite::Result<Arc<Self>> {
        let db = Connection::open(path)?;
        db.execute_batch(
            "
            CREATE TABLE IF NOT EXISTS players (
                id INTEGER PRIMARY KEY,
                email TEXT UNIQUE NOT NULL,
                password_hash TEXT NOT NULL,
                name TEXT NOT NULL DEFAULT '濠江赌神',
                avatar INTEGER NOT NULL DEFAULT 0,
                fighter INTEGER NOT NULL DEFAULT 0,
                hands INTEGER NOT NULL DEFAULT 0,
                chips INTEGER NOT NULL DEFAULT 10000
            );
            CREATE INDEX IF NOT EXISTS players_ranking ON players(chips DESC, id);
            CREATE TABLE IF NOT EXISTS deleted_players(id INTEGER PRIMARY KEY);
            CREATE TABLE IF NOT EXISTS recovery(player INTEGER PRIMARY KEY, digest TEXT NOT NULL);
            CREATE TEMP TABLE stacks(room TEXT, player INTEGER, amount INTEGER NOT NULL CHECK(amount>=0), PRIMARY KEY(room,player));
            CREATE INDEX stacks_player ON stacks(player);
            CREATE TABLE IF NOT EXISTS sessions (token TEXT PRIMARY KEY, player INTEGER NOT NULL, expires INTEGER NOT NULL);
            CREATE INDEX IF NOT EXISTS sessions_expiry ON sessions(expires);
        ",
        )?;
        db.execute(
            "UPDATE players SET fighter=0 WHERE fighter<0 OR fighter>=?",
            [poker_core::CHARACTER_COUNT],
        )?;
        Ok(Arc::new(Self {
            db: Mutex::new(db),
            workers: Semaphore::new(4),
        }))
    }

    pub async fn request(
        self: &Arc<Self>,
        login: &mut Option<Login>,
        method: String,
        data: Value,
        prepared: &mut Option<(String, String)>,
    ) -> Result<Value> {
        let store = self.clone();
        // Cheap profile and reconnect operations should not compete with password hashing.
        let permit = if matches!(
            method.as_str(),
            "auth:login" | "auth:register" | "auth:reset" | "auth:delete"
        ) {
            Some(
                tokio::time::timeout(std::time::Duration::from_secs(3), self.workers.acquire())
                    .await
                    .map_err(|_| "账号服务繁忙，请稍后重试")?
                    .map_err(|_| UNAVAILABLE)?,
            )
        } else {
            None
        };
        // Only this socket can commit the rotation it just prepared.
        let prior = data["token"].as_str().map(session_key);
        let rotation = prepared.take().and_then(|(old, next)| {
            (method == "auth:resume" && prior.as_ref() == Some(&old)).then_some(next)
        });
        let preparing = method == "auth:prepareResume";
        let mut current = login.take();
        let (result, updated) = tokio::task::spawn_blocking(move || {
            let result = store.handle_with_rotation(&mut current, &method, data, rotation);
            (result, current)
        })
        .await
        .map_err(|_| UNAVAILABLE)?;
        drop(permit);
        if preparing {
            if let (Some(old), Ok(reply)) = (prior, &result) {
                *prepared = reply["nextToken"].as_str().map(|next| (old, next.to_owned()));
            }
        }
        *login = updated;
        result
    }

    fn db(&self) -> Result<std::sync::MutexGuard<'_, Connection>> {
        self.db.lock().map_err(|_| UNAVAILABLE)
    }

    pub fn valid(&self, login: &Login) -> bool {
        self.db().is_ok_and(|db| {
            db.query_row(
                "SELECT 1 FROM sessions WHERE token=? AND expires>unixepoch()",
                [&login.token],
                |_| Ok(()),
            )
            .is_ok()
        })
    }

    #[cfg(test)]
    fn handle(&self, login: &mut Option<Login>, method: &str, data: Value) -> Result<Value> {
        self.handle_with_rotation(login, method, data, None)
    }

    fn handle_with_rotation(
        &self,
        login: &mut Option<Login>,
        method: &str,
        data: Value,
        rotation: Option<String>,
    ) -> Result<Value> {
        if let Some(user) = login {
            match method {
                "auth:delete" => {
                    let password = data["password"].as_str().ok_or(INVALID)?;
                    if !(6..=128).contains(&password.chars().count()) {
                        return Err(INVALID);
                    }
                    let hash: String = self
                        .db()?
                        .query_row(
                            "SELECT password_hash FROM players WHERE id=?",
                            [user.id],
                            |r| r.get(0),
                        )
                        .map_err(|_| INVALID)?;
                    Argon2::default()
                        .verify_password(
                            password.as_bytes(),
                            &PasswordHash::new(&hash).map_err(|_| UNAVAILABLE)?,
                        )
                        .map_err(|_| INVALID)?;
                    let mut db = self.db()?;
                    let tx = db.transaction().map_err(|_| UNAVAILABLE)?;
                    // Recheck the session after hashing, while serialized with wallet operations.
                    if tx
                        .query_row(
                            "SELECT EXISTS(SELECT 1 FROM stacks WHERE player=?)",
                            [user.id],
                            |r| r.get::<_, bool>(0),
                        )
                        .map_err(|_| UNAVAILABLE)?
                    {
                        return Err("请先在所有设备上离开牌桌，等待结算后重试");
                    }
                    if tx.execute("DELETE FROM players WHERE id=? AND password_hash=? AND EXISTS
                        (SELECT 1 FROM sessions WHERE player=players.id AND token=? AND expires>unixepoch())",
                        params![user.id,hash,user.token]).map_err(|_| UNAVAILABLE)? != 1 {
                        return Err("请重新登录");
                    }
                    tx.execute("DELETE FROM sessions WHERE player=?", [user.id])
                        .map_err(|_| UNAVAILABLE)?;
                    tx.execute("DELETE FROM recovery WHERE player=?", [user.id])
                        .map_err(|_| UNAVAILABLE)?;
                    // Never reassign an ID that can still occur in a room or a local history.
                    tx.execute("INSERT INTO deleted_players VALUES(?)", [user.id])
                        .map_err(|_| UNAVAILABLE)?;
                    tx.commit().map_err(|_| UNAVAILABLE)?;
                    *login = None;
                    return Ok(json!({}));
                }
                "auth:logout" => {
                    self.db()?
                        .execute("DELETE FROM sessions WHERE token=?", [&user.token])
                        .map_err(|_| UNAVAILABLE)?;
                    *login = None;
                    return Ok(json!({}));
                }
                "auth:profile" => {
                    let name = player_name(&data)?;
                    let avatar = avatar_value(&data["avatarId"])?;
                    let fighter = data["characterId"].as_u64().unwrap_or(99);
                    if fighter >= u64::from(poker_core::CHARACTER_COUNT) {
                        return Err("玩家资料无效");
                    }
                    self.db()?
                        .execute(
                            "UPDATE players SET name=?,avatar=?,fighter=? WHERE id=?",
                            params![name, avatar, fighter, user.id],
                        )
                        .map_err(|_| UNAVAILABLE)?;
                }
                "auth:player" => {
                    let id = data["accountId"]
                        .as_str()
                        .and_then(|v| v.parse::<i64>().ok())
                        .filter(|id| *id > 0)
                        .ok_or("玩家 ID 无效")?;
                    return self.public_player(id);
                }
                "auth:leaderboard" => {
                    let page = data
                        .get("page")
                        .map_or(Some(0), Value::as_u64)
                        .and_then(|n| u32::try_from(n).ok())
                        .ok_or("页码无效")?;
                    return Self::leaderboard(&*self.db()?, user.id, page).map_err(|_| UNAVAILABLE);
                }
                "auth:me" => (),
                _ => return Err("请先退出当前账号"),
            }
            return self.profile(user.id);
        }

        let mut verified = None;
        let mut previous = None;
        let id = match method {
            "auth:resume" | "auth:prepareResume" => {
                let key = data["token"].as_str().ok_or("请重新登录")?;
                let digest = session_key(key);
                let player = self
                    .db()?
                    .query_row(
                        "SELECT player FROM sessions WHERE token=? AND expires>unixepoch()",
                        [&digest],
                        |row| row.get(0),
                    )
                    .optional()
                    .map_err(|_| UNAVAILABLE)?
                    .ok_or("请重新登录")?;
                if method == "auth:prepareResume" {
                    return Ok(json!({"nextToken": SaltString::generate(&mut OsRng).to_string()}));
                }
                previous = Some(digest);
                player
            }
            "auth:register" | "auth:login" | "auth:reset" => {
                let email = data["email"].as_str().unwrap_or("").trim().to_lowercase();
                let options = Options {
                    minimum_sub_domains: 2,
                    allow_domain_literal: false,
                    allow_display_text: false,
                    ..Default::default()
                };
                if email.len() > 254 || EmailAddress::parse_with_options(&email, options).is_err() {
                    return Err("请输入有效邮箱");
                }
                let password = data["password"].as_str().unwrap_or("");
                if !(6..=128).contains(&password.chars().count()) || password.trim().is_empty() {
                    return Err("密码需为 6 至 128 个字符，不能全为空格");
                }
                if method != "auth:login" {
                    if data["confirmPassword"].as_str() != Some(password) {
                        return Err("两次输入的密码不一致");
                    }
                    let invalid = "邮箱或恢复码错误";
                    enum AccountWrite<'a> {
                        Reset(String),
                        Register(&'a str, rusqlite::types::Value),
                    }
                    let operation = if method == "auth:reset" {
                        let code = data["recoveryCode"].as_str().ok_or(invalid)?.trim();
                        if code.len() != 22 {
                            return Err(invalid);
                        }
                        let digest:String=self.db()?.query_row("SELECT digest FROM recovery JOIN players ON players.id=recovery.player WHERE email=?",[&email],|row|row.get(0)).map_err(|_|invalid)?;
                        Argon2::default()
                            .verify_password(
                                code.as_bytes(),
                                &PasswordHash::new(&digest).map_err(|_| UNAVAILABLE)?,
                            )
                            .map_err(|_| invalid)?;
                        AccountWrite::Reset(digest)
                    } else {
                        AccountWrite::Register(
                            player_name(&data)?,
                            avatar_value(data.get("avatarId").unwrap_or(&json!(0)))?,
                        )
                    };
                    let hash = |value: &str| {
                        Argon2::default()
                            .hash_password(value.as_bytes(), &SaltString::generate(&mut OsRng))
                            .map(|h| h.to_string())
                            .map_err(|_| UNAVAILABLE)
                    };
                    let password_hash = hash(password)?;
                    let code = SaltString::generate(&mut OsRng).to_string();
                    let digest = hash(&code)?;
                    let mut db = self.db()?;
                    let tx = db.transaction().map_err(|_| UNAVAILABLE)?;
                    match operation {
                        AccountWrite::Reset(old) => {
                            let id:i64=tx.query_row("UPDATE recovery SET digest=? WHERE digest=? AND player=(SELECT id FROM players WHERE email=?) RETURNING player",params![digest,old,email],|row|row.get(0)).map_err(|_|invalid)?;
                            tx.execute(
                                "UPDATE players SET password_hash=? WHERE id=?",
                                params![password_hash, id],
                            )
                            .map_err(|_| UNAVAILABLE)?;
                            tx.execute("DELETE FROM sessions WHERE player=?", [id])
                                .map_err(|_| UNAVAILABLE)?;
                        }
                        AccountWrite::Register(name, avatar) => {
                            if tx.execute("INSERT INTO players(id,email,password_hash,name,avatar)
                            VALUES(max(coalesce((SELECT max(id) FROM players),0),coalesce((SELECT max(id) FROM deleted_players),0))+1,?,?,?,?)
                            ON CONFLICT(email) DO NOTHING",params![email,password_hash,name,avatar]).map_err(|_|UNAVAILABLE)?==0 {return Err("该邮箱已注册")}
                            tx.execute(
                                "INSERT INTO recovery VALUES(?,?)",
                                params![tx.last_insert_rowid(), digest],
                            )
                            .map_err(|_| UNAVAILABLE)?;
                        }
                    }
                    tx.commit().map_err(|_| UNAVAILABLE)?;
                    return Ok(json!({"recoveryCode":code}));
                }
                let (id, hash): (i64, String) = self
                    .db()?
                    .query_row(
                        "SELECT id,password_hash FROM players WHERE email=?",
                        [email],
                        |row| Ok((row.get(0)?, row.get(1)?)),
                    )
                    .optional()
                    .map_err(|_| UNAVAILABLE)?
                    .ok_or(INVALID)?;
                Argon2::default()
                    .verify_password(
                        password.as_bytes(),
                        &PasswordHash::new(&hash).map_err(|_| UNAVAILABLE)?,
                    )
                    .map_err(|_| INVALID)?;
                verified = Some(hash);
                id
            }
            _ => return Err("请先登录"),
        };
        let mut profile = self.profile(id)?;
        let token = rotation.unwrap_or_else(|| SaltString::generate(&mut OsRng).to_string());
        let db = self.db()?;
        if let Some(hash) = verified {
            db.query_row(
                "SELECT 1 FROM players WHERE id=? AND password_hash=?",
                params![id, hash],
                |_| Ok(()),
            )
            .map_err(|_| INVALID)?;
        }
        db.execute("DELETE FROM sessions WHERE expires<=unixepoch()", [])
            .map_err(|_| UNAVAILABLE)?;
        let digest = session_key(&token);
        if let Some(old) = previous {
            // Recheck at rotation so a concurrent reset or resume cannot revive this login.
            let changed = db.execute(
                "UPDATE sessions SET token=?,expires=unixepoch()+? WHERE token=? AND expires>unixepoch()",
                params![digest, SESSION_SECONDS, old],
            ).map_err(|_| UNAVAILABLE)?;
            if changed != 1 {
                return Err("请重新登录");
            }
        } else {
            db.execute(
                "INSERT INTO sessions VALUES(?,?,unixepoch()+?)",
                params![digest, id, SESSION_SECONDS],
            )
            .map_err(|_| UNAVAILABLE)?;
        }
        profile["token"] = json!(token);
        *login = Some(Login { id, token: digest });
        Ok(profile)
    }

    fn public_player(&self, id: i64) -> Result<Value> {
        self.db()?
            .query_row(
                "SELECT name,avatar,fighter,hands,chips,
             1+(SELECT count(*) FROM players WHERE chips>p.chips)
             FROM players p WHERE id=?",
                [id],
                |row| {
                    Ok(json!({
                        "accountId": id.to_string(),
                        "playerName": row.get::<_, String>(0)?,
                        "avatarId": read_avatar(row, 1)?,
                        "characterId": row.get::<_, i64>(2)?,
                        "handsPlayed": row.get::<_, i64>(3)?,
                        "chips": row.get::<_, i64>(4)?,
                        "rank": row.get::<_, i64>(5)?
                    }))
                },
            )
            .optional()
            .map_err(|_| UNAVAILABLE)?
            .ok_or("该玩家不存在")
    }

    fn leaderboard(db: &Connection, id: i64, page: u32) -> rusqlite::Result<Value> {
        const SIZE: i64 = 20;
        let offset = i64::from(page) * SIZE;
        let (chips, rank): (i64, i64) = db.query_row(
            "SELECT chips, 1+(SELECT count(*) FROM players WHERE chips>p.chips)
             FROM players p WHERE id=?",
            [id],
            |r| Ok((r.get(0)?, r.get(1)?)),
        )?;
        let mut stmt = db.prepare(
            "SELECT id,name,avatar,chips FROM players ORDER BY chips DESC,id LIMIT ? OFFSET ?",
        )?;
        let mut rows = stmt.query(params![SIZE + 1, offset])?;
        let mut entries = Vec::new();
        let mut previous = None;
        let mut place = 1;
        let mut more = false;
        while let Some(row) = rows.next()? {
            let index = entries.len() as i64;
            if index == SIZE {
                more = true;
                break;
            }
            let total: i64 = row.get(3)?;
            // A tie may start on a previous page.
            if index == 0 && offset > 0 {
                place = db.query_row(
                    "SELECT 1+count(*) FROM players WHERE chips>?",
                    [total],
                    |r| r.get::<_, i64>(0),
                )?;
            } else if previous != Some(total) {
                place = offset + index + 1;
            }
            previous = Some(total);
            let account_id: i64 = row.get(0)?;
            entries.push(json!({
                "accountId": account_id.to_string(),
                "rank": place, "playerName": row.get::<_,String>(1)?,
                "avatarId": read_avatar(row, 2)?, "chips": total, "isMe": account_id == id
            }));
        }
        Ok(json!({"entries": entries, "hasMore": more, "myRank": rank, "myChips": chips}))
    }

    fn profile(&self, id: i64) -> Result<Value> {
        self.db()?
            .query_row(
                "SELECT email,name,avatar,fighter,hands,chips-(SELECT coalesce(sum(amount),0) FROM stacks WHERE player=players.id) FROM players WHERE id=?",
                [id],
                |row| {
                    Ok(json!({
                        "accountId": id.to_string(),
                        "email": row.get::<_,String>(0)?,
                        "playerName": row.get::<_,String>(1)?,
                        "avatarId": read_avatar(row, 2)?,
                        "characterId": row.get::<_,i64>(3)?,
                        "handsPlayed": row.get::<_,i64>(4)?,
                        "globalChips": row.get::<_,i64>(5)?
                    }))
                },
            )
            .map_err(|_| UNAVAILABLE)
    }

    pub async fn record_hand(self: &Arc<Self>, ids: Vec<i64>) {
        let store = self.clone();
        let result = tokio::task::spawn_blocking(move || -> rusqlite::Result<()> {
            let mut db = store.db.lock().unwrap();
            let tx = db.transaction()?;
            for id in ids {
                tx.execute("UPDATE players SET hands=hands+1 WHERE id=?", [id])?;
            }
            tx.commit()
        })
        .await;
        if !matches!(result, Ok(Ok(()))) {
            tracing::error!("保存参与手数失败: {result:?}");
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn leaderboard_ranks_totals_and_preserves_ties_across_pages() {
        let store = Accounts::open(":memory:").unwrap();
        let method = "auth:leaderboard";
        assert!(store.handle(&mut None, method, json!({})).is_err());
        let mut login = Some(Login {
            id: 22,
            token: String::new(),
        });
        store
            .db()
            .unwrap()
            .execute_batch(
                "
            WITH RECURSIVE ids(n) AS (VALUES(1) UNION ALL SELECT n+1 FROM ids WHERE n<22)
            INSERT INTO players(id,email,password_hash) SELECT n,n,'secret' FROM ids;
            UPDATE players SET chips=12000 WHERE id=2;
            UPDATE players SET chips=8000 WHERE id=22;
            INSERT INTO stacks VALUES('table',2,5000);
        ",
            )
            .unwrap();
        let first = store.handle(&mut login, method, json!({})).unwrap();
        assert_eq!(first["entries"].as_array().unwrap().len(), 20);
        assert_eq!(first["hasMore"], true);
        assert_eq!(first["myRank"], 22);
        assert_eq!(first["myChips"], 8000);
        assert_eq!(
            first["entries"][0],
            json!({"accountId":"2","rank":1,"playerName":"濠江赌神","avatarId":0,"chips":12000,"isMe":false})
        );
        let target = json!({"accountId":first["entries"][0]["accountId"]});
        assert!(store
            .handle(&mut None, "auth:player", target.clone())
            .is_err());
        let public = store.handle(&mut login, "auth:player", target).unwrap();
        assert_eq!(
            public,
            json!({"accountId":"2","playerName":"濠江赌神","avatarId":0,
            "characterId":0,"handsPlayed":0,"chips":12000,"rank":1})
        );
        assert!(store
            .handle(&mut login, "auth:player", json!({"accountId":"23"}))
            .is_err());
        let last = store.handle(&mut login, method, json!({"page":1})).unwrap();
        assert_eq!(last["entries"][0]["rank"], 2);
        assert_eq!(last["entries"][1]["rank"], 22);
        assert_eq!(last["entries"][1]["isMe"], true);
        assert_eq!(last["hasMore"], false);
        assert!(store
            .handle(&mut login, method, json!({"page":-1}))
            .is_err());
    }

    #[test]
    fn delete_requires_password_and_settlement_and_revokes_sessions() {
        let db = Accounts::open(":memory:").unwrap();
        let data = json!({"playerName":"复测","email":"review@example.com","password":"testing","confirmPassword":"testing"});
        let mut a = None;
        let mut b = None;
        db.handle(&mut a, "auth:register", data.clone()).unwrap();
        db.handle(&mut a, "auth:login", data.clone()).unwrap();
        db.handle(&mut b, "auth:login", data.clone()).unwrap();
        let id = a.as_ref().unwrap().id;
        assert!(db
            .handle(&mut a, "auth:delete", json!({"password":"incorrect"}))
            .is_err());
        db.db()
            .unwrap()
            .execute("INSERT INTO stacks VALUES('table',?,50)", [id])
            .unwrap();
        assert!(db.handle(&mut a, "auth:delete", data.clone()).is_err());
        db.db().unwrap().execute("DELETE FROM stacks", []).unwrap();
        db.handle(&mut a, "auth:delete", data.clone()).unwrap();
        assert!(a.is_none() && !db.valid(b.as_ref().unwrap()));
        assert!(db.handle(&mut a, "auth:login", data.clone()).is_err());
        assert_eq!(
            db.db()
                .unwrap()
                .query_row("SELECT count(*) FROM recovery", [], |r| r.get::<_, i64>(0))
                .unwrap(),
            0
        );
        db.handle(&mut a, "auth:register", data.clone()).unwrap();
        db.handle(&mut a, "auth:login", data).unwrap();
        assert_ne!(a.unwrap().id, id);
    }

    #[test]
    fn registration_requires_valid_identity() {
        let db = Accounts::open(":memory:").unwrap();
        let mut data = json!({"email":"new@example.org","password":"testing","confirmPassword":"testing"});
        assert!(db.handle(&mut None, "auth:register", data.clone()).is_err());
        for invalid in ["   ", "一二三四五六七八九十一二三四五六七", "名\n字"] {
            data["playerName"] = json!(invalid);
            assert!(db.handle(&mut None, "auth:register", data.clone()).is_err());
        }
        data["playerName"] = json!("初见");
        data["avatarId"] = json!("A99龙");
        assert_eq!(db.handle(&mut None, "auth:register", data), Err("头像无效"));
    }

    #[tokio::test]
    async fn database_reopen_preserves_progress_and_balance() {
        let path = std::env::temp_dir().join(format!("dp-{}.sqlite3", rand::random::<u64>()));
        let credentials = json!({"playerName":"初始","email":"test@example.com","password":"testing","confirmPassword":"testing"});
        let db = Accounts::open(path.to_str().unwrap()).unwrap();
        let mut login = None;
        db.handle(&mut login, "auth:register", credentials.clone())
            .unwrap();
        let first = db
            .handle(&mut login, "auth:login", credentials.clone())
            .unwrap();
        let id = login.unwrap().id;
        db.record_hand(vec![id]).await;
        db.db()
            .unwrap()
            .execute("UPDATE players SET chips=8500,fighter=99 WHERE id=?", [id])
            .unwrap();
        drop(db);

        let db = Accounts::open(path.to_str().unwrap()).unwrap();
        let mut login = None;
        assert_eq!(first["avatarId"], 0);
        assert_eq!(first["playerName"], "初始");
        let next = db
            .handle(&mut login, "auth:resume", json!({"token":first["token"]}))
            .unwrap();
        assert_ne!(first["token"], next["token"]);
        assert_ne!(login.as_ref().unwrap().token, next["token"]);
        assert!(db.valid(login.as_ref().unwrap()));
        assert!(db
            .handle(&mut None, "auth:resume", json!({"token":first["token"]}))
            .is_err());
        let last = poker_core::CHARACTER_COUNT - 1;
        let selected = db
            .handle(
                &mut login,
                "auth:profile",
                json!({"playerName":"玩家", "avatarId":0, "characterId":last}),
            )
            .unwrap();
        assert_eq!(selected["characterId"], last);
        assert!(db
            .handle(
                &mut login,
                "auth:profile",
                json!({
                    "playerName":"玩家", "avatarId":0, "characterId":poker_core::CHARACTER_COUNT
                })
            )
            .is_err());
        db.db()
            .unwrap()
            .execute("UPDATE sessions SET expires=unixepoch()", [])
            .unwrap();
        assert!(!db.valid(login.as_ref().unwrap()));
        assert!(db
            .handle(&mut None, "auth:resume", json!({"token":next["token"]}))
            .is_err());
        assert_eq!(next["accountId"], first["accountId"]);
        assert_eq!(next["handsPlayed"], 1);
        assert_eq!(next["globalChips"], 8500);
        assert_eq!(next["characterId"], 0);
        drop(db);
        std::fs::remove_file(path).unwrap();
    }
}
