# Creates the kind cluster, installs Gatekeeper + Kyverno, builds and loads
# the demo Java image, and applies all policies. Idempotent — safe to re-run.
#
# Prereqs on PATH: docker, kind, kubectl.  (~5 minutes on first run)
#   .\scripts\setup.ps1

$ErrorActionPreference = "Stop"
$ClusterName = "knolx-policy"
$GatekeeperVersion = "v3.17.1"
$KyvernoVersion = "v1.13.4"
$Root = Split-Path -Parent $PSScriptRoot

function Assert-Command($Name) {
    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        throw "'$Name' is required but was not found on PATH."
    }
}
function Assert-LastExit($What) {
    if ($LASTEXITCODE -ne 0) { throw "$What failed (exit $LASTEXITCODE)." }
}

Assert-Command docker
Assert-Command kind
Assert-Command kubectl

# --- 1. kind cluster ---------------------------------------------------------
Write-Host "==> Ensuring kind cluster '$ClusterName' exists" -ForegroundColor Yellow
$clusters = @(kind get clusters)
if ($clusters -contains $ClusterName) {
    Write-Host "    cluster already exists, skipping create"
} else {
    kind create cluster --config "$Root\cluster\kind-config.yaml"
    Assert-LastExit "kind create cluster"
}
kubectl config use-context "kind-$ClusterName" | Out-Null

# --- 2. Gatekeeper -----------------------------------------------------------
Write-Host "==> Installing Gatekeeper $GatekeeperVersion" -ForegroundColor Yellow
kubectl apply --server-side -f "https://raw.githubusercontent.com/open-policy-agent/gatekeeper/$GatekeeperVersion/deploy/gatekeeper.yaml"
Assert-LastExit "gatekeeper install"
kubectl -n gatekeeper-system wait deployment --all --for=condition=Available --timeout=180s
Assert-LastExit "gatekeeper rollout"

# --- 3. Kyverno --------------------------------------------------------------
Write-Host "==> Installing Kyverno $KyvernoVersion" -ForegroundColor Yellow
kubectl apply --server-side -f "https://github.com/kyverno/kyverno/releases/download/$KyvernoVersion/install.yaml"
Assert-LastExit "kyverno install"
kubectl -n kyverno wait deployment --all --for=condition=Available --timeout=180s
Assert-LastExit "kyverno rollout"

# --- 4. demo image -----------------------------------------------------------
Write-Host "==> Building and loading the demo Java image" -ForegroundColor Yellow
docker build -t knolx/java-demo:1.0.0 "$Root\app"
Assert-LastExit "docker build"
kind load docker-image knolx/java-demo:1.0.0 --name $ClusterName
Assert-LastExit "kind load"

# --- 5. namespace + policies -------------------------------------------------
Write-Host "==> Applying namespace and policies" -ForegroundColor Yellow
kubectl apply -f "$Root\manifests\namespace.yaml"
kubectl apply -f "$Root\policies\gatekeeper\templates"
Assert-LastExit "gatekeeper templates"

# Constraint CRDs are created asynchronously from the templates — wait for them.
$constraintCrds = @(
    "k8srequiredresources.constraints.gatekeeper.sh",
    "k8sblocklatesttag.constraints.gatekeeper.sh"
)
foreach ($crd in $constraintCrds) {
    $found = $false
    for ($attempt = 0; $attempt -lt 30; $attempt++) {
        kubectl get crd $crd 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) { $found = $true; break }
        Start-Sleep -Seconds 2
    }
    if (-not $found) { throw "constraint CRD '$crd' never appeared" }
    kubectl wait --for=condition=Established "crd/$crd" --timeout=60s | Out-Null
}

kubectl apply -f "$Root\policies\gatekeeper\constraints"
Assert-LastExit "gatekeeper constraints"
kubectl apply -f "$Root\policies\kyverno"
Assert-LastExit "kyverno policies"

Write-Host ""
Write-Host "Setup complete. Run the demo with: .\scripts\demo.ps1" -ForegroundColor Green
