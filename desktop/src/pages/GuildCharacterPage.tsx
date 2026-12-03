import { useCallback, useEffect, useState } from "react";
import { useNavigate, useParams, useSearchParams } from "react-router-dom";
import Button from "@mui/material/Button";
import Paper from "@mui/material/Paper";
import Stack from "@mui/material/Stack";
import Typography from "@mui/material/Typography";
import SnapshotView from "../components/SnapshotView";
import { useConfig } from "../config";
import { pushLog } from "../log";
import { api } from "../tauri";
import type { GuildCharacterDetail, SnapshotPayload } from "../types";

export default function GuildCharacterPage() {
  const { charId = "" } = useParams();
  const [searchParams] = useSearchParams();
  const { config } = useConfig();
  const navigate = useNavigate();
  const guildId =
    searchParams.get("guild")?.trim() || config?.guild_id || "";
  const [data, setData] = useState<GuildCharacterDetail | null>(null);
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState("");
  const [epoch, setEpoch] = useState(0);

  const load = useCallback(async () => {
    if (!guildId || !charId) {
      setData(null);
      setErr("缺少公会或角色 id");
      return;
    }
    setBusy(true);
    try {
      const c = await api.getGuildCharacter(guildId, charId);
      setData(c);
      setErr("");
      setEpoch((n) => n + 1);
    } catch (e) {
      setData(null);
      setErr(String(e));
      pushLog("error", "加载云端角色失败: " + String(e));
    } finally {
      setBusy(false);
    }
  }, [guildId, charId]);

  useEffect(() => {
    void load();
  }, [load]);

  const payload = (data?.latest_snapshot?.payload || null) as SnapshotPayload | null;
  const titleBits = [
    data?.name,
    data?.realm,
    data?.class,
    data?.spec,
    data?.level != null ? `Lv${data.level}` : "",
    data?.item_level != null ? `装等 ${Math.round(Number(data.item_level))}` : "",
  ].filter(Boolean);

  return (
    <Paper sx={{ p: 2.5 }}>
      <Stack
        direction="row"
        sx={{
          justifyContent: "space-between",
          alignItems: "center",
          mb: 2,
          gap: 1,
          flexWrap: "wrap",
        }}
      >
        <div>
          <Typography variant="h6" sx={{ fontWeight: 700 }}>
            {data?.name || "角色详情"}
          </Typography>
          <Typography variant="body2" color="text.secondary">
            {titleBits.slice(1).join(" · ") || "云端快照"}
            {data?.latest_snapshot?.captured_at
              ? ` · 快照 ${new Date(data.latest_snapshot.captured_at).toLocaleString()}`
              : ""}
          </Typography>
        </div>
        <Stack direction="row" spacing={1}>
          <Button
            size="small"
            variant="outlined"
            disabled={busy}
            onClick={() => void load()}
          >
            {busy ? "刷新中…" : "刷新"}
          </Button>
          <Button
            size="small"
            onClick={() =>
              navigate(
                guildId
                  ? `/guild/members?guild=${encodeURIComponent(guildId)}`
                  : "/guild/members"
              )
            }
          >
            返回成员
          </Button>
        </Stack>
      </Stack>

      {err ? (
        <Typography color="error" sx={{ mb: 1 }}>
          {err}
        </Typography>
      ) : null}

      {busy && !data ? (
        <Typography color="text.secondary">正在从服务器加载…</Typography>
      ) : null}

      {data && !payload ? (
        <Typography color="text.secondary">该角色暂无云端快照</Typography>
      ) : null}

      {payload ? (
        <section className="card">
          <h2>云端快照</h2>
          <p className="hint">
            数据来自服务器最新上传
            {data?.latest_snapshot?.addon_version
              ? ` · 插件 ${data.latest_snapshot.addon_version}`
              : ""}
          </p>
          <SnapshotView payload={payload} epoch={epoch} />
        </section>
      ) : null}
    </Paper>
  );
}
