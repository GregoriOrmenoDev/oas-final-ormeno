param(
  [string]$RepoRoot = (Resolve-Path "$PSScriptRoot\..").Path
)

$ErrorActionPreference = "Stop"

# ---------------------------------------------------------------------------
# Bootstrap del estado remoto.
#
# En una cuenta AWS normal este paso lo hace infra/bootstrap con Terraform.
# En AWS Academy / Vocareum el SCP bloquea s3:GetBucketObjectLockConfiguration,
# por lo que el proveedor de Terraform no puede leer ningun bucket creado con
# el recurso aws_s3_bucket. Para que la entrega siga siendo reproducible se
# crea el bucket con la API de S3 (versionado + cifrado + acceso publico
# bloqueado) y el resto de la infraestructura sigue siendo 100 % Terraform.
# ---------------------------------------------------------------------------

$region = "us-east-1"
$accountId = aws sts get-caller-identity --query Account --output text
if ($LASTEXITCODE -ne 0 -or -not $accountId) { throw "No hay credenciales AWS validas" }

$bucket = "oas-ap10-ormeno-tfstate-$accountId"

Write-Host "==> Verificando bucket de estado remoto s3://$bucket"
aws s3api head-bucket --bucket $bucket 2>$null
if ($LASTEXITCODE -ne 0) {
  Write-Host "==> Creando bucket de estado remoto"
  if ($region -eq "us-east-1") {
    aws s3api create-bucket --bucket $bucket --region $region | Out-Null
  } else {
    aws s3api create-bucket --bucket $bucket --region $region `
      --create-bucket-configuration LocationConstraint=$region | Out-Null
  }
  if ($LASTEXITCODE -ne 0) { throw "No se pudo crear el bucket de estado" }
}

Write-Host "==> Aplicando versionado, cifrado y bloqueo de acceso publico"
aws s3api put-bucket-versioning --bucket $bucket `
  --versioning-configuration Status=Enabled
if ($LASTEXITCODE -ne 0) { throw "No se pudo activar el versionado" }

$encryptionFile = Join-Path $env:TEMP "ap10-bucket-encryption.json"
'{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}' |
  Set-Content -Path $encryptionFile -Encoding ascii
aws s3api put-bucket-encryption --bucket $bucket `
  --server-side-encryption-configuration "file://$($encryptionFile -replace '\\','/')"
if ($LASTEXITCODE -ne 0) { throw "No se pudo activar el cifrado" }
Remove-Item $encryptionFile -Force -ErrorAction SilentlyContinue

aws s3api put-public-access-block --bucket $bucket `
  --public-access-block-configuration 'BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true'
if ($LASTEXITCODE -ne 0) { throw "No se pudo bloquear el acceso publico" }

$backend = @"
bucket       = "$bucket"
key          = "ap10/terraform.tfstate"
region       = "$region"
encrypt      = true
use_lockfile = true
"@
Set-Content -Path (Join-Path $RepoRoot "infra\backend.hcl") -Value $backend -NoNewline

Push-Location (Join-Path $RepoRoot "infra")
try {
  Write-Host "==> Inicializando Terraform con backend remoto s3://$bucket"
  terraform init "-backend-config=backend.hcl" -reconfigure -input=false
  if ($LASTEXITCODE -ne 0) { throw "terraform init (backend remoto) fallo" }
} finally {
  Pop-Location
}

Write-Host "Backend remoto listo: s3://$bucket/ap10/terraform.tfstate"
