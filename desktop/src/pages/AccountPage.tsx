import { useState } from "react";
import { useNavigate } from "react-router-dom";
import LogoutIcon from "@mui/icons-material/Logout";
import Button from "@mui/material/Button";
import Stack from "@mui/material/Stack";
import Typography from "@mui/material/Typography";
import { useConfig } from "../config";
import { pushLog } from "../log";
import { api } from "../tauri";

export default function AccountPage() {
  const { config, refresh } = useConfig();
  const navigate = useNavigate();
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState("");

  async function logout() {
    setBusy(true);
    setMsg("");
    try {
      await api.logout();
      await refresh();
      navigate("/");
    } catch (e) {
      setMsg(String(e));
      pushLog("error", "退出失败: " + String(e));
    } finally {
      setBusy(false);
    }
  }

  if (!config?.has_token || !config.username) {
    return (
      <div className="main">
        <div className="panel">
          <Typography color="text.secondary">未登录</Typography>
          <Button
            sx={{ mt: 1 }}
            size="small"
            variant="contained"
            onClick={() => navigate("/login")}
          >
            去登录
          </Button>
        </div>
      </div>
    );
  }

  return (
    <div className="main">
      <div className="tool">
        <Typography sx={{ fontWeight: 700 }}>用户信息</Typography>
      </div>
      <div className="panel" style={{ maxWidth: 420 }}>
        <Stack spacing={1.5}>
          <div>
            <Typography variant="caption" color="text.secondary">
              用户名
            </Typography>
            <Typography sx={{ fontWeight: 600 }}>{config.username}</Typography>
          </div>
          {config.guild_name ? (
            <div>
              <Typography variant="caption" color="text.secondary">
                当前公会
              </Typography>
              <Typography>{config.guild_name}</Typography>
            </div>
          ) : null}
          {msg ? (
            <Typography variant="body2" color="error">
              {msg}
            </Typography>
          ) : null}
          <Button
            size="small"
            variant="outlined"
            color="inherit"
            startIcon={<LogoutIcon />}
            disabled={busy}
            onClick={() => void logout()}
            sx={{ alignSelf: "flex-start" }}
          >
            退出登录
          </Button>
        </Stack>
      </div>
    </div>
  );
}
