#!/bin/bash

# sync_build_mirror.sh
# 用途: 從 mirror.ini 讀取設定，將已完成 build 的 DL_DIR 與 SSTATE_DIR 同步到 mirror 目錄
#
# mirror.ini 範例內容:
#   DL_DIR=/build/poky/downloads
#   SSTATE_DIR=/build/poky/sstate-cache
#   MIRROR_DOWNLOADS=/mirror/downloads
#   MIRROR_SSTATE=/mirror/sstate-cache
#
# 用法:
#   ./sync_build_mirror.sh [mirror.ini 路徑]
#
# 若未提供參數，預設會在目前目錄尋找 ./mirror.ini

set -euo pipefail

usage() {
    cat <<EOF
用途: 從 mirror.ini 讀取設定，將已完成 build 的 DL_DIR 與 SSTATE_DIR 同步到 mirror 目錄

用法:
  $(basename "$0") [mirror.ini 路徑]

說明:
  若未指定 mirror.ini，預設使用 ./mirror.ini

mirror.ini 需至少包含:
  DL_DIR=/path/to/downloads
  SSTATE_DIR=/path/to/sstate-cache

可選項 (若未設定則用預設值):
  MIRROR_DOWNLOADS=/mirror/downloads
  MIRROR_SSTATE=/mirror/sstate-cache

範例:
  $(basename "$0")
  $(basename "$0") /etc/yocto/mirror.ini
EOF
}

INI_FILE="${1:-./mirror.ini}"

if [[ ! -f "$INI_FILE" ]]; then
    echo "錯誤: 找不到設定檔 mirror.ini: $INI_FILE" >&2
    usage
    exit 1
fi

# 讀取 mirror.ini
# 嚴格只接受 "KEY=VALUE" 形式，忽略註解與空白行
# shellcheck disable=SC1090
while IFS='=' read -r key value; do
    # 去除前後空白
    key="$(echo "$key" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
    value="$(echo "$value" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"

    # 跳過空行與註解
    [[ -z "$key" ]] && continue
    [[ "$key" =~ ^# ]] && continue

    case "$key" in
        DL_DIR)           DL_DIR="$value" ;;
        SSTATE_DIR)       SSTATE_DIR="$value" ;;
        MIRROR_DOWNLOADS) MIRROR_DOWNLOADS="$value" ;;
        MIRROR_SSTATE)    MIRROR_SSTATE="$value" ;;
        *)                ;; # 忽略未使用的 key
    esac
done < "$INI_FILE"

# 檢查必要設定
: "${DL_DIR:?mirror.ini 未設定 DL_DIR}"
: "${SSTATE_DIR:?mirror.ini 未設定 SSTATE_DIR}"

# 設定預設值
MIRROR_DOWNLOADS="${MIRROR_DOWNLOADS:-/mirror/downloads}"
MIRROR_SSTATE="${MIRROR_SSTATE:-/mirror/sstate-cache}"

# 檢查目錄存在性
if [[ ! -d "$DL_DIR" ]]; then
    echo "錯誤: DL_DIR 不存在: $DL_DIR" >&2
    exit 1
fi

if [[ ! -d "$SSTATE_DIR" ]]; then
    echo "錯誤: SSTATE_DIR 不存在: $SSTATE_DIR" >&2
    exit 1
fi

mkdir -p "$MIRROR_DOWNLOADS" "$MIRROR_SSTATE"

echo "使用設定檔: $INI_FILE"
echo "同步 DL_DIR: $DL_DIR -> $MIRROR_DOWNLOADS"
rsync -avh --delete "$DL_DIR"/ "$MIRROR_DOWNLOADS"/

echo "同步 SSTATE_DIR: $SSTATE_DIR -> $MIRROR_SSTATE"
rsync -avh --delete "$SSTATE_DIR"/ "$MIRROR_SSTATE"/

echo "同步完成。"
