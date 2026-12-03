import { useCallback, useEffect, useMemo, useState, type ReactNode } from "react";
import { useNavigate } from "react-router-dom";
import SettingsIcon from "@mui/icons-material/Settings";
import Button from "@mui/material/Button";
import Checkbox from "@mui/material/Checkbox";
import FormControl from "@mui/material/FormControl";
import FormControlLabel from "@mui/material/FormControlLabel";
import IconButton from "@mui/material/IconButton";
import MenuItem from "@mui/material/MenuItem";
import Popover from "@mui/material/Popover";
import Select from "@mui/material/Select";
import Stack from "@mui/material/Stack";
import ToggleButton from "@mui/material/ToggleButton";
import ToggleButtonGroup from "@mui/material/ToggleButtonGroup";
import Typography from "@mui/material/Typography";
import { foreverRulesetLabel } from "@wga/ui";
import { useConfig } from "../config";
import {
  buildCharacterGuildKey,
  isGuildRegionUnknown,
  syncGuildForCharacter,
} from "../guildSync";
import { pushLog } from "../log";
import { api, listen } from "../tauri";
import type { LocalCharacter } from "../types";

const GLOBAL_AUTO_TIP = "请先在「设置 → 全局连接」中打开自动上传";

type GroupMode = "auto" | "flat" | "realm" | "guild";

function resolveMode(mode: GroupMode, count: number): "flat" | "realm" | "guild" {
  if (mode === "auto") return count <= 6 ? "flat" : "realm";
  return mode;
}

function normName(s: string) {
  return s.trim().toLowerCase();
}

