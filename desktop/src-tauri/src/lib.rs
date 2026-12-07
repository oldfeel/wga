mod activity_bridge;
mod api;
mod casc_local;
mod config;
mod icon_resolve;
mod local_db;
mod parse_sv;
mod watch;

use api::Api;
use config::AppConfig;
use local_db::LocalDb;
use serde::Serialize;
use std::path::PathBuf;
use std::sync::Mutex;
use tauri::{
    image::Image,
    menu::{Menu, MenuItem},
    tray::{MouseButton, MouseButtonState, TrayIconBuilder, TrayIconEvent},
    AppHandle, Emitter, Manager, State,
};
use tauri_plugin_dialog::{DialogExt, FilePath};

struct AppState {
    cfg: Mutex<AppConfig>,
    api: Api,
    last_hash: Mutex<Option<String>>,
    db: LocalDb,
}

#[derive(Serialize)]
struct PublicConfig {
    api_base_url: String,
    wow_root: String,
    auto_upload: bool,
    username: String,
    guild_id: String,
    guild_name: String,
    guild_membership: String,
    has_token: bool,
    active_character_id: Option<i64>,
    character_list_group: String,
    forever_region_key: String,
}

fn public_cfg(c: &AppConfig) -> PublicConfig {
    PublicConfig {
        api_base_url: c.api_base_url.clone(),
        wow_root: c.wow_root.clone(),
        auto_upload: c.auto_upload,
        username: c.username.clone(),
        guild_id: c.guild_id.clone(),
        guild_name: c.guild_name.clone(),
        guild_membership: c.guild_membership.clone(),
        has_token: !c.token.is_empty(),
        active_character_id: c.active_character_id,
        character_list_group: c.character_list_group.clone(),
        forever_region_key: c.forever_region_key.clone(),
    }
}

fn emit_log(app: &AppHandle, level: &str, message: impl Into<String>) {
    let _ = app.emit(
        "wga-log",
        serde_json::json!({ "level": level, "message": message.into() }),
    );
}

fn ingest_sv_into_db(
    state: &AppState,
    path: &std::path::Path,
) -> Result<(i64, serde_json::Value, String), String> {
    let bundle = parse_sv::read_sv_bundle(path)?;
    let source = bundle.path.clone();
    let mut last_id: Option<i64> = None;

    for (key, parsed) in &bundle.chars {
        let slim = local_db::slim_payload_for_store(parsed.payload.clone());
        let id = state
            .db
            .upsert_payload(&slim, &source, Some(key.as_str()))?;
        if bundle
            .last_char_key
            .as_ref()
            .map(|k| k == key)
            .unwrap_or(false)
        {
            last_id = Some(id);
        }
    }

    if let Some(parsed) = &bundle.last {
        let slim = local_db::slim_payload_for_store(parsed.payload.clone());
        let id = state.db.upsert_payload(&slim, &source, bundle.last_char_key.as_deref())?;
        last_id = Some(id);
    }

    let mut cfg = state.cfg.lock().map_err(|e| e.to_string())?;
    if let Some(id) = last_id {
        cfg.active_character_id = Some(id);
        config::save(&cfg)?;
    }
    let active_id = cfg
        .active_character_id
        .or(last_id)
        .ok_or_else(|| "无可用角色快照（请游戏内 /wga）".to_string())?;
    drop(cfg);

    let (payload, hash) = state
        .db
        .get_payload(active_id)?
        .ok_or_else(|| "选中角色无快照数据".to_string())?;
    Ok((active_id, payload, hash))
}

