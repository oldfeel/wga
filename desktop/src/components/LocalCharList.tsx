import { useCallback, useEffect, useState } from "react";
import { useNavigate } from "react-router-dom";
import Button from "@mui/material/Button";
import { useConfig } from "../config";
import { buildCharacterGuildKey, isGuildRegionUnknown, syncGuildForCharacter } from "../guildSync";
import { pushLog } from "../log";
import { api, listen } from "../tauri";
import type { LocalCharacter } from "../types";

/** 角色 Tab 左侧列表（对齐插件 220 侧栏） */
export default function LocalCharList() {
  const { config, refresh } = useConfig();
  const navigate = useNavigate();
  const [chars, setChars] = useState<LocalCharacter[]>([]);
  const active = config?.active_character_id ?? null;

  const reload = useCallback(async () => {
    try {
      const data = await api.listLocalCharacters();
      setChars(data.characters || []);
    } catch (e) {
      pushLog("warn", "角色列表: " + String(e));
    }
  }, []);

  useEffect(() => {
    void reload();
  }, [reload]);

  useEffect(() => {
    let dead = false;
    const offs: Array<() => void> = [];
    listen("wga-characters-changed", () => {
      void reload();
      void refresh();
    }).then((off) => {
      if (dead) off();
      else offs.push(off);
    });
    return () => {
      dead = true;
      offs.forEach((o) => o());
    };
  }, [reload, refresh]);

  async function onSelect(id: number) {
    try {
      await api.setActiveCharacter(id);
      const cfg = await refresh();
      const row = chars.find((c) => c.id === id) || null;
      const key = buildCharacterGuildKey(row, null);
      if (key?.guild_name && cfg?.has_token && !isGuildRegionUnknown(key, cfg)) {
        try {
          const r = await syncGuildForCharacter({
            key,
            config: cfg,
            refreshConfig: refresh,
            allowEnsure: true,
          });
          if (r?.switched) pushLog("info", `已切换公会「${r.name}」`);
        } catch (e) {
          pushLog("warn", "切换角色时同步公会跳过: " + String(e));
        }
      }
      navigate(`/character/${id}`);
    } catch (e) {
      pushLog("error", "切换角色失败: " + String(e));
    }
  }

  return (
    <aside className="side panel">
      <div className="tool">
        <p className="tool-title">角色</p>
        <span className="tool-grow" />
        <Button size="small" onClick={() => void reload()}>
          刷新
        </Button>
      </div>
      <div className="panel-fill">
        {chars.length === 0 ? (
          <p className="muted">尚无本地角色。游戏内 /wga 后点刷新。</p>
        ) : (
          chars.map((c) => (
            <button
              key={c.id}
              type="button"
              className={"side-item" + (c.id === active ? " active" : "")}
              onClick={() => void onSelect(c.id)}
            >
              <span className="name">
                {c.name}
                {c.visibility === "private" ? " · 隐私" : ""}
              </span>
              <span className="meta">
                {[c.realm, c.guild_name, c.item_level != null ? `ilvl ${c.item_level}` : ""]
                  .filter(Boolean)
                  .join(" · ")}
              </span>
            </button>
          ))
        )}
      </div>
    </aside>
  );
}
