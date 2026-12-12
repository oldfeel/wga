import { useCallback, useEffect, useMemo, useState } from "react";
import { useNavigate } from "react-router-dom";
import Box from "@mui/material/Box";
import Button from "@mui/material/Button";
import Checkbox from "@mui/material/Checkbox";
import FormControlLabel from "@mui/material/FormControlLabel";
import MenuItem from "@mui/material/MenuItem";
import Stack from "@mui/material/Stack";
import TextField from "@mui/material/TextField";
import Typography from "@mui/material/Typography";
import { AdapterDayjs } from "@mui/x-date-pickers/AdapterDayjs";
import { DateTimePicker } from "@mui/x-date-pickers/DateTimePicker";
import { LocalizationProvider } from "@mui/x-date-pickers/LocalizationProvider";
import {
  FOREVER_BATTLEGROUNDS,
  FOREVER_DUNGEONS,
  FOREVER_RAIDS,
  FOREVER_ZONES,
  foreverBattlegroundNames,
  foreverDungeonNames,
  foreverZoneNames,
} from "@wga/ui";
import dayjs, { type Dayjs } from "dayjs";
import "dayjs/locale/zh-cn";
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

const SLOT_DEFAULT: ActivitySlots = { tank: 1, healer: 1, dps: 3 };
const CATEGORY_OPTIONS: { value: ActivityCategory; label: string }[] = [
  { value: "dungeon", label: "地下城" },
  { value: "raid", label: "团队副本" },
  { value: "quest", label: "任务" },
  { value: "battleground", label: "战场" },
  { value: "custom", label: "自定义" },
];

function defaultScheduleAt(): Dayjs {
  return dayjs().hour(20).minute(0).second(0).millisecond(0);
}

