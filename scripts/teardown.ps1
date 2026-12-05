param(
  [string]$RepoRoot = (Resolve-Path "$PSScriptRoot\..").Path,
  [switch]$Full,
  [switch]$Yes
)

# PowerShell 5.1 convierte stderr de comandos nativos en ErrorRecord; con EAP=Stop eso aborta el script. Usamos Continue y validamos $LASTEXITCODE.
$ErrorActionPreference = "Continue"

function Remove-Bucket([string]$Name) {
  if (-not $Name) { return }
  aws s3api head-bucket --bucket $Name 2>$null
  if ($LASTEXITCODE -ne 0) {
    Write-Host "   bucket $Name ya no existe"
    return
  }
  Write-Host "==> Vaciando y borrando bucket $Name"
  aws s3 rm "s3://$Name" --recursive --quiet 2>$null | Out-Null

  # Borrar versiones y marcadores de borrado (versionado habilitado).
  $versionsFile = Join-Path $env:TEMP "ap10-versions-$([guid]::NewGuid().ToString('N')).json"
  for ($i = 0; $i -lt 200; $i++) {
    $raw = aws s3api list-object-versions --bucket $Name --max-keys 1000 --output json 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $raw) { break }
    $obj = $raw | ConvertFrom-Json
    $items = @()
    if ($obj.Versions) { $items += $obj.Versions | ForEach-Object { @{ Key = $_.Key; VersionId = $_.VersionId } } }
    if ($obj.DeleteMarkers) { $items += $obj.DeleteMarkers | ForEach-Object { @{ Key = $_.Key; VersionId = $_.VersionId } } }
    if ($items.Count -eq 0) { break }
    @{ Objects = $items; Quiet = $true } | ConvertTo-Json -Depth 5 | Set-Content $versionsFile -Encoding ascii
    aws s3api delete-objects --bucket $Name --delete "file://$($versionsFile -replace '\\','/')" 2>$null | Out-Null
  }
  Remove-Item $versionsFile -Force -ErrorAction SilentlyContinue
  aws s3api delete-bucket --bucket $Name 2>$null
  if ($LASTEXITCODE -eq 0) { Write-Host "   bucket $Name eliminado" } else { Write-Warning "No se pudo borrar $Name" }
}

Push-Location (Join-Path $RepoRoot "infra")
try {
  $region  = terraform output -raw region 2>$null
  $cluster = terraform output -raw cluster_name 2>$null
} finally {
  Pop-Location
}

if ($cluster) {
  Write-Host "==> Eliminando cargas de trabajo e Ingress (para que AWS borre el ALB antes del destroy)"
  aws eks update-kubeconfig --region $region --name $cluster 2>$null
  kubectl delete ingress andesbloom-ingress -n andesbloom --ignore-not-found --timeout=120s 2>$null
  for ($i = 0; $i -lt 40; $i++) {
    $lb = aws elbv2 describe-load-balancers --region $region --names andesbloom-alb --query "LoadBalancers[0].State.Code" --output text 2>$null
    if (-not $lb -or $lb -eq "None") { break }
    Write-Host "   esperando que el ALB termine de borrarse ($lb)..."
    Start-Sleep -Seconds 15
  }
  Write-Host "==> Eliminando el namespace andesbloom (libera PVCs y volumenes EBS)"
  kubectl delete namespace andesbloom --ignore-not-found --timeout=180s 2>$null
}

Push-Location (Join-Path $RepoRoot "infra")
try {
  $albDns = terraform output -raw alb_dns_name 2>$null
  $albSuffix = terraform output -raw alb_arn_suffix 2>$null
  $tfArgs = @("destroy", "-input=false")
  if ($Yes) { $tfArgs += "-auto-approve" }
  if ($albDns) { $tfArgs += @("-var", "alb_dns_name=$albDns") }
  if ($albSuffix) { $tfArgs += @("-var", "alb_arn_suffix=$albSuffix") }
  Write-Host "==> terraform destroy"
  & terraform @tfArgs
  if ($LASTEXITCODE -ne 0) { throw "terraform destroy fallo" }
} finally {
  Pop-Location
}

if ($Full) {
  Push-Location (Join-Path $RepoRoot "infra")
  try {
    $stateBucket = "oas-ap10-ormeno-tfstate-730335284122"
    $frontBucket = terraform output -raw frontend_bucket 2>$null
  } finally {
    Pop-Location
  }
  Remove-Bucket $frontBucket
  Remove-Bucket $stateBucket
}

Write-Host ""
Write-Host "==> Verificacion final de AP10 (debe quedar vacio)"
$vpcIds = aws ec2 describe-vpcs --region $region --filters "Name=tag:Project,Values=AP10" --query "Vpcs[].VpcId" --output text
$alb = aws elbv2 describe-load-balancers --region $region --query "LoadBalancers[].LoadBalancerName" --output text
$nat = aws ec2 describe-nat-gateways --region $region --filter "Name=state,Values=available" --query "NatGateways[].NatGatewayId" --output text
$rds = aws rds describe-db-instances --region $region --query "DBInstances[].DBInstanceIdentifier" --output text
$eks = aws eks list-clusters --region $region --query "clusters" --output text
$cf  = aws cloudfront list-distributions --query "DistributionList.Items[].Id" --output text
Write-Host "VPC AP10      : $vpcIds"
Write-Host "ALB           : $alb"
Write-Host "NAT           : $nat"
Write-Host "RDS           : $rds"
Write-Host "Clusters EKS  : $eks"
Write-Host "CloudFront    : $cf"
Write-Host "Destroy completo."
