import { useCallback, useEffect, useState } from "react";
import { useNavigate, useSearchParams } from "react-router-dom";
import Button from "@mui/material/Button";
import Paper from "@mui/material/Paper";
import Stack from "@mui/material/Stack";
import Typography from "@mui/material/Typography";
import { useConfig } from "../config";
import { pushLog } from "../log";
import { api } from "../tauri";

export default function GuildMembersPage() {
  const { config, refresh } = useConfig();
  const navigate = useNavigate();
  const [searchParams] = useSearchParams();
  const guildId =
    searchParams.get("guild")?.trim() || config?.guild_id || "";
  const [guildName, setGuildName] = useState(config?.guild_name || "");
  const [msg, setMsg] = useState("");

  const load = useCallback(async () => {
    if (!guildId) {
      setMsg("尚未关联公会");
      return;
    }
    try {
      const g = await api.getGuild(guildId);
      if (g?.name) {
        setGuildName(g.name);
        await api.selectGuild(g.id, g.name, g.membership || "member");
        await refresh();
      }
      setMsg("");
    } catch (e) {
      setMsg(String(e));
      pushLog("warn", "读取公会信息: " + String(e));
    }
  }, [guildId, refresh]);

  useEffect(() => {
    void load();
  }, [load]);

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
        <Typography variant="h6">
          {guildName ? `${guildName} · 成员` : "公会成员"}
        </Typography>
        <Button
          size="small"
          onClick={() =>
            navigate(
              guildId
                ? `/guild?guild=${encodeURIComponent(guildId)}`
                : "/guild"
            )
          }
        >
          返回公会
        </Button>
      </Stack>

      {!guildId ? (
        <Typography color="text.secondary">{msg || "未选择公会"}</Typography>
      ) : (
        <Stack spacing={1}>
          {msg ? (
            <Typography variant="body2" color="error">
              {msg}
            </Typography>
          ) : null}
          <Typography color="text.secondary">暂无成员</Typography>
        </Stack>
      )}
    </Paper>
  );
}
