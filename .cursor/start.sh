#!/usr/bin/env bash
# Per-boot runtime setup for the "Kubernetes with Go" learning environment.
#
# Cloud Agent VMs run inside a nested container whose root filesystem is
# overlayfs and whose host firewall only NATs the default Docker bridge. This
# script reconciles the two workarounds that make `kind create cluster` work:
#
#   1. Back /var/lib/docker with a real ext4 filesystem (loopback image) so the
#      overlay2 storage driver -- and the inner containerd inside the kind node
#      -- can create overlay mounts. Overlay-on-overlay / overlay-on-fuse both
#      fail with "invalid argument" in this environment.
#   2. Raise inotify limits so the node's kubelet/controllers can start.
#
# It is idempotent and safe to re-run: it only creates/mounts/starts what is
# missing. The kind cluster itself is created on demand via scripts/kind-up.sh.
set -euo pipefail

DOCKER_DATA_IMG="/var/lib/kind-docker-data.img"
DOCKER_DATA_MNT="/mnt/docker-data"
DOCKER_DATA_SIZE="30G"
DOCKERD_LOG="/var/log/dockerd.log"

log() { printf '\n\033[1;32m[start]\033[0m %s\n' "$*"; }

# --- 1. Kernel limits for a Kubernetes node --------------------------------
sudo sysctl -w fs.inotify.max_user_watches=524288 >/dev/null
sudo sysctl -w fs.inotify.max_user_instances=512 >/dev/null

# --- 2. Real ext4 backing store for Docker's overlay2 driver ---------------
if ! mountpoint -q "$DOCKER_DATA_MNT"; then
  log "Preparing ext4 backing store for Docker at ${DOCKER_DATA_MNT}"
  sudo mkdir -p "$DOCKER_DATA_MNT"
  if ! sudo blkid "$DOCKER_DATA_IMG" >/dev/null 2>&1; then
    sudo truncate -s "$DOCKER_DATA_SIZE" "$DOCKER_DATA_IMG"
    sudo mkfs.ext4 -q -F "$DOCKER_DATA_IMG"
  fi
  sudo mount -o loop "$DOCKER_DATA_IMG" "$DOCKER_DATA_MNT"
fi

# --- 3. Docker daemon config -----------------------------------------------
sudo mkdir -p /etc/docker
printf '{\n  "data-root": "%s",\n  "storage-driver": "overlay2"\n}\n' "$DOCKER_DATA_MNT" \
  | sudo tee /etc/docker/daemon.json >/dev/null

# --- 4. Start the Docker daemon (no systemd in this VM) --------------------
if ! sudo docker info >/dev/null 2>&1; then
  log "Starting dockerd"
  sudo rm -f /var/run/docker.pid
  sudo bash -c "setsid dockerd >'${DOCKERD_LOG}' 2>&1 < /dev/null &"
  for _ in $(seq 1 60); do
    sudo docker info >/dev/null 2>&1 && break
    sleep 1
  done
  if ! sudo docker info >/dev/null 2>&1; then
    log "dockerd failed to become ready; last log lines:"
    sudo tail -n 30 "$DOCKERD_LOG" || true
    exit 1
  fi
fi

# Allow the unprivileged user to use the socket without sudo.
sudo chgrp docker /var/run/docker.sock 2>/dev/null || true
sudo chmod g+rw /var/run/docker.sock 2>/dev/null || true

# --- 5. Make `kind` default to the egress-capable Docker network -----------
# The host firewall only NATs the default bridge subnet (172.17.0.0/16); other
# Docker networks are blackholed. Pin kind to the default bridge so nodes and
# pods can pull images.
echo 'export KIND_EXPERIMENTAL_DOCKER_NETWORK=bridge' \
  | sudo tee /etc/profile.d/kind-network.sh >/dev/null

log "Docker ready: $(sudo docker version -f '{{.Server.Version}}' 2>/dev/null) (storage: $(sudo docker info -f '{{.Driver}}' 2>/dev/null))"
log "Create the learning cluster with: scripts/kind-up.sh"
log "start complete"
