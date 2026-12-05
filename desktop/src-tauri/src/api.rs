use crate::config::AppConfig;
use reqwest::Client;
use serde_json::Value;

#[derive(Clone)]
pub struct Api {
    client: Client,
}

impl Api {
    pub fn new() -> Self {
        Self {
            client: Client::new(),
        }
    }

    async fn request(
        &self,
        cfg: &AppConfig,
        method: reqwest::Method,
        path: &str,
        body: Option<&Value>,
        auth: bool,
    ) -> Result<Value, String> {
        let url = format!(
            "{}{}",
            cfg.api_base_url.trim_end_matches('/'),
            path
        );
        let mut req = self.client.request(method, &url);
        if auth {
            if cfg.token.is_empty() {
                return Err("not logged in".into());
            }
            req = req.bearer_auth(&cfg.token);
        }
        if let Some(b) = body {
            req = req.json(b);
        }
        let res = req.send().await.map_err(|e| e.to_string())?;
        let status = res.status();
        let text = res.text().await.map_err(|e| e.to_string())?;
        let data: Value = if text.is_empty() {
            Value::Null
        } else {
            serde_json::from_str(&text).unwrap_or(serde_json::json!({ "raw": text }))
        };
        if !status.is_success() {
            let msg = data
                .pointer("/error/message")
                .and_then(|v| v.as_str())
                .unwrap_or(status.as_str());
            return Err(msg.to_string());
        }
        Ok(data)
    }

    pub async fn login(&self, cfg: &AppConfig, username: &str, password: &str) -> Result<Value, String> {
        self.request(
            cfg,
            reqwest::Method::POST,
            "/auth/login",
            Some(&serde_json::json!({ "username": username, "password": password })),
            false,
        )
        .await
    }

    pub async fn captcha(&self, cfg: &AppConfig) -> Result<Value, String> {
        self.request(cfg, reqwest::Method::GET, "/auth/captcha", None, false)
            .await
    }

    pub async fn register(
        &self,
        cfg: &AppConfig,
        username: &str,
        password: &str,
        display_name: &str,
        captcha_id: &str,
        captcha_code: &str,
    ) -> Result<Value, String> {
        self.request(
            cfg,
            reqwest::Method::POST,
            "/auth/register",
            Some(&serde_json::json!({
                "username": username,
                "password": password,
                "display_name": display_name,
                "captcha_id": captcha_id,
                "captcha_code": captcha_code
            })),
            false,
        )
        .await
    }

    pub async fn me(&self, cfg: &AppConfig) -> Result<Value, String> {
        self.request(cfg, reqwest::Method::GET, "/auth/me", None, true)
            .await
    }

    pub async fn lookup_guild(
        &self,
        cfg: &AppConfig,
        flavor: &str,
        region_key: &str,
        realm_name: &str,
        guild_name: &str,
    ) -> Result<Value, String> {
        let q = format!(
            "/guilds/lookup?flavor={}&region_key={}&realm_name={}&guild_name={}",
            urlencoding_lite(flavor),
            urlencoding_lite(region_key),
            urlencoding_lite(realm_name),
            urlencoding_lite(guild_name),
        );
        self.request(cfg, reqwest::Method::GET, &q, None, true)
            .await
    }

    pub async fn create_guild(
        &self,
        cfg: &AppConfig,
        name: &str,
        flavor: &str,
        region_key: &str,
        realm_name: &str,
    ) -> Result<Value, String> {
        self.request(
            cfg,
            reqwest::Method::POST,
            "/guilds",
            Some(&serde_json::json!({
                "name": name,
                "flavor": flavor,
                "region_key": region_key,
                "realm_name": realm_name
            })),
            true,
        )
        .await
    }

    pub async fn ensure_guild(
        &self,
        cfg: &AppConfig,
        flavor: &str,
        region_key: &str,
        realm_name: &str,
        guild_name: &str,
        is_leader: bool,
        character_name: &str,
        message: &str,
    ) -> Result<Value, String> {
        self.request(
            cfg,
            reqwest::Method::POST,
            "/guilds/ensure",
            Some(&serde_json::json!({
                "flavor": flavor,
                "region_key": region_key,
                "realm_name": realm_name,
                "guild_name": guild_name,
                "is_leader": is_leader,
                "character_name": character_name,
                "message": message
            })),
            true,
        )
        .await
    }

