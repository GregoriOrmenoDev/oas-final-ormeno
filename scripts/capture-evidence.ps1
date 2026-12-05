param(
  [string]$RepoRoot = (Resolve-Path "$PSScriptRoot\..").Path,
  [string]$CloudFrontDomain = ""
)

$ErrorActionPreference = "Continue"
$dir = Join-Path $RepoRoot "docs\evidencias"
New-Item -ItemType Directory -Force -Path $dir | Out-Null

function Save-Text([string]$Name, [scriptblock]$Block) {
  Write-Host "==> $Name"
  $out = & $Block 2>&1 | Out-String -Width 200
  Set-Content -Path (Join-Path $dir $Name) -Value $out -Encoding utf8
}

Push-Location (Join-Path $RepoRoot "infra")
try {
  $region = terraform output -raw region
  $cluster = terraform output -raw cluster_name
  $cf = if ($CloudFrontDomain) { $CloudFrontDomain } else { terraform output -raw cloudfront_domain_name }
  $alb = terraform output -raw alb_dns_name
  $cfEnabled = terraform output -raw cloudfront_enabled
  $bucket = terraform output -raw frontend_bucket
  $topic = terraform output -raw sns_topic_arn
  $dbEndpoint = terraform output -raw db_endpoint
} finally { Pop-Location }

aws eks update-kubeconfig --region $region --name $cluster | Out-Null

Save-Text "fase1-identidad.txt" { aws sts get-caller-identity; aws eks describe-cluster --name $cluster --region $region --query "cluster.{name:name,version:version,status:status,createdAt:createdAt}" --output json }
Save-Text "fase3-red.txt" { aws ec2 describe-vpcs --filters "Name=tag:Project,Values=AP10" --query "Vpcs[].{id:VpcId,cidr:CidrBlock}" --output json; aws ec2 describe-subnets --filters "Name=tag:Project,Values=AP10" --query "Subnets[].{id:SubnetId,az:AvailabilityZone,cidr:CidrBlock,public:MapPublicIpOnLaunch}" --output json; aws ec2 describe-nat-gateways --filter "Name=tag:Project,Values=AP10" --query "NatGateways[].{id:NatGatewayId,state:State}" --output json }
Save-Text "fase3-rds.txt" { aws rds describe-db-instances --query "DBInstances[?DBInstanceIdentifier=='andesbloom-db'].{id:DBInstanceIdentifier,class:DBInstanceClass,engine:Engine,version:EngineVersion,public:PubliclyAccessible,storage:AllocatedStorage,multiAZ:MultiAZ,status:DBInstanceStatus}" --output json; aws secretsmanager describe-secret --secret-id "ap10/andesbloom/db" --query "{name:Name,rotation:RotationEnabled}" --output json }
Save-Text "fase3-ecr.txt" { aws ecr describe-repositories --query "repositories[?starts_with(repositoryName,'andesbloom/')].{name:repositoryName,uri:repositoryUri}" --output json; aws ecr describe-images --repository-name andesbloom/catalog-service --query "sort_by(imageDetails,&imagePushedAt)[-3:].{tag:imageTags,pushed:imagePushedAt,size:imageSizeInBytes}" --output json }
Save-Text "fase4-pods.txt" { kubectl -n andesbloom get all -o wide; kubectl -n andesbloom get externalsecret,secret }
Save-Text "fase4-ingress.txt" { kubectl -n andesbloom describe ingress andesbloom-ingress }
Save-Text "fase4-hpa.txt" { kubectl -n andesbloom get hpa; kubectl -n andesbloom describe hpa catalog-service }
Save-Text "fase4-api.txt" {
  if ($cf) { $base = "https://$cf" } elseif ($alb) { $base = "http://$alb" } else { $base = "" }
  if ($base) {
    "GET $base/api/products"
    (Invoke-WebRequest -UseBasicParsing "$base/api/products").Content
    "GET $base/api/version"
    (Invoke-WebRequest -UseBasicParsing "$base/api/version").Content
    "GET $base/api/products/1"
    (Invoke-WebRequest -UseBasicParsing "$base/api/products/1").Content
    "GET $base/ (frontend)"
    $front = Invoke-WebRequest -UseBasicParsing "$base/"
    "HTTP $($front.StatusCode) · $($front.Content.Length) bytes"
  }
}
Save-Text "fase6-alarmas.txt" { aws cloudwatch describe-alarms --alarm-name-prefix "ap10-andesbloom" --query "MetricAlarms[].{name:AlarmName,state:StateValue,metric:MetricName,threshold:Threshold}" --output json; aws sns list-subscriptions-by-topic --topic-arn $topic --query "Subscriptions[].{protocol:Protocol,endpoint:Endpoint,confirmed:SubscriptionArn}" --output json }
Save-Text "fase6-costos.txt" { Get-Content (Join-Path $RepoRoot "docs\costos.md") -Raw }

Write-Host "Evidencias guardadas en $dir"
Get-ChildItem $dir | Select-Object Name,Length
