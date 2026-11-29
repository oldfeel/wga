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
