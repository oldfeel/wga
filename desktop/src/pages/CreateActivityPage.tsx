import { useCallback, useEffect, useState } from "react";
import { useNavigate } from "react-router-dom";
import Box from "@mui/material/Box";
import Button from "@mui/material/Button";
import Card from "@mui/material/Card";
import CardActionArea from "@mui/material/CardActionArea";
import Checkbox from "@mui/material/Checkbox";
import MenuItem from "@mui/material/MenuItem";
import Paper from "@mui/material/Paper";
import Stack from "@mui/material/Stack";
import TextField from "@mui/material/TextField";
import Typography from "@mui/material/Typography";
import { FOREVER_DUNGEONS, foreverDungeonNames } from "@wga/ui";
import { useConfig } from "../config";
import { pushLog } from "../log";
import { api } from "../tauri";
import type {
  ActivityCategory,
  ActivityScheduleMode,
  ActivitySlots,
  GuildCharacterRow,
  LocalCharacter,
} from "../types";

type HostOption = {
  key: string;
  cloudId?: string;
  name: string;
  realm: string;
  class?: string | null;
  spec?: string | null;
  level?: number | null;
};

function roleAtLeast(role: string | undefined, min: "officer" | "owner") {
  if (!role) return false;
  if (min === "owner") return role === "owner";
  return role === "owner" || role === "officer";
}

const DEFAULT_SLOTS: ActivitySlots = { tank: 2, healer: 4, dps: 14 };
const DUNGEON_SLOTS: ActivitySlots = { tank: 1, healer: 1, dps: 3 };
const CATEGORY_OPTIONS: { value: ActivityCategory; label: string }[] = [
  { value: "dungeon", label: "地下城" },
  { value: "quest", label: "任务" },
  { value: "battleground", label: "战场" },
  { value: "custom", label: "自定义" },
];