    pub async fn get_guild(&self, cfg: &AppConfig, guild_id: &str) -> Result<Value, String> {
        let path = format!("/guilds/{guild_id}");
        self.request(cfg, reqwest::Method::GET, &path, None, true)
            .await
    }

    pub async fn request_guild_verification(
        &self,
        cfg: &AppConfig,
        guild_id: &str,
        message: &str,
    ) -> Result<Value, String> {
        let path = format!("/guilds/{guild_id}/verification-applications");
        self.request(
            cfg,
            reqwest::Method::POST,
            &path,
            Some(&serde_json::json!({ "message": message })),
            true,
        )
        .await
    }

    pub async fn list_announcements(
        &self,
        cfg: &AppConfig,
        guild_id: &str,
    ) -> Result<Value, String> {
        let path = format!("/guilds/{guild_id}/announcements");
        self.request(cfg, reqwest::Method::GET, &path, None, true)
            .await
    }

    pub async fn list_characters(
        &self,
        cfg: &AppConfig,
        guild_id: &str,
    ) -> Result<Value, String> {
        let path = format!("/guilds/{guild_id}/characters");
        self.request(cfg, reqwest::Method::GET, &path, None, true)
            .await
    }

    pub async fn get_character(
        &self,
        cfg: &AppConfig,
        guild_id: &str,
        char_id: &str,
    ) -> Result<Value, String> {
        let path = format!("/guilds/{guild_id}/characters/{char_id}");
        self.request(cfg, reqwest::Method::GET, &path, None, true)
            .await
    }

    pub async fn ensure_character(
        &self,
        cfg: &AppConfig,
        guild_id: &str,
        name: &str,
        realm: &str,
        class: Option<&str>,
        spec: Option<&str>,
        level: Option<i64>,
    ) -> Result<Value, String> {
        let path = format!("/guilds/{guild_id}/characters/ensure");
        let mut body = serde_json::json!({ "name": name, "realm": realm });
        if let Some(c) = class {
            body["class"] = serde_json::Value::String(c.to_string());
        }
        if let Some(s) = spec {
            body["spec"] = serde_json::Value::String(s.to_string());
        }
        if let Some(l) = level {
            body["level"] = serde_json::json!(l);
        }
        self.request(cfg, reqwest::Method::POST, &path, Some(&body), true)
            .await
    }

    pub async fn get_character_settings(
        &self,
        cfg: &AppConfig,
        guild_id: &str,
        char_id: &str,
    ) -> Result<Value, String> {
        let path = format!("/guilds/{guild_id}/characters/{char_id}/settings");
        self.request(cfg, reqwest::Method::GET, &path, None, true)
            .await
    }

    pub async fn patch_character_settings(
        &self,
        cfg: &AppConfig,
        guild_id: &str,
        char_id: &str,
        body: &Value,
    ) -> Result<Value, String> {
        let path = format!("/guilds/{guild_id}/characters/{char_id}/settings");
        self.request(cfg, reqwest::Method::PATCH, &path, Some(body), true)
            .await
    }

    pub async fn favorite_character(
        &self,
        cfg: &AppConfig,
        guild_id: &str,
        char_id: &str,
    ) -> Result<Value, String> {
        let path = format!("/guilds/{guild_id}/characters/{char_id}/favorite");
        self.request(cfg, reqwest::Method::POST, &path, None, true)
            .await
    }

    pub async fn unfavorite_character(
        &self,
        cfg: &AppConfig,
        guild_id: &str,
        char_id: &str,
    ) -> Result<Value, String> {
        let path = format!("/guilds/{guild_id}/characters/{char_id}/favorite");
        self.request(cfg, reqwest::Method::DELETE, &path, None, true)
            .await
    }

    pub async fn list_activities(
        &self,
        cfg: &AppConfig,
        guild_id: &str,
    ) -> Result<Value, String> {
        let path = format!("/guilds/{guild_id}/activities");
        self.request(cfg, reqwest::Method::GET, &path, None, true)
            .await
    }

