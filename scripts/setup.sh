#!/usr/bin/env bash
# Creates the kind cluster, installs Gatekeeper + Kyverno, builds and loads
# the demo Java image, and applies all policies. Idempotent — safe to re-run.
# Prereqs on PATH: docker, kind, kubectl.
set -euo pipefail

CLUSTER_NAME="knolx-policy"
GATEKEEPER_VERSION="v3.17.1"
KYVERNO_VERSION="v1.13.4"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

for cmd in docker kind kubectl; do
  command -v "$cmd" >/dev/null || { echo "'$cmd' is required but not on PATH" >&2; exit 1; }
done

echo "==> Ensuring kind cluster '$CLUSTER_NAME' exists"
if kind get clusters 2>/dev/null | grep -qx "$CLUSTER_NAME"; then
  echo "    cluster already exists, skipping create"
else
  kind create cluster --config "$ROOT/cluster/kind-config.yaml"
fi
kubectl config use-context "kind-$CLUSTER_NAME" >/dev/null

echo "==> Installing Gatekeeper $GATEKEEPER_VERSION"
kubectl apply --server-side -f "https://raw.githubusercontent.com/open-policy-agent/gatekeeper/$GATEKEEPER_VERSION/deploy/gatekeeper.yaml"
kubectl -n gatekeeper-system wait deployment --all --for=condition=Available --timeout=180s

echo "==> Installing Kyverno $KYVERNO_VERSION"
kubectl apply --server-side -f "https://github.com/kyverno/kyverno/releases/download/$KYVERNO_VERSION/install.yaml"
kubectl -n kyverno wait deployment --all --for=condition=Available --timeout=180s

echo "==> Building and loading the demo Java image"
docker build -t knolx/java-demo:1.0.0 "$ROOT/app"
kind load docker-image knolx/java-demo:1.0.0 --name "$CLUSTER_NAME"

echo "==> Applying namespace and policies"
kubectl apply -f "$ROOT/manifests/namespace.yaml"
kubectl apply -f "$ROOT/policies/gatekeeper/templates"

# Constraint CRDs are created asynchronously from the templates — wait for them.
for crd in k8srequiredresources.constraints.gatekeeper.sh k8sblocklatesttag.constraints.gatekeeper.sh; do
  for _ in $(seq 1 30); do
    kubectl get crd "$crd" >/dev/null 2>&1 && break
    sleep 2
  done
  kubectl wait --for=condition=Established "crd/$crd" --timeout=60s >/dev/null
done

kubectl apply -f "$ROOT/policies/gatekeeper/constraints"
kubectl apply -f "$ROOT/policies/kyverno"

echo
echo "Setup complete. Run the demo with: ./scripts/demo.sh"
