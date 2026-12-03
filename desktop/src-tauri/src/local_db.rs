use rusqlite::{params, Connection, OptionalExtension};
use serde::Serialize;
use serde_json::Value;
use sha2::{Digest, Sha256};
use std::path::PathBuf;
use std::sync::Mutex;

pub fn db_path() -> PathBuf {
    let dir = dirs::data_dir()
        .unwrap_or_else(|| PathBuf::from("."))
        .join("WGA");
    std::fs::create_dir_all(&dir).ok();
    dir.join("wga-local.db")
}

pub struct LocalDb {
    conn: Mutex<Connection>,
}

#[derive(Debug, Clone, Serialize)]
pub struct CharacterRow {
    pub id: i64,
    pub flavor: String,
    pub region_key: String,
    pub realm: String,
    pub name: String,
    pub guild_name: Option<String>,
    pub class: Option<String>,
    pub spec: Option<String>,
    pub level: Option<i64>,
    pub item_level: Option<f64>,
    pub captured_at: Option<String>,
    pub addon_version: Option<String>,
    pub content_hash: Option<String>,
    pub updated_at: Option<String>,
    pub addon_char_key: Option<String>,
    pub visibility: String,
    pub upload_enabled: bool,
}

fn table_has_column(conn: &Connection, table: &str, col: &str) -> Result<bool, String> {
    let mut stmt = conn
        .prepare(&format!("PRAGMA table_info({table})"))
        .map_err(|e| e.to_string())?;
    let rows = stmt
        .query_map([], |row| row.get::<_, String>(1))
        .map_err(|e| e.to_string())?;
    for r in rows {
        if r.map_err(|e| e.to_string())? == col {
            return Ok(true);
        }
    }
    Ok(false)
}

fn ensure_privacy_columns(conn: &Connection) -> Result<(), String> {
    if !table_has_column(conn, "characters", "visibility")? {
        conn.execute(
            "ALTER TABLE characters ADD COLUMN visibility TEXT NOT NULL DEFAULT 'guild'",
            [],
        )
        .map_err(|e| e.to_string())?;
    }
    if !table_has_column(conn, "characters", "upload_enabled")? {
        conn.execute(
            "ALTER TABLE characters ADD COLUMN upload_enabled INTEGER NOT NULL DEFAULT 1",
            [],
        )
        .map_err(|e| e.to_string())?;
    }
    Ok(())
}

impl LocalDb {
    pub fn open() -> Result<Self, String> {
        let path = db_path();
        let conn = Connection::open(&path).map_err(|e| e.to_string())?;
        conn.execute_batch(
            r#"
            PRAGMA journal_mode=WAL;
            CREATE TABLE IF NOT EXISTS characters (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              flavor TEXT NOT NULL,
              region_key TEXT NOT NULL,
              realm TEXT NOT NULL,
              name TEXT NOT NULL,
              guild_name TEXT,
              class TEXT,
              spec TEXT,
              level INTEGER,
              item_level REAL,
              captured_at TEXT,
              addon_version TEXT,
              content_hash TEXT,
              updated_at TEXT,
              addon_char_key TEXT,
              visibility TEXT NOT NULL DEFAULT 'guild',
              upload_enabled INTEGER NOT NULL DEFAULT 1,
              UNIQUE(flavor, region_key, realm, name)
            );
            CREATE TABLE IF NOT EXISTS character_snapshots (
              character_id INTEGER PRIMARY KEY,
              payload_json TEXT NOT NULL,
              source_path TEXT,
              hash TEXT,
              FOREIGN KEY(character_id) REFERENCES characters(id) ON DELETE CASCADE
            );
            "#,
        )
        .map_err(|e| e.to_string())?;
        ensure_privacy_columns(&conn)?;
        Ok(Self {
            conn: Mutex::new(conn),
        })
    }

