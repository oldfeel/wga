import { useCallback, useEffect, useMemo, useState } from "react";
import { useNavigate } from "react-router-dom";
import Button from "@mui/material/Button";
import FormControl from "@mui/material/FormControl";
import InputLabel from "@mui/material/InputLabel";
import MenuItem from "@mui/material/MenuItem";
import Select from "@mui/material/Select";
import Stack from "@mui/material/Stack";
import {
  FOREVER_RULESETS,
  coerceForeverRegionKey,
  foreverRulesetLabel,
} from "@wga/ui";
import { useConfig } from "../config";
import { pushLog } from "../log";
import { guildInfoText, snapGuildKey } from "../snapshot";
import { api } from "../tauri";
import type {
  JoinApp,
  MyGuild,
  PendingClaim,
  PendingGuild,
  SnapshotPayload,
} from "../types";

const FOREVER_RULESET_LS = "wga.foreverRuleset";

function loadRememberedRuleset() {
  try {
    return coerceForeverRegionKey(localStorage.getItem(FOREVER_RULESET_LS) || "");
  } catch {
    return "UNKNOWN";
  }
}

function rememberRuleset(region: string) {
  try {
    localStorage.setItem(FOREVER_RULESET_LS, region);
  } catch {
    /* ignore */
  }
}

function verificationLabel(status?: string) {
  if (status === "verified") return "已认证";
  if (status === "rejected") return "已拒绝";
  return "待认证";
}

