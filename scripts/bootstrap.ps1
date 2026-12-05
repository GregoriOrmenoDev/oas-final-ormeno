param(
  [string]$RepoRoot = (Resolve-Path "$PSScriptRoot\..").Path
)

# PowerShell 5.1 convierte stderr de comandos nativos en ErrorRecord; con EAP=Stop eso aborta el script. Usamos Continue y validamos $LASTEXITCODE.
$ErrorActionPreference = "Continue"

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
$frontendBucket = "andesbloom-frontend-$accountId"

function Ensure-Bucket([string]$Name) {
  aws s3api head-bucket --bucket $Name 2>$null
  if ($LASTEXITCODE -ne 0) {
    Write-Host "==> Creando bucket $Name"
    if ($region -eq "us-east-1") {
      aws s3api create-bucket --bucket $Name --region $region | Out-Null
    } else {
      aws s3api create-bucket --bucket $Name --region $region `
        --create-bucket-configuration LocationConstraint=$region | Out-Null
    }
    if ($LASTEXITCODE -ne 0) { throw "No se pudo crear el bucket $Name" }
  }

  aws s3api put-bucket-versioning --bucket $Name `
    --versioning-configuration Status=Enabled
  if ($LASTEXITCODE -ne 0) { throw "No se pudo activar el versionado de $Name" }

  $encryptionFile = Join-Path $env:TEMP "ap10-bucket-encryption.json"
  '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}' |
    Set-Content -Path $encryptionFile -Encoding ascii
  aws s3api put-bucket-encryption --bucket $Name `
    --server-side-encryption-configuration "file://$($encryptionFile -replace '\\','/')"
  if ($LASTEXITCODE -ne 0) { throw "No se pudo activar el cifrado de $Name" }
  Remove-Item $encryptionFile -Force -ErrorAction SilentlyContinue

  aws s3api put-public-access-block --bucket $Name `
    --public-access-block-configuration 'BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true'
  if ($LASTEXITCODE -ne 0) { throw "No se pudo bloquear el acceso publico de $Name" }
}

Write-Host "==> Verificando bucket de estado remoto s3://$bucket"
Ensure-Bucket $bucket
Write-Host "==> Verificando bucket del frontend s3://$frontendBucket"
Ensure-Bucket $frontendBucket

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