async fn do_upload_active(
    app: &AppHandle,
    state: &AppState,
    manual: bool,
) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    if cfg.api_base_url.trim().is_empty() {
        return Err("未配置 API 地址".into());
    }
    let char_id = cfg
        .active_character_id
        .ok_or_else(|| "请先选择角色或刷新本地快照".to_string())?;
    if let Some(row) = state.db.get_character(char_id)? {
        if !row.upload_enabled {
            return Err("该角色已设为隐私/禁止上传，已跳过".into());
        }
    }
    let (mut payload, hash) = state
        .db
        .get_payload(char_id)?
        .ok_or_else(|| "选中角色无快照，请先刷新".to_string())?;
    // 旧插件 captured_at 无时区，补 Z 以免服务端拒收
    if let Some(captured) = payload.get("captured_at").and_then(|v| v.as_str()) {
        let t = captured.trim();
        if !t.is_empty()
            && !t.ends_with('Z')
            && !t.contains('+')
            && t.matches('-').count() >= 2
        {
            payload["captured_at"] = serde_json::Value::String(format!("{t}Z"));
        }
    }
    let has_guild_in_snap = payload
        .pointer("/guild/name")
        .and_then(|v| v.as_str())
        .map(|s| !s.trim().is_empty())
        .unwrap_or(false);
    if cfg.guild_id.is_empty() && !has_guild_in_snap {
        return Err("快照无公会信息，请先登录并选择公会，或在游戏内加入公会后重新采集".into());
    }
    {
        let mut last = state.last_hash.lock().map_err(|e| e.to_string())?;
        if !manual && last.as_deref() == Some(hash.as_str()) {
            emit_log(app, "info", "与上次上传内容相同，跳过");
            return Ok(serde_json::json!({ "skipped": true }));
        }
        *last = Some(hash.clone());
    }
    // 优先按快照公会上传（可匿名）；否则回退到当前选中公会
    let res = if has_guild_in_snap {
        state.api.upload_snapshot_open(&cfg, &payload).await?
    } else {
        state
            .api
            .upload_snapshot(&cfg, &cfg.guild_id, &payload)
            .await?
    };
    let name = payload
        .pointer("/character/name")
        .and_then(|v| v.as_str())
        .unwrap_or("?");
    let realm = payload
        .pointer("/character/realm")
        .and_then(|v| v.as_str())
        .unwrap_or("?");
    if res.get("skipped").and_then(|v| v.as_bool()).unwrap_or(false) {
        emit_log(
            app,
            "info",
            format!(
                "跳过上传 {name}-{realm}（云端已有更新快照）"
            ),
        );
        return Ok(res);
    }
    let sid = res.get("snapshot_id").and_then(|v| v.as_str()).unwrap_or("?");
    let anon = if cfg.token.is_empty() { " · 匿名" } else { "" };
    emit_log(
        app,
        "ok",
        format!("已上传 {name}-{realm} → snapshot {sid}{anon}"),
    );
    Ok(res)
}

#[tauri::command]
fn get_config(state: State<'_, AppState>) -> Result<PublicConfig, String> {
    let c = state.cfg.lock().map_err(|e| e.to_string())?;
    Ok(public_cfg(&c))
}

#[tauri::command]
fn save_settings(
    app: AppHandle,
    state: State<'_, AppState>,
    api_base_url: Option<String>,
    wow_root: Option<String>,
    auto_upload: Option<bool>,
) -> Result<PublicConfig, String> {
    let mut c = state.cfg.lock().map_err(|e| e.to_string())?;
    if let Some(v) = api_base_url {
        c.api_base_url = v;
    }
    let mut root_changed = false;
    if let Some(v) = wow_root {
        if v != c.wow_root {
            root_changed = true;
            c.wow_root = v;
        }
    }
    if let Some(v) = auto_upload {
        c.auto_upload = v;
    }
    config::save(&c)?;
    let pubc = public_cfg(&c);
    let root = c.wow_root.clone();
    drop(c);
    if root_changed {
        casc_local::reset();
        watch::spawn_watcher(app.clone(), root);
    }
    emit_log(&app, "info", "设置已保存");
    Ok(pubc)
}

#[tauri::command]
async fn login(
    app: AppHandle,
    state: State<'_, AppState>,
    username: String,
    password: String,
) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    let data = state.api.login(&cfg, &username, &password).await?;
    let token = data
        .pointer("/token")
        .and_then(|v| v.as_str())
        .ok_or("no token")?
        .to_string();
    let uname = data
        .pointer("/user/username")
        .and_then(|v| v.as_str())
        .unwrap_or(&username)
        .to_string();
    {
        let mut c = state.cfg.lock().map_err(|e| e.to_string())?;
        c.token = token;
        c.username = uname.clone();
        config::save(&c)?;
    }
    emit_log(&app, "ok", format!("已登录 {uname}"));
    Ok(data)
}

#[tauri::command]
async fn get_captcha(state: State<'_, AppState>) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    state.api.captcha(&cfg).await
}

#[tauri::command]
async fn register(
    app: AppHandle,
    state: State<'_, AppState>,
    username: String,
    password: String,
    display_name: String,
    captcha_id: String,
    captcha_code: String,
) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    let data = state
        .api
        .register(
            &cfg,
            &username,
            &password,
            &display_name,
            &captcha_id,
            &captcha_code,
        )
        .await?;
    let token = data
        .pointer("/token")
        .and_then(|v| v.as_str())
        .ok_or("no token")?
        .to_string();
    {
        let mut c = state.cfg.lock().map_err(|e| e.to_string())?;
        c.token = token;
        c.username = username.clone();
        config::save(&c)?;
    }
    emit_log(&app, "ok", format!("已注册并登录 {username}"));
    Ok(data)
}

