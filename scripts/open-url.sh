#!/usr/bin/env bash
# gh browse / xdg-open から呼ばれ、渡された URL を VNC 仮想デスクトップの
# Chrome で開く。Cloud Agent の仮想デスクトップ（Cursor の画面）で閲覧できる。
# ヘッドレスなシェル（DISPLAY 未設定）から呼ばれても動くよう DISPLAY を補う。
set -euo pipefail
exec env DISPLAY="${DISPLAY:-:1}" google-chrome --no-first-run "$@"
