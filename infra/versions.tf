terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # El backend se configura con -backend-config=backend.hcl.
  # El bucket lo crea infra/bootstrap (versionado + cifrado) y el archivo
  # backend.hcl se genera con scripts/bootstrap.ps1 (no se versiona).
  backend "s3" {}
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = local.common_tags
  }
}
