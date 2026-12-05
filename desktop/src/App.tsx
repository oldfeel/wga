import { lazy, Suspense, useEffect, useRef, type ReactNode } from "react";
import { Link as RouterLink, Navigate, Route, Routes, useLocation, useNavigate } from "react-router-dom";
import LoginIcon from "@mui/icons-material/Login";
import LogoutIcon from "@mui/icons-material/Logout";
import PersonAddIcon from "@mui/icons-material/PersonAdd";
import SettingsIcon from "@mui/icons-material/Settings";
import Box from "@mui/material/Box";
import Button from "@mui/material/Button";
import CircularProgress from "@mui/material/CircularProgress";
import Link from "@mui/material/Link";
import Stack from "@mui/material/Stack";
import Typography from "@mui/material/Typography";
import CharacterSidebar from "./components/CharacterSidebar";
import { useConfig } from "./config";
import { homeRefreshBound, runHomeRefresh } from "./homeRefresh";
import { pushLog } from "./log";
import { api, listen } from "./tauri";

const LoginPage = lazy(() => import("./pages/LoginPage"));
const RegisterPage = lazy(() => import("./pages/RegisterPage"));
const SettingsPage = lazy(() => import("./pages/SettingsPage"));
const HomePage = lazy(() => import("./pages/HomePage"));
const GuildPage = lazy(() => import("./pages/GuildPage"));
const CreateActivityPage = lazy(() => import("./pages/CreateActivityPage"));
const GuildMembersPage = lazy(() => import("./pages/GuildMembersPage"));
const GuildCharacterPage = lazy(() => import("./pages/GuildCharacterPage"));
const CharacterPage = lazy(() => import("./pages/CharacterPage"));

const LAST_ROUTE_KEY = "wga.last_route";
const RESTORE_ROUTES = new Set([
  "/",
  "/guild",
  "/guild/activities/new",
  "/guild/members",
  "/settings",
]);

function isRestorableRoute(path: string) {
  return (
    RESTORE_ROUTES.has(path) ||
    /^\/character\/\d+$/.test(path) ||
    /^\/guild\/characters\/[^/]+$/.test(path)
  );
}

function PageFallback() {
  return (
    <Box sx={{ display: "grid", placeItems: "center", py: 8 }}>
      <CircularProgress size={28} />
    </Box>
  );
}

/** Remember last page across desktop restarts (webview always boots at /). */
function RoutePersistence() {
  const location = useLocation();
  const navigate = useNavigate();
  const { ready, config } = useConfig();
  const restored = useRef(false);

  useEffect(() => {
    if (!ready || restored.current) return;
    restored.current = true;
    const saved = localStorage.getItem(LAST_ROUTE_KEY) || "";
    if (!isRestorableRoute(saved) || saved === location.pathname) return;
    // Stay on auth pages if user intentionally opened them; otherwise restore.
    if (location.pathname === "/login" || location.pathname === "/register") return;
    if (
      (saved === "/guild" ||
        saved === "/guild/activities/new" ||
        saved === "/guild/members" ||
        saved === "/settings") &&
      !config?.has_token
    ) {
      return;
    }
    navigate(saved, { replace: true });
  }, [ready, config?.has_token, location.pathname, navigate]);

  useEffect(() => {
    if (!restored.current) return;
    if (isRestorableRoute(location.pathname)) {
      localStorage.setItem(LAST_ROUTE_KEY, location.pathname);
    }
  }, [location.pathname]);

  return null;
}

function isCharacterHomePath(path: string) {
  return path === "/" || /^\/character\/\d+$/.test(path);
}

// 活动创建后 Reload 会立刻写盘；过长防抖会导致桌面「半天不出活动」
const SV_UPLOAD_DEBOUNCE_MS = 2_500;

function DesktopEvents() {
  const location = useLocation();
  const { config } = useConfig();
  const pathRef = useRef(location.pathname);
  pathRef.current = location.pathname;
  const autoUploadRef = useRef(!!config?.auto_upload);
  autoUploadRef.current = !!config?.auto_upload;
  const debounceTimer = useRef<number | null>(null);
  const pendingPath = useRef<string | null>(null);

  useEffect(() => {
    let dead = false;
    const offs: Array<() => void> = [];
    listen<{ level: string; message: string }>("wga-log", (p) => {
      pushLog(p.level, p.message);
    }).then((off) => {
      if (dead) off();
      else offs.push(off);
    });
    listen<{ path: string }>("wga-sv-changed", (p) => {
      pendingPath.current = p.path;
      pushLog("info", `检测到变更: ${p.path} · ${SV_UPLOAD_DEBOUNCE_MS / 1000} 秒后处理活动队列`);
      if (debounceTimer.current != null) {
        window.clearTimeout(debounceTimer.current);
      }
      debounceTimer.current = window.setTimeout(() => {
        debounceTimer.current = null;
        const path = pendingPath.current;
        pendingPath.current = null;
        if (!path) return;
        void (async () => {
          try {
            // 角色页：刷新纸娃娃；自动上传开启时一并上传
            if (isCharacterHomePath(pathRef.current) && homeRefreshBound()) {
              await runHomeRefresh(path);
              try {
                await api.syncActivityBridge();
              } catch (e) {
                pushLog("warn", "活动桥接: " + String(e));
              }
              return;
            }
            // upload_path 内会跑活动桥接；自动上传关闭时仍处理 outbox
            pushLog("info", "文件已稳定，开始处理快照/活动队列…");
            await api.uploadPath(path);
          } catch (e) {
            pushLog("warn", "变更处理失败: " + String(e));
          }
        })();
      }, SV_UPLOAD_DEBOUNCE_MS);
    }).then((off) => {
      if (dead) off();
      else offs.push(off);
    });
    return () => {
      dead = true;
      if (debounceTimer.current != null) {
        window.clearTimeout(debounceTimer.current);
        debounceTimer.current = null;
      }
      offs.forEach((off) => off());
    };
  }, []);

  return null;
}

