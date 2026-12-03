import { useCallback, useEffect, useRef, useState } from "react";
import { useNavigate, useParams } from "react-router-dom";
import Button from "@mui/material/Button";
import FormControl from "@mui/material/FormControl";
import FormControlLabel from "@mui/material/FormControlLabel";
import InputLabel from "@mui/material/InputLabel";
import Link from "@mui/material/Link";
import MenuItem from "@mui/material/MenuItem";
import Select from "@mui/material/Select";
import Stack from "@mui/material/Stack";
import Switch from "@mui/material/Switch";
import Typography from "@mui/material/Typography";
import {
  FOREVER_RULESETS,
  coerceForeverRegionKey,
  foreverRulesetLabel,
} from "@wga/ui";
import LogPanel from "../components/LogPanel";
import SnapshotView from "../components/SnapshotView";
import { useConfig } from "../config";
import {
  buildCharacterGuildKey,
  isGuildRegionUnknown,
  resolveGuildRegionKey,
  syncGuildForCharacter,
  syncKeyString,
} from "../guildSync";
import { bindHomeRefresh } from "../homeRefresh";
import { iconStats, resetIconSession, whenIconsIdle } from "../icons";
import { pushLog } from "../log";
import { api, listen } from "../tauri";
import type { LocalCharacter, SnapshotPayload } from "../types";

