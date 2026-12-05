param(
  [string]$Tag = "v1.0.0",
  [string]$RepoRoot = (Resolve-Path "$PSScriptRoot\..").Path,
  [switch]$SkipFrontend
)

# PowerShell 5.1 convierte stderr de comandos nativos en ErrorRecord; con EAP=Stop eso aborta el script. Usamos Continue y validamos $LASTEXITCODE.
$ErrorActionPreference = "Continue"

function Get-TfOutput([string]$Name) {
  Push-Location (Join-Path $RepoRoot "infra")
  try {
    $value = terraform output -raw $Name 2>$null
  } finally {
    Pop-Location
  }
  return $value
}

$region      = Get-TfOutput "region"
$cluster     = Get-TfOutput "cluster_name"
$dbHost      = Get-TfOutput "db_endpoint"
$bucket      = Get-TfOutput "frontend_bucket"
$distId      = Get-TfOutput "cloudfront_distribution_id"

Write-Host "==> kubectl apuntando a $cluster ($region)"
aws eks update-kubeconfig --region $region --name $cluster
if ($LASTEXITCODE -ne 0) { throw "update-kubeconfig fallo" }

Write-Host "==> Renderizando manifiestos (tag $Tag)"
& (Join-Path $PSScriptRoot "render-manifests.ps1") -Tag $Tag -DbHost $dbHost -RepoRoot $RepoRoot
if ($LASTEXITCODE -ne 0) { throw "render-manifests fallo" }

$rendered = Join-Path $RepoRoot "k8s\rendered"

Write-Host "==> Aplicando namespace y configuracion"
kubectl apply -f (Join-Path $rendered "00-namespace.yaml")
kubectl apply -f (Join-Path $rendered "01-configmap.yaml")
kubectl apply -f (Join-Path $rendered "02-external-secret.yaml")
kubectl apply -f (Join-Path $rendered "03-cluster-secret-store.yaml")

Write-Host "==> Esperando que External Secrets sincronice el secreto de RDS"
kubectl -n andesbloom wait --for=condition=Ready externalsecret/andesbloom-db --timeout=180s
if ($LASTEXITCODE -ne 0 -or -not (kubectl -n andesbloom get secret andesbloom-db --ignore-not-found -o name)) {
  Write-Warning "ESO no sincronizo el secreto (posible IMDS bloqueado en el laboratorio)."
  Write-Host "==> Fallback: creando el Secret directamente desde AWS Secrets Manager"
  $secretJson = aws secretsmanager get-secret-value --secret-id "ap10/andesbloom/db" --query SecretString --output text
  if ($LASTEXITCODE -ne 0 -or -not $secretJson) { throw "No se pudo leer el secreto desde Secrets Manager" }
  $obj = $secretJson | ConvertFrom-Json
  kubectl -n andesbloom create secret generic andesbloom-db `
    --from-literal=username=$($obj.username) `
    --from-literal=password=$($obj.password) `
    --from-literal=host=$($obj.host) `
    --from-literal=port=$($obj.port) `
    --from-literal=dbname=$($obj.dbname) `
    --from-literal=engine=$($obj.engine) `
    --dry-run=client -o yaml | kubectl apply -f -
  if ($LASTEXITCODE -ne 0) { throw "No se pudo crear el Secret de Kubernetes" }
}

Write-Host "==> Desplegando microservicios, HPA, PDB e Ingress"
kubectl apply -f $rendered

foreach ($svc in @("catalog-service", "order-service", "payment-service", "frontend")) {
  Write-Host "==> Esperando rollout de $svc"
  kubectl -n andesbloom rollout status "deployment/$svc" --timeout=300s
  if ($LASTEXITCODE -ne 0) { throw "rollout de $svc fallo" }
}

Write-Host "==> Esperando el ALB del Ingress"
$albDns = ""
for ($i = 0; $i -lt 60; $i++) {
  $albDns = kubectl -n andesbloom get ingress andesbloom-ingress -o jsonpath="{.status.loadBalancer.ingress[0].hostname}" 2>$null
  if ($albDns) { break }
  Start-Sleep -Seconds 10
}
if (-not $albDns) { throw "El ALB no obtuvo DNS. Revisa kubectl -n andesbloom describe ingress andesbloom-ingress" }
Write-Host "ALB: http://$albDns"

$cfEnabled = Get-TfOutput "cloudfront_enabled"
if ($cfEnabled -eq "true") {
  Write-Host "==> Segunda fase de Terraform: CloudFront (OAC) + alarma 5XX del ALB"
  $albArn = aws elbv2 describe-load-balancers --region $region --names andesbloom-alb --query "LoadBalancers[0].LoadBalancerArn" --output text
  if ($LASTEXITCODE -ne 0 -or -not $albArn -or $albArn -eq "None") {
    throw "No se encontro el ALB andesbloom-alb en el balanceador"
  }
  $albSuffix = ($albArn -split ":loadbalancer/")[1]

  Push-Location (Join-Path $RepoRoot "infra")
  try {
    terraform apply -auto-approve -input=false `
      -var "alb_dns_name=$albDns" `
      -var "alb_arn_suffix=$albSuffix"
    if ($LASTEXITCODE -ne 0) { throw "terraform apply (CloudFront) fallo" }
    $bucket = terraform output -raw frontend_bucket
    $distId = terraform output -raw cloudfront_distribution_id
    $cfDomain = terraform output -raw cloudfront_domain_name
  } finally {
    Pop-Location
  }

  if (-not $SkipFrontend) {
    Write-Host "==> Subiendo frontend a s3://$bucket"
    aws s3 sync (Join-Path $RepoRoot "frontend") "s3://$bucket" --delete `
      --exclude "Dockerfile" --exclude "nginx.conf" --exclude ".dockerignore"
    if ($LASTEXITCODE -ne 0) { throw "s3 sync fallo" }

    if ($distId) {
      Write-Host "==> Invalidando CloudFront $distId"
      aws cloudfront create-invalidation --distribution-id $distId --paths "/*" | Out-Null
    }
  }
} else {
  Write-Host "==> CloudFront deshabilitado (enable_cloudfront=false): el frontend se sirve desde EKS por el ALB"
  $cfDomain = $albDns
}

Write-Host ""
Write-Host "==== LISTO ===="
if ($cfEnabled -eq "true") {
  Write-Host "Frontend CloudFront : https://$cfDomain"
  Write-Host "Swagger-less API    : https://$cfDomain/api/products"
} else {
  Write-Host "Frontend (ALB)      : http://$albDns"
  Write-Host "Swagger-less API    : http://$albDns/api/products"
}
Write-Host "ALB directo         : http://$albDns"
Write-Host ""
Write-Host "Verifica: kubectl -n andesbloom get pods,hpa,ingress"
