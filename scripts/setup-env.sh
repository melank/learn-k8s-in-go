#!/usr/bin/env bash
# learn-k8s-in-go の開発環境をインストールする（Cloud Agent の install フェーズ）。
# 冪等に書いてあるので何度実行しても安全。
set -euo pipefail

KIND_VERSION="v0.33.0"
KUBECTL_VERSION="v1.37.0"
ARCH="$(dpkg --print-architecture)" # amd64 を想定

log() { printf '\n=== %s ===\n' "$*"; }

log "システムパッケージ (docker.io / fuse-overlayfs / iptables)"
sudo apt-get update -qq
# Cloud Agent VM は overlay 上の overlay になるため fuse-overlayfs が必須。
# 会話を挟まないよう DEBIAN_FRONTEND=noninteractive + confold を指定する。
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
  -o Dpkg::Options::=--force-confold \
  docker.io fuse-overlayfs uidmap iptables curl ca-certificates >/dev/null
sudo dpkg --configure -a --force-confold >/dev/null 2>&1 || true

log "Docker デーモン設定 (nested container 向け fuse-overlayfs)"
# overlay-on-overlay は 'invalid argument' で失敗するので storage driver を切り替える。
sudo mkdir -p /etc/docker
sudo tee /etc/docker/daemon.json >/dev/null <<'JSON'
{
  "storage-driver": "fuse-overlayfs",
  "features": { "containerd-snapshotter": false }
}
JSON

log "docker グループへユーザーを追加"
sudo groupadd -f docker
sudo usermod -aG docker "$(id -un)"

log "kind ${KIND_VERSION}"
if ! command -v kind >/dev/null 2>&1 || [ "$(kind version 2>/dev/null | awk '{print $2}')" != "${KIND_VERSION}" ]; then
  curl -fsSLo /tmp/kind "https://kind.sigs.k8s.io/dl/${KIND_VERSION}/kind-linux-${ARCH}"
  sudo install -m 0755 /tmp/kind /usr/local/bin/kind
  rm -f /tmp/kind
fi
kind version

log "kubectl ${KUBECTL_VERSION}"
if ! command -v kubectl >/dev/null 2>&1 || [ "$(kubectl version --client -o json 2>/dev/null | grep -o '"gitVersion":"[^"]*"' | head -1)" != "\"gitVersion\":\"${KUBECTL_VERSION}\"" ]; then
  curl -fsSLo /tmp/kubectl "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/${ARCH}/kubectl"
  sudo install -m 0755 /tmp/kubectl /usr/local/bin/kubectl
  rm -f /tmp/kubectl
fi
kubectl version --client

log "Go モジュール"
# 依存が増えても壊れないよう download しておく（現状は依存なし）。
go mod download

log "インストール完了"