#[tauri::command]
async fn me(state: State<'_, AppState>) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    state.api.me(&cfg).await
}

#[tauri::command]
async fn lookup_guild(
    state: State<'_, AppState>,
    flavor: String,
    region_key: String,
    realm_name: String,
    guild_name: String,
) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    state
        .api
        .lookup_guild(&cfg, &flavor, &region_key, &realm_name, &guild_name)
        .await
}

#[tauri::command]
async fn create_guild(
    app: AppHandle,
    state: State<'_, AppState>,
    name: String,
    flavor: String,
    region_key: String,
    realm_name: String,
) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    let g = state
        .api
        .create_guild(&cfg, &name, &flavor, &region_key, &realm_name)
        .await?;
    let id = g.get("id").and_then(|v| v.as_str()).unwrap_or("").to_string();
    let gname = g
        .get("name")
        .and_then(|v| v.as_str())
        .unwrap_or(&name)
        .to_string();
    {
        let mut c = state.cfg.lock().map_err(|e| e.to_string())?;
        c.guild_id = id;
        c.guild_name = gname.clone();
        config::save(&c)?;
    }
    emit_log(&app, "ok", format!("已创建公会 {gname}（待认证）"));
    Ok(g)
}

#[tauri::command]
async fn apply_join_guild(
    app: AppHandle,
    state: State<'_, AppState>,
    guild_id: String,
    message: String,
) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    let g = state.api.apply_join_guild(&cfg, &guild_id, &message).await?;
    emit_log(&app, "ok", "已提交入会申请，等待会长审核");
    Ok(g)
}

#[tauri::command]
async fn apply_claim_guild(
    app: AppHandle,
    state: State<'_, AppState>,
    guild_id: String,
    character_name: String,
    realm_name: String,
    is_leader: bool,
    message: String,
) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    let g = state
        .api
        .apply_claim_guild(
            &cfg,
            &guild_id,
            &character_name,
            &realm_name,
            is_leader,
            &message,
        )
        .await?;
    emit_log(&app, "ok", "已提交认领申请，等待管理员审核");
    Ok(g)
}

#[tauri::command]
async fn list_join_applications(
    state: State<'_, AppState>,
    guild_id: String,
) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    state.api.list_join_applications(&cfg, &guild_id).await
}

#[tauri::command]
async fn decide_join_application(
    app: AppHandle,
    state: State<'_, AppState>,
    guild_id: String,
    app_id: String,
    decision: String,
) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    let g = state
        .api
        .decide_join_application(&cfg, &guild_id, &app_id, &decision)
        .await?;
    emit_log(&app, "ok", format!("入会申请已{decision}"));
    Ok(g)
}

#[tauri::command]
async fn admin_list_guilds(state: State<'_, AppState>) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    state.api.admin_list_guilds(&cfg).await
}

#[tauri::command]
async fn admin_verify_guild(
    app: AppHandle,
    state: State<'_, AppState>,
    guild_id: String,
    decision: String,
    region_key: String,
) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    let g = state
        .api
        .admin_verify_guild(&cfg, &guild_id, &decision, &region_key)
        .await?;
    emit_log(&app, "ok", format!("公会认证 {decision}"));
    Ok(g)
}

#[tauri::command]
async fn admin_list_claims(state: State<'_, AppState>) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    state.api.admin_list_claims(&cfg).await
}

#[tauri::command]
async fn admin_decide_claim(
    app: AppHandle,
    state: State<'_, AppState>,
    app_id: String,
    decision: String,
) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    let g = state
        .api
        .admin_decide_claim(&cfg, &app_id, &decision)
        .await?;
    emit_log(&app, "ok", format!("认领申请已{decision}"));
    Ok(g)
}

#[tauri::command]
fn select_guild(
    app: AppHandle,
    state: State<'_, AppState>,
    id: String,
    name: String,
    membership: Option<String>,
) -> Result<PublicConfig, String> {
    let mut c = state.cfg.lock().map_err(|e| e.to_string())?;
    c.guild_id = id;
    c.guild_name = name.clone();
    c.guild_membership = membership.unwrap_or_else(|| "member".into());
    config::save(&c)?;
    let pubc = public_cfg(&c);
    emit_log(
        &app,
        "info",
        format!("当前公会 → {name} ({})", pubc.guild_membership),
    );
    Ok(pubc)
}

