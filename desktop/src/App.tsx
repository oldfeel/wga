import { lazy, Suspense, useEffect, useRef, type ReactNode } from "react";
import {
  Link as RouterLink,
  Navigate,
  Route,
  Routes,
  useLocation,
  useNavigate,
} from "react-router-dom";
import LoginIcon from "@mui/icons-material/Login";
import PersonAddIcon from "@mui/icons-material/PersonAdd";
import Box from "@mui/material/Box";
import Button from "@mui/material/Button";
import CircularProgress from "@mui/material/CircularProgress";
import Tab from "@mui/material/Tab";
import Tabs from "@mui/material/Tabs";
import Typography from "@mui/material/Typography";
import { useConfig } from "./config";
import { homeRefreshBound, runHomeRefresh } from "./homeRefresh";
import { pushLog } from "./log";
import { api, listen } from "./tauri";

const LoginPage = lazy(() => import("./pages/LoginPage"));
const RegisterPage = lazy(() => import("./pages/RegisterPage"));
const SettingsPage = lazy(() => import("./pages/SettingsPage"));
const AccountPage = lazy(() => import("./pages/AccountPage"));
const HomePage = lazy(() => import("./pages/HomePage"));
const ActivityPage = lazy(() => import("./pages/ActivityPage"));
const CreateActivityPage = lazy(() => import("./pages/CreateActivityPage"));
const GuildPage = lazy(() => import("./pages/GuildPage"));
const GuildCharacterPage = lazy(() => import("./pages/GuildCharacterPage"));
const CharacterPage = lazy(() => import("./pages/CharacterPage"));
const ChatPage = lazy(() => import("./pages/ChatPage"));
const CharactersLayout = lazy(() => import("./pages/CharactersLayout"));

const LAST_ROUTE_KEY = "wga.last_route";

type MainTab = "activity" | "chat" | "chars" | "guild" | "settings";

const MAIN_TABS: { id: MainTab; label: string }[] = [
  { id: "activity", label: "活动" },
  { id: "chat", label: "聊天" },
  { id: "chars", label: "角色" },
  { id: "guild", label: "公会" },
  { id: "settings", label: "设置" },
];

function isRestorableRoute(path: string) {
  return (
    path === "/" ||
    path === "/guild" ||
    path === "/guild/info" ||
    path === "/guild/activities/new" ||
    path === "/chat" ||
    path === "/settings" ||
    path === "/account" ||
    /^\/character\/\d+$/.test(path) ||
    /^\/guild\/characters\/[^/]+$/.test(path)
  );
}

function tabFromPath(path: string): MainTab | false {
  if (path === "/login" || path === "/register" || path === "/account")
    return false;
  if (path === "/chat") return "chat";
  if (path === "/settings") return "settings";
  if (path === "/" || /^\/character\/\d+$/.test(path)) return "chars";
  if (
    path === "/guild/info" ||
    /^\/guild\/characters\//.test(path)
  ) {
    return "guild";
  }
  if (path === "/guild" || path.startsWith("/guild/activities/")) return "activity";
  return "activity";
}

function pathForTab(
  tab: MainTab,
  config: { active_character_id?: number | null } | null
) {
  if (tab === "activity") return "/guild";
  if (tab === "chat") return "/chat";
  if (tab === "guild") return "/guild/info";
  if (tab === "settings") return "/settings";
  const id = config?.active_character_id;
  if (id != null && id > 0) return `/character/${id}`;
  return "/";
}

function PageFallback() {
  return (
    <Box sx={{ display: "grid", placeItems: "center", py: 8 }}>
      <CircularProgress size={28} />
    </Box>
  );
}

