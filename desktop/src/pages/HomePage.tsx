import { useEffect, useState } from "react";
import { useNavigate } from "react-router-dom";
import Button from "@mui/material/Button";
import Stack from "@mui/material/Stack";
import Typography from "@mui/material/Typography";
import { useConfig } from "../config";
import { api } from "../tauri";

const LAST_ROUTE_KEY = "wga.last_route";

function characterIdFromRoute(path: string): number | null {
  const m = path.match(/^\/character\/(\d+)$/);
  if (!m) return null;
  const id = Number(m[1]);
  return Number.isFinite(id) && id > 0 ? id : null;
}

/** 首页不再单独一套 UI：跳转到上次/当前角色详情。 */
export default function HomePage() {
  const { config, ready, refresh } = useConfig();
  const navigate = useNavigate();
  const [empty, setEmpty] = useState(false);

  useEffect(() => {
    if (!ready) return;
    let cancelled = false;
    void (async () => {
      let id =
        config?.active_character_id != null && config.active_character_id > 0
          ? config.active_character_id
          : null;
      if (!id) {
        id = characterIdFromRoute(localStorage.getItem(LAST_ROUTE_KEY) || "");
      }
      if (!id) {
        try {
          const list = await api.listLocalCharacters();
          const first = list.characters?.[0];
          if (first?.id) {
            id = first.id;
            await api.setActiveCharacter(id);
            await refresh();
          }
        } catch {
          /* ignore */
        }
      }
      if (cancelled) return;
      if (id) {
        navigate(`/character/${id}`, { replace: true });
        return;
      }
      setEmpty(true);
    })();
    return () => {
      cancelled = true;
    };
  }, [ready, config?.active_character_id, navigate, refresh]);

  if (!empty) {
    return (
      <Typography color="text.secondary" sx={{ py: 4 }}>
        正在打开角色…
      </Typography>
    );
  }

  return (
    <Stack spacing={1.5} sx={{ py: 4 }}>
      <Typography variant="h6">暂无本机角色</Typography>
      <Typography color="text.secondary">
        请在游戏内用插件同步（/wga）后点侧栏刷新，或点下方读取 SavedVariables。
      </Typography>
      <Button
        variant="contained"
        sx={{ alignSelf: "flex-start" }}
        onClick={() => {
          void (async () => {
            try {
              await api.getLocalSnapshot();
              const list = await api.listLocalCharacters();
              const first = list.characters?.[0];
              if (!first?.id) {
                window.alert("仍未读到角色，请确认插件已 /wga");
                return;
              }
              await api.setActiveCharacter(first.id);
              await refresh();
              navigate(`/character/${first.id}`, { replace: true });
            } catch (e) {
              window.alert(String(e));
            }
          })();
        }}
      >
        读取本地快照
      </Button>
    </Stack>
  );
}