#[tauri::command]
async fn ensure_guild(
    app: AppHandle,
    state: State<'_, AppState>,
    flavor: String,
    region_key: String,
    realm_name: String,
    guild_name: String,
    is_leader: bool,
    character_name: String,
    message: Option<String>,
) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    let g = state
        .api
        .ensure_guild(
            &cfg,
            &flavor,
            &region_key,
            &realm_name,
            &guild_name,
            is_leader,
            &character_name,
            message.as_deref().unwrap_or(""),
        )
        .await?;
    let id = g.get("id").and_then(|v| v.as_str()).unwrap_or("").to_string();
    let name = g
        .get("name")
        .and_then(|v| v.as_str())
        .unwrap_or(&guild_name)
        .to_string();
    let membership = g
        .get("membership")
        .and_then(|v| v.as_str())
        .unwrap_or("")
        .to_string();
    if !id.is_empty() {
        let mut c = state.cfg.lock().map_err(|e| e.to_string())?;
        c.guild_id = id;
        c.guild_name = name.clone();
        c.guild_membership = membership.clone();
        config::save(&c)?;
    }
    emit_log(
        &app,
        "ok",
        format!("公会关联 {name} · membership={membership}"),
    );
    Ok(g)
}

#[tauri::command]
async fn get_guild(state: State<'_, AppState>, guild_id: String) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    state.api.get_guild(&cfg, &guild_id).await
}

#[tauri::command]
async fn request_guild_verification(
    app: AppHandle,
    state: State<'_, AppState>,
    guild_id: String,
    message: Option<String>,
) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    let g = state
        .api
        .request_guild_verification(&cfg, &guild_id, message.as_deref().unwrap_or(""))
        .await?;
    emit_log(&app, "ok", "已提交公会认证申请");
    Ok(g)
}

#[tauri::command]
async fn list_announcements(
    state: State<'_, AppState>,
    guild_id: String,
) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    state.api.list_announcements(&cfg, &guild_id).await
}

#[tauri::command]
async fn list_guild_characters(
    state: State<'_, AppState>,
    guild_id: String,
) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    state.api.list_characters(&cfg, &guild_id).await
}

#[tauri::command]
async fn get_guild_character(
    state: State<'_, AppState>,
    guild_id: String,
    char_id: String,
) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    state.api.get_character(&cfg, &guild_id, &char_id).await
}

#[tauri::command]
async fn ensure_character(
    state: State<'_, AppState>,
    guild_id: String,
    name: String,
    realm: String,
    class: Option<String>,
    spec: Option<String>,
    level: Option<i64>,
) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    state
        .api
        .ensure_character(
            &cfg,
            &guild_id,
            &name,
            &realm,
            class.as_deref(),
            spec.as_deref(),
            level,
        )
        .await
}

#[tauri::command]
async fn get_character_settings(
    state: State<'_, AppState>,
    guild_id: String,
    char_id: String,
) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    state
        .api
        .get_character_settings(&cfg, &guild_id, &char_id)
        .await
}

#[tauri::command]
async fn patch_character_settings(
    app: AppHandle,
    state: State<'_, AppState>,
    guild_id: String,
    char_id: String,
    visibility: Option<String>,
    hidden: Option<bool>,
    upload_enabled: Option<bool>,
) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    let mut body = serde_json::Map::new();
    if let Some(v) = visibility {
        body.insert("visibility".into(), serde_json::Value::String(v));
    }
    if let Some(v) = hidden {
        body.insert("hidden".into(), serde_json::Value::Bool(v));
    }
    if let Some(v) = upload_enabled {
        body.insert("upload_enabled".into(), serde_json::Value::Bool(v));
    }
    let g = state
        .api
        .patch_character_settings(&cfg, &guild_id, &char_id, &serde_json::Value::Object(body))
        .await?;
    emit_log(&app, "info", "角色设置已保存");
    Ok(g)
}

#[tauri::command]
async fn favorite_character(
    state: State<'_, AppState>,
    guild_id: String,
    char_id: String,
) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    state.api.favorite_character(&cfg, &guild_id, &char_id).await
}

#[tauri::command]
async fn unfavorite_character(
    state: State<'_, AppState>,
    guild_id: String,
    char_id: String,
) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    state
        .api
        .unfavorite_character(&cfg, &guild_id, &char_id)
        .await
}

#[tauri::command]
async fn list_activities(
    state: State<'_, AppState>,
    guild_id: String,
) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    state.api.list_activities(&cfg, &guild_id).await
}