export default function CharacterSidebar() {
  const { config, refresh } = useConfig();
  const navigate = useNavigate();
  const [chars, setChars] = useState<LocalCharacter[]>([]);
  const [active, setActive] = useState<number | null>(null);
  const [mode, setMode] = useState<GroupMode>(
    (config?.character_list_group as GroupMode) || "auto"
  );
  const [settingsFor, setSettingsFor] = useState<LocalCharacter | null>(null);
  const [anchorEl, setAnchorEl] = useState<HTMLElement | null>(null);
  const [vis, setVis] = useState<"guild" | "private">("guild");
  const [uploadEnabled, setUploadEnabled] = useState(true);
  const [saving, setSaving] = useState(false);

  const reload = useCallback(async () => {
    try {
      const data = await api.listLocalCharacters();
      setChars(data.characters || []);
      setActive(data.active_character_id ?? null);
    } catch (e) {
      pushLog("warn", "角色列表: " + String(e));
    }
  }, []);

  useEffect(() => {
    void reload();
  }, [reload]);

  useEffect(() => {
    if (config?.character_list_group) {
      setMode(config.character_list_group as GroupMode);
    }
    if (config?.active_character_id != null) {
      setActive(config.active_character_id);
    }
  }, [config?.character_list_group, config?.active_character_id]);

  useEffect(() => {
    let dead = false;
    const offs: Array<() => void> = [];
    listen<{ active?: number }>("wga-characters-changed", () => {
      void reload();
      void refresh();
    }).then((off) => {
      if (dead) off();
      else offs.push(off);
    });
    return () => {
      dead = true;
      offs.forEach((o) => o());
    };
  }, [reload, refresh]);

  const effective = resolveMode(mode, chars.length);

  const flavors = useMemo(
    () => new Set(chars.map((c) => c.flavor || "forever")),
    [chars]
  );
  const multiFlavor = flavors.size > 1;

  async function onSelect(id: number) {
    try {
      await api.setActiveCharacter(id);
      setActive(id);
      const cfg = await refresh();
      const row = chars.find((c) => c.id === id) || null;
      const key = buildCharacterGuildKey(row, null);
      // 规则集 UNKNOWN 时不同步公会，避免串到错误公会
      if (key?.guild_name && cfg?.has_token && !isGuildRegionUnknown(key, cfg)) {
        try {
          const r = await syncGuildForCharacter({
            key,
            config: cfg,
            refreshConfig: refresh,
            allowEnsure: true,
          });
          if (r?.switched) {
            pushLog("info", `已切换公会「${r.name}」`);
          }
        } catch (e) {
          pushLog("warn", "切换角色时同步公会跳过: " + String(e));
        }
      }
      navigate(`/character/${id}`);
    } catch (e) {
      pushLog("error", "切换角色失败: " + String(e));
    }
  }

  async function onModeChange(next: GroupMode) {
    setMode(next);
    try {
      await api.setCharacterListGroup(next);
      await refresh();
    } catch (e) {
      pushLog("warn", String(e));
    }
  }

  function openSettings(e: React.MouseEvent<HTMLElement>, c: LocalCharacter) {
    e.stopPropagation();
    e.preventDefault();
    setSettingsFor(c);
    setVis(c.visibility === "private" ? "private" : "guild");
    setUploadEnabled(c.upload_enabled !== false && c.visibility !== "private");
    setAnchorEl(e.currentTarget);
  }

  function closeSettings() {
    setAnchorEl(null);
    setSettingsFor(null);
  }

  async function saveSettings() {
    if (!settingsFor) return;
    setSaving(true);
    try {
      const visibility = vis === "private" ? "private" : "guild";
      const allowUpload = visibility === "private" ? false : uploadEnabled;
      if (allowUpload && !config?.auto_upload) {
        window.alert(GLOBAL_AUTO_TIP);
      }
      await api.setLocalCharacterPrivacy(settingsFor.id, visibility, allowUpload);

      const guildId = config?.guild_id;
      if (
        guildId &&
        config?.has_token &&
        config.guild_membership !== "pending_join"
      ) {
        try {
          const list = await api.listCharacters(guildId);
          const hit = (list.characters || []).find(
            (s) =>
              s.is_mine !== false &&
              normName(s.name) === normName(settingsFor.name) &&
              (!s.realm ||
                !settingsFor.realm ||
                normName(s.realm) === normName(settingsFor.realm))
          );
          if (hit) {
            await api.patchCharacterSettings(guildId, hit.id, {
              visibility,
              hidden: visibility === "private",
              uploadEnabled: allowUpload,
            });
          }
        } catch (e) {
          pushLog("warn", "云端角色设置同步失败: " + String(e));
        }
      }
      pushLog(
        "info",
        `${settingsFor.name} → ${visibility === "private" ? "隐私" : "公开"}${
          allowUpload ? " · 角色自动上传开" : " · 角色自动上传关"
        }`
      );
      await reload();
      closeSettings();
    } catch (e) {
      pushLog("error", String(e));
    } finally {
      setSaving(false);
    }
  }

  const renderCharBtn = (c: LocalCharacter) => {
    const privateMark = c.visibility === "private";
    return (
      <button
        key={c.id}
        type="button"
        className={"char-side-item" + (c.id === active ? " active" : "")}
        onClick={() => void onSelect(c.id)}
      >
        <IconButton
          className="char-side-settings"
          size="small"
          aria-label={`${c.name} 设置`}
          title="公开 / 隐私"
          onClick={(e) => openSettings(e, c)}
        >
          <SettingsIcon sx={{ fontSize: 14 }} />
        </IconButton>
        <span className="char-side-name">
          {c.name}
          {privateMark ? (
            <span className="char-side-privacy">隐私</span>
          ) : null}
        </span>
        <span className="char-side-meta">
          {c.realm}
          {c.item_level != null ? ` · ilvl ${c.item_level}` : ""}
        </span>
        {c.guild_name ? (
          <span className="char-side-guild">{c.guild_name}</span>
        ) : null}
      </button>
    );
  };

  let body: ReactNode;
  if (!chars.length) {
    body = (
      <Typography variant="body2" color="text.secondary" sx={{ px: 0.5 }}>
        尚无本地角色。游戏内各号 /wga 后点刷新。
      </Typography>
    );
  } else if (effective === "flat") {
    body = <div className="char-side-list">{chars.map(renderCharBtn)}</div>;
  } else if (effective === "realm") {
    type Node = { label: string; children?: Record<string, Node>; chars?: LocalCharacter[] };
    const root: Record<string, Node> = {};
    for (const c of chars) {
      const flavor = c.flavor || "forever";
      const region = foreverRulesetLabel(c.region_key);
      const realm = c.realm || "?";
      let cursor = root;
      if (multiFlavor) {
        cursor[flavor] = cursor[flavor] || { label: flavor, children: {} };
        cursor = cursor[flavor].children!;
      }
      cursor[region] = cursor[region] || { label: region, children: {} };
      const reg = cursor[region];
      reg.children = reg.children || {};
      reg.children[realm] = reg.children[realm] || { label: realm, chars: [] };
      reg.children[realm].chars!.push(c);
    }
    const renderTree = (nodes: Record<string, Node>, depth: number): ReactNode =>
      Object.values(nodes).map((n) => (
        <div key={`${depth}-${n.label}`} className="char-side-group" style={{ marginLeft: depth ? 8 : 0 }}>
          <div className="char-side-group-label">{n.label}</div>
          {n.children ? renderTree(n.children, depth + 1) : null}
          {n.chars ? <div className="char-side-list">{n.chars.map(renderCharBtn)}</div> : null}
        </div>
      ));
    body = <div>{renderTree(root, 0)}</div>;
  } else {
    const groups = new Map<string, { title: string; sub: string; chars: LocalCharacter[] }>();
    for (const c of chars) {
      const gname = c.guild_name || "无公会";
      const key = `${c.flavor}|${c.region_key}|${c.realm}|${gname}`;
      if (!groups.has(key)) {
        groups.set(key, {
          title: gname,
          sub: `${foreverRulesetLabel(c.region_key)} · ${c.realm}`,
          chars: [],
        });
      }
      groups.get(key)!.chars.push(c);
    }
    body = (
      <div>
        {[...groups.values()].map((g) => (
          <div key={g.title + g.sub} className="char-side-group">
            <div className="char-side-group-label">{g.title}</div>
            <div className="char-side-group-sub">{g.sub}</div>
            <div className="char-side-list">{g.chars.map(renderCharBtn)}</div>
          </div>
        ))}
      </div>
    );
  }

  return (
    <aside className="char-sidebar">
      <div className="char-side-head">
        <Typography variant="subtitle2" sx={{ fontWeight: 700 }}>
          角色
        </Typography>
        <FormControl size="small" fullWidth sx={{ mt: 1 }}>
          <Select
            value={mode}
            onChange={(e) => void onModeChange(e.target.value as GroupMode)}
            displayEmpty
          >
            <MenuItem value="auto">自动</MenuItem>
            <MenuItem value="flat">平铺</MenuItem>
            <MenuItem value="realm">按区服</MenuItem>
            <MenuItem value="guild">按公会</MenuItem>
          </Select>
        </FormControl>
      </div>
      <div className="char-side-body">{body}</div>

      <Popover
        open={Boolean(anchorEl) && Boolean(settingsFor)}
        anchorEl={anchorEl}
        onClose={closeSettings}
        anchorOrigin={{ vertical: "bottom", horizontal: "right" }}
        transformOrigin={{ vertical: "top", horizontal: "right" }}
      >
        <Stack spacing={1.25} sx={{ p: 1.5, minWidth: 240 }}>
          <Typography variant="subtitle2" sx={{ fontWeight: 700 }}>
            {settingsFor?.name} · 角色设置
          </Typography>
          <ToggleButtonGroup
            exclusive
            size="small"
            fullWidth
            value={vis}
            onChange={(_, v) => {
              if (!v) return;
              setVis(v);
              if (v === "private") setUploadEnabled(false);
            }}
          >
            <ToggleButton value="guild">公开</ToggleButton>
            <ToggleButton value="private">隐私</ToggleButton>
          </ToggleButtonGroup>
          <FormControlLabel
            control={
              <Checkbox
                size="small"
                checked={uploadEnabled}
                disabled={vis === "private"}
                onChange={(e) => {
                  const next = e.target.checked;
                  if (next && !config?.auto_upload) {
                    window.alert(GLOBAL_AUTO_TIP);
                  }
                  setUploadEnabled(next);
                }}
              />
            }
            label="该角色自动上传"
          />
          <Typography variant="caption" color="text.secondary">
            公开：本会可见。隐私：仅自己且关闭自动上传。实际上传需「全局自动上传 +
            该角色自动上传」都开。
            {!config?.auto_upload
              ? " 当前全局未开，请到设置 → 全局连接开启。"
              : ""}
          </Typography>
          <Stack direction="row" spacing={1} sx={{ justifyContent: "flex-end" }}>
            <Button size="small" onClick={closeSettings} disabled={saving}>
              取消
            </Button>
            <Button
              size="small"
              variant="contained"
              disabled={saving}
              onClick={() => void saveSettings()}
            >
              {saving ? "保存中…" : "保存"}
            </Button>
          </Stack>
        </Stack>
      </Popover>
    </aside>
  );
}
