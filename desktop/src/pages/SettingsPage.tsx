import { useCallback, useEffect, useState } from "react";
import { disable as disableAutostart, enable as enableAutostart, isEnabled as isAutostartEnabled } from "@tauri-apps/plugin-autostart";
import Button from "@mui/material/Button";
import Checkbox from "@mui/material/Checkbox";
import FormControlLabel from "@mui/material/FormControlLabel";
import Stack from "@mui/material/Stack";
import TextField from "@mui/material/TextField";
import ToggleButton from "@mui/material/ToggleButton";
import ToggleButtonGroup from "@mui/material/ToggleButtonGroup";
import Typography from "@mui/material/Typography";
import { useConfig } from "../config";
import { pushLog } from "../log";
import { api } from "../tauri";
import type { LocalCharacter } from "../types";

type CharPrivacy = LocalCharacter & { serverId?: string };

function normName(s: string) {
  return s.trim().toLowerCase();
}

export default function SettingsPage() {
  const { config, refresh } = useConfig();
  const [apiBase, setApiBase] = useState("");
  const [wowRoot, setWowRoot] = useState("");
  const [autoUpload, setAutoUpload] = useState(false);
  const [msg, setMsg] = useState("");
  const [chars, setChars] = useState<CharPrivacy[]>([]);
  const [charMsg, setCharMsg] = useState("");
  const [busyId, setBusyId] = useState<number | null>(null);
  const [autostart, setAutostart] = useState(false);
  const [autostartBusy, setAutostartBusy] = useState(false);
  const [autostartMsg, setAutostartMsg] = useState("");

  useEffect(() => {
    if (!config) return;
    setApiBase(config.api_base_url);
    setWowRoot(config.wow_root);
    setAutoUpload(config.auto_upload);
  }, [config]);

  useEffect(() => {
    let dead = false;
    void (async () => {
      try {
        const on = await isAutostartEnabled();
        if (!dead) setAutostart(on);
      } catch (e) {
        if (!dead) {
          setAutostartMsg("无法读取开机启动状态（需桌面端）");
          pushLog("warn", "开机启动: " + String(e));
        }
      }
    })();
    return () => {
      dead = true;
    };
  }, []);

  async function toggleAutostart(next: boolean) {
    setAutostartBusy(true);
    setAutostartMsg("");
    try {
      if (next) await enableAutostart();
      else await disableAutostart();
      const on = await isAutostartEnabled();
      setAutostart(on);
      setAutostartMsg(on ? "已开启开机启动" : "已关闭开机启动");
    } catch (e) {
      setAutostartMsg(String(e));
      pushLog("error", "开机启动设置失败: " + String(e));
    } finally {
      setAutostartBusy(false);
    }
  }

  const loadChars = useCallback(async () => {
    try {
      const local = await api.listLocalCharacters();
      let rows: CharPrivacy[] = (local.characters || []).map((c) => ({
        ...c,
        visibility: c.visibility || "guild",
        upload_enabled: c.upload_enabled !== false,
      }));
      const guildId = config?.guild_id;
      if (guildId && config?.guild_membership !== "pending_join" && config?.has_token) {
        try {
          const list = await api.listCharacters(guildId);
          const mine = (list.characters || []).filter((c) => c.is_mine !== false);
          rows = await Promise.all(
            rows.map(async (loc) => {
              const hit = mine.find(
                (s) =>
                  normName(s.name) === normName(loc.name) &&
                  (!s.realm ||
                    !loc.realm ||
                    normName(s.realm) === normName(loc.realm))
              );
              if (!hit) return loc;
              try {
                const settings = await api.getCharacterSettings(guildId, hit.id);
                return {
                  ...loc,
                  serverId: hit.id,
                  visibility: settings.visibility || loc.visibility || "guild",
                  upload_enabled:
                    settings.upload_enabled !== false &&
                    loc.upload_enabled !== false,
                };
              } catch {
                return { ...loc, serverId: hit.id };
              }
            })
          );
        } catch (e) {
          pushLog("warn", "读取云端角色设置: " + String(e));
        }
      }
      setChars(rows);
    } catch (e) {
      setCharMsg(String(e));
    }
  }, [config?.guild_id, config?.guild_membership, config?.has_token]);

  useEffect(() => {
    void loadChars();
  }, [loadChars]);

  async function saveGlobal() {
    try {
      await api.saveSettings(apiBase.trim() || null, autoUpload);
      await refresh();
      setMsg("已保存全局设置");
    } catch (e) {
      setMsg(String(e));
    }
  }

  async function pick() {
    try {
      await api.pickWowRoot();
      await refresh();
    } catch (e) {
      setMsg(String(e));
    }
  }

  async function saveChar(c: CharPrivacy) {
    const visibility = c.visibility === "private" ? "private" : "guild";
    const uploadEnabled = visibility === "private" ? false : c.upload_enabled !== false;
    setBusyId(c.id);
    try {
      await api.setLocalCharacterPrivacy(c.id, visibility, uploadEnabled);
      if (c.serverId && config?.guild_id) {
        await api.patchCharacterSettings(config.guild_id, c.serverId, {
          visibility,
          hidden: visibility === "private",
          uploadEnabled,
        });
      }
      setCharMsg(
        `已保存 ${c.name}：${visibility === "private" ? "隐私" : "公开"}${
          uploadEnabled ? "" : " · 禁止上传"
        }`
      );
      await loadChars();
    } catch (e) {
      setCharMsg(String(e));
    } finally {
      setBusyId(null);
    }
  }

  return (
    <div className="main panel" style={{ maxWidth: 720 }}>
      <Typography variant="h6">设置</Typography>

      <Typography variant="subtitle1" sx={{ mt: 1, fontWeight: 700 }}>
        全局连接
      </Typography>
      <p className="hint">配置 API 与无限服目录，供快照同步使用。</p>
      <Stack spacing={1.5}>
        <TextField
          label="API 地址"
          value={apiBase}
          onChange={(e) => setApiBase(e.target.value)}
          size="small"
          fullWidth
        />
        <Stack direction="row" spacing={1}>
          <TextField
            label="无限服目录"
            value={wowRoot}
            size="small"
            fullWidth
            slotProps={{ input: { readOnly: true } }}
          />
          <Button variant="contained" onClick={() => void pick()} sx={{ flexShrink: 0 }}>
            浏览
          </Button>
        </Stack>
        <FormControlLabel
          control={
            <Checkbox
              checked={autoUpload}
              onChange={(e) => setAutoUpload(e.target.checked)}
            />
          }
          label="全局自动上传"
        />
        <FormControlLabel
          control={
            <Checkbox
              checked={autostart}
              disabled={autostartBusy}
              onChange={(e) => void toggleAutostart(e.target.checked)}
            />
          }
          label="开机自动启动"
        />
        {autostartMsg ? (
          <Typography variant="body2" color="text.secondary">
            {autostartMsg}
          </Typography>
        ) : null}
        <Button variant="contained" onClick={() => void saveGlobal()} sx={{ alignSelf: "flex-start" }}>
          保存全局设置
        </Button>
        {msg ? <Typography variant="body2">{msg}</Typography> : null}
      </Stack>

      <Typography variant="subtitle1" sx={{ mt: 3, fontWeight: 700 }}>
        本机角色公开 / 隐私
      </Typography>
      <p className="hint">
        公开：本会成员可见。隐私：仅自己可见并关闭自动上传。
      </p>
      <Stack spacing={1.5}>
        {chars.map((c) => {
          const vis = c.visibility === "private" ? "private" : "guild";
          return (
            <div key={c.id} className="panel">
              <Typography sx={{ fontWeight: 700 }}>
                {c.name}
                {c.realm ? `-${c.realm}` : ""}
              </Typography>
              <ToggleButtonGroup
                exclusive
                size="small"
                value={vis}
                sx={{ my: 1 }}
                onChange={(_, v) => {
                  if (!v) return;
                  setChars((rows) =>
                    rows.map((r) =>
                      r.id === c.id
                        ? {
                            ...r,
                            visibility: v,
                            upload_enabled: v === "private" ? false : r.upload_enabled,
                          }
                        : r
                    )
                  );
                }}
              >
                <ToggleButton value="guild">公开</ToggleButton>
                <ToggleButton value="private">隐私</ToggleButton>
              </ToggleButtonGroup>
              <FormControlLabel
                control={
                  <Checkbox
                    checked={vis !== "private" && c.upload_enabled !== false}
                    disabled={vis === "private"}
                    onChange={(e) => {
                      const on = e.target.checked;
                      setChars((rows) =>
                        rows.map((r) =>
                          r.id === c.id ? { ...r, upload_enabled: on } : r
                        )
                      );
                    }}
                  />
                }
                label="该角色自动上传"
              />
              <Button
                size="small"
                variant="contained"
                disabled={busyId === c.id}
                onClick={() => void saveChar(c)}
              >
                {busyId === c.id ? "保存中…" : "保存角色设置"}
              </Button>
            </div>
          );
        })}
      </Stack>
      {charMsg ? <p className="muted">{charMsg}</p> : null}
    </div>
  );
}
