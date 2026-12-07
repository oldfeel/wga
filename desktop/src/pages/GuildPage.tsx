import { useCallback, useEffect, useMemo, useState } from "react";
import { useNavigate } from "react-router-dom";
import Button from "@mui/material/Button";
import Typography from "@mui/material/Typography";
import { foreverRulesetLabel } from "@wga/ui";
import ClassIcon from "../components/ClassIcon";
import { useConfig } from "../config";
import {
  buildCharacterGuildKey,
  findMyGuild,
  isGuildRegionUnknown,
  syncGuildForCharacter,
} from "../guildSync";
import { pushLog } from "../log";
import { api } from "../tauri";
import type {
  GuildCharacterRow,
  GuildDetail,
  LocalCharacter,
  MyGuild,
} from "../types";

type GuildSideItem = {
  id: string;
  name: string;
  fromConfig?: boolean;
  cloud?: boolean;
  flavor?: string;
  region_key?: string;
  realm_name?: string;
};

function normName(s: string) {
  return s.trim().toLowerCase();
}

function guildMetaLine(g: {
  flavor?: string;
  region_key?: string;
  realm_name?: string;
}) {
  return [g.flavor, foreverRulesetLabel(g.region_key), g.realm_name]
    .filter(Boolean)
    .join("/");
}

