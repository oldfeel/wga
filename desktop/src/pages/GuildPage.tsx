import { useCallback, useEffect, useMemo, useState } from "react";
import { useLocation, useNavigate } from "react-router-dom";
import Box from "@mui/material/Box";
import Button from "@mui/material/Button";
import Collapse from "@mui/material/Collapse";
import Paper from "@mui/material/Paper";
import Stack from "@mui/material/Stack";
import ToggleButton from "@mui/material/ToggleButton";
import ToggleButtonGroup from "@mui/material/ToggleButtonGroup";
import Typography from "@mui/material/Typography";
import {
  foreverBattlegroundNames,
  foreverDungeonNames,
  foreverRulesetLabel,
  foreverZoneNames,
} from "@wga/ui";
import { useConfig } from "../config";
import { pushLog } from "../log";
import { api, listen } from "../tauri";
import type {
  ActivityDetail,
  ActivitySignup,
  ActivitySlots,
  GuildActivity,
  GuildDetail,
  JoinApp,
} from "../types";

type ListFilter = "open" | "mine" | "all";
type SignupRole = "tank" | "healer" | "dps";

function activityPlaceNames(
  category: string | undefined,
  ids: string[] | undefined
) {
  if (!ids?.length) return [] as string[];
  if (category === "quest") return foreverZoneNames(ids);
  if (category === "battleground") return foreverBattlegroundNames(ids);
  return foreverDungeonNames(ids);
}

