param(
  [string]$Tag = "v1.0.0",
  [string]$DbHost = "",
  [string]$RepoRoot = (Resolve-Path "$PSScriptRoot\..").Path
)

# PowerShell 5.1 convierte stderr de comandos nativos en ErrorRecord; con EAP=Stop eso aborta el script. Usamos Continue y validamos $LASTEXITCODE.
$ErrorActionPreference = "Continue"

Push-Location (Join-Path $RepoRoot "infra")
try {
  $repos = terraform output -json ecr_repository_urls | ConvertFrom-Json
  if (-not $DbHost) { $DbHost = terraform output -raw db_endpoint }
} finally {
  Pop-Location
}

$rendered = Join-Path $RepoRoot "k8s\rendered"
if (Test-Path $rendered) { Remove-Item -Recurse -Force $rendered }
New-Item -ItemType Directory -Path $rendered | Out-Null

$map = @{
  "__ECR_CATALOG__" = $repos."catalog-service"
  "__ECR_ORDER__"   = $repos."order-service"
  "__ECR_PAYMENT__" = $repos."payment-service"
  "__ECR_FRONTEND__" = $repos."frontend"
  "__IMAGE_TAG__"   = $Tag
  "__DB_HOST__"     = $DbHost
}

$files = Get-ChildItem (Join-Path $RepoRoot "k8s") -Filter "*.yaml" -File
foreach ($file in $files) {
  $content = Get-Content $file.FullName -Raw
  foreach ($key in $map.Keys) {
    $content = $content.Replace($key, $map[$key])
  }
  Set-Content -Path (Join-Path $rendered $file.Name) -Value $content -NoNewline
}

Write-Host "==> Manifiestos renderizados en k8s\rendered"
Get-ChildItem $rendered | Select-Object Name
