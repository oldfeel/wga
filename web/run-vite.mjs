import { realpathSync } from "node:fs";
import { spawn } from "node:child_process";

// 从工作区别名启动时，先切到真实路径，避免 Vite 依赖预构建和 Rollup 路径不一致。
process.chdir(realpathSync(process.cwd()));

const child = spawn("vite", process.argv.slice(2), {
  stdio: "inherit",
  shell: true,
});
child.on("exit", (code, signal) => {
  if (signal) process.kill(process.pid, signal);
  process.exit(code ?? 1);
});
