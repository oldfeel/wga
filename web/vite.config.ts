import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";

// 工作区路径和真实路径不一致时，Rollup 会把 index.html 收成绝对路径并构建失败。
const root = fs.realpathSync(path.dirname(fileURLToPath(import.meta.url)));

export default defineConfig({
  root,
  plugins: [react()],
  server: {
    port: 5173,
    proxy: {
      "/api": {
        target: "http://127.0.0.1:8088",
        changeOrigin: true,
      },
    },
  },
});
