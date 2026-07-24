#!/usr/bin/env bash
# The live demo, step by step. Run after ./scripts/setup.sh.
# Pauses between steps so you can narrate — press Enter to continue.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

step()  { printf '\n%s\n  %s\n%s\n' "$(printf '=%.0s' {1..78})" "$1" "$(printf '=%.0s' {1..78})"; }
show()  { printf '\n  $ %s\n\n' "$1"; }
pause() { read -rp "  [Enter] to continue " _; }

step "STEP 1 - Shift-left: same rules, no cluster (skipped if conftest absent)"
if command -v conftest >/dev/null; then
  show "conftest test workloads/bad/ -p policies/conftest/policy"
  conftest test "$ROOT/workloads/bad" -p "$ROOT/policies/conftest/policy" || true
  show "conftest test workloads/good/ -p policies/conftest/policy"
  conftest test "$ROOT/workloads/good" -p "$ROOT/policies/conftest/policy" || true
else
  echo "  conftest not installed - skipping (https://www.conftest.dev)"
fi
pause

step "STEP 2 - The gate says no: four bad Deployments, four different denials"
for f in 01-no-resources.yaml 02-latest-tag.yaml 03-runs-as-root.yaml 04-no-probes.yaml; do
  show "kubectl apply -f workloads/bad/$f"
  kubectl apply -f "$ROOT/workloads/bad/$f" || true
  pause
done

step "STEP 3 - Kitchen sink: everything wrong at once still bounces"
show "kubectl apply -f workloads/bad/99-kitchen-sink.yaml"
kubectl apply -f "$ROOT/workloads/bad/99-kitchen-sink.yaml" || true
pause

step "STEP 4 - The paved road: the compliant app is admitted"
show "kubectl apply -f workloads/good/java-app.yaml"
kubectl apply -f "$ROOT/workloads/good/java-app.yaml"
kubectl -n demo rollout status deployment/java-app --timeout=120s
kubectl -n demo get pods
pause

step "STEP 5 - Proof of mutation: env nobody wrote, heap nobody tuned"
show 'kubectl -n demo get deploy java-app -o jsonpath="{.spec.template.spec.containers[0].env}"'
kubectl -n demo get deploy java-app -o jsonpath="{.spec.template.spec.containers[0].env}"
echo
echo "  The Deployment was applied with NO env - Kyverno injected JAVA_TOOL_OPTIONS."
show "curl http://localhost:18080/   (via port-forward)"
kubectl -n demo port-forward deploy/java-app 18080:8080 >/dev/null 2>&1 &
PF_PID=$!
sleep 4
curl -s http://localhost:18080/ || true
kill "$PF_PID" 2>/dev/null
echo "  max heap ~= 371 MiB = ~75% of the 512Mi limit (default would be ~128 MiB)"
echo "  user.name = appuser - runAsNonRoot did its job"
pause

step "STEP 6 - Audit: Gatekeeper also scans what already exists"
show "kubectl get constraints"
kubectl get constraints
echo
echo "Demo complete. Reset the app between runs with:"
echo "  kubectl delete -f workloads/good/java-app.yaml"