function roleAtLeast(role: string | undefined, min: "officer" | "owner") {
  if (!role) return false;
  if (min === "owner") return role === "owner";
  return role === "owner" || role === "officer";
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

export default function GuildPage() {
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
  const guildId = qsGuild || navGuildId || config?.guild_id || "";
  const [guild, setGuild] = useState<GuildDetail | null>(null);
  const [activities, setActivities] = useState<GuildActivity[]>([]);
  const [myHostIds, setMyHostIds] = useState<Set<string>>(new Set());
  const [apps, setApps] = useState<JoinApp[]>([]);
  const [detail, setDetail] = useState<ActivityDetail | null>(null);
  const [selectedId, setSelectedId] = useState<string | null>(null);
  const [msg, setMsg] = useState("");
  const [busy, setBusy] = useState(false);
  const [adminOpen, setAdminOpen] = useState(false);
  const [moreOpen, setMoreOpen] = useState(false);
  const [listFilter, setListFilter] = useState<ListFilter>("open");
  const [signupRole, setSignupRole] = useState<SignupRole>("dps");
  const [selectedCharId, setSelectedCharId] = useState<string | null>(null);

  const membership = guild?.membership || config?.guild_membership || "";
  const isMember = membership === "member";
  const isPending = membership === "pending_join";
  const canOfficer = isMember && roleAtLeast(guild?.role, "officer");

  const loadList = useCallback(async () => {
    if (!guildId) {
      setGuild(null);
      setMsg("尚未关联公会。请在主页选规则集并同步角色后再试。");
      return;
    }
    setBusy(true);
    try {
      const g = await api.getGuild(guildId);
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
          api.listActivities(guildId),
          api.listCharacters(guildId).catch(() => ({ characters: [] })),
        ]);
        setActivities(acts.activities || []);
        const mine = new Set(
          (chars.characters || [])
            .filter((c) => c.is_mine)
            .map((c) => c.id)
            .filter(Boolean)
        );
        setMyHostIds(mine);
        if (roleAtLeast(g.role, "officer")) {
          try {
            const join = await api.listJoinApplications(guildId);
            setApps(join.applications || []);
          } catch {
            setApps([]);
          }
        } else {
          setApps([]);
        }
      } else {
        setActivities([]);
        setMyHostIds(new Set());
        setApps([]);
      }
      setMsg("");
    } catch (e) {
      setMsg(String(e));
      pushLog("error", "加载公会页失败: " + String(e));
    } finally {
      setBusy(false);
    }
  }, [guildId, refresh]);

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

  const title = useMemo(() => {
    if (!guild?.name) return config?.guild_name || "公会";
    if (isPending) return `${guild.name}（待审核）`;
    return guild.name;
  }, [guild, config?.guild_name, isPending]);

  const filteredActivities = useMemo(() => {
    return activities.filter((a) => {
      if (listFilter === "open") {
        return (
          a.status === "open" ||
          a.status === "draft" ||
          a.status === "locked"
        );
      }
      if (listFilter === "mine") {
        return !!(a.host_character_id && myHostIds.has(a.host_character_id));
      }
      return true;
    });
  }, [activities, listFilter, myHostIds]);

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

  async function decideJoin(appId: string, decision: "approve" | "reject") {
    await api.decideJoinApplication(guildId, appId, decision);
    await loadList();
  }

  async function openActivity(id: string) {
    await loadDetail(id);
  }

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
    <Paper sx={{ p: 2.5 }}>
      <Stack
        direction="row"
        sx={{
          justifyContent: "space-between",
          alignItems: "center",
          mb: 1,
          flexWrap: "wrap",
          gap: 1,
        }}
      >
        <Typography variant="h6">{title}</Typography>
        <Stack direction="row" spacing={1} sx={{ flexWrap: "wrap" }}>
          {isMember ? (
            <Button
              size="small"
              variant="contained"
              onClick={() => navigate("/guild/activities/new")}
            >
              创建活动
            </Button>
          ) : null}
          {guildId ? (
            <Button
              size="small"
              variant="outlined"
              onClick={() => {
                navigate(`/guild/members?guild=${encodeURIComponent(guildId)}`);
              }}
            >
              成员
            </Button>
          ) : null}
          <Button
            size="small"
            variant="outlined"
            onClick={() =>
              void (selectedId ? loadDetail(selectedId) : loadList())
            }
            disabled={busy}
          >
            刷新
          </Button>
          <Button size="small" onClick={() => navigate("/")}>
            返回
          </Button>
        </Stack>
      </Stack>

      {!guildId ? (
        <Typography color="text.secondary">{msg || "未选择公会"}</Typography>
      ) : null}

      {guild ? (
        <Stack spacing={2}>
          <Typography variant="body2" color="text.secondary">
            {guild.flavor}/{foreverRulesetLabel(guild.region_key)}/
            {guild.realm_name}
            {guild.role ? ` · ${guild.role}` : ""}
            {isPending ? " · 入会申请审核中" : ""}
          </Typography>

          {isPending ? (
            <Typography variant="body2">
              入会审核通过后可查看活动并报名。
            </Typography>
          ) : null}

          {isMember ? (
            <Stack
              direction={{ xs: "column", md: "row" }}
              spacing={2}
              sx={{ alignItems: "stretch", minHeight: 420 }}
            >
              {/* 左：列表 */}
              <Box
                sx={{
                  width: { xs: "100%", md: 300 },
                  flexShrink: 0,
                  display: "flex",
                  flexDirection: "column",
                  gap: 1,
                }}
              >
                <Stack
                  direction="row"
                  sx={{
                    justifyContent: "space-between",
                    alignItems: "center",
                  }}
                >
                  <Typography variant="subtitle1" sx={{ fontWeight: 700 }}>
                    活动
                    {activities.length > 0
                      ? `（${filteredActivities.length}/${activities.length}）`
                      : ""}
                  </Typography>
                </Stack>

                <ToggleButtonGroup
                  exclusive
                  size="small"
                  value={listFilter}
                  onChange={(_, v: ListFilter | null) => {
                    if (v) setListFilter(v);
                  }}
                  fullWidth
                >
                  <ToggleButton value="open">开放</ToggleButton>
                  <ToggleButton value="mine">我发起的</ToggleButton>
                  <ToggleButton value="all">全部</ToggleButton>
                </ToggleButtonGroup>

                {activities.length === 0 ? (
                  <Typography variant="body2" color="text.secondary">
                    暂无活动
                  </Typography>
                ) : filteredActivities.length === 0 ? (
                  <Typography variant="body2" color="text.secondary">
                    没有符合筛选条件的活动
                  </Typography>
                ) : (
                  <Stack
                    spacing={0.75}
                    sx={{ overflow: "auto", maxHeight: { md: 520 } }}
                  >
                    {filteredActivities.map((a) => {
                      const selected = a.id === selectedId;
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
                      ]
                        .filter(Boolean)
                        .join(" · ");
                      return (
                        <Paper
                          key={a.id}
                          variant="outlined"
                          sx={{
                            p: 1.25,
                            cursor: "pointer",
                            borderColor: selected
                              ? "primary.main"
                              : "divider",
                            bgcolor: selected
                              ? "action.selected"
                              : "background.paper",
                            "&:hover": { borderColor: "primary.main" },
                          }}
                          onClick={() => void openActivity(a.id)}
                        >
                          <Typography
                            sx={{
                              fontWeight: 600,
                              lineHeight: 1.3,
                              fontSize: "0.95rem",
                            }}
                          >
                            {a.title}
                          </Typography>
                          <Typography
                            variant="body2"
                            color="text.secondary"
                            sx={{ mt: 0.35, fontSize: "0.8rem" }}
                          >
                            {sub}
                          </Typography>
                        </Paper>
                      );
                    })}
                  </Stack>
                )}
              </Box>

              {/* 右：详情 */}
              <Box sx={{ flex: 1, minWidth: 0 }}>
                {!detail ? (
                  <Paper
                    variant="outlined"
                    sx={{
                      p: 3,
                      height: "100%",
                      display: "flex",
                      alignItems: "center",
                      justifyContent: "center",
                    }}
                  >
                    <Typography color="text.secondary">
                      选择左侧活动查看详情
                    </Typography>
                  </Paper>
                ) : (
                  <Paper variant="outlined" sx={{ p: 2 }}>
                    <Stack spacing={1.5}>
                      <Typography variant="h6" sx={{ lineHeight: 1.3 }}>
                        {detail.title}
                      </Typography>

                      <Stack spacing={0.35}>
                        <Typography variant="body2" color="text.secondary">
                          状态：{activityStatusLabel(detail.status)}
                        </Typography>
                        <Typography variant="body2" color="text.secondary">
                          类别：{activityCategoryLabel(detail.category)}
                        </Typography>
                        <Typography variant="body2" color="text.secondary">
                          时间：
                          {detailTimeLabel(
                            detail.schedule_mode,
                            detail.starts_at
                          )}
                        </Typography>
                        <Typography variant="body2" color="text.secondary">
                          {placeFieldLabel(detail.category)}：
                          {placeValue(detail.category, detail.instances)}
                        </Typography>
                        <Typography variant="body2" color="text.secondary">
                          名额 坦克{slots.tank} · 治疗{slots.healer} · 伤害
                          {slots.dps}
                        </Typography>
                        {mySignup ? (
                          <Typography variant="body2" color="text.secondary">
                            我的报名：
                            {signupStatusLabel(mySignup.status)}
                            {roleLabel(mySignup.role)
                              ? ` · ${roleLabel(mySignup.role)}`
                              : ""}
                          </Typography>
                        ) : null}
                      </Stack>

                      {detail.description ? (
                        <Typography
                          variant="body2"
                          sx={{ whiteSpace: "pre-wrap" }}
                        >
                          {detail.description}
                        </Typography>
                      ) : null}

                      <Box>
                        <Typography
                          variant="subtitle2"
                          sx={{ fontWeight: 700, mb: 0.75 }}
                        >
                          {activityChars.length > 0
                            ? `角色 ${activityChars.length}（点选后可发消息）`
                            : "角色"}
                        </Typography>
                        {activityChars.length === 0 ? (
                          <Typography variant="body2" color="text.secondary">
                            暂无角色（主持人/报名同步后显示）
                          </Typography>
                        ) : (
                          <Stack spacing={0.5}>
                            {activityChars.map((s) => {
                              const selected = s.id === selectedCharId;
                              const badge =
                                s.status === "backup" ||
                                s.status === "declined"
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
                                    borderColor: selected
                                      ? "primary.main"
                                      : "transparent",
                                    bgcolor: selected
                                      ? "action.selected"
                                      : "transparent",
                                    "&:hover": {
                                      bgcolor: "action.hover",
                                    },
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
                                      border:
                                        badge
                                          ? "none"
                                          : "1px solid",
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
                                      {charSubLine(
                                        s,
                                        detail.host_character_id
                                      ) || "—"}
                                    </Typography>
                                  </Box>
                                </Box>
                              );
                            })}
                          </Stack>
                        )}
                      </Box>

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

                      <Stack
                        direction="row"
                        spacing={1}
                        sx={{ flexWrap: "wrap" }}
                      >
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
                        <Button
                          size="small"
                          onClick={() => setMoreOpen((v) => !v)}
                        >
                          {moreOpen ? "收起" : "更多"}
                        </Button>
                      </Stack>

                      <Collapse in={moreOpen}>
                        <Stack
                          direction="row"
                          spacing={1}
                          sx={{ flexWrap: "wrap" }}
                        >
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
                          <Button
                            size="small"
                            onClick={() => void checkIn()}
                          >
                            签到
                          </Button>
                        </Stack>
                      </Collapse>
                    </Stack>
                  </Paper>
                )}
              </Box>
            </Stack>
          ) : null}

          {isMember && canOfficer ? (
            <div>
              <Button size="small" onClick={() => setAdminOpen((v) => !v)}>
                {adminOpen ? "收起管理" : "管理"}
              </Button>
              <Collapse in={adminOpen}>
                <Stack spacing={1.5} sx={{ mt: 1 }}>
                  <div>
                    <Typography variant="subtitle2" sx={{ mb: 0.5 }}>
                      入会申请
                    </Typography>
                    {apps.length === 0 ? (
                      <Typography variant="body2" color="text.secondary">
                        无待审申请
                      </Typography>
                    ) : (
                      apps.map((a) => (
                        <Stack
                          key={a.id}
                          direction="row"
                          spacing={1}
                          sx={{ alignItems: "center", mb: 0.75 }}
                        >
                          <Typography sx={{ flex: 1 }}>
                            {a.display_name || a.username}
                            {a.message ? ` · ${a.message}` : ""}
                          </Typography>
                          <Button
                            size="small"
                            onClick={() => void decideJoin(a.id, "approve")}
                          >
                            通过
                          </Button>
                          <Button
                            size="small"
                            variant="outlined"
                            onClick={() => void decideJoin(a.id, "reject")}
                          >
                            拒绝
                          </Button>
                        </Stack>
                      ))
                    )}
                  </div>
                </Stack>
              </Collapse>
            </div>
          ) : null}

          {msg ? (
            <Typography variant="body2" color="error">
              {msg}
            </Typography>
          ) : null}
        </Stack>
      ) : null}
    </Paper>
  );
}
