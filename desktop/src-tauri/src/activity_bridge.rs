use crate::api::Api;
use crate::config::AppConfig;
use crate::parse_sv;
use serde_json::{json, Value};
use std::collections::{HashMap, HashSet};
use std::path::Path;

fn norm_realm(s: &str) -> String {
    s.chars()
        .filter(|c| !c.is_whitespace() && *c != '-')
        .collect::<String>()
        .to_lowercase()
}

fn realm_blankish(s: &str) -> bool {
    let n = norm_realm(s);
    n.is_empty() || n == "forever" || n == "unknown"
}

fn realms_compatible(a: &str, b: &str) -> bool {
    let na = norm_realm(a);
    let nb = norm_realm(b);
    if na == nb {
        return true;
    }
    realm_blankish(a) && realm_blankish(b)
}

/// scope = g:公会名-服务器名（公会名可含空格；按第一个 '-' 切开）
fn parse_scope_key(scope_key: &str) -> Option<(String, String)> {
    let rest = scope_key.strip_prefix("g:")?;
    if rest.is_empty() {
        return None;
    }
    if let Some((name, realm)) = rest.split_once('-') {
        let name = name.trim();
        if name.is_empty() {
            return None;
        }
        return Some((name.to_string(), realm.trim().to_string()));
    }
    Some((rest.trim().to_string(), String::new()))
}

async fn resolve_host_id(api: &Api, cfg: &AppConfig, guild_id: &str, payload: &Value) -> Option<String> {
    let name = payload.get("host_name")?.as_str()?.trim();
    let realm = payload
        .get("host_realm")
        .and_then(|v| v.as_str())
        .unwrap_or("")
        .trim();
    if name.is_empty() {
        return None;
    }
    let want_name = name.to_lowercase();
    let list = api.list_characters(cfg, guild_id).await.ok()?;
    let chars = list.get("characters")?.as_array()?;
    let mut name_only: Option<String> = None;
    for c in chars {
        let is_mine = c.get("is_mine").and_then(|v| v.as_bool()).unwrap_or(false);
        if !is_mine {
            continue;
        }
        let n = c.get("name").and_then(|v| v.as_str()).unwrap_or("");
        if n.trim().to_lowercase() != want_name {
            continue;
        }
        let r = c.get("realm").and_then(|v| v.as_str()).unwrap_or("");
        let id = c.get("id").and_then(|v| v.as_str()).map(|s| s.to_string());
        if realms_compatible(r, realm) {
            return id;
        }
        if name_only.is_none() {
            name_only = id;
        }
    }
    name_only
}

fn should_process_outbox_entry(entry: &Value) -> bool {
    if entry
        .get("server_activity_id")
        .and_then(|v| v.as_str())
        .map(|s| !s.is_empty())
        .unwrap_or(false)
    {
        return false;
    }
    let status = entry
        .get("status")
        .and_then(|v| v.as_str())
        .unwrap_or("pending");
    if status == "acked" {
        return false;
    }
    if status == "pending" || status == "processing" {
        return true;
    }
    if status != "error" {
        return false;
    }
    let err = entry
        .get("error")
        .and_then(|v| v.as_str())
        .unwrap_or("");
    // 多公会：旧的「与当前桌面公会不匹配」应自动重试
    err.contains("scope")
        || err.contains("找不到主持人")
        || err.contains("尚未同步")
        || err.contains("host character")
        || err.contains("公会")
        || err.contains("guild")
}

fn region_key(cfg: &AppConfig) -> &str {
    if cfg.forever_region_key.trim().is_empty() {
        "PVP"
    } else {
        cfg.forever_region_key.trim()
    }
}

