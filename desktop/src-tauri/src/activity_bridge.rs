use crate::api::Api;
use crate::config::AppConfig;
use crate::parse_sv;
use serde_json::{json, Value};
use std::path::Path;

fn norm_realm(s: &str) -> String {
    s.chars()
        .filter(|c| !c.is_whitespace() && *c != '-')
        .collect::<String>()
        .to_lowercase()
}

fn char_key(realm: &str, name: &str) -> String {
    format!("{}|{}", norm_realm(realm), name.trim().to_lowercase())
}

async fn resolve_host_id(api: &Api, cfg: &AppConfig, guild_id: &str, payload: &Value) -> Option<String> {
    let name = payload.get("host_name")?.as_str()?.trim();
    let realm = payload.get("host_realm")?.as_str()?.trim();
    if name.is_empty() || realm.is_empty() {
        return None;
    }
    let want = char_key(realm, name);
    let list = api.list_characters(cfg, guild_id).await.ok()?;
    let chars = list.get("characters")?.as_array()?;
    for c in chars {
        let is_mine = c.get("is_mine").and_then(|v| v.as_bool()).unwrap_or(false);
        if !is_mine {
            continue;
        }
        let n = c.get("name").and_then(|v| v.as_str()).unwrap_or("");
        let r = c.get("realm").and_then(|v| v.as_str()).unwrap_or("");
        if char_key(r, n) == want {
            return c.get("id").and_then(|v| v.as_str()).map(|s| s.to_string());
        }
    }
    None
}

fn scope_matches_guild(scope_key: &str, guild_name: &str, realm_hint: &str) -> bool {
    if scope_key.is_empty() {
        return true;
    }
    let Some(rest) = scope_key.strip_prefix("g:") else {
        return false;
    };
    let gn = guild_name.trim();
    if gn.is_empty() {
        return true;
    }
    // scope = g:Name-NormalizedRealm
    if rest.starts_with(gn) {
        let after = &rest[gn.len()..];
        if after.starts_with('-') {
            let realm_part = &after[1..];
            if realm_hint.is_empty() {
                return true;
            }
            return realm_part.eq_ignore_ascii_case(&norm_realm(realm_hint))
                || realm_part.is_empty();
        }
    }
    rest.to_lowercase().contains(&gn.to_lowercase())
}

pub async fn sync_activity_bridge(
    api: &Api,
    cfg: &AppConfig,
    sv_path: &Path,
    guild_name: &str,
) -> Result<String, String> {
    if cfg.token.trim().is_empty() {
        return Ok("未登录，跳过活动桥接".into());
    }
    if cfg.guild_id.trim().is_empty() {
        return Ok("未选择公会，跳过活动桥接".into());
    }
    let guild_id = cfg.guild_id.clone();

    let mut outbox = parse_sv::read_activity_outbox(sv_path)?;
    let mut processed = 0usize;
    let mut errors = 0usize;

    for entry in outbox.iter_mut() {
        let status = entry
            .get("status")
            .and_then(|v| v.as_str())
            .unwrap_or("pending");
        if status != "pending" {
            continue;
        }
        let scope = entry
            .get("scope_key")
            .and_then(|v| v.as_str())
            .unwrap_or("");
        let realm_hint = entry
            .pointer("/payload/host_realm")
            .and_then(|v| v.as_str())
            .unwrap_or("");
        if !scope_matches_guild(scope, guild_name, realm_hint) {
            entry["status"] = json!("error");
            entry["error"] = json!("scope 与当前桌面公会不匹配");
            errors += 1;
            continue;
        }
        let op = entry
            .get("op")
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .to_string();
        let payload = entry.get("payload").cloned().unwrap_or(json!({}));

        let result = match op.as_str() {
            "create" => match resolve_host_id(api, cfg, &guild_id, &payload).await {
                None => Err("找不到主持人云端角色，请先上传该角色快照".into()),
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
                    )
                    .await
                }
            },
            "signup" => {
                let aid = payload
                    .get("activity_id")
                    .and_then(|v| v.as_str())
                    .unwrap_or("")
                    .to_string();
                if aid.is_empty() || aid.starts_with('c') {
                    Err("活动尚未同步，无法报名".into())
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
                if aid.is_empty() || aid.starts_with('c') {
                    Err("活动尚未同步，无法签到".into())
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

    // 拉取本会列表写入 cache
    let list = api.list_activities(cfg, &guild_id).await?;
    let activities = list
        .get("activities")
        .and_then(|v| v.as_array())
        .cloned()
        .unwrap_or_default();

    // 尽量标注 my_host / my_signup（详情按需；列表先标 host）
    let mut cache: Vec<Value> = Vec::with_capacity(activities.len());
    let my_chars = api
        .list_characters(cfg, &guild_id)
        .await
        .ok()
        .and_then(|v| v.get("characters").cloned())
        .and_then(|v| v.as_array().cloned())
        .unwrap_or_default();
    let my_ids: std::collections::HashSet<String> = my_chars
        .iter()
        .filter(|c| c.get("is_mine").and_then(|v| v.as_bool()).unwrap_or(false))
        .filter_map(|c| c.get("id").and_then(|v| v.as_str()).map(|s| s.to_string()))
        .collect();

    for a in activities {
        let mut row = a.clone();
        let host_id = a
            .get("host_character_id")
            .and_then(|v| v.as_str())
            .unwrap_or("");
        row["my_host"] = json!(my_ids.contains(host_id));
        cache.push(row);
    }

    let meta = json!({
        "cache_fetched_at": chrono_like_now(),
        "guild_scope": format!("g:{}-", guild_name),
    });

    let outbox_val = Value::Array(outbox);
    let cache_val = Value::Array(cache);
    parse_sv::write_activity_bridge_fields(sv_path, &outbox_val, &cache_val, &meta)?;

    Ok(format!(
        "活动桥接：处理 {processed} 条，失败 {errors}，缓存 {} 条",
        cache_val.as_array().map(|a| a.len()).unwrap_or(0)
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
