#!/usr/bin/env bash
# Tear down the local kind learning cluster.
set -euo pipefail

CLUSTER_NAME="learn"

if kind get clusters 2>/dev/null | grep -qx "$CLUSTER_NAME"; then
  kind delete cluster --name "$CLUSTER_NAME"
else
  echo "No '${CLUSTER_NAME}' cluster to delete."
fi
