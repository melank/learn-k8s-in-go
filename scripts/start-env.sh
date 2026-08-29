#!/usr/bin/env bash
# 起動ごとに必要なランタイム初期化（Cloud Agent の start フェーズ）。
# dockerd の起動と nested container 向けのカーネル/iptables 調整を行う。
# 冪等かつ再起動に強いように書いてあり、準備完了を確認してから return する。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

log() { printf '\n=== %s ===\n' "$*"; }

log "sysctl (Kubernetes in Docker 向け)"
# kubelet/etcd が多数の inotify watch とファイルを開くため上限を引き上げる。
sudo sysctl -qw fs.inotify.max_user_watches=1048576 || true
sudo sysctl -qw fs.inotify.max_user_instances=8192 || true
sudo sysctl -qw fs.file-max=2097152 || true

log "dockerd を起動"
if sudo docker info >/dev/null 2>&1; then
  echo "dockerd は既に稼働中"
else
  sudo rm -f /var/run/docker.pid
  sudo nohup dockerd >/tmp/dockerd.log 2>&1 &
  for i in $(seq 1 60); do
    if sudo docker info >/dev/null 2>&1; then
      echo "dockerd 起動完了 (${i}s)"
      break
    fi
    sleep 1
  done
  if ! sudo docker info >/dev/null 2>&1; then
    echo "dockerd の起動に失敗しました。ログ:" >&2
    tail -n 40 /tmp/dockerd.log >&2 || true
    exit 1
  fi
fi

log "nested NAT 修正 (kind ノードの外向き通信)"
# ホストには nf_tables と legacy の両方の iptables が存在する。
# docker は kind ブリッジ(172.18.0.0/16)の MASQUERADE/FORWARD を nf_tables 側に書くが、
# legacy FORWARD の policy が DROP のままだと転送パケットが落ちて image pull が i/o timeout になる。
if command -v iptables-legacy >/dev/null 2>&1; then
  sudo iptables-legacy -P FORWARD ACCEPT || true
fi

log "gh browse の既定ブラウザ設定"
# ヘッドレス VM では既定の xdg-open が開けるブラウザを見つけられず失敗する。
# VNC 仮想デスクトップの Chrome で開くラッパーを既定ブラウザにする
# （Cloud Agent の仮想デスクトップ上で閲覧できる）。
# URL を出力するだけにしたい場合は下行を `gh config set browser echo` に変える。
if command -v gh >/dev/null 2>&1; then
  gh config set browser "${SCRIPT_DIR}/open-url.sh" 2>/dev/null || true
fi

log "start フェーズ完了"
