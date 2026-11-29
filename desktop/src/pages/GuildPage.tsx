import { useCallback, useEffect, useMemo, useState } from "react";
import { useNavigate } from "react-router-dom";
import Button from "@mui/material/Button";
import Checkbox from "@mui/material/Checkbox";
import Collapse from "@mui/material/Collapse";
import FormControlLabel from "@mui/material/FormControlLabel";
import MenuItem from "@mui/material/MenuItem";
import Paper from "@mui/material/Paper";
import Stack from "@mui/material/Stack";
import TextField from "@mui/material/TextField";
import Typography from "@mui/material/Typography";
import {
  FOREVER_DUNGEONS,
  foreverDungeonNames,
  foreverRulesetLabel,
} from "@wga/ui";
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

function verificationLabel(status?: string, requested?: boolean) {
  if (status === "verified") return "已认证";
  if (requested) return "认证审核中";
  return "待认证";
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
const DUNGEON_SLOTS: ActivitySlots = { tank: 1, healer: 1, dps: 3 };

export default function GuildPage() {
  const { config, refresh } = useConfig();
  const navigate = useNavigate();
  const guildId = config?.guild_id || "";
  const [guild, setGuild] = useState<GuildDetail | null>(null);
  const [activities, setActivities] = useState<GuildActivity[]>([]);
  const [apps, setApps] = useState<JoinApp[]>([]);
  const [detail, setDetail] = useState<ActivityDetail | null>(null);
  const [msg, setMsg] = useState("");
  const [actTitle, setActTitle] = useState("");
  const [actStarts, setActStarts] = useState("");
  const [actDesc, setActDesc] = useState("");
  const [actCategory, setActCategory] = useState<ActivityCategory>("dungeon");
  const [actInstances, setActInstances] = useState<string[]>([]);
  const [actSlots, setActSlots] = useState<ActivitySlots>({ ...DUNGEON_SLOTS });
  const [busy, setBusy] = useState(false);
  const [adminOpen, setAdminOpen] = useState(false);

  const membership = guild?.membership || config?.guild_membership || "";
  const isMember = membership === "member";
  const isPending = membership === "pending_join";
  const canOfficer = isMember && roleAtLeast(guild?.role, "officer");
  const canOwner = isMember && roleAtLeast(guild?.role, "owner");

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
      setMsg("");
    } catch (e) {
      setMsg(String(e));
      pushLog("error", "加载活动详情失败: " + String(e));
    } finally {
      setBusy(false);
    }
  }, []);

  useEffect(() => {
    void loadList();
  }, [loadList]);

  const title = useMemo(() => {
    if (!guild?.name) return config?.guild_name || "公会";
    if (isPending) return `${guild.name}（待审核）`;
    return guild.name;
  }, [guild, config?.guild_name, isPending]);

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

  async function requestVerify() {
    if (!guildId) return;
    try {
      await api.requestGuildVerification(guildId, "");
      await loadList();
    } catch (e) {
      window.alert("申请认证失败: " + e);
    }
  }

  async function decideJoin(appId: string, decision: "approve" | "reject") {
    await api.decideJoinApplication(guildId, appId, decision);
    await loadList();
  }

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

  async function createActivity() {
    if (!actTitle.trim() || !actStarts.trim()) {
      window.alert("请填写标题与开始时间");
      return;
    }
    if (actCategory === "dungeon" && actInstances.length === 0) {
      window.alert("请至少选择一个地下城");
      return;
    }
    const iso = new Date(actStarts).toISOString();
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
      actCategory === "dungeon" ? actInstances : []
    );
    setActTitle("");
    setActDesc("");
    setActStarts("");
    setActCategory("dungeon");
    setActInstances([]);
    setActSlots({ ...DUNGEON_SLOTS });
    await loadList();
  }

  async function openActivity(id: string) {
    await loadDetail(id);
  }

  async function backToList() {
    setDetail(null);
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
        <Stack direction="row" spacing={1}>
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
            {guild.flavor}/{foreverRulesetLabel(guild.region_key)}/{guild.realm_name} ·{" "}
            {verificationLabel(guild.verification_status, guild.verification_requested)}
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
              <Typography variant="subtitle1" sx={{ fontWeight: 700 }}>
                活动
              </Typography>

              {canOfficer ? (
                <Paper variant="outlined" sx={{ p: 1.5 }}>
                  <Typography variant="body2" sx={{ mb: 1, fontWeight: 600 }}>
                    创建活动
                  </Typography>
                  <Stack spacing={1}>
                    <TextField
                      size="small"
                      label="活动标题"
                      value={actTitle}
                      onChange={(e) => setActTitle(e.target.value)}
                    />
                    <TextField
                      size="small"
                      select
                      label="分类"
                      value={actCategory}
                      onChange={(e) =>
                        setCategory(e.target.value as ActivityCategory)
                      }
                    >
                      {CATEGORY_OPTIONS.map((o) => (
                        <MenuItem key={o.value} value={o.value}>
                          {o.label}
                        </MenuItem>
                      ))}
                    </TextField>
                    {actCategory === "dungeon" ? (
                      <Paper
                        variant="outlined"
                        sx={{
                          p: 1,
                          maxHeight: 220,
                          overflow: "auto",
                          bgcolor: "action.hover",
                        }}
                      >
                        <Stack
                          direction="row"
                          sx={{
                            justifyContent: "space-between",
                            alignItems: "center",
                            mb: 0.5,
                            px: 0.5,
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
                            <Button
                              size="small"
                              onClick={() => setActInstances([])}
                            >
                              清空
                            </Button>
                          </Stack>
                        </Stack>
                        <Stack>
                          {FOREVER_DUNGEONS.map((d) => (
                            <FormControlLabel
                              key={d.id}
                              sx={{
                                m: 0,
                                px: 0.5,
                                py: 0.15,
                                "& .MuiFormControlLabel-label": {
                                  fontSize: "0.85rem",
                                },
                              }}
                              control={
                                <Checkbox
                                  size="small"
                                  checked={actInstances.includes(d.id)}
                                  onChange={() => toggleInstance(d.id)}
                                />
                              }
                              label={`${d.name}（${d.level}）`}
                            />
                          ))}
                        </Stack>
                      </Paper>
                    ) : null}
                    <TextField
                      size="small"
                      label="开始时间"
                      type="datetime-local"
                      value={actStarts}
                      onChange={(e) => setActStarts(e.target.value)}
                      slotProps={{ inputLabel: { shrink: true } }}
                    />
                    <TextField
                      size="small"
                      label="说明"
                      value={actDesc}
                      onChange={(e) => setActDesc(e.target.value)}
                      multiline
                      minRows={2}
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
                    <Button
                      size="small"
                      variant="contained"
                      sx={{ alignSelf: "flex-start" }}
                      onClick={() => void createActivity()}
                    >
                      创建
                    </Button>
                  </Stack>
                </Paper>
              ) : null}

              {activities.length === 0 ? (
                <Typography variant="body2" color="text.secondary">
                  暂无活动
                </Typography>
              ) : (
                <Stack spacing={1}>
                  {activities.map((a) => (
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
                          : ""}{" "}
                        · {new Date(a.starts_at).toLocaleString()} ·{" "}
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
                  : ""}{" "}
                · {new Date(detail.starts_at).toLocaleString()} ·{" "}
                {activityStatusLabel(detail.status)} · T{slots.tank}/H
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

          {isMember && (canOwner || canOfficer) ? (
            <div>
              <Button size="small" onClick={() => setAdminOpen((v) => !v)}>
                {adminOpen ? "收起管理" : "管理"}
              </Button>
              <Collapse in={adminOpen}>
                <Stack spacing={1.5} sx={{ mt: 1 }}>
                  {canOwner && guild.verification_status !== "verified" ? (
                    <Stack direction="row" spacing={1} sx={{ alignItems: "center" }}>
                      <Typography variant="body2">
                        {guild.verification_requested
                          ? "已提交公会认证申请，等待平台管理员终审"
                          : "公会尚未认证"}
                      </Typography>
                      {!guild.verification_requested ? (
                        <Button
                          size="small"
                          variant="contained"
                          onClick={() => void requestVerify()}
                        >
                          申请认证
                        </Button>
                      ) : null}
                    </Stack>
                  ) : null}

                  {canOfficer ? (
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
                  ) : null}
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