export default function CharacterPage() {
  const { characterId: idParam } = useParams();
  const characterId = Number(idParam);
  const navigate = useNavigate();
  const { config, refresh: refreshConfig } = useConfig();
  const [meta, setMeta] = useState<LocalCharacter | null>(null);
  const [snap, setSnap] = useState<SnapshotPayload | null>(null);
  const [status, setStatus] = useState<"loading" | "ready" | "error">("loading");
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  const [epoch, setEpoch] = useState(0);
  const started = useRef(0);
  const skipNextActiveLoad = useRef(false);
  const lastEnsureKey = useRef("");

  const applyPayload = useCallback((payload: SnapshotPayload) => {
    const equip = payload.equipment || [];
    const withFid = equip.filter((e) => Number(e.icon_file_id) > 0).length;
    pushLog(
      "info",
      `快照已读 · 装备 ${equip.length} · 有fileId ${withFid} · 插件 ${payload.addon_version || "?"}`
    );
    setSnap(payload);
    setError("");
    setStatus("ready");
    setEpoch((n) => n + 1);
  }, []);

  const load = useCallback(async () => {
    if (!Number.isFinite(characterId) || characterId <= 0) {
      setStatus("error");
      setError("无效角色");
      return;
    }
    setStatus((s) => (s === "ready" ? s : "loading"));
    started.current = performance.now();
    resetIconSession();
    try {
      const [list, data] = await Promise.all([
        api.listLocalCharacters(),
        api.getLocalCharacterSnapshot(characterId),
      ]);
      const row =
        (list.characters || []).find((c) => c.id === characterId) || null;
      setMeta(row);
      applyPayload(data.payload || {});
      await api.setActiveCharacter(characterId);
      await refreshConfig();
    } catch (e) {
      setStatus("error");
      setError(String(e));
      pushLog("error", "加载角色详情失败: " + String(e));
    }
  }, [characterId, applyPayload, refreshConfig]);

  useEffect(() => {
    void load();
  }, [load]);

  useEffect(() => {
    lastEnsureKey.current = "";
  }, [characterId]);

  useEffect(() => {
    if (!epoch) return;
    const t0 = started.current;
    let cancel = false;
    whenIconsIdle().then(() => {
      if (cancel) return;
      const s = iconStats();
      pushLog(
        "info",
        `图标完成 ok=${s.ok} fail=${s.fail} skip=${s.skip} · ${Math.round(performance.now() - t0)}ms`
      );
    });
    return () => {
      cancel = true;
    };
  }, [epoch]);

  useEffect(() => {
    let dead = false;
    const offs: Array<() => void> = [];
    listen<{ active?: number }>("wga-characters-changed", async (p) => {
      if (skipNextActiveLoad.current) {
        skipNextActiveLoad.current = false;
        return;
      }
      if (p?.active == null) return;
      if (p.active !== characterId) {
        navigate(`/character/${p.active}`);
        return;
      }
      try {
        started.current = performance.now();
        resetIconSession();
        const [list, data] = await Promise.all([
          api.listLocalCharacters(),
          api.getLocalCharacterSnapshot(p.active),
        ]);
        setMeta(
          (list.characters || []).find((c) => c.id === p.active) || null
        );
        applyPayload(data.payload || {});
      } catch (e) {
        pushLog("error", "加载角色失败: " + String(e));
      }
    }).then((off) => {
      if (dead) off();
      else offs.push(off);
    });
    return () => {
      dead = true;
      offs.forEach((o) => o());
    };
  }, [applyPayload, characterId, navigate]);

  useEffect(() => {
    bindHomeRefresh(async (path) => {
      try {
        skipNextActiveLoad.current = true;
        await api.getLocalSnapshot();
        await load();
      } catch (e) {
        setStatus((s) => (s === "ready" ? s : "error"));
        setError(String(e));
        pushLog("error", "刷新失败: " + String(e));
        return;
      }
      try {
        await api.uploadPath(path);
      } catch (err) {
        pushLog("error", String(err));
      }
    });
    return () => bindHomeRefresh(null);
  }, [load]);

  useEffect(() => {
    if (!config?.has_token) return;
    const key = buildCharacterGuildKey(meta, snap);
    if (!key?.guild_name || !key.realm_name) return;
    const region = resolveGuildRegionKey(key, config);
    // UNKNOWN 不自动关联，避免串会
    if (key.flavor === "forever" && (!region || region === "UNKNOWN")) {
      return;
    }
    const ensureKey = syncKeyString(characterId, key, region);
    if (lastEnsureKey.current === ensureKey) return;
    let cancelled = false;
    (async () => {
      try {
        const r = await syncGuildForCharacter({
          key,
          config,
          refreshConfig,
          allowEnsure: true,
        });
        if (cancelled) return;
        lastEnsureKey.current = ensureKey;
        if (r?.switched) {
          pushLog("info", `已切换公会「${r.name}」`);
        }
      } catch (e) {
        if (cancelled) return;
        pushLog("warn", "自动关联公会跳过: " + String(e));
      }
    })();
    return () => {
      cancelled = true;
    };
  }, [
    characterId,
    meta,
    snap,
    config?.has_token,
    config?.guild_id,
    config?.forever_region_key,
    refreshConfig,
  ]);

  async function openCharacterGuild() {
    const key = buildCharacterGuildKey(meta, snap);
    if (!key?.guild_name) {
      pushLog("warn", "当前角色快照无公会信息");
      return;
    }
    if (!config?.has_token) {
      navigate("/login");
      return;
    }
    if (isGuildRegionUnknown(key, config)) {
      const tip = "规则集未知，请先选择规则集后再进入公会";
      pushLog("warn", tip);
      setError(tip);
      return;
    }
    setBusy(true);
    try {
      const r = await syncGuildForCharacter({
        key,
        config,
        refreshConfig,
        allowEnsure: true,
      });
      if (!r?.id) {
        throw new Error("未能切换到该角色公会（可能尚未在云端关联）");
      }
      lastEnsureKey.current = syncKeyString(
        characterId,
        key,
        resolveGuildRegionKey(key, config)
      );
      navigate(`/guild?guild=${encodeURIComponent(r.id)}`);
    } catch (e) {
      pushLog("error", "打开公会失败: " + String(e));
      setError(String(e));
    } finally {
      setBusy(false);
    }
  }

  async function onRefresh() {
    if (busy) return;
    setBusy(true);
    try {
      skipNextActiveLoad.current = true;
      await api.getLocalSnapshot();
      await load();
    } catch (e) {
      setError(String(e));
      pushLog("error", "刷新失败: " + String(e));
    } finally {
      setBusy(false);
    }
  }

  async function onUpload() {
    try {
      await api.setActiveCharacter(characterId);
      // 已登录时尽量同步当前公会；未登录也可直接按快照公会匿名上传
      const key = buildCharacterGuildKey(meta, snap);
      if (key?.guild_name && config?.has_token) {
        try {
          await syncGuildForCharacter({
            key,
            config,
            refreshConfig,
            allowEnsure: true,
          });
        } catch (e) {
          pushLog("warn", "同步公会跳过，继续上传: " + String(e));
        }
      }
      await api.uploadNow();
      await refreshConfig();
      pushLog("ok", "已上传当前角色快照");
    } catch (e) {
      pushLog("error", String(e));
    }
  }

  async function onPickRuleset(nextRaw: string) {
    const next = coerceForeverRegionKey(nextRaw);
    if (next === "UNKNOWN") return;
    try {
      await api.setForeverRegionKey(next);
      try {
        localStorage.setItem("wga.foreverRuleset", next);
      } catch {
        /* ignore */
      }
      await refreshConfig();
      await load();
      pushLog("ok", `已选择规则集 ${foreverRulesetLabel(next)}`);
    } catch (e) {
      pushLog("error", "保存规则集失败: " + String(e));
    }
  }

  const globalAutoOn = !!config?.auto_upload;
  const charAutoOn =
    meta?.visibility !== "private" && meta?.upload_enabled !== false;
  const charPrivate = meta?.visibility === "private";

  async function onToggleCharAutoUpload(next: boolean) {
    if (charPrivate) {
      window.alert("隐私角色不能开启自动上传，请先改为公开");
      return;
    }
    if (next && !globalAutoOn) {
      window.alert("请先在「设置 → 全局连接」中打开自动上传");
    }
    try {
      const visibility =
        meta?.visibility === "private" ? "private" : "guild";
      await api.setLocalCharacterPrivacy(characterId, visibility, next);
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
              (s.name || "").trim().toLowerCase() ===
                (meta?.name || "").trim().toLowerCase() &&
              (!s.realm ||
                !meta?.realm ||
                (s.realm || "").trim().toLowerCase() ===
                  meta.realm.trim().toLowerCase())
          );
          if (hit) {
            await api.patchCharacterSettings(guildId, hit.id, {
              visibility,
              hidden: false,
              uploadEnabled: next,
            });
          }
        } catch (e) {
          pushLog("warn", "云端角色设置同步失败: " + String(e));
        }
      }
      await load();
      pushLog(
        "ok",
        next
          ? globalAutoOn
            ? "已开启本角色自动上传"
            : "已开启本角色自动上传（仍需在设置中打开全局自动上传才会实际上传）"
          : "已关闭本角色自动上传"
      );
    } catch (e) {
      pushLog("error", "保存角色自动上传失败: " + String(e));
    }
  }

  const name =
    meta?.name ||
    snap?.character?.name ||
    (Number.isFinite(characterId) ? `角色 #${characterId}` : "角色");
  const flavor = meta?.flavor || "forever";
  const flavorLabel =
    flavor === "forever"
      ? "无限"
      : flavor === "classic"
        ? "怀旧"
        : flavor === "retail"
          ? "正式"
          : flavor;
  const rawRegion = (meta?.region_key || "").toUpperCase();
  const savedRegion = (config?.forever_region_key || "").toUpperCase();
  const regionKey =
    rawRegion && rawRegion !== "UNKNOWN"
      ? rawRegion
      : savedRegion && savedRegion !== "UNKNOWN"
        ? savedRegion
        : "";
  const realm = meta?.realm || snap?.character?.realm || "";
  const rulesetPart =
    flavor === "forever"
      ? regionKey
        ? foreverRulesetLabel(regionKey)
        : ""
      : regionKey;
  const needRulesetPick = flavor === "forever" && !regionKey;
  const regionRealm = [rulesetPart, realm].filter(Boolean).join("/");
  const guild = meta?.guild_name || snap?.guild?.name || "";
  const classSpec = [
    meta?.class || snap?.character?.class,
    meta?.spec || snap?.character?.spec,
  ]
    .filter(Boolean)
    .join(" · ");
  const sep = (
    <Typography
      component="span"
      sx={{ fontWeight: 700, mx: 0.75, opacity: 0.45 }}
    >
      ·
    </Typography>
  );

  return (
    <>
      <Stack
        direction="row"
        sx={{
          justifyContent: "space-between",
          alignItems: "center",
          mb: 1,
          gap: 1,
        }}
      >
        <div>
          <Stack
            direction="row"
            sx={{ alignItems: "center", flexWrap: "wrap", rowGap: 0.5 }}
          >
            <Typography variant="h6" sx={{ fontWeight: 700 }}>
              {flavorLabel}
            </Typography>
            {sep}
            {needRulesetPick ? (
              <Stack direction="row" sx={{ alignItems: "center" }}>
                <FormControl size="small" sx={{ minWidth: 148 }}>
                  <InputLabel id="char-ruleset-label">规则集</InputLabel>
                  <Select
                    labelId="char-ruleset-label"
                    label="规则集"
                    value="UNKNOWN"
                    onChange={(e) => void onPickRuleset(String(e.target.value))}
                  >
                    {FOREVER_RULESETS.map((r) => (
                      <MenuItem
                        key={r.value}
                        value={r.value}
                        disabled={r.value === "UNKNOWN"}
                      >
                        {r.label}
                        {r.value !== "UNKNOWN" ? ` (${r.value})` : ""}
                      </MenuItem>
                    ))}
                  </Select>
                </FormControl>
                {realm ? (
                  <Typography variant="h6" sx={{ fontWeight: 700, ml: 0.5 }}>
                    /{realm}
                  </Typography>
                ) : null}
              </Stack>
            ) : (
              <Typography variant="h6" sx={{ fontWeight: 700 }}>
                {regionRealm || "—"}
              </Typography>
            )}
            {sep}
            <Typography variant="h6" sx={{ fontWeight: 700 }}>
              {name}
            </Typography>
            {guild ? (
              <>
                {sep}
                {config?.has_token && !needRulesetPick ? (
                  <Link
                    component="button"
                    type="button"
                    variant="h6"
                    underline="always"
                    onClick={() => {
                      if (!busy) void openCharacterGuild();
                    }}
                    sx={{
                      fontWeight: 700,
                      cursor: busy ? "wait" : "pointer",
                      border: 0,
                      background: "none",
                      p: 0,
                      font: "inherit",
                      color: "primary.main",
                      "&:hover": { color: "primary.dark" },
                    }}
                  >
                    {guild}
                  </Link>
                ) : (
                  <Typography
                    variant="h6"
                    sx={{
                      fontWeight: 700,
                      color: needRulesetPick ? "text.secondary" : undefined,
                    }}
                    title={
                      needRulesetPick
                        ? "规则集未知，选择后再进入公会"
                        : undefined
                    }
                  >
                    {guild}
                  </Typography>
                )}
              </>
            ) : null}
          </Stack>
          {classSpec ? (
            <Typography variant="body2" color="text.secondary">
              {classSpec}
            </Typography>
          ) : null}
          {needRulesetPick ? (
            <Typography variant="caption" color="text.secondary">
              插件未读出规则集，请在上方选择（与游戏内一致）；选好前不可进入公会
            </Typography>
          ) : null}
        </div>
        <Stack
          direction="row"
          spacing={1}
          sx={{ alignItems: "center", flexWrap: "wrap" }}
        >
          <Button
            size="small"
            variant="outlined"
            disabled={busy}
            onClick={() => void onRefresh()}
          >
            {busy ? "刷新中…" : "刷新"}
          </Button>
          <Button
            size="small"
            variant="contained"
            onClick={() => void onUpload()}
          >
            上传
          </Button>
        </Stack>
      </Stack>

      <Stack
        direction="row"
        spacing={1.5}
        sx={{ alignItems: "center", flexWrap: "wrap", mb: 1.25 }}
      >
        <FormControlLabel
          control={
            <Switch
              size="small"
              checked={charAutoOn}
              disabled={charPrivate}
              onChange={(e) => void onToggleCharAutoUpload(e.target.checked)}
            />
          }
          label="本角色自动上传"
        />
        <Typography variant="caption" color="text.secondary">
          {charPrivate
            ? "隐私角色不可自动上传"
            : !globalAutoOn
              ? "全局自动上传未开：请到「设置 → 全局连接」打开后才会上传"
              : "全局已开；监听 WGA.lua，稳定 30 秒后上传当前角色"}
        </Typography>
      </Stack>

      <section className="card">
        <h2>本地快照</h2>
        <p className="hint">
          刷新会读取插件 SavedVariables 并写入本机库。侧栏切换角色只读库，不要求重进游戏。
        </p>
        {status === "loading" && !snap ? (
          <div className="muted">正在读取…</div>
        ) : null}
        {status === "error" && !snap ? (
          <div className="error">{error || "读取失败"}</div>
        ) : null}
        {snap ? (
          <SnapshotView payload={snap} epoch={epoch} />
        ) : status === "ready" ? (
          <div className="muted">暂无快照（请在游戏内 /wga 后点刷新）</div>
        ) : null}
      </section>
      <LogPanel />
    </>
  );
}
