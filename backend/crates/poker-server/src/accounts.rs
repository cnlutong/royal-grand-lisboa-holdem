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
            "auth:login" | "auth:register" | "auth:reset"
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
                "auth:logout" => {
                    self.db()?
                        .execute("DELETE FROM sessions WHERE token=?", [&user.token])
                        .map_err(|_| UNAVAILABLE)?;
                    *login = None;
                    return Ok(json!({}));
                }
                "auth:profile" => {
                    let name = data["playerName"].as_str().unwrap_or("").trim();
                    let avatar = data["avatarId"].as_u64().unwrap_or(99);
                    let fighter = data["characterId"].as_u64().unwrap_or(99);
                    if name.is_empty()
                        || name.chars().count() > 16
                        || name.chars().any(char::is_control)
                        || avatar >= 12
                        || fighter >= u64::from(poker_core::CHARACTER_COUNT)
                    {
                        return Err("玩家资料无效");
                    }
                    self.db()?
                        .execute(
                            "UPDATE players SET name=?,avatar=?,fighter=? WHERE id=?",
                            params![name, avatar, fighter, user.id],
                        )
                        .map_err(|_| UNAVAILABLE)?;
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
                    let previous = if method == "auth:reset" {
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
                        Some(digest)
                    } else {
                        None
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
                    if let Some(old) = previous {
                        let id:i64=tx.query_row("UPDATE recovery SET digest=? WHERE digest=? AND player=(SELECT id FROM players WHERE email=?) RETURNING player",params![digest,old,email],|row|row.get(0)).map_err(|_|invalid)?;
                        tx.execute(
                            "UPDATE players SET password_hash=? WHERE id=?",
                            params![password_hash, id],
                        )
                        .map_err(|_| UNAVAILABLE)?;
                        tx.execute("DELETE FROM sessions WHERE player=?", [id])
                            .map_err(|_| UNAVAILABLE)?;
                    } else {
                        if tx.execute("INSERT INTO players(email,password_hash) VALUES(?,?) ON CONFLICT(email) DO NOTHING",params![email,password_hash]).map_err(|_|UNAVAILABLE)?==0 {return Err("该邮箱已注册")}
                        tx.execute(
                            "INSERT INTO recovery VALUES(?,?)",
                            params![tx.last_insert_rowid(), digest],
                        )
                        .map_err(|_| UNAVAILABLE)?;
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
                        "avatarId": row.get::<_,i64>(2)?,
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

    #[tokio::test]
    async fn database_reopen_preserves_progress_and_balance() {
        let path = std::env::temp_dir().join(format!("dp-{}.sqlite3", rand::random::<u64>()));
        let credentials =
            json!({"email":"test@example.com","password":"testing","confirmPassword":"testing"});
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
            .execute("UPDATE players SET chips=8500,fighter=7 WHERE id=?", [id])
            .unwrap();
        drop(db);

        let db = Accounts::open(path.to_str().unwrap()).unwrap();
        let mut login = None;
        let next = db
            .handle(&mut login, "auth:resume", json!({"token":first["token"]}))
            .unwrap();
        assert_ne!(first["token"], next["token"]);
        assert_ne!(login.as_ref().unwrap().token, next["token"]);
        assert!(db.valid(login.as_ref().unwrap()));
        assert!(db
            .handle(&mut None, "auth:resume", json!({"token":first["token"]}))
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
        assert!(db
            .handle(
                &mut login,
                "auth:profile",
                json!({
                    "playerName":"玩家", "avatarId":0, "characterId":5
                })
            )
            .is_err());
        drop(db);
        std::fs::remove_file(path).unwrap();
    }
}
