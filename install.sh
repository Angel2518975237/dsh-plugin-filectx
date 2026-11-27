#!/usr/bin/env bash
# dsh-plugin-filectx 安装脚本
#
# 把插件包复制到两处解析位置：
#   1. ~/node_modules/dsh-plugin-filectx            —— preset 组合行的包解析路径
#   2. ~/.dsh/profiles/<profile>/node_modules/...   —— 已存在时同步刷新
#
# 第 2 处很关键：当插件是通过 `dsh plugin install`（profile 依赖）装的，
# profile 的 node_modules **优先于** ~/node_modules 被解析；只更新前者会让
# 宿主继续跑旧代码（lib/ 里的 index.js 仍是上一版，症状是 /filectx-api 仍 404）。
set -euo pipefail

SRC="$(cd "$(dirname "$0")" && pwd)"
DEST="$HOME/node_modules/dsh-plugin-filectx"

if [ ! -f "$SRC/lib/index.js" ] || [ ! -f "$SRC/lib/client.js" ]; then
  echo "错误：请在仓库根目录运行本脚本（找不到 lib/index.js 或 lib/client.js）" >&2
  exit 1
fi

install_one() {
  local dest="$1"
  # rm -rf 先断开与 pnpm 硬链接的关联，避免写入穿透到全局 store。
  rm -rf "$dest"
  mkdir -p "$dest/lib"
  cp "$SRC/package.json" "$dest/package.json"
  cp "$SRC/lib/index.js" "$dest/lib/index.js"
  cp "$SRC/lib/client.js" "$dest/lib/client.js"
  echo "✅ 已安装到 $dest"
}

mkdir -p "$HOME/node_modules"
install_one "$DEST"

# 同步已存在的 profile 拷贝（dsh plugin install 的落点）。
synced=0
for dir in "$HOME"/.dsh/profiles/*/node_modules/dsh-plugin-filectx; do
  [ -d "$dir" ] || continue
  install_one "$dir"
  synced=$((synced + 1))
done
if [ "$synced" -eq 0 ]; then
  echo "ℹ️  未发现 profile 内的插件拷贝（只装了 preset 行时属于正常情况）。"
fi

echo
echo "下一步：重启 dsh host（两端都要重新加载：宿主半注册路由，客户端半重打包）。"
echo "  在跑 dsh web 的终端里 Ctrl+C，然后重新执行原来的启动命令。"
echo "  重启后自检： curl -s http://127.0.0.1:3080/filectx-api/ping"
echo "  期望输出： {\"ok\":true,\"plugin\":\"dsh-plugin-filectx\"}"
echo
echo "若还没把插件行加入 agent preset："
echo "  快捷方式：  ./add-to-preset.sh standard"
echo "  手动方式：  编辑 ~/.dsh/.agent-presets/<你的preset>/agent.cordis.yml，追加："
echo
echo "  - id: file-context-menu"
echo "    name: 'dsh-plugin-filectx'"