    pub fn list_characters(&self) -> Result<Vec<CharacterRow>, String> {
        let conn = self.conn.lock().map_err(|e| e.to_string())?;
        let mut stmt = conn
            .prepare(
                r#"
                SELECT id, flavor, region_key, realm, name, guild_name, class, spec,
                       level, item_level, captured_at, addon_version, content_hash,
                       updated_at, addon_char_key,
                       COALESCE(visibility, 'guild'),
                       COALESCE(upload_enabled, 1)
                FROM characters
                ORDER BY flavor, region_key, realm, name
                "#,
            )
            .map_err(|e| e.to_string())?;
        let rows = stmt
            .query_map([], |row| {
                let upload: i64 = row.get(16)?;
                Ok(CharacterRow {
                    id: row.get(0)?,
                    flavor: row.get(1)?,
                    region_key: row.get(2)?,
                    realm: row.get(3)?,
                    name: row.get(4)?,
                    guild_name: row.get(5)?,
                    class: row.get(6)?,
                    spec: row.get(7)?,
                    level: row.get(8)?,
                    item_level: row.get(9)?,
                    captured_at: row.get(10)?,
                    addon_version: row.get(11)?,
                    content_hash: row.get(12)?,
                    updated_at: row.get(13)?,
                    addon_char_key: row.get(14)?,
                    visibility: row.get(15)?,
                    upload_enabled: upload != 0,
                })
            })
            .map_err(|e| e.to_string())?;
        let mut out = Vec::new();
        for r in rows {
            out.push(r.map_err(|e| e.to_string())?);
        }
        Ok(out)
    }

    pub fn get_character(&self, character_id: i64) -> Result<Option<CharacterRow>, String> {
        Ok(self
            .list_characters()?
            .into_iter()
            .find(|c| c.id == character_id))
    }

    /// Rewrite forever characters still tagged UNKNOWN to the user-chosen ruleset,
    /// then collapse duplicate (flavor, realm, name) rows.
    pub fn apply_forever_region_key(&self, region_key: &str) -> Result<usize, String> {
        let key = region_key.trim().to_uppercase();
        if key.is_empty() || key == "UNKNOWN" {
            return Err("无效规则集".into());
        }
        let conn = self.conn.lock().map_err(|e| e.to_string())?;
        let n = conn
            .execute(
                r#"
                UPDATE characters
                SET region_key = ?1, updated_at = datetime('now')
                WHERE flavor = 'forever'
                  AND (region_key = '' OR upper(region_key) = 'UNKNOWN')
                "#,
                params![key],
            )
            .map_err(|e| e.to_string())?;
        drop(conn);
        let _ = self.dedupe_characters_by_identity()?;
        Ok(n as usize)
    }

    /// Keep one row per (flavor, realm, name): prefer non-UNKNOWN region_key, then newest id.
    pub fn dedupe_characters_by_identity(&self) -> Result<usize, String> {
        let conn = self.conn.lock().map_err(|e| e.to_string())?;
        let mut stmt = conn
            .prepare(
                r#"
                SELECT flavor, realm, name, COUNT(*) AS n
                FROM characters
                GROUP BY flavor, realm, name
                HAVING COUNT(*) > 1
                "#,
            )
            .map_err(|e| e.to_string())?;
        let groups: Vec<(String, String, String)> = stmt
            .query_map([], |row| {
                Ok((row.get::<_, String>(0)?, row.get::<_, String>(1)?, row.get::<_, String>(2)?))
            })
            .map_err(|e| e.to_string())?
            .collect::<Result<Vec<_>, _>>()
            .map_err(|e| e.to_string())?;
        drop(stmt);

        let mut removed = 0usize;
        for (flavor, realm, name) in groups {
            let mut ids_stmt = conn
                .prepare(
                    r#"
                    SELECT id, region_key FROM characters
                    WHERE flavor=?1 AND realm=?2 AND name=?3
                    ORDER BY
                      CASE WHEN region_key='' OR upper(region_key)='UNKNOWN' THEN 1 ELSE 0 END,
                      id DESC
                    "#,
                )
                .map_err(|e| e.to_string())?;
            let rows: Vec<(i64, String)> = ids_stmt
                .query_map(params![flavor, realm, name], |row| {
                    Ok((row.get(0)?, row.get(1)?))
                })
                .map_err(|e| e.to_string())?
                .collect::<Result<Vec<_>, _>>()
                .map_err(|e| e.to_string())?;
            drop(ids_stmt);
            if rows.len() < 2 {
                continue;
            }
            let keep_id = rows[0].0;
            for (id, _) in rows.into_iter().skip(1) {
                // move snapshot if keeper has none
                conn.execute(
                    r#"
                    INSERT INTO character_snapshots (character_id, payload_json, source_path, hash)
                    SELECT ?1, payload_json, source_path, hash
                    FROM character_snapshots WHERE character_id=?2
                    AND NOT EXISTS (SELECT 1 FROM character_snapshots WHERE character_id=?1)
                    "#,
                    params![keep_id, id],
                )
                .ok();
                conn.execute("DELETE FROM character_snapshots WHERE character_id=?1", params![id])
                    .map_err(|e| e.to_string())?;
                conn.execute("DELETE FROM characters WHERE id=?1", params![id])
                    .map_err(|e| e.to_string())?;
                removed += 1;
            }
        }
        Ok(removed)
    }

