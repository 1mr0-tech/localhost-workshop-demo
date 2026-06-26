#!/usr/bin/env bash
#
# setup-demo.sh
#
# Spins up a local k3d Kubernetes cluster and installs Cilium Tetragon
# via Helm, ready for the "shell-in-container" runtime detection demo.
#
# Prerequisites (install these yourself beforehand):
#   - Docker (k3d runs nodes as Docker containers)
#   - k3d        https://k3d.io
#   - kubectl
#   - helm
#
# Usage:
#   chmod +x setup-demo.sh
#   ./setup-demo.sh
#
set -euo pipefail

CLUSTER_NAME="ebpf-demo"

echo "==> [1/5] Checking required tools are installed"
# We check upfront rather than letting the script fail halfway through,
# since a missing tool mid-setup leaves the cluster in a half-configured state.
for tool in docker k3d kubectl helm; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "ERROR: '$tool' is not installed or not on PATH. Install it and re-run." >&2
    exit 1
  fi
done

echo "==> [2/5] Creating k3d cluster '$CLUSTER_NAME' (1 server + 1 agent node)"
# Two nodes (not just one) so the talk's "one eBPF agent per node" point is
# visible later via `kubectl get pods -n kube-system -l app.kubernetes.io/name=tetragon`.
if k3d cluster list | grep -q "$CLUSTER_NAME"; then
  echo "    Cluster '$CLUSTER_NAME' already exists, skipping creation."
else
  k3d cluster create "$CLUSTER_NAME" --agents 1 --wait
fi

echo "==> [3/5] Pointing kubectl at the new cluster"
# k3d normally does this automatically, but we set it explicitly so the
# script is safe to re-run without depending on prior shell state.
kubectl config use-context "k3d-$CLUSTER_NAME"

echo "==> [4/5] Installing Cilium Tetragon via Helm"
# Tetragon ships as a DaemonSet: one eBPF-powered agent pod per node,
# which is exactly the "node-wide visibility, no sidecars" story from the talk.
helm repo add cilium https://helm.cilium.io 2>/dev/null || true
helm repo update cilium >/dev/null

helm upgrade --install tetragon cilium/tetragon \
  --namespace kube-system \
  --create-namespace \
  --wait

echo "==> [5/5] Waiting for Tetragon pods to be ready"
kubectl rollout status -n kube-system ds/tetragon --timeout=120s

echo ""
echo "Cluster and Tetragon are ready."
echo ""
echo "Next steps:"
echo "  1. kubectl apply -f tracing-policy.yaml"
echo "  2. kubectl apply -f victim-pod.yaml"
echo "  3. Follow demo-runbook.md for the live walkthrough"
