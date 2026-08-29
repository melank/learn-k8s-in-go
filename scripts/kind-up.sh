#!/usr/bin/env bash
# Create the local kind learning cluster and (optionally) a demo nginx workload.
#
# Usage:
#   scripts/kind-up.sh            # create/recreate the "learn" cluster
#   scripts/kind-up.sh --demo     # also deploy + expose nginx and smoke-test it
#
# Requires the environment prepared by .cursor/start.sh (Docker running on an
# ext4-backed overlay2 store). kind is pinned to the default Docker bridge
# because that is the only egress-capable network in this VM.
set -euo pipefail

CLUSTER_NAME="learn"
export KIND_EXPERIMENTAL_DOCKER_NETWORK="${KIND_EXPERIMENTAL_DOCKER_NETWORK:-bridge}"

log() { printf '\n\033[1;36m[kind-up]\033[0m %s\n' "$*"; }

if ! docker info >/dev/null 2>&1; then
  echo "Docker is not available. Run .cursor/start.sh first." >&2
  exit 1
fi

# Fresh cluster every time so a stale node container from a previous boot never
# leaves the control plane in a broken state.
if kind get clusters 2>/dev/null | grep -qx "$CLUSTER_NAME"; then
  log "Deleting existing cluster '${CLUSTER_NAME}'"
  kind delete cluster --name "$CLUSTER_NAME"
fi

log "Creating cluster '${CLUSTER_NAME}' (Kubernetes v1.37.0)"
kind create cluster --name "$CLUSTER_NAME" --wait 120s

log "Cluster nodes:"
kubectl get nodes -o wide

if [ "${1:-}" = "--demo" ]; then
  log "Deploying demo nginx workload"
  kubectl create deployment web --image=nginx:stable --replicas=2
  kubectl rollout status deployment/web --timeout=120s
  kubectl expose deployment web --port=80 --name=web
  log "Workload:"
  kubectl get deploy,svc,pods -l app=web -o wide
  log "Reach nginx locally with:"
  echo "  kubectl port-forward svc/web 8080:80"
fi

log "Done. Try: kubectl get pods -A"