export default function GuildPage() {
  const { config, refresh } = useConfig();
  const navigate = useNavigate();
  const [localChars, setLocalChars] = useState<LocalCharacter[]>([]);
  const [myGuilds, setMyGuilds] = useState<MyGuild[]>([]);
  const [selectedId, setSelectedId] = useState("");
  const [guild, setGuild] = useState<GuildDetail | null>(null);
  const [chars, setChars] = useState<GuildCharacterRow[]>([]);
  const [msg, setMsg] = useState("");
  const [busy, setBusy] = useState(false);
  const [aligned, setAligned] = useState(false);

  const sideGuilds = useMemo(() => {
    const map = new Map<string, GuildSideItem>();
    for (const g of myGuilds) {
      if (!g.id || !g.name) continue;
      map.set(g.id, {
        id: g.id,
        name: g.name,
        cloud: true,
        flavor: g.flavor,
        region_key: g.region_key,
        realm_name: g.realm_name,
      });
    }
    if (config?.guild_id && config.guild_name) {
      const prev = map.get(config.guild_id);
      map.set(config.guild_id, {
        id: config.guild_id,
        name: config.guild_name,
        fromConfig: true,
        cloud: true,
        flavor: prev?.flavor,
        region_key: prev?.region_key,
        realm_name: prev?.realm_name,
      });
    }
    for (const c of localChars) {
      const name = (c.guild_name || "").trim();
      if (!name) continue;
      const key = buildCharacterGuildKey(c, null);
      const cloudHit = key ? findMyGuild(myGuilds, key) : undefined;
      if (cloudHit) continue;
      if ([...map.values()].some((g) => normName(g.name) === normName(name))) {
        continue;
      }
      const id = "name:" + normName(name);
      map.set(id, {
        id,
        name,
        flavor: c.flavor || undefined,
        region_key: c.region_key || undefined,
        realm_name: c.realm || undefined,
      });
    }
    return [...map.values()];
  }, [config?.guild_id, config?.guild_name, localChars, myGuilds]);

  const activeId = selectedId || config?.guild_id || sideGuilds[0]?.id || "";

  const loadLists = useCallback(async () => {
    try {
      const [local, me] = await Promise.all([
        api
          .listLocalCharacters()
          .catch(() => ({ characters: [] as LocalCharacter[] })),
        config?.has_token
          ? api.me().catch(() => ({ guilds: [] as MyGuild[] }))
          : Promise.resolve({ guilds: [] as MyGuild[] }),
      ]);
      setLocalChars(local.characters || []);
      setMyGuilds(me.guilds || []);
      return {
        localChars: local.characters || [],
        myGuilds: me.guilds || [],
      };
    } catch (e) {
      pushLog("warn", "公会列表: " + String(e));
      return { localChars: [] as LocalCharacter[], myGuilds: [] as MyGuild[] };
    }
  }, [config?.has_token]);

  /** 按当前/本地角色纠正同名错误公会（forever vs classic） */
  const alignToCharacterGuild = useCallback(async () => {
    if (!config?.has_token) return null;
    const { localChars: locals, myGuilds: cloud } = await loadLists();
    const active =
      locals.find((c) => c.id === config.active_character_id) ||
      locals.find((c) => normName(c.guild_name || "") === normName(config.guild_name || "")) ||
      locals[0] ||
      null;
    const key = buildCharacterGuildKey(active, null);
    if (!key || isGuildRegionUnknown(key, config)) return null;
    const hit = findMyGuild(cloud, key);
    if (hit?.id && hit.id !== config.guild_id) {
      pushLog(
        "info",
        `公会已纠正为「${hit.name}」(${hit.flavor}/${hit.region_key || "?"})`
      );
      await api.selectGuild(hit.id, hit.name, "member");
      await refresh();
      setSelectedId(hit.id);
      return hit.id;
    }
    if (!hit) {
      try {
        const r = await syncGuildForCharacter({
          key,
          config,
          refreshConfig: refresh,
          allowEnsure: false,
        });
        if (r?.id) {
          setSelectedId(r.id);
          return r.id;
        }
      } catch {
        /* ignore */
      }
    }
    return null;
  }, [config, loadLists, refresh]);

  const resolveNameGuild = useCallback(
    async (nameKey: string): Promise<string | null> => {
      const want = normName(nameKey.replace(/^name:/, ""));
      if (!want) return null;
      const row =
        localChars.find((c) => normName(c.guild_name || "") === want) || null;
      const key = buildCharacterGuildKey(row, null);
      if (key && !isGuildRegionUnknown(key, config)) {
        const hit = findMyGuild(myGuilds, key);
        if (hit?.id) return hit.id;
      }
      // 无角色键时：仅当同名云端公会唯一才采用
      const sameName = myGuilds.filter((g) => normName(g.name) === want);
      if (sameName.length === 1) return sameName[0].id;
      if (sameName.length > 1) {
        throw new Error(
          "存在多个同名公会，请在「角色」页选对应角色后再进入，或点侧栏带规则集的那一项"
        );
      }
      if (!key) return null;
      if (!config?.has_token) {
        throw new Error("请先登录后再关联公会");
      }
      if (isGuildRegionUnknown(key, config)) {
        throw new Error("规则集未知，请先在「角色」页选择规则集后再进入公会");
      }
      const r = await syncGuildForCharacter({
        key,
        config,
        refreshConfig: refresh,
        allowEnsure: true,
      });
      return r?.id || null;
    },
    [config, localChars, myGuilds, refresh]
  );

  const loadGuild = useCallback(
    async (id: string) => {
      if (!id) {
        setGuild(null);
        setChars([]);
        setMsg("尚未关联公会");
        return;
      }
      setBusy(true);
      setMsg("");
      try {
        let guildId = id;
        if (guildId.startsWith("name:")) {
          const resolved = await resolveNameGuild(guildId);
          if (!resolved) {
            setGuild(null);
            setChars([]);
            setMsg("该公会尚未关联云端，请在「角色」页同步后再试。");
            return;
          }
          guildId = resolved;
          setSelectedId(guildId);
          await loadLists();
        }
        const g = await api.getGuild(guildId);
        setGuild(g);
        if (g?.name) {
          await api.selectGuild(g.id, g.name, g.membership || "member");
          await refresh();
        }
        try {
          const list = await api.listCharacters(guildId);
          setChars(list.characters || []);
        } catch (e) {
          setChars([]);
          pushLog("warn", "公会角色列表: " + String(e));
        }
        setMsg("");
      } catch (e) {
        setGuild(null);
        setChars([]);
        setMsg(String(e));
        pushLog("warn", "加载公会失败: " + String(e));
      } finally {
        setBusy(false);
      }
    },
    [loadLists, refresh, resolveNameGuild]
  );

  useEffect(() => {
    let dead = false;
    void (async () => {
      await loadLists();
      if (dead) return;
      const corrected = await alignToCharacterGuild();
      if (dead) return;
      setAligned(true);
      if (corrected) return; // selectedId 变化会触发 loadGuild
    })();
    return () => {
      dead = true;
    };
  }, [alignToCharacterGuild, loadLists]);

  useEffect(() => {
    if (!aligned) return;
    if (activeId) void loadGuild(activeId);
  }, [activeId, aligned, loadGuild]);

  const title = guild?.name || config?.guild_name || "公会";

  return (
    <div className="split">
      <aside className="side panel">
        <div className="tool">
          <p className="tool-title">公会</p>
          <span className="tool-grow" />
          <Button
            size="small"
            disabled={busy}
            onClick={() => {
              void (async () => {
                await loadLists();
                await alignToCharacterGuild();
                if (activeId) void loadGuild(activeId);
              })();
            }}
          >
            刷新
          </Button>
        </div>
        <div className="panel-fill">
          {sideGuilds.length === 0 ? (
            <p className="muted">尚无公会</p>
          ) : (
            sideGuilds.map((g) => (
              <button
                key={g.id}
                type="button"
                className={"side-item" + (g.id === activeId ? " active" : "")}
                onClick={() => setSelectedId(g.id)}
              >
                <span className="name">{g.name}</span>
                <span className="meta">
                  {[
                    guildMetaLine(g) || null,
                    g.fromConfig
                      ? "当前"
                      : g.cloud
                        ? "已加入"
                        : "本地 · 待关联",
                  ]
                    .filter(Boolean)
                    .join(" · ")}
                </span>
              </button>
            ))
          )}
        </div>
      </aside>

      <section className="main">
        <div className="tool">
          <Typography variant="h6" className="tool-grow">
            {title}
          </Typography>
          <Button
            size="small"
            variant="contained"
            onClick={() => navigate("/guild")}
          >
            查看活动
          </Button>
        </div>
        <div className="panel panel-fill">
          {!activeId ? (
            <p className="muted">{msg || "未选择公会"}</p>
          ) : (
            <>
              {msg ? <p className="error">{msg}</p> : null}
              {guild ? (
                <p className="muted">
                  {guild.flavor}/{foreverRulesetLabel(guild.region_key)}/
                  {guild.realm_name}
                  {guild.role ? ` · ${guild.role}` : ""}
                  {guild.membership === "pending_join" ? " · 待审核" : ""}
                </p>
              ) : null}
              <p className="tool-title" style={{ marginTop: 12 }}>
                本会角色{chars.length ? `（${chars.length}）` : ""}
              </p>
              {chars.length === 0 ? (
                <p className="muted">{busy ? "加载中…" : "暂无已同步角色"}</p>
              ) : (
                chars.map((c) => (
                  <button
                    key={c.id}
                    type="button"
                    className="side-item"
                    onClick={() =>
                      navigate(`/guild/characters/${encodeURIComponent(c.id)}`)
                    }
                  >
                    <span
                      style={{ display: "flex", alignItems: "center", gap: 8 }}
                    >
                      <ClassIcon className={c.class} size={22} />
                      <span>
                        <span className="name">
                          {c.name}
                          {c.realm ? `-${c.realm}` : ""}
                        </span>
                        <span className="meta">
                          {[
                            c.class,
                            c.spec,
                            c.item_level != null ? `装等 ${c.item_level}` : "",
                          ]
                            .filter(Boolean)
                            .join(" · ")}
                        </span>
                      </span>
                    </span>
                  </button>
                ))
              )}
            </>
          )}
        </div>
      </section>
    </div>
  );
}
