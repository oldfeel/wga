import { useCallback, useEffect, useMemo, useState } from "react";
import { useLocation, useNavigate } from "react-router-dom";
import Box from "@mui/material/Box";
import Button from "@mui/material/Button";
import Collapse from "@mui/material/Collapse";
import FormControl from "@mui/material/FormControl";
import InputLabel from "@mui/material/InputLabel";
import MenuItem from "@mui/material/MenuItem";
import Select from "@mui/material/Select";
import Stack from "@mui/material/Stack";
import TextField from "@mui/material/TextField";
import ToggleButton from "@mui/material/ToggleButton";
import ToggleButtonGroup from "@mui/material/ToggleButtonGroup";
import Typography from "@mui/material/Typography";
import {
  foreverBattlegroundNames,
  foreverDungeonNames,
  foreverZoneNames,
} from "@wga/ui";
import ClassIcon from "../components/ClassIcon";
import RoleIcon from "../components/RoleIcon";
import { useConfig } from "../config";
import {
  buildCharacterGuildKey,
  findMyGuild,
  isGuildRegionUnknown,
  syncGuildForCharacter,
} from "../guildSync";
import { pushLog } from "../log";
import { api, listen } from "../tauri";
import type {
  ActivityDetail,
  ActivitySignup,
  ActivitySlots,
  GuildActivity,
  GuildDetail,
  LocalCharacter,
} from "../types";

type SignupRole = "tank" | "healer" | "dps";
type CategoryFilter =
  | "all"
  | "dungeon"
  | "raid"
  | "quest"
  | "battleground"
  | "custom";
type SortMode = "members_desc" | "members_asc" | "newest";

type AdvFilter = {
  sort: SortMode;
  needTank: boolean;
  needHealer: boolean;
  needDps: boolean;
  hasTank: boolean;
  hasHealer: boolean;
  excludeClasses: Record<string, boolean>;
};

const CATEGORY_OPTS: { id: CategoryFilter; label: string }[] = [
  { id: "all", label: "全部类型" },
  { id: "dungeon", label: "地下城" },
  { id: "raid", label: "团队副本" },
  { id: "quest", label: "任务" },
  { id: "battleground", label: "战场" },
  { id: "custom", label: "自定义" },
];

const FILTER_CLASSES = [
  { file: "WARRIOR", label: "战" },
  { file: "PALADIN", label: "骑" },
  { file: "HUNTER", label: "猎" },
  { file: "ROGUE", label: "贼" },
  { file: "PRIEST", label: "牧" },
  { file: "SHAMAN", label: "萨" },
  { file: "MAGE", label: "法" },
  { file: "WARLOCK", label: "术" },
  { file: "DRUID", label: "德" },
];

const CLASS_CN: Record<string, string> = {
  战士: "WARRIOR",
  圣骑士: "PALADIN",
  猎人: "HUNTER",
  潜行者: "ROGUE",
  盗贼: "ROGUE",
  牧师: "PRIEST",
  死亡骑士: "DEATHKNIGHT",
  萨满祭司: "SHAMAN",
  萨满: "SHAMAN",
  法师: "MAGE",
  术士: "WARLOCK",
  德鲁伊: "DRUID",
};

function classFileOf(name?: string | null) {
  if (!name) return "";
  if (CLASS_CN[name]) return CLASS_CN[name];
  const u = name.toUpperCase();
  if (FILTER_CLASSES.some((c) => c.file === u)) return u;
  return "";
}

function rosterStats(row: GuildActivity) {
  let tank = 0;
  let healer = 0;
  let dps = 0;
  const classes: Record<string, boolean> = {};
  const members = listSignedMembers(row);
  for (const m of members) {
    if (m.role === "tank") tank += 1;
    else if (m.role === "healer") healer += 1;
    else dps += 1;
    const cf = classFileOf(m.className);
    if (cf) classes[cf] = true;
  }
  return { tank, healer, dps, total: members.length, classes };
}

function activityPlaceNames(
  category: string | undefined,
  ids: string[] | undefined
) {
  if (!ids?.length) return [] as string[];
  if (category === "quest") return foreverZoneNames(ids);
  if (category === "battleground") return foreverBattlegroundNames(ids);
  return foreverDungeonNames(ids);
}

function activityStatusLabel(status?: string) {
  switch (status) {
    case "draft":
      return "草稿";
    case "open":
      return "报名中";
    case "locked":
      return "已锁定";
    case "done":
      return "已结束";
    case "cancelled":
      return "已取消";
    default:
      return status || "?";
  }
}

function activityCategoryLabel(category?: string) {
  switch (category) {
    case "dungeon":
      return "地下城";
    case "raid":
      return "团队副本";
    case "quest":
      return "任务";
    case "battleground":
      return "战场";
    case "custom":
      return "自定义";
    default:
      return category || "自定义";
  }
}