#[tauri::command]
async fn create_activity(
    app: AppHandle,
    state: State<'_, AppState>,
    guild_id: String,
    title: String,
    description: String,
    starts_at: String,
    slots: Option<serde_json::Value>,
    category: Option<String>,
    instances: Option<Vec<String>>,
    host_character_id: Option<String>,
    schedule_mode: Option<String>,
) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    let g = state
        .api
        .create_activity(
            &cfg,
            &guild_id,
            &title,
            &description,
            &starts_at,
            slots.as_ref(),
            category.as_deref(),
            instances.as_deref(),
            host_character_id.as_deref(),
            schedule_mode.as_deref(),
            None,
        )
        .await?;
    emit_log(&app, "ok", format!("已创建活动 {title}"));
    Ok(g)
}

#[tauri::command]
async fn get_activity(
    state: State<'_, AppState>,
    activity_id: String,
) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    state.api.get_activity(&cfg, &activity_id).await
}

#[tauri::command]
async fn signup_activity(
    state: State<'_, AppState>,
    activity_id: String,
    status: Option<String>,
    note: Option<String>,
    role: Option<String>,
) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    state
        .api
        .signup_activity(
            &cfg,
            &activity_id,
            status.as_deref().unwrap_or("signed"),
            note.as_deref().unwrap_or(""),
            role.as_deref(),
        )
        .await
}

#[tauri::command]
async fn check_in_activity(
    state: State<'_, AppState>,
    activity_id: String,
) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    state.api.check_in_activity(&cfg, &activity_id).await
}

#[tauri::command]
fn logout(app: AppHandle, state: State<'_, AppState>) -> Result<(), String> {
    let mut c = state.cfg.lock().map_err(|e| e.to_string())?;
    c.token.clear();
    c.username.clear();
    c.guild_id.clear();
    c.guild_name.clear();
    c.guild_membership.clear();
    config::save(&c)?;
    emit_log(&app, "info", "已退出登录");
    Ok(())
}

fn latest_wga_lua(wow_root: &str) -> Result<PathBuf, String> {
    let mut files = config::list_wga_lua_files(wow_root);
    if files.is_empty() {
        return Err("未找到 WGA.lua，请先游戏内快照并 /reload 或小退".into());
    }
    files.sort_by_key(|p| {
        std::fs::metadata(p)
            .and_then(|m| m.modified())
            .ok()
    });
    Ok(files.pop().unwrap())
}

#[tauri::command]
fn get_local_snapshot(
    app: AppHandle,
    state: State<'_, AppState>,
) -> Result<serde_json::Value, String> {
    let wow_root = state.cfg.lock().map_err(|e| e.to_string())?.wow_root.clone();
    eprintln!("[snap] get_local_snapshot wow_root={wow_root}");
    let path = latest_wga_lua(&wow_root).map_err(|e| {
        eprintln!("[snap] latest lua err: {e}");
        e
    })?;
    let (char_id, payload, hash) = ingest_sv_into_db(&state, &path).map_err(|e| {
        eprintln!("[snap] ingest err: {e}");
        e
    })?;
    let equip_n = payload
        .get("equipment")
        .and_then(|v| v.as_array())
        .map(|a| a.len())
        .unwrap_or(0);
    let with_fid = payload
        .get("equipment")
        .and_then(|v| v.as_array())
        .map(|a| {
            a.iter()
                .filter(|e| e.get("icon_file_id").and_then(|x| x.as_u64()).unwrap_or(0) > 0)
                .count()
        })
        .unwrap_or(0);
    let body = serde_json::json!({
        "path": path.display().to_string(),
        "hash": hash,
        "character_id": char_id,
        "payload": payload,
    });
    let bytes = body.to_string().len();
    eprintln!(
        "[snap] ok path={} char_id={} equip={} with_file_id={} hash={} bytes={}",
        path.display(),
        char_id,
        equip_n,
        with_fid,
        hash,
        bytes
    );
    let char_name = body
        .pointer("/payload/character/name")
        .and_then(|v| v.as_str())
        .unwrap_or("?");
    let set_n = body
        .pointer("/payload/equipment_sets")
        .and_then(|v| v.as_array())
        .map(|a| a.len())
        .unwrap_or(0);
    emit_log(
        &app,
        "info",
        &format!(
            "Rust 快照就绪 char={char_name} id={char_id} equip={equip_n} sets={set_n} fileId={with_fid} bytes={bytes}"
        ),
    );
    let _ = app.emit("wga-characters-changed", serde_json::json!({ "active": char_id }));
    Ok(body)
}

#[tauri::command]
fn list_local_characters(state: State<'_, AppState>) -> Result<serde_json::Value, String> {
    let _ = state.db.dedupe_characters_by_identity()?;
    let list = state.db.list_characters()?;
    let mut cfg = state.cfg.lock().map_err(|e| e.to_string())?;
    if let Some(aid) = cfg.active_character_id {
        if !list.iter().any(|c| c.id == aid) {
            cfg.active_character_id = list.first().map(|c| c.id);
            let _ = config::save(&cfg);
        }
    }
    let active = cfg.active_character_id;
    Ok(serde_json::json!({ "characters": list, "active_character_id": active }))
}

