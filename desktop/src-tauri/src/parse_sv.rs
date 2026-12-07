use regex::Regex;
use sha2::{Digest, Sha256};
use std::fs;
use std::path::Path;
use std::sync::OnceLock;

fn last_json_re() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| {
        Regex::new(r#"(?:\["last_json"\]|last_json)\s*=\s*"((?:\\.|[^"\\])*)""#).expect("regex")
    })
}

fn chars_json_re() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| {
        Regex::new(r#"(?:\["chars_json"\]|chars_json)\s*=\s*"((?:\\.|[^"\\])*)""#).expect("regex")
    })
}

fn last_char_key_re() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| {
        Regex::new(r#"(?:\["last_char_key"\]|last_char_key)\s*=\s*"((?:\\.|[^"\\])*)""#)
            .expect("regex")
    })
}

fn json_field_re(field: &str) -> Regex {
    Regex::new(&format!(
        r#"(?:\["{field}"\]|{field})\s*=\s*"((?:\\.|[^"\\])*)""#
    ))
    .expect("regex")
}

fn unescape_lua_string(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    let mut chars = s.chars().peekable();
    while let Some(c) = chars.next() {
        if c == '\\' {
            match chars.next() {
                Some('"') => out.push('"'),
                Some('n') => out.push('\n'),
                Some('r') => out.push('\r'),
                Some('\\') => out.push('\\'),
                Some(other) => {
                    out.push('\\');
                    out.push(other);
                }
                None => out.push('\\'),
            }
        } else {
            out.push(c);
        }
    }
    out
}

pub fn extract_last_json(lua_text: &str) -> Option<String> {
    let caps = last_json_re().captures(lua_text)?;
    Some(unescape_lua_string(caps.get(1)?.as_str()))
}

pub fn extract_chars_json(lua_text: &str) -> Option<String> {
    let caps = chars_json_re().captures(lua_text)?;
    Some(unescape_lua_string(caps.get(1)?.as_str()))
}

pub fn extract_last_char_key(lua_text: &str) -> Option<String> {
    let caps = last_char_key_re().captures(lua_text)?;
    Some(unescape_lua_string(caps.get(1)?.as_str()))
}

pub fn extract_named_json(lua_text: &str, field: &str) -> Option<String> {
    let re = json_field_re(field);
    let caps = re.captures(lua_text)?;
    Some(unescape_lua_string(caps.get(1)?.as_str()))
}

fn escape_lua_string(s: &str) -> String {
    let mut out = String::with_capacity(s.len() + 8);
    for c in s.chars() {
        match c {
            '\\' => out.push_str("\\\\"),
            '"' => out.push_str("\\\""),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            other => out.push(other),
        }
    }
    out
}