export default function CreateActivityPage() {
  const { config, refresh } = useConfig();
  const navigate = useNavigate();
  const guildId = config?.guild_id || "";

  const [msg, setMsg] = useState("");
  const [busy, setBusy] = useState(false);
  const [ready, setReady] = useState(false);
  const [allowed, setAllowed] = useState(false);

  const [actTitle, setActTitle] = useState("");
  const [actStarts, setActStarts] = useState("");
  const [actScheduleMode, setActScheduleMode] =
    useState<ActivityScheduleMode>("fill");
  const [actDesc, setActDesc] = useState("");
  const [actCategory, setActCategory] = useState<ActivityCategory>("dungeon");
  const [actInstances, setActInstances] = useState<string[]>([]);
  const [actHostKey, setActHostKey] = useState("");
  const [hostOptions, setHostOptions] = useState<HostOption[]>([]);
  const [actSlots, setActSlots] = useState<ActivitySlots>({ ...DUNGEON_SLOTS });

  const load = useCallback(async () => {
    if (!guildId) {
      setMsg("尚未关联公会");
      setAllowed(false);
      setReady(true);
      return;
    }
    setBusy(true);
    try {
      const g = await api.getGuild(guildId);
      if (g.name) {
        await api.selectGuild(g.id, g.name, g.membership || "member");
        await refresh();
      }
      if (g.membership !== "member" || !roleAtLeast(g.role, "officer")) {
        setMsg("需要公会官员或会长才能创建活动");
        setAllowed(false);
        setReady(true);
        return;
      }
      const [cloud, local] = await Promise.all([
        api
          .listCharacters(guildId)
          .catch(() => ({ characters: [] as GuildCharacterRow[] })),
        api
          .listLocalCharacters()
          .catch(() => ({ characters: [] as LocalCharacter[] })),
      ]);
      const mine = (cloud.characters || []).filter((c) => c.is_mine);
      const guildName = (g.name || "").trim().toLowerCase();
      const localMine = (local.characters || []).filter((c) => {
        const gn = (c.guild_name || "").trim().toLowerCase();
        return gn && guildName && gn === guildName;
      });
      const opts: HostOption[] = [];
      const seen = new Set<string>();
      for (const c of mine) {
        const k = `${(c.realm || "").toLowerCase()}|${c.name.toLowerCase()}`;
        seen.add(k);
        opts.push({
          key: c.id,
          cloudId: c.id,
          name: c.name,
          realm: c.realm || "",
          class: c.class,
          spec: c.spec,
        });
      }
      for (const c of localMine) {
        const k = `${c.realm.toLowerCase()}|${c.name.toLowerCase()}`;
        if (seen.has(k)) continue;
        seen.add(k);
        opts.push({
          key: `local:${c.id}`,
          name: c.name,
          realm: c.realm,
          class: c.class,
          spec: c.spec,
          level: c.level,
        });
      }
      setHostOptions(opts);
      setActHostKey(opts[0]?.key || "");
      setAllowed(true);
      setMsg("");
    } catch (e) {
      setMsg(String(e));
      setAllowed(false);
      pushLog("error", "加载创建活动页失败: " + String(e));
    } finally {
      setBusy(false);
      setReady(true);
    }
  }, [guildId, refresh]);

  useEffect(() => {
    void load();
  }, [load]);

  function setCategory(next: ActivityCategory) {
    setActCategory(next);
    if (next === "dungeon") {
      setActSlots((s) =>
        s.tank === DEFAULT_SLOTS.tank &&
        s.healer === DEFAULT_SLOTS.healer &&
        s.dps === DEFAULT_SLOTS.dps
          ? { ...DUNGEON_SLOTS }
          : s
      );
    } else {
      setActInstances([]);
    }
  }

  function toggleInstance(id: string) {
    setActInstances((prev) => {
      const has = prev.includes(id);
      const next = has ? prev.filter((x) => x !== id) : [...prev, id];
      if (!actTitle.trim()) {
        const names = foreverDungeonNames(next);
        if (names.length === 1) setActTitle(names[0]);
        else if (names.length > 1) setActTitle(names.join(" / "));
        else setActTitle("");
      }
      return next;
    });
  }

  async function submit() {
    if (!actTitle.trim()) {
      window.alert("请填写标题");
      return;
    }
    if (actScheduleMode === "scheduled" && !actStarts.trim()) {
      window.alert("预约活动请选择开始时间");
      return;
    }
    const host = hostOptions.find((o) => o.key === actHostKey);
    if (!host) {
      window.alert("请选择开组角色（本机该公会角色，或已同步到云端的角色）");
      return;
    }
    if (actCategory === "dungeon" && actInstances.length === 0) {
      window.alert("请至少选择一个地下城");
      return;
    }
    setBusy(true);
    try {
      let hostId = host.cloudId || "";
      if (!hostId) {
        const ensured = await api.ensureCharacter({
          guildId,
          name: host.name,
          realm: host.realm,
          class: host.class || undefined,
          spec: host.spec || undefined,
          level: host.level ?? undefined,
        });
        hostId = ensured.id;
      }
      const iso =
        actScheduleMode === "scheduled"
          ? new Date(actStarts).toISOString()
          : "";
      await api.createActivity(
        guildId,
        actTitle.trim(),
        actDesc.trim(),
        iso,
        {
          tank: Math.max(0, actSlots.tank | 0),
          healer: Math.max(0, actSlots.healer | 0),
          dps: Math.max(0, actSlots.dps | 0),
        },
        actCategory,
        actCategory === "dungeon" ? actInstances : [],
        hostId,
        actScheduleMode
      );
      navigate("/guild");
    } catch (e) {
      window.alert("创建失败: " + e);
      pushLog("error", "创建活动失败: " + String(e));
    } finally {
      setBusy(false);
    }
  }

  return (
    <Paper sx={{ p: 2.5 }}>
      <Stack
        direction="row"
        sx={{ justifyContent: "space-between", alignItems: "center", mb: 2 }}
      >
        <Typography variant="h6">创建活动</Typography>
        <Button size="small" onClick={() => navigate("/guild")}>
          返回公会
        </Button>
      </Stack>

      {!ready ? (
        <Typography color="text.secondary">加载中…</Typography>
      ) : !allowed ? (
        <Typography color="text.secondary">{msg || "无法创建活动"}</Typography>
      ) : (
        <Stack spacing={1.5} sx={{ maxWidth: 720 }}>
          <TextField
            size="small"
            label="活动标题"
            value={actTitle}
            onChange={(e) => setActTitle(e.target.value)}
          />
          <TextField
            size="small"
            select
            label="开组角色"
            value={actHostKey}
            onChange={(e) => setActHostKey(e.target.value)}
            helperText={
              hostOptions.length === 0
                ? "暂无本会角色：请在游戏同步该公会角色到本机"
                : undefined
            }
          >
            {hostOptions.length === 0 ? (
              <MenuItem value="" disabled>
                无可用角色
              </MenuItem>
            ) : (
              hostOptions.map((c) => (
                <MenuItem key={c.key} value={c.key}>
                  {c.name}
                  {c.class || c.spec
                    ? ` · ${[c.class, c.spec].filter(Boolean).join(" ")}`
                    : ""}
                  {!c.cloudId ? " · 本机" : ""}
                </MenuItem>
              ))
            )}
          </TextField>
          <TextField
            size="small"
            select
            label="分类"
            value={actCategory}
            onChange={(e) => setCategory(e.target.value as ActivityCategory)}
          >
            {CATEGORY_OPTIONS.map((o) => (
              <MenuItem key={o.value} value={o.value}>
                {o.label}
              </MenuItem>
            ))}
          </TextField>
          {actCategory === "dungeon" ? (
            <Box>
              <Stack
                direction="row"
                sx={{
                  justifyContent: "space-between",
                  alignItems: "center",
                  mb: 1,
                }}
              >
                <Typography variant="caption" color="text.secondary">
                  地下城（可多选）· 已选 {actInstances.length}
                </Typography>
                <Stack direction="row" spacing={0.5}>
                  <Button
                    size="small"
                    onClick={() =>
                      setActInstances(FOREVER_DUNGEONS.map((d) => d.id))
                    }
                  >
                    全选
                  </Button>
                  <Button size="small" onClick={() => setActInstances([])}>
                    清空
                  </Button>
                </Stack>
              </Stack>
              <Box
                sx={{
                  display: "flex",
                  flexWrap: "wrap",
                  gap: 1,
                  maxHeight: 320,
                  overflow: "auto",
                }}
              >
                {FOREVER_DUNGEONS.map((d) => {
                  const checked = actInstances.includes(d.id);
                  return (
                    <Card
                      key={d.id}
                      variant="outlined"
                      sx={{
                        width: 148,
                        position: "relative",
                        borderColor: checked ? "primary.main" : "divider",
                        bgcolor: checked
                          ? "action.selected"
                          : "background.paper",
                      }}
                    >
                      <Checkbox
                        size="small"
                        checked={checked}
                        onChange={() => toggleInstance(d.id)}
                        onClick={(e) => e.stopPropagation()}
                        sx={{
                          position: "absolute",
                          top: 2,
                          right: 2,
                          zIndex: 1,
                          p: 0.25,
                        }}
                      />
                      <CardActionArea
                        onClick={() => toggleInstance(d.id)}
                        sx={{ alignItems: "stretch", height: "100%" }}
                      >
                        <Box sx={{ p: 1.25, pr: 3.5, minHeight: 56 }}>
                          <Typography
                            variant="body2"
                            sx={{ fontWeight: 600, lineHeight: 1.25 }}
                          >
                            {d.name}
                          </Typography>
                          <Typography variant="caption" color="text.secondary">
                            {d.level}
                          </Typography>
                        </Box>
                      </CardActionArea>
                    </Card>
                  );
                })}
              </Box>
            </Box>
          ) : null}
          <TextField
            size="small"
            select
            label="开组时间"
            value={actScheduleMode}
            onChange={(e) =>
              setActScheduleMode(e.target.value as ActivityScheduleMode)
            }
          >
            <MenuItem value="fill">在线 · 组满开</MenuItem>
            <MenuItem value="scheduled">预约时间</MenuItem>
          </TextField>
          {actScheduleMode === "scheduled" ? (
            <TextField
              size="small"
              label="预约开始时间"
              type="datetime-local"
              value={actStarts}
              onChange={(e) => setActStarts(e.target.value)}
              slotProps={{ inputLabel: { shrink: true } }}
            />
          ) : (
            <Typography variant="caption" color="text.secondary">
              人齐即开，不设固定开始时间
            </Typography>
          )}
          <TextField
            size="small"
            label="说明"
            value={actDesc}
            onChange={(e) => setActDesc(e.target.value)}
            multiline
            minRows={3}
          />
          <Stack direction="row" spacing={1}>
            <TextField
              size="small"
              label="坦克"
              type="number"
              value={actSlots.tank}
              onChange={(e) =>
                setActSlots((s) => ({
                  ...s,
                  tank: Number(e.target.value) || 0,
                }))
              }
              sx={{ width: 100 }}
              slotProps={{ htmlInput: { min: 0 } }}
            />
            <TextField
              size="small"
              label="治疗"
              type="number"
              value={actSlots.healer}
              onChange={(e) =>
                setActSlots((s) => ({
                  ...s,
                  healer: Number(e.target.value) || 0,
                }))
              }
              sx={{ width: 100 }}
              slotProps={{ htmlInput: { min: 0 } }}
            />
            <TextField
              size="small"
              label="输出"
              type="number"
              value={actSlots.dps}
              onChange={(e) =>
                setActSlots((s) => ({
                  ...s,
                  dps: Number(e.target.value) || 0,
                }))
              }
              sx={{ width: 100 }}
              slotProps={{ htmlInput: { min: 0 } }}
            />
          </Stack>
          <Stack direction="row" spacing={1}>
            <Button
              variant="contained"
              disabled={busy}
              onClick={() => void submit()}
            >
              {busy ? "创建中…" : "创建"}
            </Button>
            <Button
              variant="outlined"
              disabled={busy}
              onClick={() => navigate("/guild")}
            >
              取消
            </Button>
          </Stack>
          {msg ? (
            <Typography variant="body2" color="error">
              {msg}
            </Typography>
          ) : null}
        </Stack>
      )}
    </Paper>
  );
}
