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
import ToggleButton from "@mui/material/ToggleButton";
import ToggleButtonGroup from "@mui/material/ToggleButtonGroup";
import Typography from "@mui/material/Typography";
import {
  FOREVER_BATTLEGROUNDS,
  FOREVER_DUNGEONS,
  FOREVER_ZONES,
  foreverBattlegroundNames,
  foreverDungeonNames,
  foreverZoneNames,
} from "@wga/ui";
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
  const [showAllMaps, setShowAllMaps] = useState(false);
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
      if (g.membership !== "member") {
        setMsg("需要已加入公会的成员才能创建活动");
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
      const localByKey = new Map<string, LocalCharacter>();
      for (const c of localMine) {
        localByKey.set(
          `${c.realm.toLowerCase()}|${c.name.toLowerCase()}`,
          c
        );
      }
      for (const c of mine) {
        const k = `${(c.realm || "").toLowerCase()}|${c.name.toLowerCase()}`;
        seen.add(k);
        const local = localByKey.get(k);
        opts.push({
          key: c.id,
          cloudId: c.id,
          name: c.name,
          realm: c.realm || "",
          class: c.class,
          spec: c.spec,
          level: c.level ?? local?.level ?? null,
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
    setActInstances([]);
    setShowAllMaps(false);
    if (next === "dungeon") {
      setActSlots((s) =>
        s.tank === DEFAULT_SLOTS.tank &&
        s.healer === DEFAULT_SLOTS.healer &&
        s.dps === DEFAULT_SLOTS.dps
          ? { ...DUNGEON_SLOTS }
          : s
      );
    }
  }

  function parseLevelBand(level: string): [number, number] | null {
    const m = level.replace(/[–—～~]/g, "-").match(/(\d+)\s*-\s*(\d+)/);
    if (!m) return null;
    return [Number(m[1]), Number(m[2])];
  }

  function zoneFitsLevel(levelBand: string, lv: number) {
    const band = parseLevelBand(levelBand);
    if (!band) return true;
    return lv >= band[0] && lv <= band[1];
  }

  const hostLevel = hostOptions.find((o) => o.key === actHostKey)?.level ?? null;

  type PickItem = { id: string; name: string; level: string; size?: string };
  const pickItems: PickItem[] = (() => {
    if (actCategory === "quest") {
      const zones =
        showAllMaps || hostLevel == null
          ? [...FOREVER_ZONES]
          : FOREVER_ZONES.filter((z) => zoneFitsLevel(z.level, hostLevel));
      return zones.map((z) => ({ id: z.id, name: z.name, level: z.level }));
    }
    if (actCategory === "battleground") {
      const bgs =
        showAllMaps || hostLevel == null
          ? [...FOREVER_BATTLEGROUNDS]
          : FOREVER_BATTLEGROUNDS.filter((b) =>
              zoneFitsLevel(b.level, hostLevel)
            );
      return bgs.map((b) => ({
        id: b.id,
        name: b.name,
        level: b.level,
        size: b.size,
      }));
    }
    if (actCategory === "dungeon") {
      const dungeons =
        showAllMaps || hostLevel == null
          ? [...FOREVER_DUNGEONS]
          : FOREVER_DUNGEONS.filter((d) => zoneFitsLevel(d.level, hostLevel));
      return dungeons.map((d) => ({
        id: d.id,
        name: d.name,
        level: d.level,
      }));
    }
    return [];
  })();

  function placeNames(ids: string[]) {
    if (actCategory === "quest") return foreverZoneNames(ids);
    if (actCategory === "battleground") return foreverBattlegroundNames(ids);
    return foreverDungeonNames(ids);
  }

  function toggleInstance(id: string) {
    setActInstances((prev) => {
      const has = prev.includes(id);
      const next = has ? prev.filter((x) => x !== id) : [...prev, id];
      if (!actTitle.trim()) {
        const names = placeNames(next);
        if (names.length === 1) setActTitle(names[0]);
        else if (names.length > 1) setActTitle(names.join(" / "));
        else setActTitle("");
      }
      return next;
    });
  }

  const pickSummary =
    actInstances.length === 0
      ? actCategory === "dungeon"
        ? "未选择副本"
        : actCategory === "quest"
          ? "不限地图"
          : actCategory === "battleground"
            ? "不限战场"
            : ""
      : `已选：${placeNames(actInstances).join("、")}`;

  const showAllLabel =
    actCategory === "dungeon"
      ? "显示全部地下城"
      : actCategory === "battleground"
        ? "显示全部战场"
        : "显示全部地图";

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
      window.alert("请选择主持角色（本机该公会角色，或已同步到云端的角色）");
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
        actCategory === "dungeon" ||
          actCategory === "quest" ||
          actCategory === "battleground"
          ? actInstances
          : [],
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
        sx={{
          justifyContent: "space-between",
          alignItems: "center",
          mb: 2,
          flexWrap: "wrap",
          gap: 1,
        }}
      >
        <Box>
          <Typography variant="h6">创建本会活动</Typography>
          {pickSummary ? (
            <Typography variant="body2" color="text.secondary">
              {pickSummary}
            </Typography>
          ) : null}
        </Box>
        <Button size="small" onClick={() => navigate("/guild")}>
          返回
        </Button>
      </Stack>

      {!ready ? (
        <Typography color="text.secondary">加载中…</Typography>
      ) : !allowed ? (
        <Typography color="text.secondary">{msg || "无法创建活动"}</Typography>
      ) : (
        <Stack spacing={1.5} sx={{ maxWidth: 720 }}>
          {/* 类别 */}
          <Box>
            <Typography variant="caption" color="text.secondary" sx={{ mb: 0.5, display: "block" }}>
              类别
            </Typography>
            <ToggleButtonGroup
              exclusive
              size="small"
              value={actCategory}
              onChange={(_, v: ActivityCategory | null) => {
                if (v) setCategory(v);
              }}
            >
              {CATEGORY_OPTIONS.map((o) => (
                <ToggleButton key={o.value} value={o.value}>
                  {o.label}
                </ToggleButton>
              ))}
            </ToggleButtonGroup>
          </Box>

          {/* 开组 */}
          <Box>
            <Typography variant="caption" color="text.secondary" sx={{ mb: 0.5, display: "block" }}>
              开组
            </Typography>
            <ToggleButtonGroup
              exclusive
              size="small"
              value={actScheduleMode}
              onChange={(_, v: ActivityScheduleMode | null) => {
                if (v) setActScheduleMode(v);
              }}
            >
              <ToggleButton value="fill">组满开</ToggleButton>
              <ToggleButton value="scheduled">预约时间</ToggleButton>
            </ToggleButtonGroup>
          </Box>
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
            <Typography
              variant="body2"
              color="text.secondary"
              sx={{ py: 0.25 }}
            >
              人齐即开，不设固定开始时间
            </Typography>
          )}

          {/* 挑选网格（自定义无地点选择） */}
          {actCategory === "dungeon" ||
          actCategory === "quest" ||
          actCategory === "battleground" ? (
            <Box>
              <Stack
                direction="row"
                sx={{
                  justifyContent: "space-between",
                  alignItems: "center",
                  mb: 1,
                  flexWrap: "wrap",
                  gap: 0.5,
                }}
              >
                <Typography variant="caption" color="text.secondary">
                  {actCategory === "quest"
                    ? hostLevel != null && !showAllMaps
                      ? `适合 ${hostLevel} 级地图 · 已选 ${actInstances.length}`
                      : `任务地图（可多选，可不选=不限）· 已选 ${actInstances.length}`
                    : actCategory === "battleground"
                      ? hostLevel != null && !showAllMaps
                        ? `适合 ${hostLevel} 级战场 · 已选 ${actInstances.length}`
                        : `战场（可多选，可不选=不限）· 已选 ${actInstances.length}`
                      : hostLevel != null && !showAllMaps
                        ? `适合 ${hostLevel} 级地下城 · 已选 ${actInstances.length}`
                        : `地下城（可多选）· 已选 ${actInstances.length}`}
                </Typography>
                <Stack
                  direction="row"
                  spacing={0.5}
                  sx={{ alignItems: "center" }}
                >
                  <Stack
                    direction="row"
                    spacing={0.5}
                    sx={{ alignItems: "center", mr: 1 }}
                  >
                    <Checkbox
                      size="small"
                      checked={showAllMaps}
                      onChange={(e) => setShowAllMaps(e.target.checked)}
                    />
                    <Typography variant="caption" color="text.secondary">
                      {showAllLabel}
                    </Typography>
                  </Stack>
                  <Button
                    size="small"
                    onClick={() =>
                      setActInstances(pickItems.map((d) => d.id))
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
                {pickItems.map((d) => {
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
                          <Typography
                            variant="caption"
                            color="text.secondary"
                          >
                            {d.size ? `${d.size} · ${d.level}` : d.level}
                          </Typography>
                        </Box>
                      </CardActionArea>
                    </Card>
                  );
                })}
              </Box>
            </Box>
          ) : null}

          {actCategory === "custom" ? (
            <Typography variant="body2" color="text.secondary">
              该类无需选择地点，可直接填写标题
            </Typography>
          ) : null}

          <TextField
            size="small"
            label="标题"
            value={actTitle}
            onChange={(e) => setActTitle(e.target.value)}
            sx={{ mt: 0.5 }}
          />
          <TextField
            size="small"
            label="说明"
            value={actDesc}
            onChange={(e) => setActDesc(e.target.value)}
            multiline
            minRows={3}
          />

          <Box>
            <Typography
              variant="caption"
              color="text.secondary"
              sx={{ mb: 0.5, display: "block" }}
            >
              名额
            </Typography>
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
                label="伤害"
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
          </Box>

          <TextField
            size="small"
            select
            label="主持角色"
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
              返回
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
