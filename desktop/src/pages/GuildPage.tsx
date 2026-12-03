import { useCallback, useEffect, useMemo, useState } from "react";
import { useLocation, useNavigate } from "react-router-dom";
import Button from "@mui/material/Button";
import Collapse from "@mui/material/Collapse";
import MenuItem from "@mui/material/MenuItem";
import Paper from "@mui/material/Paper";
import Stack from "@mui/material/Stack";
import TextField from "@mui/material/TextField";
import Typography from "@mui/material/Typography";
import { foreverDungeonNames, foreverRulesetLabel } from "@wga/ui";
import { useConfig } from "../config";
import { pushLog } from "../log";
import { api } from "../tauri";
import type {
  ActivityCategory,
  ActivityDetail,
  ActivitySignup,
  ActivitySlots,
  GuildActivity,
  GuildDetail,
  JoinApp,
} from "../types";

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

function activityScheduleLabel(
  mode?: string,
  startsAt?: string
) {
  if (mode === "fill") return "在线 · 组满开";
  if (startsAt) return `预约 · ${new Date(startsAt).toLocaleString()}`;
  return "预约";
}

function signupDisplayName(s: ActivitySignup) {
  return s.display_name || s.username || s.user_id.slice(0, 8);
}

const DEFAULT_SLOTS: ActivitySlots = { tank: 2, healer: 4, dps: 14 };
const CATEGORY_OPTIONS: { value: ActivityCategory; label: string }[] = [
  { value: "dungeon", label: "地下城" },
  { value: "quest", label: "任务" },
  { value: "battleground", label: "战场" },
  { value: "custom", label: "自定义" },
];
const STATUS_FILTER_OPTIONS: { value: string; label: string }[] = [
  { value: "all", label: "全部状态" },
  { value: "open", label: "报名中" },
  { value: "locked", label: "已锁定" },
  { value: "done", label: "已结束" },
  { value: "cancelled", label: "已取消" },
  { value: "draft", label: "草稿" },
];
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
  const [apps, setApps] = useState<JoinApp[]>([]);
  const [detail, setDetail] = useState<ActivityDetail | null>(null);
  const [msg, setMsg] = useState("");
  const [busy, setBusy] = useState(false);
  const [adminOpen, setAdminOpen] = useState(false);
  const [filterStatus, setFilterStatus] = useState("all");
  const [filterCategory, setFilterCategory] = useState<"all" | ActivityCategory>(
    "all"
  );
  const [filterQuery, setFilterQuery] = useState("");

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
        const acts = await api.listActivities(guildId);
        setActivities(acts.activities || []);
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
    // 公会页默认进活动列表，不自动恢复上次详情
    localStorage.removeItem(LAST_ACTIVITY_KEY);
    setDetail(null);
    void loadList();
  }, [loadList, guildId]);

  const title = useMemo(() => {
    if (!guild?.name) return config?.guild_name || "公会";
    if (isPending) return `${guild.name}（待审核）`;
    return guild.name;
  }, [guild, config?.guild_name, isPending]);

  const filteredActivities = useMemo(() => {
    const q = filterQuery.trim().toLowerCase();
    return activities.filter((a) => {
      if (filterStatus !== "all" && a.status !== filterStatus) return false;
      if (filterCategory !== "all" && a.category !== filterCategory) return false;
      if (!q) return true;
      const hay = [
        a.title,
        a.description || "",
        a.host_character?.name || "",
        ...(a.instances || []).flatMap((id) => foreverDungeonNames([id])),
      ]
        .join(" ")
        .toLowerCase();
      return hay.includes(q);
    });
  }, [activities, filterStatus, filterCategory, filterQuery]);

  const slots = detail?.slots || DEFAULT_SLOTS;

  const signupColumns = useMemo(() => {
    const tank: ActivitySignup[] = [];
    const healer: ActivitySignup[] = [];
    const dps: ActivitySignup[] = [];
    const backup: ActivitySignup[] = [];
    const declined: ActivitySignup[] = [];
    for (const s of detail?.signups || []) {
      if (s.status === "backup") backup.push(s);
      else if (s.status === "declined") declined.push(s);
      else if (s.role === "tank") tank.push(s);
      else if (s.role === "healer") healer.push(s);
      else if (s.role === "dps") dps.push(s);
      else backup.push(s);
    }
    return { tank, healer, dps, backup, declined };
  }, [detail]);

  async function decideJoin(appId: string, decision: "approve" | "reject") {
    await api.decideJoinApplication(guildId, appId, decision);
    await loadList();
  }

  async function openActivity(id: string) {
    await loadDetail(id);
  }

  async function backToList() {
    setDetail(null);
    localStorage.removeItem(LAST_ACTIVITY_KEY);
    await loadList();
  }

  async function signup(
    status: "signed" | "backup" | "declined",
    role?: "tank" | "healer" | "dps"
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

  function renderSignupCol(
    label: string,
    list: ActivitySignup[],
    cap?: number
  ) {
    const countLabel =
      typeof cap === "number" ? `${list.length}/${cap}` : String(list.length);
    return (
      <Paper variant="outlined" sx={{ p: 1.25, flex: 1, minWidth: 120 }}>
        <Typography variant="subtitle2" sx={{ mb: 0.75, fontWeight: 700 }}>
          {label}（{countLabel}）
        </Typography>
        {list.length === 0 ? (
          <Typography variant="body2" color="text.secondary">
            —
          </Typography>
        ) : (
          list.map((s) => (
            <Typography key={s.id} variant="body2" sx={{ mb: 0.5 }}>
              {signupDisplayName(s)}
              {s.checked_in_at ? " · 已签到" : ""}
              {s.note ? ` · ${s.note}` : ""}
            </Typography>
          ))
        )}
      </Paper>
    );
  }

  return (
    <Paper sx={{ p: 2.5 }}>
      <Stack direction="row" sx={{ justifyContent: "space-between", alignItems: "center", mb: 1 }}>
        <Typography variant="h6">{title}</Typography>
        <Stack direction="row" spacing={1} sx={{ flexWrap: "wrap" }}>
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
            onClick={() => void (detail ? loadDetail(detail.id) : loadList())}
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
            {guild.flavor}/{foreverRulesetLabel(guild.region_key)}/{guild.realm_name}
            {guild.role ? ` · ${guild.role}` : ""}
            {isPending ? " · 入会申请审核中" : ""}
          </Typography>

          {isPending ? (
            <Typography variant="body2">
              入会审核通过后可查看活动并报名。
            </Typography>
          ) : null}

          {isMember && !detail ? (
            <>
              <Stack
                direction="row"
                sx={{
                  justifyContent: "space-between",
                  alignItems: "center",
                  flexWrap: "wrap",
                  gap: 1,
                }}
              >
                <Typography variant="subtitle1" sx={{ fontWeight: 700 }}>
                  活动
                  {activities.length > 0
                    ? `（${filteredActivities.length}/${activities.length}）`
                    : ""}
                </Typography>
                {canOfficer ? (
                  <Button
                    size="small"
                    variant="contained"
                    onClick={() => navigate("/guild/activities/new")}
                  >
                    创建活动
                  </Button>
                ) : null}
              </Stack>

              <Stack
                direction={{ xs: "column", sm: "row" }}
                spacing={1}
                sx={{ alignItems: { sm: "center" } }}
              >
                <TextField
                  size="small"
                  label="搜索"
                  placeholder="标题 / 地下城 / 开组"
                  value={filterQuery}
                  onChange={(e) => setFilterQuery(e.target.value)}
                  sx={{ flex: 1, minWidth: 160 }}
                />
                <TextField
                  size="small"
                  select
                  label="状态"
                  value={filterStatus}
                  onChange={(e) => setFilterStatus(e.target.value)}
                  sx={{ minWidth: 128 }}
                >
                  {STATUS_FILTER_OPTIONS.map((o) => (
                    <MenuItem key={o.value} value={o.value}>
                      {o.label}
                    </MenuItem>
                  ))}
                </TextField>
                <TextField
                  size="small"
                  select
                  label="分类"
                  value={filterCategory}
                  onChange={(e) =>
                    setFilterCategory(e.target.value as "all" | ActivityCategory)
                  }
                  sx={{ minWidth: 128 }}
                >
                  <MenuItem value="all">全部分类</MenuItem>
                  {CATEGORY_OPTIONS.map((o) => (
                    <MenuItem key={o.value} value={o.value}>
                      {o.label}
                    </MenuItem>
                  ))}
                </TextField>
              </Stack>

              {activities.length === 0 ? (
                <Typography variant="body2" color="text.secondary">
                  暂无活动
                </Typography>
              ) : filteredActivities.length === 0 ? (
                <Typography variant="body2" color="text.secondary">
                  没有符合筛选条件的活动
                </Typography>
              ) : (
                <Stack spacing={1}>
                  {filteredActivities.map((a) => (
                    <Paper
                      key={a.id}
                      variant="outlined"
                      sx={{
                        p: 1.5,
                        cursor: "pointer",
                        "&:hover": { borderColor: "primary.main" },
                      }}
                      onClick={() => void openActivity(a.id)}
                    >
                      <Typography sx={{ fontWeight: 600 }}>{a.title}</Typography>
                      <Typography variant="body2" color="text.secondary">
                        {activityCategoryLabel(a.category)}
                        {a.category === "dungeon" && a.instances?.length
                          ? ` · ${foreverDungeonNames(a.instances).join("、")}`
                          : ""}
                        {a.host_character?.name
                          ? ` · 开组 ${a.host_character.name}`
                          : ""}{" "}
                        · {activityScheduleLabel(a.schedule_mode, a.starts_at)} ·{" "}
                        {activityStatusLabel(a.status)}
                        {a.slots
                          ? ` · T${a.slots.tank}/H${a.slots.healer}/D${a.slots.dps}`
                          : ""}
                      </Typography>
                      {a.description ? (
                        <Typography
                          variant="body2"
                          color="text.secondary"
                          sx={{
                            mt: 0.5,
                            whiteSpace: "pre-wrap",
                            display: "-webkit-box",
                            WebkitLineClamp: 2,
                            WebkitBoxOrient: "vertical",
                            overflow: "hidden",
                          }}
                        >
                          {a.description}
                        </Typography>
                      ) : null}
                    </Paper>
                  ))}
                </Stack>
              )}
            </>
          ) : null}

          {isMember && detail ? (
            <Stack spacing={1.5}>
              <Stack direction="row" spacing={1} sx={{ alignItems: "center" }}>
                <Button size="small" onClick={() => void backToList()}>
                  ← 返回列表
                </Button>
              </Stack>
              <Typography variant="h6">{detail.title}</Typography>
              <Typography variant="body2" color="text.secondary">
                {activityCategoryLabel(detail.category)}
                {detail.category === "dungeon" && detail.instances?.length
                  ? ` · ${foreverDungeonNames(detail.instances).join("、")}`
                  : ""}
                {detail.host_character?.name
                  ? ` · 开组 ${detail.host_character.name}`
                  : ""}{" "}
                · {activityScheduleLabel(detail.schedule_mode, detail.starts_at)}{" "}
                · {activityStatusLabel(detail.status)} · T{slots.tank}/H
                {slots.healer}/D{slots.dps}
              </Typography>
              {detail.description ? (
                <Typography variant="body2" sx={{ whiteSpace: "pre-wrap" }}>
                  {detail.description}
                </Typography>
              ) : null}

              <Stack direction="row" spacing={1} sx={{ flexWrap: "wrap" }}>
                <Button
                  size="small"
                  variant="contained"
                  onClick={() => void signup("signed", "tank")}
                >
                  坦克
                </Button>
                <Button
                  size="small"
                  variant="contained"
                  onClick={() => void signup("signed", "healer")}
                >
                  治疗
                </Button>
                <Button
                  size="small"
                  variant="contained"
                  onClick={() => void signup("signed", "dps")}
                >
                  输出
                </Button>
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
                  请假
                </Button>
                <Button size="small" onClick={() => void checkIn()}>
                  签到
                </Button>
              </Stack>

              <Stack
                direction={{ xs: "column", sm: "row" }}
                spacing={1}
                sx={{ alignItems: "stretch" }}
              >
                {renderSignupCol("坦克", signupColumns.tank, slots.tank)}
                {renderSignupCol("治疗", signupColumns.healer, slots.healer)}
                {renderSignupCol("输出", signupColumns.dps, slots.dps)}
              </Stack>
              <Stack
                direction={{ xs: "column", sm: "row" }}
                spacing={1}
                sx={{ alignItems: "stretch" }}
              >
                {renderSignupCol("替补", signupColumns.backup)}
                {renderSignupCol("不参加", signupColumns.declined)}
              </Stack>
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