/// 替换或追加 `WGADB` 内某个 JSON 字符串字段（仅改该字段，不整文件重写业务表）。
pub fn upsert_named_json_field(lua_text: &str, field: &str, json: &str) -> String {
    let escaped = escape_lua_string(json);
    let re = json_field_re(field);
    // NoExpand：JSON 里若出现 `$` 不能被 regex replace 当成背参
    let replacement = format!(r#"["{field}"] = "{escaped}""#);
    if re.is_match(lua_text) {
        return re
            .replace(lua_text, regex::NoExpand(replacement.as_str()))
            .into_owned();
    }
    // 插到文件末尾 return 前或文末
    if let Some(idx) = lua_text.rfind("WGADB") {
        let _ = idx;
    }
    let insert = format!("\nWGADB[\"{field}\"] = \"{escaped}\"\n");
    if let Some(pos) = lua_text.rfind('\n') {
        let mut out = String::with_capacity(lua_text.len() + insert.len());
        out.push_str(&lua_text[..=pos]);
        out.push_str(&insert);
        out.push_str(&lua_text[pos + 1..]);
        out
    } else {
        format!("{lua_text}{insert}")
    }
}

pub fn read_activity_outbox(path: &Path) -> Result<Vec<serde_json::Value>, String> {
    let text = fs::read_to_string(path).map_err(|e| e.to_string())?;
    let Some(raw) = extract_named_json(&text, "activity_outbox_json") else {
        return Ok(vec![]);
    };
    let v: serde_json::Value =
        serde_json::from_str(&raw).map_err(|e| format!("activity_outbox_json: {e}"))?;
    Ok(v.as_array().cloned().unwrap_or_default())
}

pub fn write_activity_bridge_fields(
    path: &Path,
    outbox: &serde_json::Value,
    cache: &serde_json::Value,
    meta: &serde_json::Value,
) -> Result<(), String> {
    let text = fs::read_to_string(path).map_err(|e| e.to_string())?;
    let outbox_s = serde_json::to_string(outbox).map_err(|e| e.to_string())?;
    let cache_s = serde_json::to_string(cache).map_err(|e| e.to_string())?;
    let meta_s = serde_json::to_string(meta).map_err(|e| e.to_string())?;
    let mut next = upsert_named_json_field(&text, "activity_outbox_json", &outbox_s);
    next = upsert_named_json_field(&next, "activity_cache_json", &cache_s);
    next = upsert_named_json_field(&next, "activity_meta_json", &meta_s);
    fs::write(path, next).map_err(|e| e.to_string())?;

    // 同步写入 WGA_Bridge.lua，避免主插件 Reload 冲掉 ack/cache
    if let Some(account_sv) = path.parent() {
        let bridge = account_sv.join("WGA_Bridge.lua");
        let bridge_body = format!(
            "WGABridgeDB = WGABridgeDB or {{}}\n\
WGABridgeDB[\"activity_outbox_json\"] = \"{}\"\n\
WGABridgeDB[\"activity_cache_json\"] = \"{}\"\n\
WGABridgeDB[\"activity_meta_json\"] = \"{}\"\n",
            escape_lua_string(&outbox_s),
            escape_lua_string(&cache_s),
            escape_lua_string(&meta_s),
        );
        let _ = fs::write(bridge, bridge_body);
    }
    Ok(())
}

#[derive(Debug)]
pub struct ParsedSnapshot {
    pub payload: serde_json::Value,
    pub hash: String,
    pub source: String,
}

#[derive(Debug)]
pub struct ParsedSvBundle {
    pub path: String,
    pub last: Option<ParsedSnapshot>,
    /// key -> payload
    pub chars: Vec<(String, ParsedSnapshot)>,
    pub last_char_key: Option<String>,
}

fn parse_payload_json(json_str: &str, source: &str) -> Result<ParsedSnapshot, String> {
    let payload: serde_json::Value =
        serde_json::from_str(json_str).map_err(|e| format!("invalid JSON: {e}"))?;
    let ver = payload
        .get("schema_version")
        .and_then(|v| v.as_i64())
        .unwrap_or(0);
    if ver != 1 {
        return Err("unsupported schema_version".into());
    }
    let mut hasher = Sha256::new();
    hasher.update(json_str.as_bytes());
    let hash = hex::encode(hasher.finalize());
    Ok(ParsedSnapshot {
        payload,
        hash,
        source: source.to_string(),
    })
}

pub fn read_sv_bundle(path: &Path) -> Result<ParsedSvBundle, String> {
    let text = fs::read_to_string(path).map_err(|e| e.to_string())?;
    let source = path.display().to_string();
    let last = extract_last_json(&text)
        .map(|j| parse_payload_json(&j, &source))
        .transpose()?;
    let last_char_key = extract_last_char_key(&text);
    let mut chars = Vec::new();
    if let Some(chars_raw) = extract_chars_json(&text) {
        let map: serde_json::Value =
            serde_json::from_str(&chars_raw).map_err(|e| format!("invalid chars_json: {e}"))?;
        if let Some(obj) = map.as_object() {
            for (key, val) in obj {
                if !val.is_object() {
                    continue;
                }
                let json_str = serde_json::to_string(val).map_err(|e| e.to_string())?;
                match parse_payload_json(&json_str, &source) {
                    Ok(p) => chars.push((key.clone(), p)),
                    Err(e) => eprintln!("[snap] skip char key={key}: {e}"),
                }
            }
        }
    }
    Ok(ParsedSvBundle {
        path: source,
        last,
        chars,
        last_char_key,
    })
}