#[tauri::command]
fn get_local_character_snapshot(
    state: State<'_, AppState>,
    character_id: i64,
) -> Result<serde_json::Value, String> {
    let (payload, hash) = state
        .db
        .get_payload(character_id)?
        .ok_or_else(|| "角色不存在或无快照".to_string())?;
    Ok(serde_json::json!({
        "character_id": character_id,
        "hash": hash,
        "payload": payload,
    }))
}

#[tauri::command]
fn set_local_character_privacy(
    app: AppHandle,
    state: State<'_, AppState>,
    character_id: i64,
    visibility: String,
    upload_enabled: bool,
) -> Result<serde_json::Value, String> {
    state
        .db
        .set_character_privacy(character_id, &visibility, upload_enabled)?;
    emit_log(
        &app,
        "info",
        format!("角色隐私 → {visibility} · upload={}", upload_enabled),
    );
    Ok(serde_json::json!({
        "character_id": character_id,
        "visibility": visibility,
        "upload_enabled": upload_enabled,
    }))
}

#[tauri::command]
fn set_active_character(
    app: AppHandle,
    state: State<'_, AppState>,
    character_id: i64,
) -> Result<PublicConfig, String> {
    let (payload, _) = state
        .db
        .get_payload(character_id)?
        .ok_or_else(|| "角色不存在或无快照".to_string())?;
    let mut c = state.cfg.lock().map_err(|e| e.to_string())?;
    c.active_character_id = Some(character_id);
    config::save(&c)?;
    let pubc = public_cfg(&c);
    drop(c);
    let name = payload
        .pointer("/character/name")
        .and_then(|v| v.as_str())
        .unwrap_or("?");
    emit_log(&app, "info", format!("已切换角色 {name} (id={character_id})"));
    let _ = app.emit(
        "wga-characters-changed",
        serde_json::json!({ "active": character_id }),
    );
    Ok(pubc)
}

#[tauri::command]
fn set_character_list_group(
    state: State<'_, AppState>,
    group: String,
) -> Result<PublicConfig, String> {
    let g = match group.as_str() {
        "flat" | "realm" | "guild" | "auto" => group,
        _ => "auto".into(),
    };
    let mut c = state.cfg.lock().map_err(|e| e.to_string())?;
    c.character_list_group = g;
    config::save(&c)?;
    Ok(public_cfg(&c))
}

#[tauri::command]
fn set_forever_region_key(
    app: AppHandle,
    state: State<'_, AppState>,
    region_key: String,
) -> Result<PublicConfig, String> {
    let key = region_key.trim().to_uppercase();
    let key = match key.as_str() {
        "NORMAL" | "PVP" | "RP" | "RP_PVP" | "HARDCORE" => key,
        _ => return Err("无效规则集".into()),
    };
    let updated = state.db.apply_forever_region_key(&key)?;
    let mut c = state.cfg.lock().map_err(|e| e.to_string())?;
    c.forever_region_key = key.clone();
    config::save(&c)?;
    let pubc = public_cfg(&c);
    drop(c);
    emit_log(
        &app,
        "ok",
        format!("已保存无限服规则集 {key}（更新本机角色 {updated} 个）"),
    );
    let _ = app.emit("wga-characters-changed", serde_json::json!({}));
    Ok(pubc)
}

/// 用物品 ID 向 Wowhead 解析图标文件名（桌面端绕过 CORS；无限新增物品可能没有）
#[tauri::command]
async fn resolve_item_icon(item_id: i64) -> Result<Option<String>, String> {
    if item_id <= 0 {
        return Ok(None);
    }
    let client = reqwest::Client::builder()
        .user_agent("Mozilla/5.0 (Windows NT 10.0; Win64; x64) WGA-Sync/0.1")
        .timeout(std::time::Duration::from_millis(1800))
        .connect_timeout(std::time::Duration::from_millis(800))
        .build()
        .map_err(|e| e.to_string())?;
    let url = format!("https://nether.wowhead.com/tooltip/item/{item_id}");
    let resp = match client.get(&url).header("Accept", "application/json").send().await {
        Ok(r) => r,
        Err(_) => return Ok(None),
    };
    if !resp.status().is_success() {
        return Ok(None);
    }
    let v: serde_json::Value = match resp.json().await {
        Ok(j) => j,
        Err(_) => return Ok(None),
    };
    if let Some(icon) = v.get("icon").and_then(|x| x.as_str()) {
        let name = icon.to_ascii_lowercase();
        if !name.is_empty() && !name.chars().all(|c| c.is_ascii_digit()) {
            return Ok(Some(name));
        }
    }
    Ok(None)
}

