import { useCallback, useEffect, useMemo, useState } from "react";
import { useNavigate, useSearchParams } from "react-router-dom";
import Button from "@mui/material/Button";
import Paper from "@mui/material/Paper";
import Stack from "@mui/material/Stack";
import Table from "@mui/material/Table";
import TableBody from "@mui/material/TableBody";
import TableCell from "@mui/material/TableCell";
import TableHead from "@mui/material/TableHead";
import TableRow from "@mui/material/TableRow";
import TextField from "@mui/material/TextField";
import Typography from "@mui/material/Typography";
import ClassIcon from "../components/ClassIcon";
import { useConfig } from "../config";
import { pushLog } from "../log";
import { api } from "../tauri";
import type { GuildCharacterRow } from "../types";

function formatProfessions(row: GuildCharacterRow) {
  const list = row.professions || [];
  if (!list.length) return "—";
  return list
    .map((p) => {
      const name = p.name || "?";
      if (p.skill_current != null && p.skill_max != null) {
        return `${name} ${p.skill_current}/${p.skill_max}`;
      }
      if (p.skill_current != null) return `${name} ${p.skill_current}`;
      return name;
    })
    .join(" · ");
}

function talentText(row: GuildCharacterRow) {
  if (row.talent_label) return row.talent_label;
  if (row.spec && row.talent_points) return `${row.spec} ${row.talent_points}`;
  if (row.spec) return row.spec;
  if (row.talent_points) return row.talent_points;
  return "—";
}

export default function GuildMembersPage() {
  const { config, refresh } = useConfig();
  const navigate = useNavigate();
  const [searchParams] = useSearchParams();
  const guildId =
    searchParams.get("guild")?.trim() || config?.guild_id || "";
  const [guildName, setGuildName] = useState(config?.guild_name || "");
  const [rows, setRows] = useState<GuildCharacterRow[]>([]);
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState("");
  const [query, setQuery] = useState("");

  const load = useCallback(async () => {
    if (!guildId) {
      setRows([]);
      setMsg("尚未关联公会");
      return;
    }
    setBusy(true);
    try {
      try {
        const g = await api.getGuild(guildId);
        if (g?.name) {
          setGuildName(g.name);
          await api.selectGuild(g.id, g.name, g.membership || "member");
          await refresh();
        }
      } catch (e) {
        pushLog("warn", "读取公会信息: " + String(e));
      }
      const data = await api.listCharacters(guildId);
      setRows(data.characters || []);
      setMsg("");
    } catch (e) {
      setMsg(String(e));
      pushLog("error", "加载成员列表失败: " + String(e));
    } finally {
      setBusy(false);
    }
  }, [guildId, refresh]);

  useEffect(() => {
    void load();
  }, [load]);

  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase();
    if (!q) return rows;
    return rows.filter((r) => {
      const hay = [
        r.name,
        r.realm,
        r.class,
        r.spec,
        r.talent_label,
        r.talent_points,
        ...(r.professions || []).map((p) => p.name),
      ]
        .filter(Boolean)
        .join(" ")
        .toLowerCase();
      return hay.includes(q);
    });
  }, [rows, query]);

  function openMember(row: GuildCharacterRow) {
    if (!guildId) {
      setMsg("尚未关联公会");
      return;
    }
    navigate(
      `/guild/characters/${encodeURIComponent(row.id)}?guild=${encodeURIComponent(guildId)}`
    );
  }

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
          {rows.length ? `（${filtered.length}/${rows.length}）` : ""}
        </Typography>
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
                  ? `/guild?guild=${encodeURIComponent(guildId)}`
                  : "/guild"
              )
            }
          >
            返回公会
          </Button>
        </Stack>
      </Stack>

      {!guildId ? (
        <Typography color="text.secondary">{msg || "未选择公会"}</Typography>
      ) : (
        <Stack spacing={1.5}>
          <TextField
            size="small"
            label="搜索"
            placeholder="名字 / 职业 / 天赋 / 专业"
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            sx={{ maxWidth: 360 }}
          />
          {msg ? (
            <Typography variant="body2" color="error">
              {msg}
            </Typography>
          ) : null}
          {filtered.length === 0 ? (
            <Typography color="text.secondary">
              {rows.length === 0
                ? "暂无已上传快照的成员（成员在角色页上传后会出现在此）"
                : "没有符合筛选的成员"}
            </Typography>
          ) : (
            <Table size="small" sx={{ minWidth: 720 }}>
              <TableHead>
                <TableRow>
                  <TableCell>名字</TableCell>
                  <TableCell>职业</TableCell>
                  <TableCell>天赋</TableCell>
                  <TableCell align="right">装等</TableCell>
                  <TableCell align="right">等级</TableCell>
                  <TableCell>专业</TableCell>
                </TableRow>
              </TableHead>
              <TableBody>
                {filtered.map((r) => (
                  <TableRow
                    key={r.id}
                    hover
                    selected={!!r.is_mine}
                    onClick={() => void openMember(r)}
                    onKeyDown={(e) => {
                      if (e.key === "Enter" || e.key === " ") {
                        e.preventDefault();
                        void openMember(r);
                      }
                    }}
                    tabIndex={0}
                    sx={{ cursor: "pointer" }}
                  >
                    <TableCell>
                      <Typography sx={{ fontWeight: 600, color: "primary.main" }}>
                        {r.name}
                      </Typography>
                      {r.realm ? (
                        <Typography variant="caption" color="text.secondary">
                          {r.realm}
                        </Typography>
                      ) : null}
                    </TableCell>
                    <TableCell>
                      <Stack direction="row" spacing={1} sx={{ alignItems: "center" }}>
                        <ClassIcon className={r.class} size={26} />
                        <Typography variant="body2">{r.class || "—"}</Typography>
                      </Stack>
                    </TableCell>
                    <TableCell>
                      <Typography variant="body2">{talentText(r)}</Typography>
                    </TableCell>
                    <TableCell align="right">
                      {r.item_level != null ? Math.round(Number(r.item_level)) : "—"}
                    </TableCell>
                    <TableCell align="right">{r.level ?? "—"}</TableCell>
                    <TableCell>
                      <Typography variant="body2" sx={{ whiteSpace: "pre-wrap" }}>
                        {formatProfessions(r)}
                      </Typography>
                    </TableCell>
                  </TableRow>
                ))}
              </TableBody>
            </Table>
          )}
        </Stack>
      )}
    </Paper>
  );
}