function Shell({ children }: { children: ReactNode }) {
  const { config, ready, refresh } = useConfig();
  const navigate = useNavigate();
  const loggedIn = !!(config?.has_token && config.username);

  async function logout() {
    await api.logout();
    await refresh();
    navigate("/");
  }

  return (
    <div className="app-frame app-frame-wide">
      <Stack
        direction="row"
        spacing={1.5}
        sx={{
          alignItems: "center",
          justifyContent: "space-between",
          mb: 1.75,
          pb: 1.5,
          borderBottom: 1,
          borderColor: "divider",
          flexWrap: "wrap",
        }}
      >
        <Stack
          direction="row"
          spacing={1}
          sx={{ alignItems: "center", cursor: "pointer" }}
          onClick={() => {
            const id = config?.active_character_id;
            if (id != null && id > 0) navigate(`/character/${id}`);
            else navigate("/");
          }}
        >
          <Box
            component="img"
            src="/wga-logo.png"
            alt=""
            width={28}
            height={28}
            sx={{ borderRadius: "7px" }}
          />
          <Typography variant="h6" sx={{ fontWeight: 700 }}>
            WGA Sync
          </Typography>
          {loggedIn && config?.guild_name ? (
            <Link
              component="button"
              type="button"
              variant="body2"
              underline="always"
              onClick={(e) => {
                e.stopPropagation();
                navigate("/guild");
              }}
              sx={{
                cursor: "pointer",
                border: 0,
                background: "none",
                p: 0,
                font: "inherit",
                fontWeight: 600,
              }}
            >
              {`公会 · ${config.guild_name}${
                config.guild_membership === "pending_join" ? "（待审核）" : ""
              }`}
            </Link>
          ) : (
            <Typography
              variant="body2"
              color="text.secondary"
              sx={{
                cursor: loggedIn ? "pointer" : "default",
              }}
              onClick={(e) => {
                e.stopPropagation();
                if (!loggedIn) navigate("/login");
              }}
            >
              {loggedIn ? "未关联公会" : "公会同步"}
            </Typography>
          )}
        </Stack>
        <Stack direction="row" spacing={1} sx={{ alignItems: "center" }}>
          <Button
            size="small"
            variant="outlined"
            startIcon={<SettingsIcon />}
            onClick={() => navigate("/settings")}
          >
            设置
          </Button>
          {!ready ? null : loggedIn ? (
            <>
              <Typography sx={{ fontWeight: 600 }}>{config?.username}</Typography>
              <Button
                size="small"
                variant="outlined"
                startIcon={<LogoutIcon />}
                onClick={() => void logout()}
              >
                退出
              </Button>
            </>
          ) : (
            <>
              <Button
                size="small"
                variant="outlined"
                startIcon={<LoginIcon />}
                component={RouterLink}
                to="/login"
              >
                登录
              </Button>
              <Button
                size="small"
                variant="contained"
                startIcon={<PersonAddIcon />}
                component={RouterLink}
                to="/register"
              >
                注册
              </Button>
            </>
          )}
        </Stack>
      </Stack>
      <div className="app-body">
        <CharacterSidebar />
        <main className="app-main">{children}</main>
      </div>
    </div>
  );
}

export default function App() {
  return (
    <>
      <RoutePersistence />
      <DesktopEvents />
      <Shell>
        <Suspense fallback={<PageFallback />}>
          <Routes>
            <Route path="/" element={<HomePage />} />
            <Route path="/character/:characterId" element={<CharacterPage />} />
            <Route path="/guild/members" element={<GuildMembersPage />} />
            <Route
              path="/guild/characters/:charId"
              element={<GuildCharacterPage />}
            />
            <Route
              path="/guild/activities/new"
              element={<CreateActivityPage />}
            />
            <Route path="/guild" element={<GuildPage />} />
            <Route path="/login" element={<LoginPage />} />
            <Route path="/register" element={<RegisterPage />} />
            <Route path="/settings" element={<SettingsPage />} />
            <Route path="*" element={<Navigate to="/" replace />} />
          </Routes>
        </Suspense>
      </Shell>
    </>
  );
}
