import { useNavigate } from "react-router-dom";
import Button from "@mui/material/Button";
import { useConfig } from "../config";

export default function ChatPage() {
  const navigate = useNavigate();
  const { config } = useConfig();
  const charId = config?.active_character_id;

  return (
    <div className="split">
      <aside className="side panel">
        <div className="tool">
          <p className="tool-title">会话</p>
        </div>
        <p className="muted">尚无桌面会话。密语与活动频道在游戏内插件收录。</p>
      </aside>
      <section className="main panel">
        <p className="tool-title">聊天</p>
        <p className="hint">
          桌面端不转发游戏频道。请在游戏内打开 WGA →「聊天」（<code>/wga</code>）。
        </p>
        <div className="tool">
          <Button
            size="small"
            variant="contained"
            onClick={() =>
              navigate(charId && charId > 0 ? `/character/${charId}` : "/")
            }
          >
            打开角色
          </Button>
          <Button size="small" variant="outlined" onClick={() => navigate("/guild")}>
            打开活动
          </Button>
        </div>
      </section>
    </div>
  );
}