function RoutePersistence() {
  const location = useLocation();
  const navigate = useNavigate();
  const { ready, config } = useConfig();
  const restored = useRef(false);

  useEffect(() => {
    if (!ready || restored.current) return;
    restored.current = true;
    if (location.pathname === "/login" || location.pathname === "/register") return;
    const saved = localStorage.getItem(LAST_ROUTE_KEY) || "";
    if (!isRestorableRoute(saved)) {
      if (location.pathname === "/") {
        navigate("/guild", { replace: true });
      }
      return;
    }
    if (saved === location.pathname) return;
    const needsAuth =
      saved === "/guild" ||
      saved === "/guild/activities/new" ||
      saved === "/guild/info" ||
      saved === "/settings";
    if (needsAuth && !config?.has_token) return;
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

const SV_UPLOAD_DEBOUNCE_MS = 2_500;

function DesktopEvents() {
  const location = useLocation();
  const pathRef = useRef(location.pathname);
  pathRef.current = location.pathname;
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
      pushLog(
        "info",
        `检测到变更: ${p.path} · ${SV_UPLOAD_DEBOUNCE_MS / 1000} 秒后处理`
      );
      if (debounceTimer.current != null) window.clearTimeout(debounceTimer.current);
      debounceTimer.current = window.setTimeout(() => {
        debounceTimer.current = null;
        const path = pendingPath.current;
        pendingPath.current = null;
        if (!path) return;
        void (async () => {
          try {
            if (isCharacterHomePath(pathRef.current) && homeRefreshBound()) {
              await runHomeRefresh(path);
              try {
                await api.syncActivityBridge();
              } catch (e) {
                pushLog("warn", "活动桥接: " + String(e));
              }
              return;
            }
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
      if (debounceTimer.current != null) window.clearTimeout(debounceTimer.current);
      offs.forEach((off) => off());
    };
  }, []);

  return null;
}

function Shell({ children }: { children: ReactNode }) {
  const { config, ready } = useConfig();
  const navigate = useNavigate();
  const location = useLocation();
  const loggedIn = !!(config?.has_token && config.username);
  const currentTab = tabFromPath(location.pathname);
  const canCreateActivity =
    loggedIn && config?.guild_membership === "member" && !!config?.guild_id;

  return (
    <div className="app-shell">
      <header className="app-header">
        <button
          type="button"
          className="app-brand"
          onClick={() => navigate(pathForTab("activity", config))}
        >
          <img src="/wga-logo.png" alt="" />
          <span>WGA</span>
        </button>
        <Tabs
          value={currentTab === false ? false : currentTab}
          onChange={(_, v: MainTab) => navigate(pathForTab(v, config))}
          variant="scrollable"
          scrollButtons="auto"
          sx={{
            minHeight: 40,
            "& .MuiTab-root": {
              minHeight: 40,
              minWidth: 48,
              px: 1.5,
              textTransform: "none",
              fontWeight: 600,
            },
          }}
        >
          {MAIN_TABS.map((t) => (
            <Tab key={t.id} value={t.id} label={t.label} />
          ))}
        </Tabs>
        <div className="app-header-right">
          {!ready ? null : loggedIn ? (
            <>
              {canCreateActivity ? (
                <Button
                  size="small"
                  variant="contained"
                  onClick={() => navigate("/guild/activities/new")}
                >
                  创建活动
                </Button>
              ) : null}
              <Typography
                sx={{
                  fontWeight: 600,
                  cursor: "pointer",
                  "&:hover": { textDecoration: "underline" },
                }}
                onClick={() => navigate("/account")}
              >
                {config?.username}
              </Typography>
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
        </div>
      </header>
      <div className="app-body">{children}</div>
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
            <Route element={<CharactersLayout />}>
              <Route path="/" element={<HomePage />} />
              <Route path="/character/:characterId" element={<CharacterPage />} />
            </Route>
            <Route path="/chat" element={<ChatPage />} />
            <Route path="/guild" element={<ActivityPage />} />
            <Route path="/guild/activities/new" element={<CreateActivityPage />} />
            <Route path="/guild/info" element={<GuildPage />} />
            <Route path="/guild/members" element={<Navigate to="/guild/info" replace />} />
            <Route path="/guild/characters/:charId" element={<GuildCharacterPage />} />
            <Route path="/login" element={<LoginPage />} />
            <Route path="/register" element={<RegisterPage />} />
            <Route path="/account" element={<AccountPage />} />
            <Route path="/settings" element={<SettingsPage />} />
            <Route path="*" element={<Navigate to="/guild" replace />} />
          </Routes>
        </Suspense>
      </Shell>
    </>
  );
}