function kindLabel(cat: ActivityCategory) {
  if (cat === "dungeon") return "地下城";
  if (cat === "raid") return "团队副本";
  if (cat === "quest") return "地图";
  if (cat === "battleground") return "战场";
  return "";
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

function sortByLevelBand<T extends { level: string }>(rows: T[]) {
  return [...rows].sort((a, b) => {
    const ba = parseLevelBand(a.level);
    const bb = parseLevelBand(b.level);
    const a0 = ba?.[0] ?? 0;
    const b0 = bb?.[0] ?? 0;
    if (a0 !== b0) return a0 - b0;
    return a.level.localeCompare(b.level, "zh");
  });
}

export default function CreateActivityPage() {
  const { config, refresh } = useConfig();
  const navigate = useNavigate();
  const guildId = config?.guild_id || "";

  const [msg, setMsg] = useState("");
  const [busy, setBusy] = useState(false);
  const [ready, setReady] = useState(false);
  const [allowed, setAllowed] = useState(false);

  const [actTitle, setActTitle] = useState("");
  const [titleTouched, setTitleTouched] = useState(false);
  const [scheduleAt, setScheduleAt] = useState<Dayjs | null>(defaultScheduleAt);
  const [actScheduleMode, setActScheduleMode] =
    useState<ActivityScheduleMode>("fill");
  const [actDesc, setActDesc] = useState("");
  const [actCategory, setActCategory] = useState<ActivityCategory>("dungeon");
  const [actInstances, setActInstances] = useState<string[]>([]);
  const [showAllMaps, setShowAllMaps] = useState(false);
  const [actHostKey, setActHostKey] = useState("");
  const [hostOptions, setHostOptions] = useState<HostOption[]>([]);
  const [actSlots, setActSlots] = useState<ActivitySlots>({ ...SLOT_DEFAULT });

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
        const loc = localByKey.get(k);
        opts.push({
          key: c.id,
          cloudId: c.id,
          name: c.name,
          realm: c.realm || "",
          class: c.class,
          spec: c.spec,
          level: c.level ?? loc?.level ?? null,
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

  function placeNames(ids: string[], category = actCategory) {
    if (category === "quest") return foreverZoneNames(ids);
    if (category === "battleground") return foreverBattlegroundNames(ids);
    return foreverDungeonNames(ids);
  }

  function applyAutoTitle(ids: string[], category = actCategory) {
    if (titleTouched) return;
    const names = placeNames(ids, category);
    if (names.length === 1) setActTitle(names[0]);
    else if (names.length > 1) setActTitle(names.join(" / "));
    else setActTitle("");
  }

  function setCategory(next: ActivityCategory) {
    setActCategory(next);
    setActInstances([]);
    setShowAllMaps(false);
    setTitleTouched(false);
    setActTitle("");
  }

  const hostLevel =
    hostOptions.find((o) => o.key === actHostKey)?.level ?? null;

  type PickItem = { id: string; name: string; level: string; size?: string };
  const pickSourceCount = useMemo(() => {
    if (actCategory === "quest") return FOREVER_ZONES.length;
    if (actCategory === "battleground") return FOREVER_BATTLEGROUNDS.length;
    if (actCategory === "dungeon") return FOREVER_DUNGEONS.length;
    if (actCategory === "raid") return FOREVER_RAIDS.length;
    return 0;
  }, [actCategory]);

  const pickItems: PickItem[] = useMemo(() => {
    const filterLv = !showAllMaps && hostLevel != null;
    if (actCategory === "quest") {
      const zones = filterLv
        ? FOREVER_ZONES.filter((z) => zoneFitsLevel(z.level, hostLevel))
        : [...FOREVER_ZONES];
      return sortByLevelBand(zones).map((z) => ({
        id: z.id,
        name: z.name,
        level: z.level,
      }));
    }
    if (actCategory === "battleground") {
      const bgs = filterLv
        ? FOREVER_BATTLEGROUNDS.filter((b) =>
            zoneFitsLevel(b.level, hostLevel)
          )
        : [...FOREVER_BATTLEGROUNDS];
      return sortByLevelBand(bgs).map((b) => ({
        id: b.id,
        name: b.name,
        level: b.level,
        size: b.size,
      }));
    }
    if (actCategory === "dungeon" || actCategory === "raid") {
      const source =
        actCategory === "raid" ? FOREVER_RAIDS : FOREVER_DUNGEONS;
      const dungeons = filterLv
        ? source.filter((d) => zoneFitsLevel(d.level, hostLevel))
        : [...source];
      return sortByLevelBand(dungeons).map((d) => ({
        id: d.id,
        name: d.name,
        level: d.level,
      }));
    }
    return [];
  }, [actCategory, showAllMaps, hostLevel]);

  function toggleInstance(id: string) {
    setActInstances((prev) => {
      const next = prev.includes(id)
        ? prev.filter((x) => x !== id)
        : [...prev, id];
      applyAutoTitle(next);
      return next;
    });
  }

  function setInstances(next: string[]) {
    setActInstances(next);
    applyAutoTitle(next);
  }

  const pickSummary = (() => {
    if (actCategory === "custom") return "自定义";
    if (actInstances.length === 0) {
      if (actCategory === "dungeon" || actCategory === "raid") return "未选择副本";
      if (actCategory === "quest") return "不限地图";
      if (actCategory === "battleground") return "不限战场";
      return "";
    }
    const names = placeNames(actInstances);
    const shown = names.slice(0, 3);
    const more = names.length > 3 ? "等" : "";
    return `已选：${shown.join("、")}${more}`;
  })();

  const pickHead = (() => {
    const kind = kindLabel(actCategory);
    const n = actInstances.length;
    if (hostLevel != null && !showAllMaps) {
      return `适合 ${hostLevel} 级${kind} · 已选 ${n}`;
    }
    return `${kind}（全部）· 已选 ${n}`;
  })();

  const emptyFitTip =
    !showAllMaps &&
    hostLevel != null &&
    pickItems.length === 0 &&
    pickSourceCount > 0
      ? `适合 ${hostLevel} 级：暂无${kindLabel(actCategory)}，可勾选显示全部`
      : "";

  async function submit() {
    if (!actTitle.trim()) {
      window.alert("请填写标题");
      return;
    }
    if (actScheduleMode === "scheduled") {
      if (!scheduleAt || !scheduleAt.isValid()) {
        window.alert("预约活动请选择开始时间");
        return;
      }
    }
    const host = hostOptions.find((o) => o.key === actHostKey);
    if (!host) {
      window.alert("请选择主持角色（本机该公会角色，或已同步到云端的角色）");
      return;
    }
    if (
      (actCategory === "dungeon" || actCategory === "raid") &&
      actInstances.length === 0
    ) {
      window.alert(
        actCategory === "raid" ? "请至少选择一个团队副本" : "请至少选择一个地下城"
      );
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
        actScheduleMode === "scheduled" && scheduleAt?.isValid()
          ? scheduleAt.toDate().toISOString()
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
          actCategory === "raid" ||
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
    <div className="main panel panel-fill create-act">
      <div className="tool" style={{ marginBottom: 8 }}>
        <Typography sx={{ fontWeight: 700 }}>创建本会活动</Typography>
        {pickSummary ? (
          <Typography
            variant="body2"
            color="text.secondary"
            className="tool-grow"
            sx={{ textAlign: "right" }}
          >
            {pickSummary}
          </Typography>
        ) : (
          <span className="tool-grow" />
        )}
      </div>

      {!ready ? (
        <Typography color="text.secondary">加载中…</Typography>
      ) : !allowed ? (
        <Typography color="text.secondary">{msg || "无法创建活动"}</Typography>
      ) : (
        <>
          <div className="create-act-body">
            <Stack spacing={1.25} sx={{ maxWidth: 760 }}>
              <div className="create-field-row">
                <span className="create-label">类别</span>
                <div className="create-chip-group">
                  {CATEGORY_OPTIONS.map((o) => (
                    <button
                      key={o.value}
                      type="button"
                      className={
                        "create-chip" +
                        (actCategory === o.value ? " active" : "")
                      }
                      onClick={() => setCategory(o.value)}
                    >
                      {o.label}
                    </button>
                  ))}
                </div>
              </div>

              <div className="create-field-row schedule-row">
                <span className="create-label">开组</span>
                <div className="create-chip-group">
                  <button
                    type="button"
                    className={
                      "create-chip" +
                      (actScheduleMode === "fill" ? " active" : "")
                    }
                    onClick={() => setActScheduleMode("fill")}
                  >
                    组满开
                  </button>
                  <button
                    type="button"
                    className={
                      "create-chip" +
                      (actScheduleMode === "scheduled" ? " active" : "")
                    }
                    onClick={() => {
                      setActScheduleMode("scheduled");
                      setScheduleAt((v) =>
                        v && v.isValid() ? v : defaultScheduleAt()
                      );
                    }}
                  >
                    预约时间
                  </button>
                  <div
                    className={
                      "create-schedule-slot" +
                      (actScheduleMode === "scheduled" ? "" : " is-hidden")
                    }
                  >
                    <LocalizationProvider
                      dateAdapter={AdapterDayjs}
                      adapterLocale="zh-cn"
                    >
                      <DateTimePicker
                        ampm={false}
                        format="YYYY-MM-DD HH:mm"
                        value={scheduleAt}
                        onChange={(v) => setScheduleAt(v)}
                        disabled={actScheduleMode !== "scheduled"}
                        slotProps={{
                          textField: {
                            size: "small",
                            className: "create-schedule-picker",
                          },
                          openPickerButton: {
                            size: "small",
                            sx: { p: 0.25 },
                          },
                        }}
                      />
                    </LocalizationProvider>
                  </div>
                </div>
              </div>

              {actCategory === "dungeon" ||
              actCategory === "raid" ||
              actCategory === "quest" ||
              actCategory === "battleground" ? (
                <div className="create-pick-box">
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
                      {pickHead}
                    </Typography>
                    <Stack
                      direction="row"
                      spacing={0.5}
                      sx={{ alignItems: "center" }}
                    >
                      <FormControlLabel
                        sx={{ mr: 1, ml: 0 }}
                        control={
                          <Checkbox
                            size="small"
                            checked={showAllMaps}
                            onChange={(e) => setShowAllMaps(e.target.checked)}
                          />
                        }
                        label={
                          <Typography variant="caption" color="text.secondary">
                            显示全部{kindLabel(actCategory)}
                          </Typography>
                        }
                      />
                      <button
                        type="button"
                        className="create-chip"
                        onClick={() =>
                          setInstances(pickItems.map((d) => d.id))
                        }
                      >
                        全选
                      </button>
                      <button
                        type="button"
                        className="create-chip"
                        onClick={() => setInstances([])}
                      >
                        清空
                      </button>
                    </Stack>
                  </Stack>
                  {emptyFitTip ? (
                    <Typography
                      variant="body2"
                      color="text.secondary"
                      sx={{ mb: 1 }}
                    >
                      {emptyFitTip}
                    </Typography>
                  ) : null}
                  <Box
                    sx={{
                      display: "flex",
                      flexWrap: "wrap",
                      gap: 0.75,
                      maxHeight: 280,
                      overflow: "auto",
                    }}
                  >
                    {pickItems.map((d) => {
                      const checked = actInstances.includes(d.id);
                      return (
                        <button
                          key={d.id}
                          type="button"
                          className={
                            "create-pick" + (checked ? " active" : "")
                          }
                          onClick={() => toggleInstance(d.id)}
                        >
                          <span className="name">{d.name}</span>
                          <span className="meta">
                            {d.size ? `${d.size} · ${d.level}` : d.level}
                          </span>
                        </button>
                      );
                    })}
                  </Box>
                </div>
              ) : null}

              <div className="create-field-row">
                <span className="create-label">标题</span>
                <TextField
                  size="small"
                  fullWidth
                  value={actTitle}
                  onChange={(e) => {
                    setTitleTouched(true);
                    setActTitle(e.target.value);
                  }}
                  sx={{ "& .MuiOutlinedInput-root": { bgcolor: "#18222c" } }}
                />
              </div>
              <div className="create-field-row top">
                <span className="create-label">说明</span>
                <TextField
                  size="small"
                  fullWidth
                  multiline
                  minRows={3}
                  value={actDesc}
                  onChange={(e) => setActDesc(e.target.value)}
                  sx={{ "& .MuiOutlinedInput-root": { bgcolor: "#18222c" } }}
                />
              </div>

              <div className="create-field-row">
                <span className="create-label">名额</span>
                <Stack
                  direction="row"
                  spacing={1.5}
                  sx={{ alignItems: "center", flexWrap: "wrap" }}
                >
                  {(
                    [
                      ["tank", "坦克"],
                      ["healer", "治疗"],
                      ["dps", "伤害"],
                    ] as const
                  ).map(([key, label]) => (
                    <div key={key} className="create-stepper">
                      <span className="create-stepper-label">{label}</span>
                      <button
                        type="button"
                        className="create-stepper-btn"
                        aria-label={`${label}减一`}
                        onClick={() =>
                          setActSlots((s) => ({
                            ...s,
                            [key]: Math.max(0, (s[key] | 0) - 1),
                          }))
                        }
                      >
                        −
                      </button>
                      <input
                        className="create-stepper-value"
                        type="number"
                        min={0}
                        value={actSlots[key]}
                        onChange={(e) =>
                          setActSlots((s) => ({
                            ...s,
                            [key]: Math.max(0, Number(e.target.value) || 0),
                          }))
                        }
                      />
                      <button
                        type="button"
                        className="create-stepper-btn"
                        aria-label={`${label}加一`}
                        onClick={() =>
                          setActSlots((s) => ({
                            ...s,
                            [key]: Math.max(0, (s[key] | 0) + 1),
                          }))
                        }
                      >
                        +
                      </button>
                    </div>
                  ))}
                </Stack>
              </div>

              <div className="create-field-row">
                <span className="create-label">主持</span>
                <TextField
                  size="small"
                  select
                  fullWidth
                  value={actHostKey}
                  onChange={(e) => setActHostKey(e.target.value)}
                  helperText={
                    hostOptions.length === 0
                      ? "暂无本会角色：请在游戏同步该公会角色到本机"
                      : undefined
                  }
                  sx={{ "& .MuiOutlinedInput-root": { bgcolor: "#18222c" } }}
                >
                  {hostOptions.length === 0 ? (
                    <MenuItem value="" disabled>
                      无可用角色
                    </MenuItem>
                  ) : (
                    hostOptions.map((c) => (
                      <MenuItem key={c.key} value={c.key}>
                        {c.name}
                        {c.level != null ? ` · Lv${c.level}` : ""}
                        {c.class || c.spec
                          ? ` · ${[c.class, c.spec].filter(Boolean).join(" ")}`
                          : ""}
                        {!c.cloudId ? " · 本机" : ""}
                      </MenuItem>
                    ))
                  )}
                </TextField>
              </div>

              {msg ? (
                <Typography variant="body2" color="error">
                  {msg}
                </Typography>
              ) : null}
            </Stack>
          </div>

          <div className="create-act-foot">
            <Button
              variant="contained"
              disabled={busy}
              onClick={() => void submit()}
            >
              {busy ? "创建中…" : "创建活动"}
            </Button>
            <Button
              variant="outlined"
              disabled={busy}
              onClick={() => navigate("/guild")}
            >
              返回
            </Button>
          </div>
        </>
      )}
    </div>
  );
}
