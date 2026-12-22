#!/usr/bin/env bash
# 本机：编译打包 → scp 上传 → SSH 在服务器执行 install-release（服务器不编译）。
#
# 用法:
#   ./scripts/upload-release.sh
#   DEPLOY_SSH=root@1.2.3.4 ./scripts/upload-release.sh
#   ./scripts/upload-release.sh --skip-build   # 复用已有 release/wga-release-latest.tar.gz
#
# Windows：Git Bash / WSL。需已配置 SSH 密钥到服务器。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

# 默认用本机 ~/.ssh/config 里的 DataKeep 别名（带 IdentityFile）；也可用 root@IP
DEPLOY_SSH="${DEPLOY_SSH:-DataKeep}"
DEPLOY_DIR="${DEPLOY_DIR:-/root/git/wga}"
REMOTE_BUNDLE_DIR="${REMOTE_BUNDLE_DIR:-$DEPLOY_DIR/release}"
SKIP_BUILD=false

for arg in "$@"; do
  case "$arg" in
    --skip-build) SKIP_BUILD=true ;;
    -h|--help)
      sed -n '2,12p' "$0"
      exit 0
      ;;
    *)
      echo "未知参数: $arg" >&2
      exit 1
      ;;
  esac
done

need() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "缺少命令: $1" >&2
    exit 1
  }
}

need scp
need ssh

if [[ "$SKIP_BUILD" != "true" ]]; then
  "$ROOT/scripts/build-release.sh"
else
  echo "==> 跳过编译，使用已有包"
fi

BUNDLE="$ROOT/release/wga-release-latest.tar.gz"
# Windows/MSYS 的 ln 常变成拷贝；优先取带时间戳的包，避免远端写成自指 symlink
REAL_BUNDLE=""
if [[ -L "$BUNDLE" ]]; then
  if command -v readlink >/dev/null 2>&1; then
    REAL_BUNDLE="$(readlink -f "$BUNDLE" 2>/dev/null || readlink "$BUNDLE" || true)"
  fi
fi
if [[ -z "$REAL_BUNDLE" || ! -f "$REAL_BUNDLE" ]]; then
  REAL_BUNDLE="$(ls -1t "$ROOT"/release/wga-release-*.tar.gz 2>/dev/null | grep -v 'wga-release-latest\.tar\.gz$' | head -1 || true)"
fi
if [[ -z "$REAL_BUNDLE" || ! -f "$REAL_BUNDLE" ]]; then
  if [[ -f "$BUNDLE" ]]; then
    REAL_BUNDLE="$BUNDLE"
  fi
fi
if [[ -z "$REAL_BUNDLE" || ! -f "$REAL_BUNDLE" ]]; then
  echo "找不到发布包，请先 ./scripts/build-release.sh" >&2
  exit 1
fi
REMOTE_NAME="$(basename "$REAL_BUNDLE")"
if [[ "$REMOTE_NAME" == "wga-release-latest.tar.gz" ]]; then
  REMOTE_NAME="wga-release-$(date +%Y%m%d-%H%M%S).tar.gz"
fi

echo "==> 上传 $REMOTE_NAME → ${DEPLOY_SSH}:${REMOTE_BUNDLE_DIR}/"
ssh "$DEPLOY_SSH" "mkdir -p '$REMOTE_BUNDLE_DIR' '$DEPLOY_DIR/scripts'"
scp "$REAL_BUNDLE" "${DEPLOY_SSH}:${REMOTE_BUNDLE_DIR}/${REMOTE_NAME}"
# 同步安装脚本，避免服务器未 git pull 时缺少 install-release.sh
scp "$ROOT/scripts/install-release.sh" "${DEPLOY_SSH}:${DEPLOY_DIR}/scripts/install-release.sh"
ssh "$DEPLOY_SSH" "cd '$REMOTE_BUNDLE_DIR' && rm -f wga-release-latest.tar.gz && ln -s '${REMOTE_NAME}' wga-release-latest.tar.gz && chmod +x '$DEPLOY_DIR/scripts/install-release.sh'"

echo "==> 远端安装（不编译）"
ssh "$DEPLOY_SSH" "cd '$DEPLOY_DIR' && ./scripts/install-release.sh '${REMOTE_BUNDLE_DIR}/${REMOTE_NAME}'"

echo
echo "远程部署完成。"
echo "  SSH:  $DEPLOY_SSH"
echo "  目录: $DEPLOY_DIR"
echo "  包:   $REMOTE_NAME"