    pub async fn create_activity(
        &self,
        cfg: &AppConfig,
        guild_id: &str,
        title: &str,
        description: &str,
        starts_at: &str,
        slots: Option<&serde_json::Value>,
        category: Option<&str>,
        instances: Option<&[String]>,
        host_character_id: Option<&str>,
        schedule_mode: Option<&str>,
        activity_id: Option<&str>,
    ) -> Result<Value, String> {
        let path = format!("/guilds/{guild_id}/activities");
        let mut body = serde_json::json!({
            "title": title,
            "description": description,
        });
        if let Some(aid) = activity_id {
            if !aid.is_empty() {
                body["id"] = serde_json::Value::String(aid.to_string());
            }
        }
        if !starts_at.is_empty() {
            body["starts_at"] = serde_json::Value::String(starts_at.to_string());
        }
        if let Some(s) = slots {
            body["slots"] = s.clone();
        }
        if let Some(c) = category {
            if !c.is_empty() {
                body["category"] = serde_json::Value::String(c.to_string());
            }
        }
        if let Some(inst) = instances {
            body["instances"] = serde_json::json!(inst);
        }
        if let Some(hid) = host_character_id {
            if !hid.is_empty() {
                body["host_character_id"] = serde_json::Value::String(hid.to_string());
            }
        }
        if let Some(m) = schedule_mode {
            if !m.is_empty() {
                body["schedule_mode"] = serde_json::Value::String(m.to_string());
            }
        }
        self.request(
            cfg,
            reqwest::Method::POST,
            &path,
            Some(&body),
            true,
        )
        .await
    }

    pub async fn get_activity(
        &self,
        cfg: &AppConfig,
        activity_id: &str,
    ) -> Result<Value, String> {
        let path = format!("/activities/{activity_id}");
        self.request(cfg, reqwest::Method::GET, &path, None, true)
            .await
    }

    pub async fn patch_activity(
        &self,
        cfg: &AppConfig,
        activity_id: &str,
        payload: &serde_json::Value,
    ) -> Result<Value, String> {
        let path = format!("/activities/{activity_id}");
        let mut body = serde_json::json!({});
        for key in ["title", "description", "status", "category", "schedule_mode"] {
            if let Some(v) = payload.get(key) {
                if !v.is_null() {
                    body[key] = v.clone();
                }
            }
        }
        if let Some(v) = payload.get("starts_at") {
            if let Some(s) = v.as_str() {
                if !s.is_empty() {
                    body["starts_at"] = serde_json::Value::String(s.to_string());
                }
            } else if !v.is_null() {
                body["starts_at"] = v.clone();
            }
        }
        if let Some(v) = payload.get("ends_at") {
            if !v.is_null() {
                body["ends_at"] = v.clone();
            }
        }
        if let Some(v) = payload.get("slots") {
            if !v.is_null() {
                body["slots"] = v.clone();
            }
        }
        if let Some(v) = payload.get("instances") {
            if !v.is_null() {
                body["instances"] = v.clone();
            }
        }
        self.request(cfg, reqwest::Method::PATCH, &path, Some(&body), true)
            .await
    }

    pub async fn signup_activity(
        &self,
        cfg: &AppConfig,
        activity_id: &str,
        status: &str,
        note: &str,
        role: Option<&str>,
    ) -> Result<Value, String> {
        let path = format!("/activities/{activity_id}/signups");
        let mut body = serde_json::json!({ "status": status, "note": note });
        if let Some(r) = role {
            if !r.is_empty() {
                body["role"] = serde_json::Value::String(r.to_string());
            }
        }
        self.request(
            cfg,
            reqwest::Method::POST,
            &path,
            Some(&body),
            true,
        )
        .await
    }

    pub async fn check_in_activity(
        &self,
        cfg: &AppConfig,
        activity_id: &str,
    ) -> Result<Value, String> {
        let path = format!("/activities/{activity_id}/check-in");
        self.request(
            cfg,
            reqwest::Method::POST,
            &path,
            Some(&serde_json::json!({})),
            true,
        )
        .await
    }

    pub async fn apply_join_guild(
        &self,
        cfg: &AppConfig,
        guild_id: &str,
        message: &str,
    ) -> Result<Value, String> {
        let path = format!("/guilds/{guild_id}/join-applications");
        self.request(
            cfg,
            reqwest::Method::POST,
            &path,
            Some(&serde_json::json!({ "message": message })),
            true,
        )
        .await
    }

    pub async fn apply_claim_guild(
        &self,
        cfg: &AppConfig,
        guild_id: &str,
        character_name: &str,
        realm_name: &str,
        is_leader: bool,
        message: &str,
    ) -> Result<Value, String> {
        let path = format!("/guilds/{guild_id}/claim-applications");
        self.request(
            cfg,
            reqwest::Method::POST,
            &path,
            Some(&serde_json::json!({
                "is_leader": is_leader,
                "character_name": character_name,
                "realm_name": realm_name,
                "message": message
            })),
            true,
        )
        .await
    }

