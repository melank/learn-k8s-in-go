#!/usr/bin/env bash
# Idempotent bootstrap for the "Kubernetes with Go" learning environment.
#
# Installs the durable toolchain (Docker Engine, kind, kubectl) and warms the
# Go module. Runtime services (the Docker daemon, the kind cluster) are handled
# per-boot by .cursor/start.sh instead.
set -euo pipefail

KIND_VERSION="v0.33.0"
KUBECTL_VERSION="v1.37.0"

log() { printf '\n\033[1;34m[install]\033[0m %s\n' "$*"; }

# --- Docker Engine ---------------------------------------------------------
# kind runs each Kubernetes node as a Docker container, so the Docker CLI and
# daemon must be present. Recommends (fuse3/fuse-overlayfs) can prompt on their
# conffiles, so force non-interactive defaults.
if ! command -v dockerd >/dev/null 2>&1; then
  log "Installing Docker Engine (docker.io)"
  sudo apt-get update -qq
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq \
    -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold \
    docker.io
else
  log "Docker already installed: $(docker --version)"
fi

# Let the unprivileged user talk to the daemon socket without sudo.
sudo groupadd -f docker
sudo usermod -aG docker "$(id -un)"

# --- kind ------------------------------------------------------------------
if ! command -v kind >/dev/null 2>&1 || [ "$(kind version 2>/dev/null | awk '{print $2}')" != "$KIND_VERSION" ]; then
  log "Installing kind ${KIND_VERSION}"
  curl -fsSLo /tmp/kind "https://kind.sigs.k8s.io/dl/${KIND_VERSION}/kind-linux-amd64"
  chmod +x /tmp/kind
  sudo mv /tmp/kind /usr/local/bin/kind
else
  log "kind already installed: $(kind version)"
fi

# --- kubectl ---------------------------------------------------------------
if ! command -v kubectl >/dev/null 2>&1 || [ "$(kubectl version --client 2>/dev/null | awk '/Client Version/{print $3}')" != "$KUBECTL_VERSION" ]; then
  log "Installing kubectl ${KUBECTL_VERSION}"
  curl -fsSLo /tmp/kubectl "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/amd64/kubectl"
  chmod +x /tmp/kubectl
  sudo mv /tmp/kubectl /usr/local/bin/kubectl
else
  log "kubectl already installed: $(kubectl version --client | head -1)"
fi

# --- Go module -------------------------------------------------------------
# The module has no packages yet (see README learning plan); this keeps the
# toolchain and module cache warm and fails loudly if go.mod is broken.
log "Priming Go module"
go mod download
go build ./... 2>/dev/null || true   # empty module: no packages to build yet

log "Tool versions:"
docker --version
kind version
kubectl version --client | head -1
go version
log "install complete"
