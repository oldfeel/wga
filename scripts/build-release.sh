#!/usr/bin/env bash
# 在个人电脑上交叉编译 Linux 后端 + 构建前端，打成发布包（不连服务器）。
# Windows：请在 Git Bash / WSL 中执行。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

TARGET_OS="${TARGET_OS:-linux}"
TARGET_ARCH="${TARGET_ARCH:-amd64}"
NODE_BUILD_MAX_OLD_SPACE_SIZE="${NODE_BUILD_MAX_OLD_SPACE_SIZE:-4096}"
SKIP_NPM_INSTALL="${SKIP_NPM_INSTALL:-false}"
OUT_DIR="$ROOT/release"
STAMP="$(date +%Y%m%d-%H%M%S)"
STAGE="$OUT_DIR/stage-$STAMP"
TARBALL="$OUT_DIR/wga-release-${STAMP}.tar.gz"

need() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "缺少命令: $1" >&2
    exit 1
  }
}

need go
need npm
need tar

if command -v git >/dev/null 2>&1 && git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  GIT_SHA="$(git -C "$ROOT" rev-parse --short HEAD)"
  GIT_DIRTY="$(git -C "$ROOT" status --porcelain | head -1 | wc -l | tr -d ' ')"
else
  GIT_SHA="unknown"
  GIT_DIRTY="0"
fi

echo "==> 目标: ${TARGET_OS}/${TARGET_ARCH}"
echo "==> 输出: $TARBALL"

mkdir -p "$STAGE/web" "$STAGE/migrations" "$OUT_DIR"

echo "==> 编译 server → linux 二进制"
(
  cd "$ROOT/server"
  CGO_ENABLED=0 GOOS="$TARGET_OS" GOARCH="$TARGET_ARCH" \
    go build -trimpath -ldflags="-s -w" -o "$STAGE/wga-server" ./cmd/wga
)
chmod +x "$STAGE/wga-server"

if [[ "$SKIP_NPM_INSTALL" != "true" ]]; then
  echo "==> npm install"
  (
    cd "$ROOT"
    npm install --no-audit --no-fund --include=optional
  )
else
  echo "==> 跳过 npm install（SKIP_NPM_INSTALL=true）"
fi

echo "==> 构建 web"
(
  cd "$ROOT"
  CI=1 NODE_OPTIONS="--max-old-space-size=${NODE_BUILD_MAX_OLD_SPACE_SIZE}" \
    npm run build:web
)
if [[ ! -f "$ROOT/web/dist/index.html" ]]; then
  echo "错误: web/dist/index.html 不存在，构建失败" >&2
  exit 1
fi
cp -a "$ROOT/web/dist"/. "$STAGE/web"/
cp -a "$ROOT/server/migrations"/*.sql "$STAGE/migrations"/ 2>/dev/null || true

cat >"$STAGE/MANIFEST.txt" <<EOF
name=wga
built_at=$(date -Iseconds 2>/dev/null || date)
git_sha=${GIT_SHA}
git_dirty=${GIT_DIRTY}
target_os=${TARGET_OS}
target_arch=${TARGET_ARCH}
host=$(uname -s 2>/dev/null || echo unknown)/$(uname -m 2>/dev/null || echo unknown)
EOF

echo "==> 打包"
tar -C "$STAGE" -czf "$TARBALL" .
rm -rf "$STAGE"

# 方便 upload 脚本取「最新包」（Windows/MSYS 无可靠 symlink 时改为拷贝）
LATEST="$OUT_DIR/wga-release-latest.tar.gz"
rm -f "$LATEST"
if ln -s "$(basename "$TARBALL")" "$LATEST" 2>/dev/null && [[ -L "$LATEST" ]]; then
  :
else
  rm -f "$LATEST"
  cp -f "$TARBALL" "$LATEST"
fi

echo
echo "打包完成: $TARBALL"
echo "清单: git=${GIT_SHA} dirty=${GIT_DIRTY} target=${TARGET_OS}/${TARGET_ARCH}"
echo "下一步: ./scripts/upload-release.sh   # 或手动 scp 后在服务器跑 ./scripts/install-release.sh"