    pub fn set_character_privacy(
        &self,
        character_id: i64,
        visibility: &str,
        upload_enabled: bool,
    ) -> Result<(), String> {
        let vis = match visibility {
            "guild" | "officers" | "private" => visibility,
            _ => "guild",
        };
        let conn = self.conn.lock().map_err(|e| e.to_string())?;
        let n = conn
            .execute(
                "UPDATE characters SET visibility=?1, upload_enabled=?2 WHERE id=?3",
                params![vis, if upload_enabled { 1 } else { 0 }, character_id],
            )
            .map_err(|e| e.to_string())?;
        if n == 0 {
            return Err("角色不存在".into());
        }
        Ok(())
    }

    pub fn get_payload(&self, character_id: i64) -> Result<Option<(Value, String)>, String> {
        let conn = self.conn.lock().map_err(|e| e.to_string())?;
        let row: Option<(String, Option<String>)> = conn
            .query_row(
                "SELECT payload_json, hash FROM character_snapshots WHERE character_id=?1",
                params![character_id],
                |r| Ok((r.get(0)?, r.get(1)?)),
            )
            .optional()
            .map_err(|e| e.to_string())?;
        let Some((json, hash)) = row else {
            return Ok(None);
        };
        let payload: Value = serde_json::from_str(&json).map_err(|e| e.to_string())?;
        Ok(Some((payload, hash.unwrap_or_default())))
    }

    /// Upsert 一份已 slim 的 payload；返回 character id
    pub fn upsert_payload(
        &self,
        payload: &Value,
        source_path: &str,
        addon_char_key: Option<&str>,
    ) -> Result<i64, String> {
        let flavor = payload
            .pointer("/guild/flavor")
            .and_then(|v| v.as_str())
            .unwrap_or("forever");
        let mut region_key = payload
            .pointer("/guild/region_key")
            .and_then(|v| v.as_str())
            .unwrap_or("UNKNOWN")
            .to_string();
        let realm = payload
            .pointer("/character/realm")
            .and_then(|v| v.as_str())
            .or_else(|| payload.pointer("/guild/realm_name").and_then(|v| v.as_str()))
            .unwrap_or("");
        let name = payload
            .pointer("/character/name")
            .and_then(|v| v.as_str())
            .unwrap_or("");
        if name.is_empty() || realm.is_empty() {
            return Err("snapshot missing character name/realm".into());
        }
        let guild_name = payload
            .pointer("/guild/name")
            .and_then(|v| v.as_str())
            .map(|s| s.to_string());
        let class = payload
            .pointer("/character/class")
            .and_then(|v| v.as_str())
            .map(|s| s.to_string());
        let spec = payload
            .pointer("/character/spec")
            .and_then(|v| v.as_str())
            .map(|s| s.to_string());
        let level = payload
            .pointer("/character/level")
            .and_then(|v| v.as_i64());
        let item_level = payload
            .pointer("/character/item_level")
            .and_then(|v| v.as_f64());
        let captured_at = payload
            .get("captured_at")
            .and_then(|v| v.as_str())
            .map(|s| s.to_string());
        let addon_version = payload
            .get("addon_version")
            .and_then(|v| v.as_str())
            .map(|s| s.to_string());

        let json = serde_json::to_string(payload).map_err(|e| e.to_string())?;
        let mut hasher = Sha256::new();
        hasher.update(json.as_bytes());
        let hash = hex::encode(hasher.finalize());
        let updated_at = chrono_like_now();

        let conn = self.conn.lock().map_err(|e| e.to_string())?;
        // Identity is flavor+realm+name; don't spawn a second row when SV still says UNKNOWN.
        let existing: Option<(i64, String)> = conn
            .query_row(
                r#"
                SELECT id, region_key FROM characters
                WHERE flavor=?1 AND realm=?2 AND name=?3
                ORDER BY
                  CASE WHEN region_key='' OR upper(region_key)='UNKNOWN' THEN 1 ELSE 0 END,
                  id DESC
                LIMIT 1
                "#,
                params![flavor, realm, name],
                |r| Ok((r.get(0)?, r.get(1)?)),
            )
            .optional()
            .map_err(|e| e.to_string())?;

        if let Some((eid, old_rk)) = &existing {
            let old_u = old_rk.to_uppercase();
            let new_u = region_key.to_uppercase();
            if (new_u.is_empty() || new_u == "UNKNOWN") && !old_u.is_empty() && old_u != "UNKNOWN" {
                region_key = old_rk.clone();
            }
            conn.execute(
                r#"
                UPDATE characters SET
                  region_key=?1,
                  guild_name=?2,
                  class=?3,
                  spec=?4,
                  level=?5,
                  item_level=?6,
                  captured_at=?7,
                  addon_version=?8,
                  content_hash=?9,
                  updated_at=?10,
                  addon_char_key=COALESCE(?11, addon_char_key)
                WHERE id=?12
                "#,
                params![
                    region_key,
                    guild_name,
                    class,
                    spec,
                    level,
                    item_level,
                    captured_at,
                    addon_version,
                    hash,
                    updated_at,
                    addon_char_key,
                    eid,
                ],
            )
            .map_err(|e| e.to_string())?;
        } else {
            conn.execute(
                r#"
                INSERT INTO characters (
                  flavor, region_key, realm, name, guild_name, class, spec, level, item_level,
                  captured_at, addon_version, content_hash, updated_at, addon_char_key
                ) VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11,?12,?13,?14)
                "#,
                params![
                    flavor,
                    region_key,
                    realm,
                    name,
                    guild_name,
                    class,
                    spec,
                    level,
                    item_level,
                    captured_at,
                    addon_version,
                    hash,
                    updated_at,
                    addon_char_key,
                ],
            )
            .map_err(|e| e.to_string())?;
        }

