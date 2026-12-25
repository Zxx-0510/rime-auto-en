#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

detect_rime_dir() {
    local candidates=(
        "${HOME}/.local/share/fcitx5/rime"
        "${HOME}/.config/ibus/rime"
        "${HOME}/Library/Rime"
    )
    for d in "${candidates[@]}"; do
        if [[ -d "${d}" ]]; then
            echo "${d}"
            return 0
        fi
    done
    return 1
}

if [[ $# -ge 1 ]]; then
    RIME_DIR="$1"
else
    RIME_DIR="$(detect_rime_dir || true)"
fi

if [[ -z "${RIME_DIR}" || ! -d "${RIME_DIR}" ]]; then
    echo "未自动检测到 Rime 用户目录，请手动传入路径：" >&2
    echo "  bash scripts/install.sh /path/to/rime" >&2
    exit 1
fi

mkdir -p "${RIME_DIR}/lua"
cp -v "${REPO_DIR}"/lua/auto_en_*.lua "${RIME_DIR}/lua/"

echo ""
echo "已安装 Lua 脚本至: ${RIME_DIR}/lua/"
echo "接下来请将以下补丁合并到你的方案 custom 文件（例如 ${RIME_DIR}/rime_ice.custom.yaml）："
echo ""
cat << 'EOF'
patch:
  "engine/processors/@before 0": lua_processor@*auto_en_processor
  "engine/translators/@before 6": lua_translator@*auto_en_translator
  "engine/filters/@before last": lua_filter@*auto_en_filter
EOF
echo ""
echo "完成后执行一次「重新部署」(Deploy) 即可生效；后续学习新英文词无需再部署。"
