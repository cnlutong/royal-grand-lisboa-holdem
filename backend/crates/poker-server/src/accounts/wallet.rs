use super::{Accounts, Result, UNAVAILABLE};
use rusqlite::params;
use std::sync::Arc;

// players.chips includes reserved stacks. Reservations have the same lifetime as
// in-memory tables. An interrupted hand therefore rolls back without a refund job.
pub(crate) struct TableFunds {
    store: Arc<Accounts>,
    room: String,
}

impl TableFunds {
    pub fn new(store: Arc<Accounts>, room: String) -> Self {
        Self { store, room }
    }

    pub fn buy(&self, id: i64, amount: i64) -> Result<()> {
        if amount <= 0 {
            return Err("买入金额无效");
        }
        let changed = self
            .store
            .db()?
            .execute(
                "INSERT INTO stacks(room,player,amount)
             SELECT ?1,?2,?3 FROM players WHERE id=?2 AND chips >= ?3+
                (SELECT coalesce(sum(amount),0) FROM stacks WHERE player=?2)
             ON CONFLICT(room,player) DO UPDATE SET amount=amount+excluded.amount",
                params![self.room, id, amount],
            )
            .map_err(|_| UNAVAILABLE)?;
        if changed != 1 {
            return Err("刀乐余额不足，无法买入");
        }
        Ok(())
    }

    pub fn release(&self, id: i64) -> Result<()> {
        self.store
            .db()?
            .execute(
                "DELETE FROM stacks WHERE room=? AND player=?",
                params![self.room, id],
            )
            .map_err(|_| UNAVAILABLE)?;
        Ok(())
    }

    pub fn settle(&self, balances: &[(i64, i64)]) -> rusqlite::Result<()> {
        let mut db = self.store.db.lock().unwrap();
        let tx = db.transaction()?;
        let (count, total): (usize, i64) = tx.query_row(
            "SELECT count(*),coalesce(sum(amount),0) FROM stacks WHERE room=?",
            [&self.room],
            |row| Ok((row.get(0)?, row.get(1)?)),
        )?;
        if balances.len() != count || balances.iter().map(|(_, n)| n).sum::<i64>() != total {
            return Err(rusqlite::Error::InvalidQuery);
        }
        for &(id, amount) in balances {
            let old: i64 = tx.query_row(
                "SELECT amount FROM stacks WHERE room=? AND player=?",
                params![self.room, id],
                |row| row.get(0),
            )?;
            if amount < 0
                || tx.execute(
                    "UPDATE players SET chips=chips+? WHERE id=? AND chips>=?",
                    params![amount - old, id, old],
                )? != 1
            {
                return Err(rusqlite::Error::InvalidQuery);
            }
            tx.execute(
                "UPDATE stacks SET amount=? WHERE room=? AND player=?",
                params![amount, self.room, id],
            )?;
        }
        tx.commit()
    }
}

impl Drop for TableFunds {
    fn drop(&mut self) {
        if let Ok(db) = self.store.db() {
            if let Err(e) = db.execute("DELETE FROM stacks WHERE room=?", [&self.room]) {
                tracing::error!("释放牌桌余额失败 {e}");
            }
        }
    }
}
