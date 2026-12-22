import { Link as RouterLink } from "react-router-dom";
import Box from "@mui/material/Box";
import Button from "@mui/material/Button";
import Container from "@mui/material/Container";
import Link from "@mui/material/Link";
import Paper from "@mui/material/Paper";
import Stack from "@mui/material/Stack";
import Typography from "@mui/material/Typography";
import { useAuth } from "../auth";
import SiteFooter from "../components/SiteFooter";

const FEATURES = [
  {
    title: "角色快照",
    body: "游戏内执行 /wga snapshot，记录装备、天赋和专业。数据先留在本机，需要时再同步到网站。",
  },
  {
    title: "装备提升",
    body: "按当前职业和专精，查看地下城掉落与拍卖行里能提升的装备，并给出预计提升数值。",
  },
  {
    title: "寻求组队与活动",
    body: "浏览寻求组队名单，查看本会活动、报名和签到。活动以游戏内插件为主。",
  },
  {
    title: "附魔订单",
    body: "在角色装备格旁选择附魔并生成订单，可发到公会和订单频道。",
  },
  {
    title: "聊天与公益",
    body: "右键角色名字可以选中目标、交易或邀请入会。法师可放入整组水和面包，并按对方等级施放增益。",
  },
  {
    title: "意见反馈",
    body: "不用注册即可提交问题和建议。请写清插件版本和复现步骤。",
  },
];

export default function IntroPage() {
  const auth = useAuth();
  return (
    <Box sx={{ minHeight: "100vh" }}>
      <Box
        sx={{
          borderBottom: 1,
          borderColor: "divider",
          bgcolor: "rgba(16,21,28,0.85)",
          backdropFilter: "blur(8px)",
        }}
      >
        <Container maxWidth="md">
          <Stack direction="row" spacing={1.5} sx={{ alignItems: "center", py: 1.25, flexWrap: "wrap" }}>
            <Box component="img" src="/wga-logo.png" alt="" width={28} height={28} sx={{ borderRadius: "7px" }} />
            <Typography variant="h6" sx={{ fontWeight: 700 }}>
              WGA
            </Typography>
            <Typography variant="body2" color="text.secondary" sx={{ flex: 1 }}>
              公会助手
            </Typography>
            {auth.token ? (
              <Button component={RouterLink} to="/characters" variant="contained" size="small">
                进入角色
              </Button>
            ) : (
              <>
                <Button component={RouterLink} to="/login" color="inherit" size="small">
                  登录
                </Button>
                <Button component={RouterLink} to="/register" variant="contained" size="small">
                  注册
                </Button>
              </>
            )}
          </Stack>
        </Container>
      </Box>

      <Container maxWidth="md" sx={{ py: 4 }}>
        <Stack spacing={1.5} sx={{ mb: 3 }}>
          <Typography variant="h4" sx={{ fontWeight: 700 }}>
            魔兽世界：无限 公会助手
          </Typography>
          <Typography variant="body1" color="text.secondary">
            WGA 是游戏内插件。它帮你查看角色、装备提升、寻求组队和本会活动。插件本身不联网，快照保存在本地。
          </Typography>
          <Stack direction="row" spacing={1.5} sx={{ flexWrap: "wrap", pt: 1 }}>
            <Button
              href="https://www.curseforge.com/wow/addons/wga-guild-assistant"
              target="_blank"
              rel="noreferrer"
              variant="contained"
            >
              从 CurseForge 安装
            </Button>
            <Button href="https://github.com/oldfeel/wga" target="_blank" rel="noreferrer" variant="outlined">
              查看源码
            </Button>
            <Button component={RouterLink} to="/feedback" variant="outlined">
              意见反馈
            </Button>
          </Stack>
        </Stack>

        <Box
          sx={{
            display: "grid",
            gridTemplateColumns: { xs: "1fr", sm: "1fr 1fr" },
            gap: 1.5,
            mb: 3,
          }}
        >
          {FEATURES.map((item) => (
            <Paper key={item.title} sx={{ p: 2 }}>
              <Typography variant="subtitle1" sx={{ fontWeight: 700, mb: 0.5 }}>
                {item.title}
              </Typography>
              <Typography variant="body2" color="text.secondary">
                {item.body}
              </Typography>
            </Paper>
          ))}
        </Box>

        <Paper sx={{ p: 2.5, mb: 2 }}>
          <Typography variant="h6" sx={{ mb: 1 }}>
            安装与使用
          </Typography>
          <Stack spacing={1}>
            <Typography variant="body2" color="text.secondary">
              1. 从 CurseForge 安装 WGA，或把插件目录放到 Interface/AddOns。
            </Typography>
            <Typography variant="body2" color="text.secondary">
              2. 进入游戏后输入 /wga 打开插件。
            </Typography>
            <Typography variant="body2" color="text.secondary">
              3. 需要云端角色、公会和活动时，再登录本站。插件本地功能不依赖登录。
            </Typography>
          </Stack>
          <Typography variant="body2" sx={{ mt: 1.5 }}>
            常用命令：/wga　/wga snapshot　/wga activity
          </Typography>
        </Paper>

        <Typography variant="body2" color="text.secondary">
          网站用于查看已同步的角色、公会和活动。
          {auth.token ? (
            <>
              {" "}
              <Link component={RouterLink} to="/characters">
                进入角色
              </Link>
            </>
          ) : (
            <>
              {" "}
              <Link component={RouterLink} to="/login">
                登录
              </Link>
            </>
          )}
        </Typography>
        <SiteFooter />
      </Container>
    </Box>
  );
}
