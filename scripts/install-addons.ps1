param(
  [string]$RepoRoot = (Resolve-Path "$PSScriptRoot\..").Path,
  [switch]$WithObservability
)

# PowerShell 5.1 convierte stderr de comandos nativos en ErrorRecord; con EAP=Stop eso aborta el script. Usamos Continue y validamos $LASTEXITCODE.
$ErrorActionPreference = "Continue"

Push-Location (Join-Path $RepoRoot "infra")
try {
  $region = terraform output -raw region
  $cluster = terraform output -raw cluster_name
  $vpcId = terraform output -raw vpc_id
  $lbcRole = terraform output -raw lbc_role_arn
  $esoRole = terraform output -raw eso_role_arn
} finally {
  Pop-Location
}

Write-Host "==> Configurando kubectl para $cluster ($region)"
aws eks update-kubeconfig --region $region --name $cluster
if ($LASTEXITCODE -ne 0) { throw "update-kubeconfig fallo" }

Write-Host "==> Esperando nodos Ready..."
kubectl wait --for=condition=Ready node --all --timeout=900s 2>$null
$notReady = kubectl get nodes --no-headers 2>$null | Where-Object { $_ -notmatch " Ready " }
if ($notReady) { throw "los nodos no estan Ready: $notReady" }

# En Vocareum no hay IRSA: el AWS Load Balancer Controller y External Secrets
# toman credenciales del instance profile de los nodos. Hay que habilitar IMDS
# con hop limit 2 para que los pods puedan alcanzar 169.254.169.254.
Write-Host "==> Habilitando IMDS (hop limit 2) en las instancias del cluster"
$instanceIds = aws ec2 describe-instances `
  --region $region `
  --filters "Name=tag:eks:cluster-name,Values=$cluster" "Name=instance-state-name,Values=running" `
  --query "Reservations[].Instances[].InstanceId" --output text
if ($LASTEXITCODE -eq 0 -and $instanceIds) {
  foreach ($id in ($instanceIds -split "\s+")) {
    aws ec2 modify-instance-metadata-options --region $region --instance-id $id `
      --http-endpoint enabled --http-put-response-hop-limit 2 | Out-Null
  }
  Write-Host "    IMDS configurado en: $instanceIds"
} else {
  Write-Warning "No se pudieron listar las instancias; revisa IMDS manualmente."
}

helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/ --force-update | Out-Null
helm repo add eks https://aws.github.io/eks-charts --force-update | Out-Null
helm repo add external-secrets https://charts.external-secrets.io --force-update | Out-Null
if ($WithObservability) {
  helm repo add prometheus-community https://prometheus-community.github.io/helm-charts --force-update | Out-Null
}
helm repo update | Out-Null

Write-Host "==> Instalando metrics-server (HPA)"
helm upgrade --install metrics-server metrics-server/metrics-server -n kube-system `
  --set "args[0]=--kubelet-insecure-tls" `
  --set "resources.requests.cpu=50m" `
  --set "resources.requests.memory=64Mi"

Write-Host "==> Instalando AWS Load Balancer Controller"
$lbcArgs = @(
  "upgrade", "--install", "aws-load-balancer-controller", "eks/aws-load-balancer-controller",
  "-n", "kube-system",
  "--set", "clusterName=$cluster",
  "--set", "serviceAccount.create=true",
  "--set", "serviceAccount.name=aws-load-balancer-controller",
  "--set", "region=$region",
  "--set", "vpcId=$vpcId",
  "--set", "enableServiceMutatorWebhook=false"
)
if ($lbcRole) {
  $lbcArgs += @("--set", "serviceAccount.annotations.eks\.amazonaws\.com/role-arn=$lbcRole")
}
helm @lbcArgs
if ($LASTEXITCODE -ne 0) { throw "helm LBC fallo" }

Write-Host "==> Instalando External Secrets Operator"
$esoArgs = @(
  "upgrade", "--install", "external-secrets", "external-secrets/external-secrets",
  "-n", "external-secrets", "--create-namespace",
  "--set", "installCRDs=true",
  "--set", "serviceAccount.name=external-secrets"
)
if ($esoRole) {
  $esoArgs += @("--set", "serviceAccount.annotations.eks\.amazonaws\.com/role-arn=$esoRole")
}
helm @esoArgs
if ($LASTEXITCODE -ne 0) { throw "helm ESO fallo" }

kubectl wait --for=condition=Established crd/externalsecrets.external-secrets.io --timeout=180s
kubectl -n kube-system rollout status deployment/aws-load-balancer-controller --timeout=360s
kubectl -n external-secrets rollout status deployment/external-secrets --timeout=360s

if ($WithObservability) {
  Write-Host "==> Instalando kube-prometheus-stack (opcional)"
  $values = Join-Path $RepoRoot "k8s\observability\values.yaml"
  helm upgrade --install monitoring prometheus-community/kube-prometheus-stack `
    -n monitoring --create-namespace `
    -f $values `
    --set "grafana.adminPassword=AndesBloom2026!"
  kubectl -n monitoring rollout status deployment/monitoring-grafana --timeout=600s
}

Write-Host "==> Addons listos"
kubectl get pods -n kube-system
kubectl get pods -n external-secrets
