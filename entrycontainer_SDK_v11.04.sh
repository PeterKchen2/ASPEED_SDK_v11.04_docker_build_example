#!/bin/bash

# 啟用嚴格錯誤檢查模式：
# -e: 任何指令失敗即刻退出
# -u: 使用未定義變數時報錯退出
# -o pipefail: 管道（pipe）中任何一個指令失敗，整行即算失敗
set -euo pipefail

# 顯示腳本使用說明的函式
usage() {
    cat <<EOF
用途: 讀取 mirror.ini 設定，並啟動內含 DL_DIR 與 SSTATE_DIR 掛載路徑的 OpenBMC 編譯 Docker 容器。

用法:
  $(basename "$0") [mirror.ini 路徑]

說明:
  若未指定 mirror.ini，預設使用當前目錄下的 ./mirror.ini

mirror.ini 必填項目:
  DL_DIR=/path/to/downloads
  SSTATE_DIR=/path/to/sstate-cache
  BB_GENERATE_MIRROR_TARBALLS=0 或 1
  BB_GIT_SHALLOW=0 或 1
  BB_GIT_SHALLOW_DEPTH=0 或 1
  BB_GENERATE_SHALLOW_TARBALLS=0 或 1
  BB_FETCH_PREMIRRORONLY=0 或 1
  BB_NO_NETWORK=0 或 1

mirror.ini 選填項目 (若未設定則使用預設值):
  MIRROR_DOWNLOADS=/mirror/downloads
  MIRROR_SSTATE=/mirror/sstate-cache

範例:
  $(basename "$0")
  $(basename "$0") /etc/yocto/mirror.ini
EOF
}

# 取得設定檔路徑，若未提供參數則預設為 ./mirror.ini
INI_FILE="${1:-./mirror.ini}"

# 檢查設定檔是否存在
if [[ ! -f "$INI_FILE" ]]; then
    echo "錯誤: 找不到設定檔: $INI_FILE" >&2
    usage
    exit 1
fi

# -----------------------------------------------------------------------------
# 核心邏輯：解析 INI 設定檔
# -----------------------------------------------------------------------------
# 嚴格只接受 "KEY=VALUE" 形式，並自動跳過註解與空白行
while IFS='=' read -r key value; do
    # 移除 KEY 與 VALUE 前後的空白字元（含 Space 與 Tab）
    key="$(echo "$key" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
    value="$(echo "$value" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"

    # 跳過空行
    [[ -z "$key" ]] && continue
    # 跳過以 # 開頭的註解行
    [[ "$key" =~ ^# ]] && continue

    # 依據 KEY 值將 VALUE 指派給對應的 Shell 變數
    case "$key" in
        DL_DIR)                      DL_DIR="$value" ;;
        SSTATE_DIR)                  SSTATE_DIR="$value" ;;
        MIRROR_DOWNLOADS)            MIRROR_DOWNLOADS="$value" ;;
        MIRROR_SSTATE)               MIRROR_SSTATE="$value" ;;
        BB_GENERATE_MIRROR_TARBALLS) BB_GENERATE_MIRROR_TARBALLS="$value" ;;
        BB_GIT_SHALLOW)              BB_GIT_SHALLOW="$value" ;;
        BB_GIT_SHALLOW_DEPTH)        BB_GIT_SHALLOW_DEPTH="$value" ;;
        BB_GENERATE_SHALLOW_TARBALLS) BB_GENERATE_SHALLOW_TARBALLS="$value" ;;
        BB_FETCH_PREMIRRORONLY)      BB_FETCH_PREMIRRORONLY="$value" ;;
        BB_NO_NETWORK)               BB_NO_NETWORK="$value" ;;
        TMPDIR)                      TMPDIR="$value" ;;
        *)                           ;; # 忽略未定義的 key
    esac
done < "$INI_FILE"

# -----------------------------------------------------------------------------
# 變數檢查與預設值指派
# -----------------------------------------------------------------------------
# 驗證必要變數是否存在（若未在 INI 中設定，此處會觸發 set -u 或是產生錯誤訊息並退出）
: "${DL_DIR:?mirror.ini 未設定 DL_DIR}"
: "${SSTATE_DIR:?mirror.ini 未設定 SSTATE_DIR}"
: "${BB_GENERATE_MIRROR_TARBALLS:?mirror.ini 未設定 BB_GENERATE_MIRROR_TARBALLS}"
: "${BB_GIT_SHALLOW:?mirror.ini 未設定 BB_GIT_SHALLOW}"
: "${BB_GIT_SHALLOW_DEPTH:?mirror.ini 未設定 BB_GIT_SHALLOW_DEPTH}"
: "${BB_GENERATE_SHALLOW_TARBALLS:?mirror.ini 未設定 BB_GENERATE_SHALLOW_TARBALLS}"
: "${BB_FETCH_PREMIRRORONLY:?mirror.ini 未設定 BB_FETCH_PREMIRRORONLY}"
: "${BB_NO_NETWORK:?mirror.ini 未設定 BB_NO_NETWORK}"
: "${TMPDIR:?mirror.ini 未設定 TMPDIR}"