/// 本地 CASC：fileId → BLP → PNG
#[tauri::command]
async fn resolve_equip_icon(
    app: AppHandle,
    icon: Option<String>,
    icon_file_id: Option<u32>,
    item_id: Option<i64>,
) -> Result<Option<icon_resolve::IconSrc>, String> {
    eprintln!("[icon] cmd begin file_id={icon_file_id:?}");
    match icon_resolve::resolve_equip_icon(icon, icon_file_id, item_id).await {
        Ok(src) => {
            emit_log(
                &app,
                "info",
                format!(
                    "图标 {fid} ← {src} ({ms}ms)",
                    fid = icon_file_id.unwrap_or(0),
                    src = src.source,
                    ms = src.ms
                ),
            );
            Ok(Some(src))
        }
        Err(e) => {
            eprintln!("[icon] cmd err file_id={icon_file_id:?}: {e}");
            emit_log(&app, "warn", format!("图标 fileId={icon_file_id:?}: {e}"));
            Ok(None)
        }
    }
}

#[tauri::command]
async fn upload_now(app: AppHandle, state: State<'_, AppState>) -> Result<serde_json::Value, String> {
    // 先尝试从 SV 刷新入库，再上传当前选中角色
    let wow_root = state.cfg.lock().map_err(|e| e.to_string())?.wow_root.clone();
    if let Ok(path) = latest_wga_lua(&wow_root) {
        if let Err(e) = ingest_sv_into_db(&state, &path) {
            emit_log(&app, "warn", format!("上传前刷新 SV：{e}"));
        }
        run_activity_bridge(&app, &state, path.as_path()).await;
    }
    do_upload_active(&app, &state, true).await
}

async fn run_activity_bridge(app: &AppHandle, state: &AppState, sv_path: &std::path::Path) {
    let cfg = match state.cfg.lock() {
        Ok(c) => c.clone(),
        Err(e) => {
            emit_log(app, "warn", format!("活动桥接锁失败：{e}"));
            return;
        }
    };
    let gname = cfg.guild_name.clone();
    match activity_bridge::sync_activity_bridge(&state.api, &cfg, sv_path, &gname).await {
        Ok(msg) => {
            emit_log(app, "info", msg.clone());
            let _ = app.emit(
                "wga-activities-changed",
                serde_json::json!({ "message": msg }),
            );
        }
        Err(e) => emit_log(app, "warn", format!("活动桥接：{e}")),
    }
}

#[tauri::command]
async fn upload_path(
    app: AppHandle,
    state: State<'_, AppState>,
    path: String,
) -> Result<serde_json::Value, String> {
    let auto = state.cfg.lock().map_err(|e| e.to_string())?.auto_upload;
    let sv_path = PathBuf::from(&path);
    // 活动桥接不依赖快照自动上传开关（本会活动队列仍需落库）
    if let Err(e) = ingest_sv_into_db(&state, sv_path.as_path()) {
        emit_log(&app, "warn", format!("变更入库失败：{e}"));
        // 仍尝试活动桥接（outbox 不依赖 sqlite 角色）
        run_activity_bridge(&app, &state, sv_path.as_path()).await;
        if !auto {
            return Ok(serde_json::json!({ "skipped": true, "ingest_error": e }));
        }
        return Err(e);
    }
    run_activity_bridge(&app, &state, sv_path.as_path()).await;
    if !auto {
        emit_log(&app, "info", "自动上传已关闭，跳过快照上传（活动桥接已执行）");
        return Ok(serde_json::json!({ "skipped": true }));
    }
    do_upload_active(&app, &state, false).await
}

#[tauri::command]
async fn sync_activity_bridge(
    app: AppHandle,
    state: State<'_, AppState>,
) -> Result<serde_json::Value, String> {
    let cfg = state.cfg.lock().map_err(|e| e.to_string())?.clone();
    let path = latest_wga_lua(&cfg.wow_root)?;
    let msg =
        activity_bridge::sync_activity_bridge(&state.api, &cfg, path.as_path(), &cfg.guild_name)
            .await?;
    emit_log(&app, "info", msg.clone());
    let _ = app.emit(
        "wga-activities-changed",
        serde_json::json!({ "message": msg }),
    );
    Ok(serde_json::json!({ "ok": true, "message": msg }))
}