    pub async fn list_join_applications(
        &self,
        cfg: &AppConfig,
        guild_id: &str,
    ) -> Result<Value, String> {
        let path = format!("/guilds/{guild_id}/join-applications?status=pending");
        self.request(cfg, reqwest::Method::GET, &path, None, true)
            .await
    }

    pub async fn decide_join_application(
        &self,
        cfg: &AppConfig,
        guild_id: &str,
        app_id: &str,
        decision: &str,
    ) -> Result<Value, String> {
        let path = format!("/guilds/{guild_id}/join-applications/{app_id}/decide");
        self.request(
            cfg,
            reqwest::Method::POST,
            &path,
            Some(&serde_json::json!({ "decision": decision })),
            true,
        )
        .await
    }

    pub async fn admin_list_guilds(&self, cfg: &AppConfig) -> Result<Value, String> {
        self.request(
            cfg,
            reqwest::Method::GET,
            "/admin/guilds?status=pending",
            None,
            true,
        )
        .await
    }

    pub async fn admin_verify_guild(
        &self,
        cfg: &AppConfig,
        guild_id: &str,
        decision: &str,
        region_key: &str,
    ) -> Result<Value, String> {
        let path = format!("/admin/guilds/{guild_id}/verify");
        let mut body = serde_json::json!({ "decision": decision });
        if !region_key.is_empty() {
            body["region_key"] = Value::String(region_key.to_string());
        }
        self.request(cfg, reqwest::Method::POST, &path, Some(&body), true)
            .await
    }

    pub async fn admin_list_claims(&self, cfg: &AppConfig) -> Result<Value, String> {
        self.request(
            cfg,
            reqwest::Method::GET,
            "/admin/claim-applications?status=pending",
            None,
            true,
        )
        .await
    }

    pub async fn admin_decide_claim(
        &self,
        cfg: &AppConfig,
        app_id: &str,
        decision: &str,
    ) -> Result<Value, String> {
        let path = format!("/admin/claim-applications/{app_id}/decide");
        self.request(
            cfg,
            reqwest::Method::POST,
            &path,
            Some(&serde_json::json!({ "decision": decision })),
            true,
        )
        .await
    }

    async fn post_snapshot(
        &self,
        cfg: &AppConfig,
        path: &str,
        payload: &Value,
    ) -> Result<Value, String> {
        let url = format!("{}{}", cfg.api_base_url.trim_end_matches('/'), path);
        let mut req = self.client.request(reqwest::Method::POST, &url);
        if !cfg.token.is_empty() {
            req = req.bearer_auth(&cfg.token);
        }
        let res = req.json(payload).send().await.map_err(|e| e.to_string())?;
        let status = res.status();
        let text = res.text().await.map_err(|e| e.to_string())?;
        let data: Value = if text.is_empty() {
            Value::Null
        } else {
            serde_json::from_str(&text).unwrap_or(serde_json::json!({ "raw": text }))
        };
        if !status.is_success() {
            let msg = data
                .pointer("/error/message")
                .and_then(|v| v.as_str())
                .unwrap_or(status.as_str());
            return Err(msg.to_string());
        }
        Ok(data)
    }

    pub async fn upload_snapshot(
        &self,
        cfg: &AppConfig,
        guild_id: &str,
        payload: &Value,
    ) -> Result<Value, String> {
        let path = format!("/guilds/{guild_id}/snapshots");
        self.post_snapshot(cfg, &path, payload).await
    }

    /// 按快照内公会身份上传（无需预先选择 guild_id；可匿名）
    pub async fn upload_snapshot_open(
        &self,
        cfg: &AppConfig,
        payload: &Value,
    ) -> Result<Value, String> {
        self.post_snapshot(cfg, "/snapshots", payload).await
    }
}

fn urlencoding_lite(s: &str) -> String {
    let mut out = String::with_capacity(s.len() * 3);
    for b in s.as_bytes() {
        match *b {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'_' | b'.' | b'~' => {
                out.push(*b as char)
            }
            _ => out.push_str(&format!("%{b:02X}")),
        }
    }
    out
}