function placeFieldLabel(category?: string) {
  if (category === "quest") return "地图";
  if (category === "battleground") return "战场";
  return "副本";
}

function placeValue(
  category: string | undefined,
  instances: string[] | undefined
) {
  const names = activityPlaceNames(category, instances);
  if (names.length) return names.join("、");
  if (category === "quest") return "不限地图";
  if (category === "battleground") return "不限战场";
  return "—";
}

/** 列表副行时间：短词「组满开」 */
function listTimeLabel(mode?: string, startsAt?: string) {
  if (mode === "fill" || !startsAt) return "组满开";
  return new Date(startsAt).toLocaleString();
}

/** 详情时间：组满即开 */
function detailTimeLabel(mode?: string, startsAt?: string) {
  if (mode === "fill" || !startsAt) return "组满即开";
  return new Date(startsAt).toLocaleString();
}

function roleLabel(role?: string | null) {
  switch (role) {
    case "tank":
      return "坦克";
    case "healer":
      return "治疗";
    case "dps":
      return "伤害";
    case "host":
      return "主持";
    default:
      return "";
  }
}

function signupStatusLabel(status?: string) {
  switch (status) {
    case "signed":
      return "已报名";
    case "backup":
      return "替补";
    case "declined":
      return "不参加";
    case "checked_in":
      return "已确认";
    default:
      return status || "";
  }
}

function roleBadgeColor(role?: string | null) {
  switch (role) {
    case "tank":
      return "#4a90d9";
    case "healer":
      return "#3d9b6e";
    case "dps":
      return "#c45c5c";
    default:
      return "transparent";
  }
}

function charDisplayName(s: ActivitySignup) {
  return (
    s.character_name || s.display_name || s.username || s.user_id.slice(0, 8)
  );
}

type ListMember = {
  key: string;
  name: string;
  className?: string | null;
  role: SignupRole;
  isHost: boolean;
};

function normalizeListRole(role?: string | null): SignupRole {
  const r = (role || "").toLowerCase();
  if (r === "tank" || r === "healer" || r === "dps") return r;
  return "dps";
}

const MAX_LIST_MEMBER_ICONS = 8;

/** 列表用：已报名通过成员（含主持），对齐插件职业+职责展示 */
function listSignedMembers(row: GuildActivity): ListMember[] {
  const out: ListMember[] = [];
  const seen = new Map<string, ListMember>();

  const push = (
    name: string | null | undefined,
    className: string | null | undefined,
    role: string | null | undefined,
    isHost: boolean,
    idHint?: string | null
  ) => {
    const nm = (name || "").trim();
    if (!nm) return;
    const key = (idHint || nm).toLowerCase();
    const roleId = normalizeListRole(role);
    const prev = seen.get(key);
    if (prev) {
      if (isHost) prev.isHost = true;
      if (role && role.toLowerCase() !== "host") prev.role = roleId;
      if (!prev.className && className) prev.className = className;
      return;
    }
    const item: ListMember = {
      key,
      name: nm,
      className,
      role: roleId,
      isHost,
    };
    seen.set(key, item);
    out.push(item);
  };

  const host = row.host_character;
  const hostId = row.host_character_id;
  if (host?.name) {
    let hostRole: string | null | undefined;
    for (const s of row.signups || []) {
      if (
        (hostId && s.character_id === hostId) ||
        (s.character_name || "").trim().toLowerCase() ===
          host.name.trim().toLowerCase()
      ) {
        hostRole = s.role;
        break;
      }
    }
    push(host.name, host.class, hostRole || "dps", true, hostId);
  }

  for (const s of row.signups || []) {
    if (s.status === "backup" || s.status === "declined") continue;
    const nm = charDisplayName(s);
    const isHost =
      (!!hostId && !!s.character_id && s.character_id === hostId) ||
      (!!host?.name &&
        nm.trim().toLowerCase() === host.name.trim().toLowerCase());
    push(nm, s.character_class, s.role, isHost, s.character_id || s.id);
  }

  out.sort((a, b) => Number(b.isHost) - Number(a.isHost));
  return out;
}

function charSubLine(
  s: ActivitySignup,
  hostCharacterId?: string | null
): string {
  const parts: string[] = [];
  if (s.character_class) parts.push(s.character_class);
  if (s.character_spec) parts.push(s.character_spec);
  if (s.status === "backup") parts.push("替补");
  else if (s.status === "declined") parts.push("不参加");
  else {
    const rl = roleLabel(s.role);
    if (rl) parts.push(rl);
  }
  const isHost =
    !!hostCharacterId &&
    !!s.character_id &&
    s.character_id === hostCharacterId;
  if (isHost) parts.push("主持");
  if (s.checked_in_at || s.status === "checked_in") parts.push("已确认");
  if (s.note) parts.push(s.note);
  return parts.join(" · ");
}

