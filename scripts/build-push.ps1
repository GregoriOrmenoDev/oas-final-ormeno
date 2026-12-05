param(
  [string]$Tag = "v1.0.0",
  [string]$RepoRoot = (Resolve-Path "$PSScriptRoot\..").Path
)

# PowerShell 5.1 convierte stderr de comandos nativos en ErrorRecord; con EAP=Stop eso aborta el script. Usamos Continue y validamos $LASTEXITCODE.
$ErrorActionPreference = "Continue"

Push-Location (Join-Path $RepoRoot "infra")
try {
  $region = terraform output -raw region
  $repos = terraform output -json ecr_repository_urls | ConvertFrom-Json
  $registry = terraform output -raw ecr_registry
} finally {
  Pop-Location
}

Write-Host "==> Login a ECR ($registry)"
aws ecr get-login-password --region $region | docker login --username AWS --password-stdin $registry
if ($LASTEXITCODE -ne 0) { throw "login a ECR fallo" }

$services = @("catalog-service", "order-service", "payment-service")
foreach ($svc in $services) {
  $url = $repos.$svc
  Write-Host "==> Build $svc -> ${url}:${Tag}"
  docker build -t "${url}:${Tag}" (Join-Path $RepoRoot "services\$svc")
  if ($LASTEXITCODE -ne 0) { throw "build de $svc fallo" }
  docker push "${url}:${Tag}"
  if ($LASTEXITCODE -ne 0) { throw "push de $svc fallo" }
}

$url = $repos.frontend
Write-Host "==> Build frontend -> ${url}:${Tag}"
docker build -t "${url}:${Tag}" (Join-Path $RepoRoot "frontend")
if ($LASTEXITCODE -ne 0) { throw "build de frontend fallo" }
docker push "${url}:${Tag}"
if ($LASTEXITCODE -ne 0) { throw "push de frontend fallo" }

Write-Host "==> Imagenes publicadas con tag $Tag"
foreach ($svc in $services) { Write-Host "  $($repos.$svc):$Tag" }
Write-Host "  $($repos.frontend):$Tag"
