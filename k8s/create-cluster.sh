#!/usr/bin/env bash
# learn-k8s クラスタ (kind) を作成する。
# nested container 特有の設定を吸収するラッパー:
#   - KIND_EXPERIMENTAL_CONTAINERD_SNAPSHOTTER=fuse-overlayfs
#     （ノード内 containerd の overlay-on-overlay を回避）
#   - kind-config.yaml で kube-proxy を nftables モードにする
#     （ホストカーネルと iptables-nft の非互換で iptables モードが失敗するため）
set -euo pipefail

CLUSTER_NAME="learn-k8s"
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${DIR}/.." && pwd)"

# dockerd が起動していなければ start-env.sh で起動する（毎起動の初期化が
# 走っていないシェルでも動くように自己修復する）。
if ! sudo docker info >/dev/null 2>&1; then
  echo "dockerd が起動していないため scripts/start-env.sh を実行します。"
  bash "${REPO_ROOT}/scripts/start-env.sh"
fi

# docker グループがまだ現在シェルに反映されていなければ sg で入り直す。
if ! docker info >/dev/null 2>&1; then
  if id -nG "$(id -un)" | tr ' ' '\n' | grep -qx docker; then
    exec sg docker -c "'${BASH_SOURCE[0]}' $*"
  fi
  echo "docker にアクセスできません。'newgrp docker' を実行してから再試行してください。" >&2
  exit 1
fi

export KIND_EXPERIMENTAL_CONTAINERD_SNAPSHOTTER=fuse-overlayfs

if kind get clusters 2>/dev/null | grep -qx "${CLUSTER_NAME}"; then
  echo "クラスタ '${CLUSTER_NAME}' は既に存在します。"
else
  kind create cluster --config "${DIR}/kind-config.yaml" --wait 150s
fi

kubectl cluster-info --context "kind-${CLUSTER_NAME}"
kubectl get nodes -o wide