# 針對選填項目設定預設值（若先前未讀取到值，則套用後方欄位）
MIRROR_DOWNLOADS="${MIRROR_DOWNLOADS:-/mirror/downloads}"
MIRROR_SSTATE="${MIRROR_SSTATE:-/mirror/sstate-cache}"

# 建立本機對應的資料夾，確保後續掛載或複製時路徑存在
mkdir -p "$DL_DIR" "$SSTATE_DIR" "${TMPDIR}"
mkdir -p "$MIRROR_DOWNLOADS" "$MIRROR_SSTATE"

# -----------------------------------------------------------------------------
# Docker 掛載參數與環境變數準備
# -----------------------------------------------------------------------------
HOME_DIR="${HOME}"
REPO_DIR=$(realpath ./SDK_v11.04)
MOUNT_DIRS=""
PASSTHROUGH_ADDITIONS=""

# 配置下載目錄 (DL_DIR) 的 Docker 掛載參數
# 將本機的 DL_DIR 掛載至容器內使用者的 downloads 目錄，並傳遞 DL_DIR 環境變數
if [ -n "${DL_DIR}" ]; then
   MOUNT_DIRS="--volume $(readlink -f "${DL_DIR}"):/downloads:rw --env DL_DIR=/downloads"
   PASSTHROUGH_ADDITIONS="DL_DIR"
fi

# 配置快取目錄 (SSTATE_DIR) 的 Docker 掛載參數
# 將本機的 SSTATE_DIR 掛載至容器內使用者的 sstate 目錄，並傳遞 SSTATE_DIR 環境變數
if [ -n "${SSTATE_DIR}" ]; then
   MOUNT_DIRS="${MOUNT_DIRS} --volume $(readlink -f "${SSTATE_DIR}"):/sstate-cache:rw --env SSTATE_DIR=/sstate-cache"
   # 將 SSTATE_DIR 加入白名單，與先前的 DL_DIR 以空格分隔
   PASSTHROUGH_ADDITIONS="${PASSTHROUGH_ADDITIONS} SSTATE_DIR"
fi

# 配置快取目錄 (TMPDIR) 的 Docker 掛載參數
# 將本機的 TMPDIR 掛載至容器內使用者的 sstate 目錄，並傳遞 TMPDIR 環境變數
if [ -n "${TMPDIR}" ]; then
   MOUNT_DIRS="${MOUNT_DIRS} --volume $(readlink -f "${TMPDIR}"):/release/tmp:rw --env TMPDIR=/release/tmp"
  # 將 TMPDIR 加入白名單，與先前的 DL_DIR 以空格分隔
  PASSTHROUGH_ADDITIONS="${PASSTHROUGH_ADDITIONS} TMPDIR"
fi

PASSTHROUGH_ADDITIONS="${PASSTHROUGH_ADDITIONS} BB_GENERATE_MIRROR_TARBALLS BB_GIT_SHALLOW BB_GIT_SHALLOW_DEPTH BB_GENERATE_SHALLOW_TARBALLS BB_FETCH_PREMIRRORONLY BB_NO_NETWORK SOURCE_MIRROR_URL SSTATE_MIRRORS BB_PRESSURE_MAX_CPU BB_PRESSURE_MAX_MEMORY INHERIT"
# -----------------------------------------------------------------------------
# 啟動 Docker 進行 OpenBMC 編譯
# -----------------------------------------------------------------------------
docker run \
  --memory=52g \
  --memory-swap=52g \
  --pids-limit=32768 \
  --ulimit nofile=262144:262144 --ulimit nproc=131072:131072 \
  --volume ${REPO_DIR}:${HOME_DIR}/openbmc:rw \
  --volume /mirror:/mirror:rw \
  --env BB_NUMBER_THREADS="10" \
  --env PARALLEL_MAKE="-j 10" \
  --env BB_PRESSURE_MAX_CPU="15000" \
  --env BB_PRESSURE_MAX_MEMORY="15000" \
  --env BB_GENERATE_MIRROR_TARBALLS=${BB_GENERATE_MIRROR_TARBALLS} \
  --env BB_GIT_SHALLOW=${BB_GIT_SHALLOW} \
  --env BB_GIT_SHALLOW_DEPTH=${BB_GIT_SHALLOW_DEPTH} \
  --env BB_GENERATE_SHALLOW_TARBALLS=${BB_GENERATE_SHALLOW_TARBALLS} \
  --env BB_FETCH_PREMIRRORONLY=${BB_FETCH_PREMIRRORONLY} \
  --env BB_NO_NETWORK=${BB_NO_NETWORK} \
  --env INHERIT="own-mirrors" \
  --env SOURCE_MIRROR_URL="file://${MIRROR_DOWNLOADS}" \
  --env SSTATE_MIRRORS="file://.*  file://${MIRROR_SSTATE}/PATH" \
  --workdir=${HOME_DIR}/openbmc \
  ${MOUNT_DIRS} \
  ${PASSTHROUGH_ADDITIONS:+--env BB_ENV_PASSTHROUGH_ADDITIONS="${PASSTHROUGH_ADDITIONS}"} \
  --env TERM=xterm-256color --env SHELL=/bin/bash \
  --rm --init --tty --interactive \
  --hostname dockerbmc \
  obmcbuilder