/// 按活动自己的 scope 解析公会；与桌面「当前选中公会」无关
async fn resolve_guild_for_entry(
    api: &Api,
    cfg: &AppConfig,
    scope_key: &str,
    host_realm: &str,
    host_name: &str,
) -> Result<(String, String), String> {
    let (gname, mut realm) = parse_scope_key(scope_key)
        .ok_or_else(|| format!("无效 scope_key: {scope_key}"))?;
    if realm.is_empty() {
        realm = host_realm.trim().to_string();
    }
    if realm_blankish(&realm) {
        realm = "埃辛诺斯".into();
    }
    let flavor = "classic";
    let rk = region_key(cfg);

    let looked = api
        .lookup_guild(cfg, flavor, rk, &realm, &gname)
        .await
        .unwrap_or_else(|_| json!({ "status": "not_found" }));
    if looked.get("status").and_then(|v| v.as_str()) == Some("found") {
        if let Some(id) = looked.get("id").and_then(|v| v.as_str()) {
            if !id.is_empty() {
                let is_member = looked
                    .get("is_member")
                    .and_then(|v| v.as_bool())
                    .unwrap_or(false);
                if !is_member {
                    // 已有会但账号未加入：尝试 ensure（会走加入/认领逻辑）
                    let ensured = api
                        .ensure_guild(
                            cfg,
                            flavor,
                            rk,
                            &realm,
                            &gname,
                            false,
                            host_name,
                            "activity bridge join",
                        )
                        .await;
                    if let Ok(v) = ensured {
                        if let Some(eid) = v.get("id").and_then(|x| x.as_str()) {
                            return Ok((eid.to_string(), gname));
                        }
                    }
                    return Err(format!("账号不是公会「{gname}」成员，请先用该角色快照同步/加入"));
                }
                return Ok((id.to_string(), gname));
            }
        }
    }

    let ensured = api
        .ensure_guild(
            cfg,
            flavor,
            rk,
            &realm,
            &gname,
            true,
            host_name,
            "activity bridge ensure",
        )
        .await
        .map_err(|e| format!("无法确保公会「{gname}」: {e}"))?;
    let id = ensured
        .get("id")
        .and_then(|v| v.as_str())
        .ok_or_else(|| format!("确保公会「{gname}」未返回 id"))?;
    Ok((id.to_string(), gname))
}

async fn fetch_guild_activities(
    api: &Api,
    cfg: &AppConfig,
    guild_id: &str,
    guild_name: &str,
) -> Result<Vec<Value>, String> {
    let list = api.list_activities(cfg, guild_id).await?;
    let activities = list
        .get("activities")
        .and_then(|v| v.as_array())
        .cloned()
        .unwrap_or_default();
    let my_chars = api
        .list_characters(cfg, guild_id)
        .await
        .ok()
        .and_then(|v| v.get("characters").cloned())
        .and_then(|v| v.as_array().cloned())
        .unwrap_or_default();
    let my_ids: HashSet<String> = my_chars
        .iter()
        .filter(|c| c.get("is_mine").and_then(|v| v.as_bool()).unwrap_or(false))
        .filter_map(|c| c.get("id").and_then(|v| v.as_str()).map(|s| s.to_string()))
        .collect();

    let scope = format!("g:{}-", guild_name);
    let mut out = Vec::with_capacity(activities.len());
    for a in activities {
        let mut row = a.clone();
        row["guild_id"] = json!(guild_id);
        row["guild_name"] = json!(guild_name);
        row["guild_scope"] = json!(scope);
        let host_id = a
            .get("host_character_id")
            .and_then(|v| v.as_str())
            .unwrap_or("");
        row["my_host"] = json!(my_ids.contains(host_id));
        if let Some(signups) = a.get("signups").and_then(|v| v.as_array()) {
            for s in signups {
                let cid = s.get("character_id").and_then(|v| v.as_str()).unwrap_or("");
                if !cid.is_empty() && my_ids.contains(cid) {
                    row["my_signup"] = json!({
                        "status": s.get("status").cloned().unwrap_or(json!("signed")),
                        "role": s.get("role").cloned().unwrap_or(Value::Null),
                    });
                    break;
                }
            }
        }
        out.push(row);
    }
    Ok(out)
}

