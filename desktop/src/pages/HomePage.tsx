import { useCallback, useEffect, useRef, useState } from "react";
import Button from "@mui/material/Button";
import Stack from "@mui/material/Stack";
import { coerceForeverRegionKey } from "@wga/ui";
import GuildPanel from "../components/GuildPanel";
import LogPanel from "../components/LogPanel";
import SnapshotView from "../components/SnapshotView";
import { useConfig } from "../config";
import { bindHomeRefresh } from "../homeRefresh";
import { iconStats, resetIconSession, whenIconsIdle } from "../icons";
import { pushLog } from "../log";
import { snapGuildKey } from "../snapshot";
import { api, listen } from "../tauri";
import type { SnapshotPayload } from "../types";

export default function HomePage() {
  const { config, refresh: refreshConfig } = useConfig();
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
    if (!equip.length && !payload.character) {
      pushLog("warn", "快照 payload 为空，请检查 SavedVariables /wga");
    }
    setSnap(payload);
    setError("");
    setStatus("ready");
    setEpoch((n) => n + 1);
    pushLog("info", "纸娃娃已渲染 · 图标队列已挂起");
  }, []);

  const loadActiveFromDb = useCallback(async () => {
    const cfg = await refreshConfig();
    const id = cfg?.active_character_id;
    if (id == null) {
      setStatus((s) => (s === "ready" ? s : "error"));
      setError("无选中角色");
      return;
    }
    resetIconSession();
    const data = await api.getLocalCharacterSnapshot(id);
    applyPayload(data.payload || {});
  }, [applyPayload, refreshConfig]);

  const refreshSnapshot = useCallback(async () => {
    const t0 = performance.now();
    started.current = t0;
    setStatus((s) => (s === "ready" ? s : "loading"));
    pushLog("info", "刷新开始（ingest SV → SQLite）…");
    resetIconSession();
    skipNextActiveLoad.current = true;
    const data = await Promise.race([
      api.getLocalSnapshot(),
      new Promise<never>((_, rej) =>
        setTimeout(() => rej(new Error("读取快照超时（30s），请再点刷新")), 30_000)
      ),
    ]);
    pushLog(
      "info",
      `invoke 返回 keys=${data ? Object.keys(data as object).join(",") : "(null)"} · ${Math.round(performance.now() - t0)}ms`
    );
    const payload = (data && data.payload) || (data as unknown as SnapshotPayload) || {};
    applyPayload(payload);
    await refreshConfig();
  }, [applyPayload, refreshConfig]);

  useEffect(() => {
    if (!epoch) return;
    const t0 = started.current;
    let cancel = false;
    whenIconsIdle().then(() => {
      if (cancel) return;
      const s = iconStats();
      pushLog(
        "info",
        `图标完成 ok=${s.ok} fail=${s.fail} skip=${s.skip} · 总耗时 ${Math.round(performance.now() - t0)}ms`
      );
    });
    return () => {
      cancel = true;
    };
  }, [epoch]);

  useEffect(() => {
    refreshSnapshot().catch((e) => {
      // SV 没有时尝试只读库
      loadActiveFromDb().catch(() => {
        setStatus((s) => (s === "ready" ? s : "error"));
        setError(String(e));
        pushLog("error", "刷新失败: " + String(e));
      });
    });
  }, [refreshSnapshot, loadActiveFromDb]);

  useEffect(() => {
    let dead = false;
    const offs: Array<() => void> = [];
    listen<{ active?: number }>("wga-characters-changed", async (p) => {
      if (skipNextActiveLoad.current) {
        skipNextActiveLoad.current = false;
        return;
      }
      if (p?.active == null) return;
      try {
        started.current = performance.now();
        resetIconSession();
        const data = await api.getLocalCharacterSnapshot(p.active);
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
  }, [applyPayload]);

  useEffect(() => {
    bindHomeRefresh(async (path) => {
      try {
        await refreshSnapshot();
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
  }, [refreshSnapshot]);

  useEffect(() => {
    if (!config?.has_token || !snap) return;
    const key = snapGuildKey(snap);
    if (!key?.guild_name || !key.realm_name) return;
    let region =
      key.flavor === "forever"
        ? coerceForeverRegionKey(key.region_key)
        : key.region_key;
    if (key.flavor === "forever" && (!region || region === "UNKNOWN")) {
      try {
        region = coerceForeverRegionKey(
          localStorage.getItem("wga.foreverRuleset") || ""
        );
      } catch {
        region = "UNKNOWN";
      }
    }
    if (!region || region === "UNKNOWN") return;
    const ensureKey = `${key.flavor}|${region}|${key.realm_name}|${key.guild_name}|${key.is_leader}`;
    if (lastEnsureKey.current === ensureKey) return;
    if (
      config.guild_name === key.guild_name &&
      (config.guild_membership === "member" ||
        config.guild_membership === "pending_join")
    ) {
      lastEnsureKey.current = ensureKey;
      return;
    }
    let cancelled = false;
    (async () => {
      try {
        const r = await api.ensureGuild({
          flavor: key.flavor,
          regionKey: region,
          realmName: key.realm_name,
          guildName: key.guild_name,
          isLeader: key.is_leader,
          characterName: key.character_name,
        });
        if (cancelled) return;
        lastEnsureKey.current = ensureKey;
        await refreshConfig();
        pushLog(
          "info",
          `自动关联公会「${r.name}」· ${r.membership || "?"}`
        );
      } catch (e) {
        if (cancelled) return;
        pushLog("warn", "自动关联公会跳过: " + String(e));
      }
    })();
    return () => {
      cancelled = true;
    };
  }, [snap, config?.has_token, config?.guild_name, config?.guild_membership, refreshConfig]);

  async function onRefresh() {
    if (busy) return;
    setBusy(true);
    try {
      await refreshSnapshot();
    } catch (e) {
      setStatus((s) => (s === "ready" ? s : "error"));
      setError(String(e));
      pushLog("error", "刷新失败: " + String(e));
    } finally {
      setBusy(false);
    }
  }

  async function onUpload() {
    try {
      await api.uploadNow();
      await refreshConfig();
    } catch (e) {
      pushLog("error", String(e));
    }
  }

  return (
    <>
      <p className="disclaimer">监听本地快照并上传到自建 API · 多角色存于本机 SQLite</p>
      <GuildPanel snap={snap} />
      <section className="card">
        <div className="row between">
          <h2>本地快照</h2>
          <Stack direction="row" spacing={1}>
            <Button variant="outlined" disabled={busy} onClick={() => void onRefresh()}>
              {busy ? "刷新中…" : "刷新"}
            </Button>
            <Button variant="contained" onClick={() => void onUpload()}>
              上传
            </Button>
          </Stack>
        </div>
        <p className="hint">
          刷新会读取插件 SavedVariables 并写入本机库。侧栏切换角色只读库，不要求重进游戏。
        </p>
        {status === "loading" && !snap ? (
          <div className="muted">正在读取本地快照…</div>
        ) : null}
        {status === "error" && !snap ? (
          <div className="error">{error || "读取失败"}</div>
        ) : null}
        {snap ? (
          <SnapshotView payload={snap} epoch={epoch} />
        ) : status === "ready" ? (
          <div className="muted">暂无快照数据（请在游戏内 /wga 后点刷新）</div>
        ) : null}
      </section>
      <LogPanel />
    </>
  );
}
