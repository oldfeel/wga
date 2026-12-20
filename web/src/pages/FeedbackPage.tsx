import { useEffect, useState, type FormEvent } from "react";
import Alert from "@mui/material/Alert";
import Box from "@mui/material/Box";
import Button from "@mui/material/Button";
import MenuItem from "@mui/material/MenuItem";
import Paper from "@mui/material/Paper";
import Stack from "@mui/material/Stack";
import TextField from "@mui/material/TextField";
import Typography from "@mui/material/Typography";
import { api } from "../api";
import SiteFooter from "../components/SiteFooter";

export default function FeedbackPage() {
  const [kind, setKind] = useState<"bug" | "suggestion">("bug");
  const [version, setVersion] = useState("");
  const [body, setBody] = useState("");
  const [contact, setContact] = useState("");
  const [captchaId, setCaptchaId] = useState("");
  const [captchaImg, setCaptchaImg] = useState("");
  const [captchaCode, setCaptchaCode] = useState("");
  const [err, setErr] = useState("");
  const [ok, setOk] = useState("");
  const [busy, setBusy] = useState(false);

  async function loadCaptcha() {
    try {
      const c = await api.captcha();
      setCaptchaId(c.captcha_id);
      setCaptchaImg(c.image);
      setCaptchaCode("");
    } catch (ex) {
      setCaptchaImg("");
      setErr(ex instanceof Error ? ex.message : String(ex));
    }
  }

  useEffect(() => {
    loadCaptcha();
  }, []);

  async function submit(e: FormEvent) {
    e.preventDefault();
    setBusy(true);
    setErr("");
    setOk("");
    try {
      await api.submitFeedback({
        kind,
        addon_version: version.trim(),
        body: body.trim(),
        contact: contact.trim(),
        captcha_id: captchaId,
        captcha_code: captchaCode.trim(),
      });
      setOk("已收到。我们会按你留下的说明查看。");
      setBody("");
      await loadCaptcha();
    } catch (ex) {
      setErr(ex instanceof Error ? ex.message : String(ex));
      await loadCaptcha();
    } finally {
      setBusy(false);
    }
  }

  return (
    <Box sx={{ minHeight: "100vh", bgcolor: "background.default" }}>
      <Box sx={{ maxWidth: 640, mx: "auto", p: 3 }}>
        <Paper component="form" onSubmit={submit} sx={{ p: 3 }}>
          <Typography variant="h5" gutterBottom>
            意见反馈
          </Typography>
          <Typography variant="body2" color="text.secondary" sx={{ mb: 2 }}>
            不用注册。请写清插件版本和复现步骤。这里只收问题和建议。
          </Typography>
          <Stack spacing={2}>
            <TextField
              select
              label="类型"
              value={kind}
              onChange={(e) => setKind(e.target.value as "bug" | "suggestion")}
              size="small"
            >
              <MenuItem value="bug">问题</MenuItem>
              <MenuItem value="suggestion">建议</MenuItem>
            </TextField>
            <TextField
              label="插件版本"
              value={version}
              onChange={(e) => setVersion(e.target.value)}
              size="small"
              placeholder="例如 1.1.29"
            />
            <TextField
              label="说明"
              value={body}
              onChange={(e) => setBody(e.target.value)}
              required
              multiline
              minRows={5}
            />
            <TextField
              label="联系方式（选填）"
              value={contact}
              onChange={(e) => setContact(e.target.value)}
              size="small"
            />
            <Box>
              <Typography variant="caption" color="text.secondary">
                验证码
              </Typography>
              <Stack direction="row" spacing={1} sx={{ mt: 0.5, mb: 1, alignItems: "center" }}>
                {captchaImg ? (
                  <Box
                    component="img"
                    src={captchaImg}
                    alt="验证码"
                    width={140}
                    height={48}
                    title="点击刷新"
                    onClick={loadCaptcha}
                    sx={{ borderRadius: 1, border: 1, borderColor: "divider", cursor: "pointer" }}
                  />
                ) : (
                  <Typography variant="body2" color="text.secondary">
                    加载中…
                  </Typography>
                )}
                <Button type="button" variant="outlined" size="small" onClick={loadCaptcha} disabled={busy}>
                  刷新
                </Button>
              </Stack>
              <TextField
                value={captchaCode}
                onChange={(e) => setCaptchaCode(e.target.value)}
                placeholder="输入图中字符"
                required
                fullWidth
                size="small"
              />
            </Box>
            {err ? <Alert severity="error">{err}</Alert> : null}
            {ok ? <Alert severity="success">{ok}</Alert> : null}
            <Button type="submit" variant="contained" disabled={busy}>
              提交
            </Button>
          </Stack>
        </Paper>
        <SiteFooter />
      </Box>
    </Box>
  );
}
