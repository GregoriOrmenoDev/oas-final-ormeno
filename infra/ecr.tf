# ---------------------------------------------------------------------------
# ECR: un repositorio por microservicio.
# ---------------------------------------------------------------------------
locals {
  services = ["catalog-service", "order-service", "payment-service", "frontend"]
}

resource "aws_ecr_repository" "service" {
  for_each = toset(local.services)

  name                 = "andesbloom/${each.key}"
  image_tag_mutability = "MUTABLE"
  force_delete         = true

  image_scanning_configuration {
    scan_on_push = true
  }

  tags = merge(local.common_tags, { Name = "andesbloom/${each.key}" })
}

resource "aws_ecr_lifecycle_policy" "service" {
  for_each   = aws_ecr_repository.service
  repository = each.value.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Mantener solo las ultimas 10 imagenes"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 10
      }
      action = { type = "expire" }
    }]
  })
}
