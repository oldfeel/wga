import { useCallback, useEffect, useState } from "react";
import { useNavigate } from "react-router-dom";
import Button from "@mui/material/Button";
import Checkbox from "@mui/material/Checkbox";
import FormControlLabel from "@mui/material/FormControlLabel";
import Paper from "@mui/material/Paper";
import Stack from "@mui/material/Stack";
import TextField from "@mui/material/TextField";
import ToggleButton from "@mui/material/ToggleButton";
import ToggleButtonGroup from "@mui/material/ToggleButtonGroup";
import Typography from "@mui/material/Typography";
import { useConfig } from "../config";
import { pushLog } from "../log";
import { api } from "../tauri";
import type { LocalCharacter } from "../types";

type CharPrivacy = LocalCharacter & {
  serverId?: string;
};

function normName(s: string) {
  return s.trim().toLowerCase();
}

export default function SettingsPage() {
  const { config, refresh } = useConfig();
  const navigate = useNavigate();
  const [apiBase, setApiBase] = useState("");
  const [wowRoot, setWowRoot] = useState("");
  const [autoUpload, setAutoUpload] = useState(false);
  const [msg, setMsg] = useState("");
  const [chars, setChars] = useState<CharPrivacy[]>([]);
  const [charMsg, setCharMsg] = useState("");
  const [busyId, setBusyId] = useState<number | null>(null);

  useEffect(() => {
    if (!config) return;
    setApiBase(config.api_base_url);
    setWowRoot(config.wow_root);
    setAutoUpload(config.auto_upload);
  }, [config]);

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
          const serverChars = list.characters || [];
          const mine = serverChars.filter((c) => c.is_mine !== false);
          rows = await Promise.all(
            rows.map(async (loc) => {
              const hit = mine.find(
                (s) =>
                  normName(s.name) === normName(loc.name) &&
                  (!s.realm || !loc.realm || normName(s.realm) === normName(loc.realm))
              );
              if (!hit) return loc;
              try {
                const settings = await api.getCharacterSettings(guildId, hit.id);
                return {
                  ...loc,
                  serverId: hit.id,
                  visibility: settings.visibility || loc.visibility || "guild",
                  upload_enabled:
                    settings.upload_enabled !== false && loc.upload_enabled !== false,
                };
              } catch {
                return { ...loc, serverId: hit.id };
              }
            })
          );
        } catch (e) {
          pushLog("warn", "拉取云端角色设置失败: " + String(e));
        }
      }
      setChars(rows);
    } catch (e) {
      setChars([]);
      pushLog("warn", "本地角色列表: " + String(e));
    }
  }, [config?.guild_id, config?.guild_membership, config?.has_token]);

  useEffect(() => {
    void loadChars();
  }, [loadChars]);

  async function save() {
    await api.saveSettings(apiBase.trim(), autoUpload);
    await refresh();
    setMsg("已保存");
  }

  async function pick() {
    await api.pickWowRoot();
    await refresh();
  }

  async function saveChar(c: CharPrivacy) {
    const visibility = c.visibility === "private" ? "private" : "guild";
    const uploadEnabled =
      visibility === "private" ? false : c.upload_enabled !== false;
    const globalOn = autoUpload || !!config?.auto_upload;
    if (uploadEnabled && !globalOn) {
      window.alert("请先在上方「全局连接」中打开全局自动上传");
    }
    setBusyId(c.id);
    try {
      await api.setLocalCharacterPrivacy(c.id, visibility, uploadEnabled);
      if (c.serverId && config?.guild_id && config.guild_membership !== "pending_join") {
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
    <Paper sx={{ p: 2.5 }}>
      <Stack direction="row" sx={{ justifyContent: "space-between", alignItems: "center", mb: 1 }}>
        <Typography variant="h6">设置</Typography>
        <Button onClick={() => navigate("/")}>返回</Button>
      </Stack>

      <Typography variant="subtitle1" sx={{ mt: 1, mb: 0.5 }}>
        全局连接
      </Typography>
      <Typography variant="body2" color="text.secondary" sx={{ mb: 2 }}>
        配置 API 与无限服目录，供快照同步使用。
      </Typography>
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
          label="全局自动上传（监听 WGA.lua，稳定 30 秒后上传；仍需角色侧开启）"
        />
        <Button variant="contained" onClick={() => void save()} sx={{ alignSelf: "flex-start" }}>
          保存设置
        </Button>
        {msg ? (
          <Typography variant="body2" color="text.secondary">
            {msg}
          </Typography>
        ) : null}
      </Stack>

      <Typography variant="subtitle1" sx={{ mt: 3, mb: 0.5 }}>
        角色设置
      </Typography>
      <Typography variant="body2" color="text.secondary" sx={{ mb: 1.5 }}>
        公开：本会成员可见。隐私：仅自己可见并关闭自动上传。实际上传需「全局自动上传 +
        该角色自动上传」都开。
      </Typography>
      {chars.length === 0 ? (
        <Typography variant="body2" color="text.secondary">
          暂无本地角色（游戏内 /wga 后点刷新）
        </Typography>
      ) : (
        <Stack spacing={2}>
          {chars.map((c) => {
            const vis = c.visibility === "private" ? "private" : "guild";
            return (
              <Paper key={c.id} variant="outlined" sx={{ p: 1.5 }}>
                <Typography sx={{ fontWeight: 600, mb: 1 }}>
                  {c.name}
                  {c.realm ? ` · ${c.realm}` : ""}
                  {c.guild_name ? ` · ${c.guild_name}` : ""}
                  {c.id === config?.active_character_id ? " · 当前" : ""}
                </Typography>
                <Stack spacing={1}>
                  <ToggleButtonGroup
                    exclusive
                    size="small"
                    value={vis}
                    onChange={(_, v) => {
                      if (!v) return;
                      setChars((prev) =>
                        prev.map((x) =>
                          x.id === c.id
                            ? {
                                ...x,
                                visibility: v,
                                upload_enabled: v === "private" ? false : x.upload_enabled,
                              }
                            : x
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
                        checked={c.upload_enabled !== false}
                        disabled={vis === "private"}
                        onChange={(e) => {
                          const next = e.target.checked;
                          if (next && !(autoUpload || config?.auto_upload)) {
                            window.alert(
                              "请先在上方「全局连接」中打开全局自动上传"
                            );
                          }
                          setChars((prev) =>
                            prev.map((x) =>
                              x.id === c.id
                                ? { ...x, upload_enabled: next }
                                : x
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
                    sx={{ alignSelf: "flex-start" }}
                    onClick={() => void saveChar(c)}
                  >
                    {busyId === c.id ? "保存中…" : "保存角色设置"}
                  </Button>
                </Stack>
              </Paper>
            );
          })}
        </Stack>
      )}
      {charMsg ? (
        <Typography variant="body2" color="text.secondary" sx={{ mt: 1 }}>
          {charMsg}
        </Typography>
      ) : null}
    </Paper>
  );
}