const DEFAULT_SLOTS: ActivitySlots = { tank: 1, healer: 1, dps: 3 };
const LAST_ACTIVITY_KEY = "wga.last_activity_id";

export default function ActivityPage() {
  const { config, refresh } = useConfig();
  const navigate = useNavigate();
  const location = useLocation();
  const qsGuild =
    new URLSearchParams(location.search).get("guild")?.trim() || "";
  const navGuildId =
    location.state &&
    typeof location.state === "object" &&
    "guildId" in location.state &&
    typeof (location.state as { guildId?: unknown }).guildId === "string"
      ? (location.state as { guildId: string }).guildId
      : "";
  const [guildId, setGuildId] = useState(
    () => qsGuild || navGuildId || config?.guild_id || ""
  );
  const [guild, setGuild] = useState<GuildDetail | null>(null);
  const [guildOptions, setGuildOptions] = useState<
    { id: string; name: string }[]
  >([]);
  const [activities, setActivities] = useState<GuildActivity[]>([]);
  const [myHostIds, setMyHostIds] = useState<Set<string>>(new Set());
  const [detail, setDetail] = useState<ActivityDetail | null>(null);
  const [selectedId, setSelectedId] = useState<string | null>(null);
  const [msg, setMsg] = useState("");
  const [busy, setBusy] = useState(false);
  const [moreOpen, setMoreOpen] = useState(false);
  const [categoryFilter, setCategoryFilter] = useState<CategoryFilter>("all");
  const [searchQuery, setSearchQuery] = useState("");
  const [filterOpen, setFilterOpen] = useState(false);
  const [advFilter, setAdvFilter] = useState<AdvFilter>({
    sort: "members_desc",
    needTank: false,
    needHealer: false,
    needDps: false,
    hasTank: false,
    hasHealer: false,
    excludeClasses: {},
  });
  const [signupRole, setSignupRole] = useState<SignupRole>("dps");
  const [selectedCharId, setSelectedCharId] = useState<string | null>(null);

  const membership = guild?.membership || config?.guild_membership || "";
  const isMember = membership === "member";
  const isPending = membership === "pending_join";

  useEffect(() => {
    const next = qsGuild || navGuildId || config?.guild_id || "";
    if (next && next !== guildId) setGuildId(next);
  }, [qsGuild, navGuildId, config?.guild_id]);

  useEffect(() => {
    void (async () => {
      const map = new Map<string, { id: string; name: string }>();
      try {
        if (config?.has_token) {
          const me = await api.me();
          for (const g of me.guilds || []) {
            if (g.id && g.name) map.set(g.id, { id: g.id, name: g.name });
          }
        }
      } catch {
        /* ignore */
      }
      if (config?.guild_id && config.guild_name) {
        map.set(config.guild_id, {
          id: config.guild_id,
          name: config.guild_name,
        });
      }
      try {
        const data = await api.listLocalCharacters();
        for (const c of data.characters || []) {
          const name = (c.guild_name || "").trim();
          if (!name) continue;
          if (
            ![...map.values()].some(
              (g) => g.name.toLowerCase() === name.toLowerCase()
            )
          ) {
            map.set(`name:${name.toLowerCase()}`, {
              id: `name:${name.toLowerCase()}`,
              name,
            });
          }
        }
      } catch {
        /* ignore */
      }
      setGuildOptions([...map.values()]);
    })();
  }, [config?.guild_id, config?.guild_name, config?.has_token]);

  const resolveGuildId = useCallback(
    async (id: string): Promise<string | null> => {
      if (!id.startsWith("name:")) return id;
      const want = id.slice("name:".length).toLowerCase();
      let cloud: Awaited<ReturnType<typeof api.me>>["guilds"] = [];
      try {
        if (config?.has_token) {
          const me = await api.me();
          cloud = me.guilds || [];
        }
      } catch {
        /* ignore */
      }
      let row: LocalCharacter | null = null;
      try {
        const data = await api.listLocalCharacters();
        row =
          (data.characters || []).find(
            (c) => (c.guild_name || "").trim().toLowerCase() === want
          ) || null;
      } catch {
        /* ignore */
      }
      const key = buildCharacterGuildKey(row, null);
      if (key && !isGuildRegionUnknown(key, config)) {
        const hit = findMyGuild(cloud, key);
        if (hit?.id) return hit.id;
      }
      const sameName = cloud.filter(
        (g) => (g.name || "").trim().toLowerCase() === want
      );
      if (sameName.length === 1) return sameName[0].id;
      if (sameName.length > 1) {
        throw new Error("存在多个同名公会，请先在角色页选对应角色再进入活动");
      }
      if (!key) return null;
      if (!config?.has_token) {
        throw new Error("请先登录后再关联公会");
      }
      if (isGuildRegionUnknown(key, config)) {
        throw new Error("规则集未知，请先在「角色」页选择规则集");
      }
      const r = await syncGuildForCharacter({
        key,
        config,
        refreshConfig: refresh,
        allowEnsure: true,
      });
      return r?.id || null;
    },
    [config, refresh]
  );

  const loadList = useCallback(async () => {
    if (!guildId) {
      setGuild(null);
      setActivities([]);
      setMsg("尚未关联公会。请在角色页选规则集并同步后再试。");
      return;
    }
    setBusy(true);
    try {
      let id = guildId;
      if (id.startsWith("name:")) {
        const resolved = await resolveGuildId(id);
        if (!resolved) {
          setGuild(null);
          setActivities([]);
          setMsg("该公会尚未关联云端，请先在「角色」页同步。");
          return;
        }
        id = resolved;
        setGuildId(id);
        navigate(`/guild?guild=${encodeURIComponent(id)}`, { replace: true });
      }
      const g = await api.getGuild(id);
      setGuild(g);
      if (g.name) {
        await api.selectGuild(g.id, g.name, g.membership || "member");
        await refresh();
      }
      if (g.membership === "member") {
        try {
          const bridge = await api.syncActivityBridge();
          if (bridge?.message) {
            pushLog("info", bridge.message);
          }
        } catch (e) {
          pushLog("warn", "活动桥接: " + String(e));
        }
        const [acts, chars] = await Promise.all([
          api.listActivities(id),
          api.listCharacters(id).catch(() => ({ characters: [] })),
        ]);
        setActivities(acts.activities || []);
        const mine = new Set(
          (chars.characters || [])
            .filter((c) => c.is_mine)
            .map((c) => c.id)
            .filter(Boolean)
        );
        setMyHostIds(mine);
      } else {
        setActivities([]);
        setMyHostIds(new Set());
      }
      setMsg("");
    } catch (e) {
      setMsg(String(e));
      pushLog("error", "加载活动页失败: " + String(e));
    } finally {
      setBusy(false);
    }
  }, [guildId, navigate, refresh, resolveGuildId]);

  const loadDetail = useCallback(async (activityId: string) => {
    setBusy(true);
    try {
      const d = await api.getActivity(activityId);
      setDetail(d);
      setSelectedId(activityId);
      setSelectedCharId(null);
      setMoreOpen(false);
      localStorage.setItem(LAST_ACTIVITY_KEY, activityId);
      setMsg("");
    } catch (e) {
      setMsg(String(e));
      localStorage.removeItem(LAST_ACTIVITY_KEY);
      pushLog("error", "加载活动详情失败: " + String(e));
    } finally {
      setBusy(false);
    }
  }, []);

  useEffect(() => {
    localStorage.removeItem(LAST_ACTIVITY_KEY);
    setDetail(null);
    setSelectedId(null);
    void loadList();
  }, [loadList, guildId]);

  useEffect(() => {
    let off: (() => void) | undefined;
    let dead = false;
    void listen<{ message?: string }>("wga-activities-changed", () => {
      if (dead) return;
      pushLog("info", "活动已同步，刷新公会列表…");
      void loadList();
      if (selectedId) void loadDetail(selectedId);
    }).then((unlisten) => {
      if (dead) unlisten();
      else off = unlisten;
    });
    return () => {
      dead = true;
      off?.();
    };
  }, [loadList, loadDetail, selectedId]);

  const statusLine = useMemo(() => {
    const name = guild?.name || config?.guild_name;
    if (!name) return "本公会";
    if (isPending) return `本公会 ${name}（待审核）`;
    return `本公会 ${name}`;
  }, [guild, config?.guild_name, isPending]);

  const filteredActivities = useMemo(() => {
    const q = searchQuery.trim().toLowerCase();
    let rows = activities.filter((a) => {
      const st = a.status || "open";
      if (st === "cancelled" || st === "done") return false;
      if (categoryFilter !== "all") {
        const cat = (a.category || "custom") as string;
        if (cat !== categoryFilter) return false;
      }
      if (q) {
        const hay = [
          a.title,
          a.description,
          a.host_character?.name,
          ...(a.instances || []),
        ]
          .filter(Boolean)
          .join(" ")
          .toLowerCase();
        if (!hay.includes(q)) return false;
      }
      const stStats = rosterStats(a);
      const slots = a.slots || DEFAULT_SLOTS;
      if (advFilter.needTank && stStats.tank >= (slots.tank || 0)) return false;
      if (advFilter.needHealer && stStats.healer >= (slots.healer || 0))
        return false;
      if (advFilter.needDps && stStats.dps >= (slots.dps || 0)) return false;
      if (advFilter.hasTank && stStats.tank < 1) return false;
      if (advFilter.hasHealer && stStats.healer < 1) return false;
      for (const [file, on] of Object.entries(advFilter.excludeClasses)) {
        if (on && stStats.classes[file]) return false;
      }
      return true;
    });
    rows = [...rows];
    rows.sort((a, b) => {
      const sa = rosterStats(a).total;
      const sb = rosterStats(b).total;
      if (advFilter.sort === "members_asc" && sa !== sb) return sa - sb;
      if (advFilter.sort === "members_desc" && sa !== sb) return sb - sa;
      if (advFilter.sort === "newest") {
        return String(b.starts_at || "").localeCompare(String(a.starts_at || ""));
      }
      return String(a.title || "").localeCompare(String(b.title || ""));
    });
    return rows;
  }, [activities, categoryFilter, searchQuery, advFilter]);

  const slots = detail?.slots || DEFAULT_SLOTS;

  const activityChars = useMemo(() => {
    if (!detail) return [] as ActivitySignup[];
    const signups = [...(detail.signups || [])];
    const hostId = detail.host_character_id;
    const host = detail.host_character;
    if (hostId && host?.name) {
      const hasHost = signups.some((s) => s.character_id === hostId);
      if (!hasHost) {
        signups.unshift({
          id: `host:${hostId}`,
          user_id: "host",
          character_id: hostId,
          character_name: host.name,
          character_class: host.class,
          character_spec: host.spec,
          status: "signed",
          role: null,
        });
      }
    }
    // 主持优先
    signups.sort((a, b) => {
      const ah = a.character_id === hostId ? 0 : 1;
      const bh = b.character_id === hostId ? 0 : 1;
      return ah - bh;
    });
    return signups;
  }, [detail]);

  const mySignup = useMemo(() => {
    if (!detail?.signups?.length) return null;
    // 本账号报名：优先匹配本会 is_mine 角色；否则取第一条带用户名的（API 无当前 uid 时靠 character）
    for (const s of detail.signups) {
      if (s.character_id && myHostIds.has(s.character_id)) return s;
    }
    return null;
  }, [detail, myHostIds]);

  async function openActivity(id: string) {
    await loadDetail(id);
  }

  function closeDetail() {
    setDetail(null);
    setSelectedId(null);
    setSelectedCharId(null);
    setMoreOpen(false);
    localStorage.removeItem(LAST_ACTIVITY_KEY);
  }

  const detailOpen = !!(detail && selectedId);

  async function signup(
    status: "signed" | "backup" | "declined",
    role?: SignupRole
  ) {
    if (!detail) return;
    await api.signupActivity(detail.id, status, "", role);
    await loadDetail(detail.id);
  }

  async function checkIn() {
    if (!detail) return;
    await api.checkInActivity(detail.id);
    await loadDetail(detail.id);
  }

  async function sendMessage() {
    if (!detail) return;
    const picked =
      activityChars.find((c) => c.id === selectedCharId) ||
      activityChars.find(
        (c) => c.character_id === detail.host_character_id
      ) ||
      activityChars[0];
    const name = picked ? charDisplayName(picked) : detail.host_character?.name;
    if (!name) {
      setMsg("无可发消息的角色");
      return;
    }
    const when = detailTimeLabel(detail.schedule_mode, detail.starts_at);
    const text = `${name}\n活动：${detail.title}\n时间：${when}`;
    try {
      await navigator.clipboard.writeText(name);
      pushLog("info", `已复制角色名「${name}」，请到游戏内密语`);
      setMsg(`已复制「${name}」。密语参考：${detail.title} · ${when}`);
    } catch {
      setMsg(`请密语：${text}`);
    }
  }

  return (
    <div className="main">
      {!guildId ? (
        <div className="panel">
          <Typography color="text.secondary">{msg || "尚未关联公会"}</Typography>
        </div>
      ) : null}

      {guildId && !detailOpen ? (
        <>
          <div className="tool" style={{ flexWrap: "wrap", gap: 8 }}>
            <FormControl size="small" sx={{ minWidth: 140 }}>
              <InputLabel id="act-guild-label">选择公会</InputLabel>
              <Select
                labelId="act-guild-label"
                label="选择公会"
                value={guildId}
                onChange={(e) => {
                  const id = String(e.target.value);
                  setGuildId(id);
                  setDetail(null);
                  setSelectedId(null);
                  navigate(`/guild?guild=${encodeURIComponent(id)}`, {
                    replace: true,
                  });
                }}
              >
                {(guildOptions.length
                  ? guildOptions
                  : guild
                    ? [{ id: guild.id, name: guild.name }]
                    : []
                ).map((g) => (
                  <MenuItem key={g.id} value={g.id} disabled={g.id.startsWith("name:")}>
                    {g.name}
                  </MenuItem>
                ))}
              </Select>
            </FormControl>
            <FormControl size="small" sx={{ minWidth: 120 }}>
              <InputLabel id="act-cat-label">选择类型</InputLabel>
              <Select
                labelId="act-cat-label"
                label="选择类型"
                value={categoryFilter}
                onChange={(e) =>
                  setCategoryFilter(e.target.value as CategoryFilter)
                }
              >
                {CATEGORY_OPTS.map((o) => (
                  <MenuItem key={o.id} value={o.id}>
                    {o.label}
                  </MenuItem>
                ))}
              </Select>
            </FormControl>
            <TextField
              size="small"
              placeholder="搜索"
              value={searchQuery}
              onChange={(e) => setSearchQuery(e.target.value)}
              sx={{ width: 260, minWidth: 200, flex: "1 1 200px", maxWidth: 360 }}
            />
            <Typography
              variant="body2"
              color="text.secondary"
              className="tool-grow"
              sx={{ whiteSpace: "nowrap" }}
            >
              {statusLine}
            </Typography>
            <Button
              size="small"
              variant="outlined"
              onClick={() => void loadList()}
              disabled={busy}
            >
              刷新
            </Button>
            <Button
              size="small"
              variant={filterOpen ? "contained" : "outlined"}
              onClick={() => setFilterOpen((v) => !v)}
            >
              筛选
            </Button>
          </div>

          {isPending ? (
            <Typography variant="body2" color="text.secondary">
              入会审核通过后可查看活动并报名。
            </Typography>
          ) : null}

          {isMember ? (
            <div className="split" style={{ flex: 1, minHeight: 0 }}>
              <div className="main" style={{ gap: 0 }}>
                <div className="panel panel-fill">
                  {activities.length === 0 ? (
                    <Typography variant="body2" color="text.secondary">
                      暂无活动
                    </Typography>
                  ) : filteredActivities.length === 0 ? (
                    <Typography variant="body2" color="text.secondary">
                      没有符合筛选条件的活动
                    </Typography>
                  ) : (
                    filteredActivities.map((a) => {
                      const place = activityPlaceNames(
                        a.category,
                        a.instances
                      ).join("、");
                      const sub = [
                        activityCategoryLabel(a.category),
                        listTimeLabel(a.schedule_mode, a.starts_at),
                        place ||
                          (a.category === "quest"
                            ? "不限地图"
                            : a.category === "battleground"
                              ? "不限战场"
                              : ""),
                        a.host_character?.name
                          ? `主持 ${a.host_character.name}`
                          : "",
                      ]
                        .filter(Boolean)
                        .join(" · ");
                      const members = listSignedMembers(a);
                      const shown = members.slice(0, MAX_LIST_MEMBER_ICONS);
                      const more = members.length - shown.length;
                      return (
                        <button
                          key={a.id}
                          type="button"
                          className="list-item list-item-activity"
                          onClick={() => void openActivity(a.id)}
                        >
                          <span className="list-item-main">
                            <span className="name">{a.title}</span>
                            <span className="meta">{sub}</span>
                          </span>
                          {shown.length ? (
                            <span className="list-item-members" aria-hidden>
                              {more > 0 ? (
                                <span className="act-member-more">+{more}</span>
                              ) : null}
                              {shown.map((m) => (
                                <span
                                  key={m.key}
                                  className={
                                    "act-member-slot" +
                                    (m.isHost ? " is-host" : "")
                                  }
                                  title={`${m.name} · ${roleLabel(m.role)}`}
                                >
                                  <ClassIcon
                                    className={m.className}
                                    size={22}
                                  />
                                  <RoleIcon role={m.role} size={22} />
                                </span>
                              ))}
                            </span>
                          ) : null}
                        </button>
                      );
                    })
                  )}
                </div>
              </div>
              {filterOpen ? (
                <aside className="side act-filter-side">
                  <div className="panel panel-fill">
                    <Typography sx={{ fontWeight: 700, mb: 1.5 }}>
                      筛选
                    </Typography>
                    <Stack spacing={1.5}>
                      <FormControl size="small" fullWidth>
                        <InputLabel id="act-sort-label">排序</InputLabel>
                        <Select
                          labelId="act-sort-label"
                          label="排序"
                          value={advFilter.sort}
                          onChange={(e) =>
                            setAdvFilter((f) => ({
                              ...f,
                              sort: e.target.value as SortMode,
                            }))
                          }
                        >
                          <MenuItem value="members_desc">人数从多到少</MenuItem>
                          <MenuItem value="members_asc">人数从少到多</MenuItem>
                          <MenuItem value="newest">最新创建</MenuItem>
                        </Select>
                      </FormControl>
                      <Box>
                        <Typography variant="caption" color="text.secondary">
                          职责与成员
                        </Typography>
                        <Box
                          sx={{
                            display: "grid",
                            gridTemplateColumns: "repeat(3, 1fr)",
                            gap: 0.75,
                            mt: 0.75,
                          }}
                        >
                          {(
                            [
                              ["needTank", "缺坦克", "tank"],
                              ["needHealer", "缺治疗", "healer"],
                              ["needDps", "缺伤害", "dps"],
                              ["hasTank", "有坦克", "tank"],
                              ["hasHealer", "有治疗", "healer"],
                            ] as const
                          ).map(([key, label, role]) => {
                            const on = advFilter[key];
                            return (
                              <Button
                                key={key}
                                size="small"
                                variant={on ? "contained" : "outlined"}
                                color={on ? "primary" : "inherit"}
                                onClick={() =>
                                  setAdvFilter((f) => ({
                                    ...f,
                                    [key]: !f[key],
                                  }))
                                }
                                sx={{
                                  width: "100%",
                                  minWidth: 0,
                                  height: 32,
                                  px: 0.75,
                                  gap: 0.75,
                                  justifyContent: "flex-start",
                                  textTransform: "none",
                                  fontSize: "0.8125rem",
                                  fontWeight: 600,
                                }}
                              >
                                <RoleIcon role={role} size={18} />
                                {label}
                              </Button>
                            );
                          })}
                        </Box>
                      </Box>
                      <Box>
                        <Typography variant="caption" color="text.secondary">
                          排除职业
                        </Typography>
                        <Box
                          sx={{
                            display: "grid",
                            gridTemplateColumns: "repeat(3, 1fr)",
                            gap: 0.75,
                            mt: 0.75,
                          }}
                        >
                          {FILTER_CLASSES.map((c) => {
                            const on = !!advFilter.excludeClasses[c.file];
                            return (
                              <Button
                                key={c.file}
                                size="small"
                                variant={on ? "contained" : "outlined"}
                                color={on ? "primary" : "inherit"}
                                onClick={() =>
                                  setAdvFilter((f) => ({
                                    ...f,
                                    excludeClasses: {
                                      ...f.excludeClasses,
                                      [c.file]: !f.excludeClasses[c.file],
                                    },
                                  }))
                                }
                                sx={{
                                  width: "100%",
                                  minWidth: 0,
                                  height: 32,
                                  px: 0.75,
                                  gap: 0.75,
                                  justifyContent: "flex-start",
                                  textTransform: "none",
                                  fontSize: "0.8125rem",
                                  fontWeight: 600,
                                }}
                                title={`排除${c.label}`}
                              >
                                <ClassIcon className={c.file} size={18} />
                                {c.label}
                              </Button>
                            );
                          })}
                        </Box>
                      </Box>
                    </Stack>
                  </div>
                </aside>
              ) : null}
            </div>
          ) : null}
        </>
      ) : null}

      {guild && detailOpen && detail ? (
        <>
          <div className="tool">
            <Button size="small" variant="outlined" onClick={closeDetail}>
              ← 返回活动
            </Button>
            <Typography sx={{ fontWeight: 700 }} className="tool-grow" noWrap>
              {detail.title}
            </Typography>
            <Button
              size="small"
              variant="outlined"
              disabled={busy}
              onClick={() => void loadDetail(detail.id)}
            >
              刷新
            </Button>
          </div>

          <div className="detail-3">
            <div className="panel">
              <Typography variant="subtitle2" sx={{ fontWeight: 700 }}>
                详情
              </Typography>
              <Typography variant="body2" color="text.secondary">
                状态：{activityStatusLabel(detail.status)}
              </Typography>
              <Typography variant="body2" color="text.secondary">
                类别：{activityCategoryLabel(detail.category)}
              </Typography>
              <Typography variant="body2" color="text.secondary">
                时间：
                {detailTimeLabel(detail.schedule_mode, detail.starts_at)}
              </Typography>
              <Typography variant="body2" color="text.secondary">
                {placeFieldLabel(detail.category)}：
                {placeValue(detail.category, detail.instances)}
              </Typography>
              <Typography variant="body2" color="text.secondary">
                名额 坦克{slots.tank} · 治疗{slots.healer} · 伤害{slots.dps}
              </Typography>
              {mySignup ? (
                <Typography variant="body2" color="text.secondary">
                  我的报名：{signupStatusLabel(mySignup.status)}
                  {roleLabel(mySignup.role)
                    ? ` · ${roleLabel(mySignup.role)}`
                    : ""}
                </Typography>
              ) : null}
              {detail.description ? (
                <Typography variant="body2" sx={{ whiteSpace: "pre-wrap" }}>
                  {detail.description}
                </Typography>
              ) : null}

              <ToggleButtonGroup
                exclusive
                size="small"
                value={signupRole}
                onChange={(_, v: SignupRole | null) => {
                  if (v) setSignupRole(v);
                }}
              >
                <ToggleButton value="tank">坦克</ToggleButton>
                <ToggleButton value="healer">治疗</ToggleButton>
                <ToggleButton value="dps">伤害</ToggleButton>
              </ToggleButtonGroup>
              <Stack direction="row" spacing={1} sx={{ flexWrap: "wrap" }}>
                <Button
                  size="small"
                  variant="contained"
                  disabled={busy}
                  onClick={() => void signup("signed", signupRole)}
                >
                  报名
                </Button>
                <Button
                  size="small"
                  variant="outlined"
                  disabled={busy}
                  onClick={() => void sendMessage()}
                >
                  发消息
                </Button>
                <Button size="small" onClick={() => setMoreOpen((v) => !v)}>
                  {moreOpen ? "收起" : "更多"}
                </Button>
              </Stack>
              <Collapse in={moreOpen}>
                <Stack direction="row" spacing={1} sx={{ flexWrap: "wrap" }}>
                  <Button
                    size="small"
                    variant="outlined"
                    onClick={() => void signup("backup")}
                  >
                    替补
                  </Button>
                  <Button
                    size="small"
                    variant="outlined"
                    onClick={() => void signup("declined")}
                  >
                    不参加
                  </Button>
                  <Button size="small" onClick={() => void checkIn()}>
                    签到
                  </Button>
                </Stack>
              </Collapse>
            </div>

            <div className="panel">
              <Typography variant="subtitle2" sx={{ fontWeight: 700 }}>
                聊天
              </Typography>
              <Typography variant="body2" color="text.secondary">
                活动频道聊天在游戏内 WGA 插件「聊天」页。桌面端不转发频道消息。
              </Typography>
              <Button
                size="small"
                variant="outlined"
                onClick={() => navigate("/chat")}
              >
                打开聊天说明
              </Button>
            </div>

            <div className="panel">
              <Typography variant="subtitle2" sx={{ fontWeight: 700 }}>
                成员
                {activityChars.length ? `（${activityChars.length}）` : ""}
              </Typography>
              {activityChars.length === 0 ? (
                <Typography variant="body2" color="text.secondary">
                  暂无角色
                </Typography>
              ) : (
                <Stack spacing={0.5} sx={{ overflow: "auto" }}>
                  {activityChars.map((s) => {
                    const selected = s.id === selectedCharId;
                    const badge =
                      s.status === "backup" || s.status === "declined"
                        ? null
                        : s.role;
                    return (
                      <Box
                        key={s.id}
                        onClick={() => setSelectedCharId(s.id)}
                        sx={{
                          display: "flex",
                          alignItems: "flex-start",
                          gap: 1,
                          px: 1,
                          py: 0.75,
                          borderRadius: 1,
                          cursor: "pointer",
                          border: "1px solid",
                          borderColor: selected ? "primary.main" : "transparent",
                          bgcolor: selected ? "action.selected" : "transparent",
                          "&:hover": { bgcolor: "action.hover" },
                        }}
                      >
                        <Box
                          sx={{
                            width: 10,
                            height: 10,
                            borderRadius: "50%",
                            mt: 0.7,
                            flexShrink: 0,
                            bgcolor: roleBadgeColor(badge),
                            border: badge ? "none" : "1px solid",
                            borderColor: "divider",
                          }}
                        />
                        <Box sx={{ minWidth: 0 }}>
                          <Typography
                            sx={{
                              fontWeight: 600,
                              fontSize: "0.9rem",
                              lineHeight: 1.3,
                            }}
                          >
                            {charDisplayName(s)}
                          </Typography>
                          <Typography
                            variant="body2"
                            color="text.secondary"
                            sx={{ fontSize: "0.78rem" }}
                          >
                            {charSubLine(s, detail.host_character_id) || "—"}
                          </Typography>
                        </Box>
                      </Box>
                    );
                  })}
                </Stack>
              )}
            </div>
          </div>
        </>
      ) : null}

      {msg ? (
        <Typography variant="body2" color="error">
          {msg}
        </Typography>
      ) : null}
    </div>
  );
}
