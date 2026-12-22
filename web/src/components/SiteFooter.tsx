import Link from "@mui/material/Link";
import Stack from "@mui/material/Stack";
import Typography from "@mui/material/Typography";

export default function SiteFooter() {
  return (
    <>
      <Typography variant="body2" color="text.secondary" sx={{ mt: 2 }}>
        宜阳县树皮软件开发工作室 · MIT · 微信 oldfeel · 邮箱 hyt5926@163.com
      </Typography>
      <Stack direction="row" spacing={2} sx={{ mt: 1, mb: 2, flexWrap: "wrap" }}>
        <Link href="https://www.curseforge.com/wow/addons/wga-guild-assistant">CurseForge</Link>
        <Link href="/">插件介绍</Link>
        <Link href="https://wga.datakeep.site/">示例网站</Link>
        <Link href="https://github.com/oldfeel/wga">源码</Link>
        <Link href="/feedback">意见反馈</Link>
      </Stack>
    </>
  );
}
