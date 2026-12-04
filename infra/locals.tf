data "aws_availability_zones" "available" {
  state = "available"
}

data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

locals {
  azs           = slice(data.aws_availability_zones.available.names, 0, 2)
  account_id    = data.aws_caller_identity.current.account_id
  region        = data.aws_region.current.region
  bucket_name   = var.frontend_bucket_name != "" ? var.frontend_bucket_name : "andesbloom-frontend-${data.aws_caller_identity.current.account_id}"
  bucket_arn    = "arn:aws:s3:::${var.frontend_bucket_name != "" ? var.frontend_bucket_name : "andesbloom-frontend-${data.aws_caller_identity.current.account_id}"}"
  bucket_domain = "${var.frontend_bucket_name != "" ? var.frontend_bucket_name : "andesbloom-frontend-${data.aws_caller_identity.current.account_id}"}.s3.${data.aws_region.current.region}.amazonaws.com"

  common_tags = {
    Proyecto    = var.project
    Alumno      = var.owner
    Project     = var.project
    Owner       = var.owner
    Environment = "demo"
    ManagedBy   = "terraform"
    Course      = "OAS"
    Activity    = "S13-AP10"
  }

  cluster_tags = merge(local.common_tags, {
    "kubernetes.io/cluster/${var.cluster_name}" = "shared"
  })

  # Roles del laboratorio (LabRole) o roles creados por Terraform.
  cluster_role_arn = var.create_iam_roles ? one(aws_iam_role.cluster[*].arn) : one(data.aws_iam_role.cluster_lab[*].arn)
  node_role_arn    = var.create_iam_roles ? one(aws_iam_role.node[*].arn) : one(data.aws_iam_role.node_lab[*].arn)
}