#[tauri::command]
async fn pick_wow_root(app: AppHandle, state: State<'_, AppState>) -> Result<Option<String>, String> {
    let folder = app
        .dialog()
        .file()
        .set_title("选择无限服根目录（含 Wow.exe 的 _forever_）")
        .blocking_pick_folder();
    let Some(FilePath::Path(path)) = folder else {
        return Ok(None);
    };
    let s = path.display().to_string();
    {
        let mut c = state.cfg.lock().map_err(|e| e.to_string())?;
        c.wow_root = s.clone();
        config::save(&c)?;
    }
    casc_local::reset();
    watch::spawn_watcher(app.clone(), s.clone());
    Ok(Some(s))
}

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    let cfg = config::load();
    let wow_root = cfg.wow_root.clone();
    let db = LocalDb::open().expect("open local sqlite");

    tauri::Builder::default()
        .plugin(tauri_plugin_dialog::init())
        .plugin(tauri_plugin_autostart::Builder::new().build())
        .manage(AppState {
            cfg: Mutex::new(cfg),
            api: Api::new(),
            last_hash: Mutex::new(None),
            db,
        })
        .setup(move |app| {
            let handle = app.handle().clone();
            let window_icon = Image::from_bytes(include_bytes!("../icons/128x128.png"))
                .expect("window icon");
            let tray_icon = Image::from_bytes(include_bytes!("../icons/32x32.png"))
                .expect("tray icon");
            if let Some(w) = app.get_webview_window("main") {
                let _ = w.set_size(tauri::Size::Logical(tauri::LogicalSize::new(1180.0, 860.0)));
                let _ = w.set_min_size(Some(tauri::Size::Logical(tauri::LogicalSize::new(
                    980.0, 640.0,
                ))));
                let _ = w.set_icon(window_icon);
            }
            casc_local::warm_up_async();
            watch::spawn_watcher(handle.clone(), wow_root);
            let show_i = MenuItem::with_id(app, "show", "打开窗口", true, None::<&str>)?;
            let upload_i = MenuItem::with_id(app, "upload", "立即上传", true, None::<&str>)?;
            let quit_i = MenuItem::with_id(app, "quit", "退出", true, None::<&str>)?;
            let menu = Menu::with_items(app, &[&show_i, &upload_i, &quit_i])?;

            let _tray = TrayIconBuilder::new()
                .icon(tray_icon)
                .menu(&menu)
                .tooltip("WGA Sync")
                .on_menu_event(|app, event| match event.id.as_ref() {
                    "quit" => app.exit(0),
                    "show" => {
                        if let Some(w) = app.get_webview_window("main") {
                            let _ = w.show();
                            let _ = w.set_focus();
                        }
                    }
                    "upload" => {
                        let app2 = app.clone();
                        tauri::async_runtime::spawn(async move {
                            let state = app2.state::<AppState>();
                            let _ = upload_now(app2.clone(), state).await;
                        });
                    }
                    _ => {}
                })
                .on_tray_icon_event(|tray, event| {
                    if let TrayIconEvent::Click {
                        button: MouseButton::Left,
                        button_state: MouseButtonState::Up,
                        ..
                    } = event
                    {
                        let app = tray.app_handle();
                        if let Some(w) = app.get_webview_window("main") {
                            let _ = w.show();
                            let _ = w.set_focus();
                        }
                    }
                })
                .build(app)?;

            Ok(())
        })
        .invoke_handler(tauri::generate_handler![
            get_config,
            save_settings,
            login,
            get_captcha,
            register,
            me,
            lookup_guild,
            create_guild,
            ensure_guild,
            get_guild,
            request_guild_verification,
            list_announcements,
            list_guild_characters,
            get_guild_character,
            ensure_character,
            get_character_settings,
            patch_character_settings,
            favorite_character,
            unfavorite_character,
            list_activities,
            create_activity,
            get_activity,
            signup_activity,
            check_in_activity,
            apply_join_guild,
            apply_claim_guild,
            list_join_applications,
            decide_join_application,
            admin_list_guilds,
            admin_verify_guild,
            admin_list_claims,
            admin_decide_claim,
            select_guild,
            logout,
            get_local_snapshot,
            list_local_characters,
            get_local_character_snapshot,
            set_local_character_privacy,
            set_active_character,
            set_character_list_group,
            set_forever_region_key,
            resolve_item_icon,
            resolve_equip_icon,
            upload_now,
            upload_path,
            sync_activity_bridge,
            pick_wow_root
        ])
        .on_window_event(|window, event| {
            if let tauri::WindowEvent::CloseRequested { api, .. } = event {
                api.prevent_close();
                let _ = window.hide();
            }
        })
        .run(tauri::generate_context!())
        .expect("error while running tauri application");
}