pub async fn sync_activity_bridge(
    api: &Api,
    cfg: &AppConfig,
    sv_path: &Path,
    _desktop_guild_name: &str,
) -> Result<String, String> {
    if cfg.token.trim().is_empty() {
        return Ok("未登录，跳过活动桥接".into());
    }

    let mut outbox = parse_sv::read_activity_outbox(sv_path)?;
    let mut processed = 0usize;
    let mut errors = 0usize;
    // guild_id -> guild_name，用于刷新多公会缓存
    let mut touched: HashMap<String, String> = HashMap::new();
    if !cfg.guild_id.trim().is_empty() && !cfg.guild_name.trim().is_empty() {
        touched.insert(cfg.guild_id.clone(), cfg.guild_name.trim().to_string());
    }

    for entry in outbox.iter_mut() {
        let has_server_id = entry
            .get("server_activity_id")
            .and_then(|v| v.as_str())
            .map(|s| !s.is_empty())
            .unwrap_or(false);
        if has_server_id {
            let need_ack = entry.get("status").and_then(|v| v.as_str()) != Some("acked");
            if need_ack {
                entry["status"] = json!("acked");
                entry["error"] = Value::Null;
            }
            continue;
        }
        if !should_process_outbox_entry(entry) {
            continue;
        }

        let scope = entry
            .get("scope_key")
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .to_string();
        let payload = entry.get("payload").cloned().unwrap_or(json!({}));
        let host_name = payload
            .get("host_name")
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .to_string();
        let host_realm = payload
            .get("host_realm")
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .to_string();

        let (guild_id, guild_name) = match resolve_guild_for_entry(
            api,
            cfg,
            &scope,
            &host_realm,
            &host_name,
        )
        .await
        {
            Ok(v) => v,
            Err(e) => {
                entry["status"] = json!("error");
                entry["error"] = json!(e);
                errors += 1;
                continue;
            }
        };
        touched.insert(guild_id.clone(), guild_name.clone());
        entry["resolved_guild_id"] = json!(guild_id);
        entry["resolved_guild_name"] = json!(guild_name);

        let op = entry
            .get("op")
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .to_string();

        let result = match op.as_str() {
            "create" => match resolve_host_id(api, cfg, &guild_id, &payload).await {
                None => Err(
                    "找不到主持人云端角色，请先用该角色做一次快照并同步到对应公会".into(),
                ),
                Some(host_id) => {
                    let title = payload
                        .get("title")
                        .and_then(|v| v.as_str())
                        .unwrap_or("")
                        .to_string();
                    let description = payload
                        .get("description")
                        .and_then(|v| v.as_str())
                        .unwrap_or("")
                        .to_string();
                    let starts_at = payload
                        .get("starts_at")
                        .and_then(|v| v.as_str())
                        .unwrap_or("")
                        .to_string();
                    let category = payload.get("category").and_then(|v| v.as_str());
                    let schedule_mode = payload.get("schedule_mode").and_then(|v| v.as_str());
                    let slots = payload.get("slots").cloned();
                    let instances: Option<Vec<String>> = payload
                        .get("instances")
                        .and_then(|v| v.as_array())
                        .map(|arr| {
                            arr.iter()
                                .filter_map(|x| x.as_str().map(|s| s.to_string()))
                                .collect()
                        });
                    // 插件生成的 UUID：payload.activity_id 或 client_id
                    let plugin_id = payload
                        .get("activity_id")
                        .and_then(|v| v.as_str())
                        .or_else(|| entry.get("client_id").and_then(|v| v.as_str()))
                        .map(|s| s.to_string());
                    let plugin_id_ref = plugin_id
                        .as_deref()
                        .filter(|s| s.len() == 36 && !s.starts_with('c'));
                    api.create_activity(
                        cfg,
                        &guild_id,
                        &title,
                        &description,
                        &starts_at,
                        slots.as_ref(),
                        category,
                        instances.as_deref(),
                        Some(&host_id),
                        schedule_mode,
                        plugin_id_ref,
                    )
                    .await
                }
            },
            "update" => {
                let aid = payload
                    .get("activity_id")
                    .or_else(|| entry.get("server_activity_id"))
                    .or_else(|| entry.get("client_id"))
                    .and_then(|v| v.as_str())
                    .unwrap_or("")
                    .to_string();
                if aid.is_empty() {
                    Err("缺少活动 ID，无法更新".into())
                } else {
                    api.patch_activity(cfg, &aid, &payload).await
                }
            }
            "signup" => {
                let aid = payload
                    .get("activity_id")
                    .and_then(|v| v.as_str())
                    .unwrap_or("")
                    .to_string();
                if aid.is_empty() {
                    Err("缺少活动 ID，无法报名".into())
                } else {
                    let status = payload
                        .get("status")
                        .and_then(|v| v.as_str())
                        .unwrap_or("signed");
                    let note = payload
                        .get("note")
                        .and_then(|v| v.as_str())
                        .unwrap_or("");
                    let role = payload.get("role").and_then(|v| v.as_str());
                    api.signup_activity(cfg, &aid, status, note, role).await
                }
            }
            "check_in" => {
                let aid = payload
                    .get("activity_id")
                    .and_then(|v| v.as_str())
                    .unwrap_or("")
                    .to_string();
                if aid.is_empty() {
                    Err("缺少活动 ID，无法签到".into())
                } else {
                    api.check_in_activity(cfg, &aid).await
                }
            }
            other => Err(format!("未知 op: {other}")),
        };

        match result {
            Ok(res) => {
                entry["status"] = json!("acked");
                entry["error"] = Value::Null;
                if let Some(id) = res.get("id").and_then(|v| v.as_str()) {
                    entry["server_activity_id"] = json!(id);
                } else if op == "create" || op == "update" {
                    // 创建/更新：插件 UUID 即为服务器 id
                    if let Some(aid) = payload
                        .get("activity_id")
                        .and_then(|v| v.as_str())
                        .or_else(|| entry.get("client_id").and_then(|v| v.as_str()))
                    {
                        entry["server_activity_id"] = json!(aid);
                    }
                }
                processed += 1;
            }
            Err(e) => {
                entry["status"] = json!("error");
                entry["error"] = json!(e);
                errors += 1;
            }
        }
    }

    // 多公会：合并各会活动列表写入 cache（插件按当前角色公会过滤）
    let mut cache: Vec<Value> = Vec::new();
    let mut seen_ids: HashSet<String> = HashSet::new();
    for (gid, gname) in &touched {
        match fetch_guild_activities(api, cfg, gid, gname).await {
            Ok(rows) => {
                for row in rows {
                    let id = row
                        .get("id")
                        .and_then(|v| v.as_str())
                        .unwrap_or("")
                        .to_string();
                    if !id.is_empty() && !seen_ids.insert(id) {
                        continue;
                    }
                    cache.push(row);
                }
            }
            Err(e) => {
                // 单个会失败不阻断整次桥接写回 outbox
                eprintln!("[activity_bridge] list {gname}: {e}");
            }
        }
    }

    let meta = json!({
        "cache_fetched_at": chrono_like_now(),
        "multi_guild": true,
        "guilds": touched.values().cloned().collect::<Vec<_>>(),
        // 兼容旧插件：保留桌面选中会，但列表以每条活动的 guild_scope 为准
        "guild_scope": format!("g:{}-", cfg.guild_name.trim()),
        "guild_name": cfg.guild_name.trim(),
    });

    let outbox_val = Value::Array(outbox);
    let cache_val = Value::Array(cache);
    parse_sv::write_activity_bridge_fields(sv_path, &outbox_val, &cache_val, &meta)?;

    Ok(format!(
        "活动桥接：处理 {processed} 条，失败 {errors}，缓存 {} 条（{} 个公会）",
        cache_val.as_array().map(|a| a.len()).unwrap_or(0),
        touched.len()
    ))
}

fn chrono_like_now() -> String {
    use std::time::{SystemTime, UNIX_EPOCH};
    let secs = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0);
    format!("{secs}")
}