export default function GuildPanel({ snap }: { snap: SnapshotPayload | null }) {
  const { config, refresh } = useConfig();
  const navigate = useNavigate();
  const [guilds, setGuilds] = useState<MyGuild[]>([]);
  const [apps, setApps] = useState<JoinApp[]>([]);
  const [appsGuildId, setAppsGuildId] = useState("");
  const [adminGuilds, setAdminGuilds] = useState<PendingGuild[] | null>(null);
  const [adminClaims, setAdminClaims] = useState<PendingClaim[]>([]);
  const [msg, setMsg] = useState("");
  const [busy, setBusy] = useState(false);
  const snapKey = useMemo(() => snapGuildKey(snap), [snap]);
  const snapRegion = snapKey?.region_key || "UNKNOWN";
  const [regionKey, setRegionKey] = useState(() => {
    const fromSnap = coerceForeverRegionKey(snapRegion);
    if (fromSnap !== "UNKNOWN") return fromSnap;
    return loadRememberedRuleset();
  });

  useEffect(() => {
    const fromSnap = coerceForeverRegionKey(snapRegion);
    if (fromSnap !== "UNKNOWN") {
      setRegionKey(fromSnap);
      return;
    }
    const remembered = loadRememberedRuleset();
    if (remembered !== "UNKNOWN") setRegionKey(remembered);
  }, [snapRegion]);

  const reload = useCallback(async () => {
    try {
      const me = await api.me();
      const cfg = await refresh();
      const list = me.guilds || [];
      setGuilds(list);
      const current = list.find((g) => g.id === cfg?.guild_id);
      if (
        cfg?.guild_id &&
        current &&
        (current.role === "owner" || current.role === "officer")
      ) {
        try {
          const data = await api.listJoinApplications(cfg.guild_id);
          setApps(data.applications || []);
          setAppsGuildId(cfg.guild_id);
        } catch {
          setApps([]);
          setAppsGuildId("");
        }
      } else {
        setApps([]);
        setAppsGuildId("");
      }
      if (me.user?.is_admin) {
        try {
          const gdata = await api.adminListGuilds();
          const cdata = await api.adminListClaims();
          setAdminGuilds(gdata.guilds || []);
          setAdminClaims(cdata.applications || []);
        } catch {
          setAdminGuilds(null);
          setAdminClaims([]);
        }
      } else {
        setAdminGuilds(null);
        setAdminClaims([]);
      }
    } catch {
      setGuilds([]);
      setApps([]);
      setAppsGuildId("");
      setAdminGuilds(null);
      setAdminClaims([]);
    }
  }, [refresh]);

  useEffect(() => {
    void reload();
  }, [reload, config?.has_token, config?.username]);

  const runEnsure = useCallback(
    async (pickedRegion?: string) => {
      const key = snapGuildKey(snap);
      if (!key?.guild_name || !key.realm_name) {
        setMsg("需要带公会字段的本地快照（升级插件后重新 /wga）");
        return;
      }
      if (!config?.has_token) {
        setMsg("请先登录");
        return;
      }
      const region =
        key.flavor === "forever"
          ? coerceForeverRegionKey(pickedRegion ?? regionKey)
          : (pickedRegion ?? regionKey).trim() || key.region_key;
      if (key.flavor === "forever" && region === "UNKNOWN") {
        setMsg("请先选择无限服规则集（普通 / PvP / …），再关联公会");
        return;
      }
      setBusy(true);
      try {
        rememberRuleset(region);
        const r = await api.ensureGuild({
          flavor: key.flavor,
          regionKey: region,
          realmName: key.realm_name,
          guildName: key.guild_name,
          isLeader: key.is_leader,
          characterName: key.character_name,
        });
        await reload();
        if (r.membership === "pending_join") {
          setMsg(`已提交入会申请「${r.name}」，等待官员审核`);
        } else {
          setMsg(`已关联公会「${r.name}」`);
        }
      } catch (e) {
        const raw = String(e);
        const notFound =
          /guild_not_found|does not exist|wait for guild master/i.test(raw);
        setMsg(
          notFound
            ? "云端还没有这个公会。需要游戏会长先用会长角色关联一次；若你是会长但插件未标会长，可再点一次「按快照关联公会」。"
            : "关联失败: " + raw
        );
        pushLog("error", "ensure 公会失败: " + raw);
      } finally {
        setBusy(false);
      }
    },
    [snap, config?.has_token, regionKey, reload]
  );

  async function onSelect(g: MyGuild) {
    try {
      await api.selectGuild(g.id, g.name, "member");
      await reload();
    } catch (e) {
      pushLog("error", String(e));
    }
  }

  async function decideJoin(appId: string, decision: "approve" | "reject") {
    if (!appsGuildId) return;
    await api.decideJoinApplication(appsGuildId, appId, decision);
    await reload();
  }

  async function verifyGuild(guildId: string, decision: "verify" | "reject") {
    await api.adminVerifyGuild(guildId, decision, "");
    await reload();
  }

  async function decideClaim(appId: string, decision: "approve" | "reject") {
    await api.adminDecideClaim(appId, decision);
    await reload();
  }

  const membershipHint =
    config?.guild_membership === "pending_join"
      ? "（待审核）"
      : config?.guild_membership === "member"
        ? ""
        : "";
  const currentLabel = config?.guild_name
    ? `${config.guild_name}${membershipHint}`
    : config?.guild_id || "未选择";
  const effectiveRegion = coerceForeverRegionKey(regionKey);
  const needsRuleset =
    !!snapKey?.guild_name &&
    snapKey.flavor === "forever" &&
    effectiveRegion === "UNKNOWN" &&
    !config?.guild_name;

  return (
    <section className="card">
      <h2>公会</h2>
      <p>
        当前：
        <strong
          style={{
            cursor: config?.guild_id ? "pointer" : "default",
            textDecoration: config?.guild_id ? "underline" : "none",
          }}
          onClick={() => {
            if (config?.guild_id) navigate("/guild");
          }}
        >
          {currentLabel}
        </strong>
      </p>
      {needsRuleset ? (
        <p className="hint" style={{ color: "var(--mui-palette-warning-main, #b26a00)" }}>
          快照里有公会「{snapKey?.guild_name}」，但规则集未知。先选规则集（与游戏内一致），会自动关联。
        </p>
      ) : null}
      <div id="guildList">
        {guilds.map((g) => (
          <button
            key={g.id}
            type="button"
            className={g.id === config?.guild_id ? "active" : undefined}
            onClick={() => void onSelect(g)}
          >
            {g.name} · {g.role} · {verificationLabel(g.verification_status)}
          </button>
        ))}
      </div>
      <div className="hint" style={{ marginTop: 10 }}>
        {guildInfoText(snap)}
      </div>
      <FormControl size="small" sx={{ mt: 1.25, minWidth: 220 }}>
        <InputLabel id="forever-ruleset-label">无限服规则集</InputLabel>
        <Select
          labelId="forever-ruleset-label"
          label="无限服规则集"
          value={effectiveRegion}
          onChange={(e) => {
            const next = coerceForeverRegionKey(String(e.target.value));
            setRegionKey(next);
            rememberRuleset(next);
            if (next !== "UNKNOWN") void runEnsure(next);
          }}
        >
          {FOREVER_RULESETS.map((r) => (
            <MenuItem key={r.value} value={r.value}>
              {r.label}
              {r.value !== "UNKNOWN" ? ` (${r.value})` : ""}
            </MenuItem>
          ))}
        </Select>
      </FormControl>
      <p className="hint" style={{ marginTop: 6 }}>
        插件常读不出规则集（显示「{foreverRulesetLabel(snapRegion)}」）。以这里选择为准，须与游戏内一致。
      </p>
      <Stack direction="row" spacing={1} sx={{ mt: 1, flexWrap: "wrap" }}>
        <Button
          variant="contained"
          disabled={busy}
          onClick={() => void runEnsure()}
        >
          {busy ? "关联中…" : "按快照关联公会"}
        </Button>
        {config?.guild_id ? (
          <Button variant="outlined" onClick={() => navigate("/guild")}>
            打开公会页
          </Button>
        ) : null}
      </Stack>
      {msg ? <p className="hint">{msg}</p> : <p className="hint" />}
      {apps.length ? (
        <div style={{ marginTop: 12 }}>
          <h3>入会申请</h3>
          {apps.map((a) => (
            <Stack
              key={a.id}
              direction="row"
              spacing={1}
              sx={{ mb: 0.75, alignItems: "center" }}
            >
              <span style={{ flex: 1 }}>
                {a.display_name || a.username}
                {a.message ? " · " + a.message : ""}
              </span>
              <Button size="small" onClick={() => void decideJoin(a.id, "approve")}>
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
          ))}
        </div>
      ) : null}
      {adminGuilds ? (
        <div style={{ marginTop: 12 }}>
          <h3>平台管理</h3>
          <div>
            <strong>待认证公会</strong>
            {adminGuilds.map((g) => (
              <Stack
                key={g.id}
                direction="row"
                spacing={1}
                sx={{ mt: 0.75, alignItems: "center" }}
              >
                <span style={{ flex: 1 }}>
                  {g.flavor}/
                  {g.flavor === "forever"
                    ? foreverRulesetLabel(g.region_key)
                    : g.region_key}
                  /{g.realm_name} · {g.name}
                  {g.created_by ? " · @" + g.created_by : ""}
                </span>
                <Button size="small" onClick={() => void verifyGuild(g.id, "verify")}>
                  认证
                </Button>
                <Button
                  size="small"
                  variant="outlined"
                  onClick={() => void verifyGuild(g.id, "reject")}
                >
                  拒绝
                </Button>
              </Stack>
            ))}
            {adminGuilds.length === 0 ? <p className="muted">无待认证公会</p> : null}
          </div>
          <div style={{ marginTop: 8 }}>
            <strong>待审认领</strong>
            {adminClaims.map((a) => (
              <Stack
                key={a.id}
                direction="row"
                spacing={1}
                sx={{ mt: 0.75, alignItems: "center" }}
              >
                <span style={{ flex: 1 }}>
                  {a.guild_name} · @{a.username}
                  {a.character_name ? " · " + a.character_name : ""}
                </span>
                <Button size="small" onClick={() => void decideClaim(a.id, "approve")}>
                  通过
                </Button>
                <Button
                  size="small"
                  variant="outlined"
                  onClick={() => void decideClaim(a.id, "reject")}
                >
                  拒绝
                </Button>
              </Stack>
            ))}
            {adminClaims.length === 0 ? <p className="muted">无待审认领</p> : null}
          </div>
        </div>
      ) : null}
    </section>
  );
}
