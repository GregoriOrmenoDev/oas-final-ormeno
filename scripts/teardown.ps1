param(
  [string]$RepoRoot = (Resolve-Path "$PSScriptRoot\..").Path,
  [switch]$Full,
  [switch]$Yes
)

$ErrorActionPreference = "Stop"

Push-Location (Join-Path $RepoRoot "infra")
try {
  $region  = terraform output -raw region 2>$null
  $cluster = terraform output -raw cluster_name 2>$null
} finally {
  Pop-Location
}

if ($cluster) {
  Write-Host "==> Eliminando Ingress para que AWS borre el ALB antes del destroy"
  aws eks update-kubeconfig --region $region --name $cluster 2>$null
  kubectl delete ingress andesbloom-ingress -n andesbloom --ignore-not-found --timeout=120s 2>$null
  for ($i = 0; $i -lt 30; $i++) {
    $lb = aws elbv2 describe-load-balancers --region $region --names andesbloom-alb --query "LoadBalancers[0].State.Code" --output text 2>$null
    if (-not $lb -or $lb -eq "None") { break }
    Write-Host "   esperando que el ALB termine de borrarse ($lb)..."
    Start-Sleep -Seconds 15
  }
}

Push-Location (Join-Path $RepoRoot "infra")
try {
  $albDns = terraform output -raw alb_dns_name 2>$null
  $albSuffix = terraform output -raw alb_arn_suffix 2>$null
  $args = @("destroy", "-input=false")
  if ($Yes) { $args += "-auto-approve" }
  if ($albDns) { $args += @("-var", "alb_dns_name=$albDns") }
  if ($albSuffix) { $args += @("-var", "alb_arn_suffix=$albSuffix") }
  Write-Host "==> terraform destroy"
  & terraform @args
  if ($LASTEXITCODE -ne 0) { throw "terraform destroy fallo" }
} finally {
  Pop-Location
}

if ($Full) {
  Write-Host "==> Destruyendo el bucket de estado remoto (bootstrap)"
  Push-Location (Join-Path $RepoRoot "infra\bootstrap")
  try {
    $args = @("destroy", "-input=false")
    if ($Yes) { $args += "-auto-approve" }
    & terraform @args
  } finally {
    Pop-Location
  }
}

Write-Host ""
Write-Host "==> Verificacion final (debe quedar vacio)"
aws elbv2 describe-load-balancers --region $region --query "LoadBalancers[].LoadBalancerName" --output text
aws ec2 describe-nat-gateways --region $region --filter "Name=state,Values=available" --query "NatGateways[].NatGatewayId" --output text
aws rds describe-db-instances --region $region --query "DBInstances[].DBInstanceIdentifier" --output text
aws cloudfront list-distributions --query "DistributionList.Items[].Id" --output text
Write-Host "Destroy completo."
