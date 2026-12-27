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
    body: "游戏内执行 /wga snapshot，记录装备、幻化、天赋和专业。角色页可以预览当前装备。数据先留在本机，需要时再同步到网站。",
  },
  {
    title: "装备提升",
    body: "按当前职业和专精，查看副本、团本掉落与拍卖行里能提升的装备。背包和任务奖励上也会标出可提升的装等和提升数值。",
  },
  {
    title: "寻求组队",
    body: "浏览寻求组队名单，按条件筛选，用密语模板联系队长。不合适的队长可以先跳过一段时间。",
  },
  {
    title: "本会活动",
    body: "在游戏里创建活动、报名和签到。网站用于查看已同步的公会活动和角色。",
  },
  {
    title: "附魔订单",
    body: "在角色装备格旁选择附魔并生成订单，可发到公会、交易和大脚等频道。聊天里常见的附魔配方会记成收藏。",
  },
  {
    title: "聊天分组",
    body: "公共频道按附魔、任务、地下城、团本、战场和其他分组查看。分组可以暂停，关键词可以自己改。",
  },
  {
    title: "公益",
    body: "公开值班后，别人可以按 Buff、开门、传送、开箱子、切位面找到你。对方密语请求会进入队列，切位面由值班的人邀请。",
  },
  {
    title: "聊天与职业协助",
    body: "右键角色名字可以选中目标、交易或邀请入会。法师可放入整组水和面包，并施放增益或主城传送门。战士可在头像下查看战斗怒吼剩余时间。",
  },
  {
    title: "商人、爆本与模块",
    body: "商人处可自动修理、优先公会修理、出售灰色垃圾，这些默认关闭。头像旁可查看最近 24 小时的进本和爆本记录。聊天、订单、公益等模块可以在插件列表里单独关闭。",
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
            WGA 是游戏内插件。它帮你查看角色和装备提升，浏览寻求组队，处理附魔订单和聊天分组，并使用公益、本会活动。插件本身不联网，快照保存在本地。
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
              1. 从 CurseForge 安装 WGA。完整安装需要主插件和聊天、订单、装备提升、寻求组队、公益等模块。
            </Typography>
            <Typography variant="body2" color="text.secondary">
              2. 进入游戏后输入 /wga 打开插件。不需要的模块可以在插件列表里关闭。
            </Typography>
            <Typography variant="body2" color="text.secondary">
              3. 需要云端角色、公会和活动时，再登录本站。插件本地功能不依赖登录。
            </Typography>
          </Stack>
          <Typography variant="body2" sx={{ mt: 1.5 }}>
            常用命令：/wga　/wga snapshot　/wga activity　/wga chat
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
