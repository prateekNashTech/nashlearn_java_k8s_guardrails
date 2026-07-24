# The live demo, step by step. Run after .\scripts\setup.ps1.
# Pauses between steps so you can narrate — press Enter to continue.

$Root = Split-Path -Parent $PSScriptRoot

function Step($Title) {
    Write-Host ""
    Write-Host ("=" * 78) -ForegroundColor DarkGray
    Write-Host "  $Title" -ForegroundColor Yellow
    Write-Host ("=" * 78) -ForegroundColor DarkGray
}
function Show($Cmd) {
    Write-Host ""
    Write-Host "  PS> $Cmd" -ForegroundColor Cyan
    Write-Host ""
}
function Pause-Demo {
    Read-Host "  [Enter] to continue" | Out-Null
}

Step "STEP 1 - Shift-left: same rules, no cluster (skipped if conftest absent)"
if (Get-Command conftest -ErrorAction SilentlyContinue) {
    Show "conftest test workloads/bad/ -p policies/conftest/policy"
    conftest test "$Root\workloads\bad" -p "$Root\policies\conftest\policy"
    Show "conftest test workloads/good/ -p policies/conftest/policy"
    conftest test "$Root\workloads\good" -p "$Root\policies\conftest\policy"
} else {
    Write-Host "  conftest not installed - skipping (https://www.conftest.dev)"
}
Pause-Demo

Step "STEP 2 - The gate says no: four bad Deployments, four different denials"
$bad = @("01-no-resources.yaml", "02-latest-tag.yaml", "03-runs-as-root.yaml", "04-no-probes.yaml")
foreach ($f in $bad) {
    Show "kubectl apply -f workloads/bad/$f"
    kubectl apply -f "$Root\workloads\bad\$f"
    Pause-Demo
}

Step "STEP 3 - Kitchen sink: everything wrong at once still bounces"
Show "kubectl apply -f workloads/bad/99-kitchen-sink.yaml"
kubectl apply -f "$Root\workloads\bad\99-kitchen-sink.yaml"
Pause-Demo

Step "STEP 4 - The paved road: the compliant app is admitted"
Show "kubectl apply -f workloads/good/java-app.yaml"
kubectl apply -f "$Root\workloads\good\java-app.yaml"
kubectl -n demo rollout status deployment/java-app --timeout=120s
kubectl -n demo get pods
Pause-Demo

Step "STEP 5 - Proof of mutation: env nobody wrote, heap nobody tuned"
Show 'kubectl -n demo get deploy java-app -o jsonpath="{.spec.template.spec.containers[0].env}"'
kubectl -n demo get deploy java-app -o jsonpath="{.spec.template.spec.containers[0].env}"
Write-Host ""
Write-Host "  The Deployment was applied with NO env - Kyverno injected JAVA_TOOL_OPTIONS." -ForegroundColor Green
Write-Host ""
Show "curl http://localhost:8080/   (via port-forward)"
$pf = Start-Process kubectl -ArgumentList "-n demo port-forward deploy/java-app 18080:8080" -PassThru -WindowStyle Hidden
Start-Sleep -Seconds 4
try {
    (Invoke-WebRequest -Uri "http://localhost:18080/" -UseBasicParsing).Content
} finally {
    Stop-Process -Id $pf.Id -Force -Confirm:$false
}
Write-Host "  max heap ~= 371 MiB = ~75% of the 512Mi limit (default would be ~128 MiB)" -ForegroundColor Green
Write-Host "  user.name = appuser - runAsNonRoot did its job" -ForegroundColor Green
Pause-Demo

Step "STEP 6 - Audit: Gatekeeper also scans what already exists"
Show "kubectl get constraints"
kubectl get constraints
Write-Host ""
Write-Host "Demo complete. Reset the app between runs with:" -ForegroundColor Green
Write-Host "  kubectl delete -f workloads/good/java-app.yaml"