        let id: i64 = if let Some((eid, _)) = existing {
            eid
        } else {
            conn.query_row(
                "SELECT id FROM characters WHERE flavor=?1 AND region_key=?2 AND realm=?3 AND name=?4",
                params![flavor, region_key, realm, name],
                |r| r.get(0),
            )
            .map_err(|e| e.to_string())?
        };

        conn.execute(
            r#"
            INSERT INTO character_snapshots (character_id, payload_json, source_path, hash)
            VALUES (?1, ?2, ?3, ?4)
            ON CONFLICT(character_id) DO UPDATE SET
              payload_json=excluded.payload_json,
              source_path=excluded.source_path,
              hash=excluded.hash
            "#,
            params![id, json, source_path, hash],
        )
        .map_err(|e| e.to_string())?;

        Ok(id)
    }
}

fn chrono_like_now() -> String {
    use std::time::{SystemTime, UNIX_EPOCH};
    let secs = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0);
    format!("{secs}")
}

pub fn slim_payload_for_store(mut payload: Value) -> Value {
    slim_talent(&mut payload);
    slim_equip(&mut payload);
    payload
}

fn slim_talent_nodes(nodes: Option<&mut Vec<Value>>) {
    let Some(nodes) = nodes else { return };
    for n in nodes.iter_mut() {
        if let Some(obj) = n.as_object_mut() {
            obj.remove("tooltip_lines");
            obj.remove("description");
        }
    }
}

fn slim_talent(payload: &mut Value) {
    let Some(groups) = payload
        .pointer_mut("/talents/groups")
        .and_then(|v| v.as_array_mut())
    else {
        return;
    };
    for g in groups {
        slim_talent_nodes(g.get_mut("nodes").and_then(|v| v.as_array_mut()));
        if let Some(tabs) = g.get_mut("tabs").and_then(|v| v.as_array_mut()) {
            for tab in tabs {
                slim_talent_nodes(tab.get_mut("nodes").and_then(|v| v.as_array_mut()));
                if let Some(trees) = tab.get_mut("trees").and_then(|v| v.as_array_mut()) {
                    for tree in trees {
                        slim_talent_nodes(tree.get_mut("nodes").and_then(|v| v.as_array_mut()));
                    }
                }
            }
        }
        if let Some(trees) = g.get_mut("trees").and_then(|v| v.as_array_mut()) {
            for tree in trees {
                slim_talent_nodes(tree.get_mut("nodes").and_then(|v| v.as_array_mut()));
            }
        }
    }
}

fn strip_items(items: Option<&mut Vec<Value>>) {
    let Some(items) = items else { return };
    for it in items.iter_mut() {
        if let Some(obj) = it.as_object_mut() {
            obj.remove("tooltip_lines");
        }
    }
}

fn slim_equip(payload: &mut Value) {
    strip_items(payload.get_mut("equipment").and_then(|v| v.as_array_mut()));
    if let Some(sets) = payload
        .get_mut("equipment_sets")
        .and_then(|v| v.as_array_mut())
    {
        for set in sets {
            strip_items(set.get_mut("items").and_then(|v| v.as_array_mut()));
            strip_items(set.get_mut("equipment").and_then(|v| v.as_array_mut()));
        }
    }
}

