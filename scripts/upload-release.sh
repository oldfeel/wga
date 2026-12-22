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

DEPLOY_SSH="${DEPLOY_SSH:-root@wga.datakeep.site}"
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
if [[ ! -e "$BUNDLE" ]]; then
  echo "找不到 $BUNDLE，请先 ./scripts/build-release.sh" >&2
  exit 1
fi

# 解析 symlink 真实文件名，便于远端留档（macOS 无 readlink -f）
if REAL_BUNDLE="$(readlink -f "$BUNDLE" 2>/dev/null)"; then
  :
elif command -v python3 >/dev/null 2>&1; then
  REAL_BUNDLE="$(python3 -c "import os; print(os.path.realpath(r'''$BUNDLE'''))")"
else
  REAL_BUNDLE="$BUNDLE"
fi
REMOTE_NAME="$(basename "$REAL_BUNDLE")"

echo "==> 上传 → ${DEPLOY_SSH}:${REMOTE_BUNDLE_DIR}/"
ssh "$DEPLOY_SSH" "mkdir -p '$REMOTE_BUNDLE_DIR' '$DEPLOY_DIR/scripts'"
scp "$REAL_BUNDLE" "${DEPLOY_SSH}:${REMOTE_BUNDLE_DIR}/${REMOTE_NAME}"
# 同步安装脚本，避免服务器未 git pull 时缺少 install-release.sh
scp "$ROOT/scripts/install-release.sh" "${DEPLOY_SSH}:${DEPLOY_DIR}/scripts/install-release.sh"
ssh "$DEPLOY_SSH" "ln -sfn '${REMOTE_NAME}' '${REMOTE_BUNDLE_DIR}/wga-release-latest.tar.gz' && chmod +x '${DEPLOY_DIR}/scripts/install-release.sh'"

echo "==> 远端安装（不编译）"
ssh "$DEPLOY_SSH" "cd '$DEPLOY_DIR' && ./scripts/install-release.sh '${REMOTE_BUNDLE_DIR}/wga-release-latest.tar.gz'"

echo
echo "远程部署完成。"
echo "  SSH:  $DEPLOY_SSH"
echo "  目录: $DEPLOY_DIR"
echo "  包:   $REMOTE_NAME"
