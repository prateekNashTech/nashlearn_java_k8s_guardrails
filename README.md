# Guardrails at the Gate

Demo project for a training session on **application policy &
guardrails in Kubernetes** with **OPA (conftest)**, **Gatekeeper**, and
**Kyverno** — catching misconfigured **Java workloads at admission time**,
before a single pod exists.

## The story the demo tells

Kubernetes defaults are permissive, and Java workloads get burned first:

| Misconfiguration | Consequence for a JVM | Caught by |
|---|---|---|
| No memory limit | Heap sized from **node** memory → noisy neighbour, OOMKill | Gatekeeper (`K8sRequiredResources`) |
| `:latest` / untagged image | Un-reproducible fat-JAR deploys, impossible rollbacks | Gatekeeper (`K8sBlockLatestTag`) |
| Runs as root | Java base images default to UID 0 | Kyverno (`require-run-as-nonroot`) |
| No probes | Traffic hits cold JVMs; deadlocked JVMs linger | Kyverno (`require-probes`) |
| No JVM sizing flags | Default heap is only ~25% of the limit | Kyverno **mutate** (`inject-jvm-container-opts`) |

Every rule also runs **shift-left** via conftest (OPA/Rego) — same guardrails
in the PR and at the gate. Five bad manifests are denied live with actionable
messages; the compliant one is admitted and *silently improved* by mutation.

## Prerequisites

- Docker (Desktop), [kind](https://kind.sigs.k8s.io/), kubectl — required
- [conftest](https://www.conftest.dev) ≥ 0.46 — optional, for the shift-left step
- ~4 GB free RAM for the kind node

Pinned versions: Gatekeeper `v3.17.1`, Kyverno `v1.13.4`, Temurin 17.

## Quickstart

```powershell
# Windows (PowerShell)                     # macOS/Linux
.\scripts\setup.ps1                        ./scripts/setup.sh     # ~5 min first run
.\scripts\demo.ps1                         ./scripts/demo.sh      # the guided demo
.\scripts\cleanup.ps1                      ./scripts/cleanup.sh   # delete the cluster
```

`setup` creates a kind cluster named `knolx-policy`, installs both engines,
builds the demo app image (`knolx/java-demo:1.0.0`), loads it into kind, and
applies all policies (scoped to the `demo` namespace only).

## Repo map

```
app/                      tiny dependency-free Java HTTP server + Dockerfile (no Maven)
cluster/                  kind cluster config
manifests/                demo namespace
policies/
  conftest/policy/        Rego rules + unit tests (shift-left / CI)
  gatekeeper/templates/   ConstraintTemplates (Rego lives here)
  gatekeeper/constraints/ Constraint instances, scoped to namespace demo
  kyverno/                validate ×2 + mutate ×1 (plain YAML policies)
workloads/
  bad/                    five ways to ship a broken JVM — all denied at admission
  good/                   the paved road — admitted, then improved by mutation
scripts/                  setup / demo / cleanup (.ps1 and .sh)
slides/                   the training deck (self-contained HTML)
.github/workflows/        the same checks as a CI gate (conftest + kyverno CLI)
```

### Demo steps (what `demo.ps1` / `demo.sh` walks through)

1. **Shift-left** — `conftest test workloads/bad/ -p policies/conftest/policy`:
   a dozen findings in under a second, no cluster involved.
2. **The gate says no** — apply `workloads/bad/01…04`: four denials, four
   different reasons, each message naming the exact fix.
3. **Kitchen sink** — `99-kitchen-sink.yaml` violates everything at once and
   still never becomes an object in etcd.
4. **The paved road** — `workloads/good/java-app.yaml` is admitted and rolls out.
5. **Proof of mutation** — the pod carries `JAVA_TOOL_OPTIONS` nobody wrote;
   `curl` the app: max heap ≈ 371 MiB (~75% of the 512 Mi limit — default would
   be ~128 MiB), and `user.name = appuser` (non-root).
6. **Audit** — `kubectl get constraints` shows violation counts across
   pre-existing resources.

```sh
# Watch a denial happen
kubectl apply -f workloads/bad/01-no-resources.yaml

# See the injected env on the admitted app
kubectl -n demo get deploy java-app -o jsonpath="{.spec.template.spec.containers[0].env}"

# Ask the JVM how it sees its container
kubectl -n demo port-forward deploy/java-app 18080:8080   # then: curl localhost:18080

# Unit-test the Rego policies
conftest verify -p policies/conftest/policy

# Dry-run Kyverno policies against a manifest without a cluster
kyverno apply policies/kyverno/validate-require-probes.yaml --resource workloads/bad/04-no-probes.yaml
```

## Troubleshooting

- **`failed calling webhook` right after setup** — the webhooks need a few
  seconds after install; re-run the apply. The setup script waits for
  deployments, but on slow machines the first request can still race.
- **Constraint kinds not found** — ConstraintTemplates create CRDs
  asynchronously; the setup script polls for them, but if you applied
  manually, wait a moment and re-apply `policies/gatekeeper/constraints/`.
- **Image pull errors on the good app** — the image is built locally and
  loaded with `kind load docker-image`; re-run setup steps 4–5 if you rebuilt.
- **Corporate proxy** — Gatekeeper/Kyverno manifests are fetched from GitHub
  at setup time; download them once and apply from disk if needed.

## Where to go next

- Gatekeeper policy library: <https://open-policy-agent.github.io/gatekeeper-library/>
- Kyverno policy library (incl. Pod Security Standards): <https://kyverno.io/policies/>
- conftest: <https://www.conftest.dev> · OPA/Rego: <https://www.openpolicyagent.org>
- Natural follow-up session: **supply-chain guardrails** — Kyverno
  `verifyImages` + cosign (unsigned Java images bounce at admission).
