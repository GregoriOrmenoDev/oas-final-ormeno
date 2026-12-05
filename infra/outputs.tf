output "region" {
  value = var.aws_region
}

output "cluster_name" {
  value = aws_eks_cluster.this.name
}

output "cluster_endpoint" {
  value = aws_eks_cluster.this.endpoint
}

output "configure_kubectl" {
  value = "aws eks update-kubeconfig --region ${var.aws_region} --name ${aws_eks_cluster.this.name}"
}

output "vpc_id" {
  value = aws_vpc.this.id
}

output "public_subnet_ids" {
  value = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  value = aws_subnet.private[*].id
}

output "db_endpoint" {
  value = aws_db_instance.this.address
}

output "db_port" {
  value = aws_db_instance.this.port
}

output "db_name" {
  value = aws_db_instance.this.db_name
}

output "db_username" {
  value     = var.db_username
  sensitive = true
}

output "db_password" {
  value     = random_password.db.result
  sensitive = true
}

output "db_secret_arn" {
  value = aws_secretsmanager_secret.db.arn
}

output "ecr_registry" {
  value = split("/", aws_ecr_repository.service["catalog-service"].repository_url)[0]
}

output "ecr_repository_urls" {
  value = { for k, repo in aws_ecr_repository.service : k => repo.repository_url }
}

output "frontend_bucket" {
  value = local.bucket_name
}

output "cloudfront_enabled" {
  value = var.enable_cloudfront
}

output "cloudfront_distribution_id" {
  value = (var.enable_cloudfront && var.alb_dns_name != "") ? aws_cloudfront_distribution.frontend[0].id : ""
}

output "cloudfront_domain_name" {
  value = (var.enable_cloudfront && var.alb_dns_name != "") ? aws_cloudfront_distribution.frontend[0].domain_name : ""
}

output "alb_dns_name" {
  value = var.alb_dns_name
}

output "sns_topic_arn" {
  value = aws_sns_topic.alerts.arn
}

output "lbc_role_arn" {
  value = var.enable_irsa ? aws_iam_role.lbc[0].arn : ""
}

output "eso_role_arn" {
  value = var.enable_irsa ? aws_iam_role.eso[0].arn : ""
}

output "github_actions_role_arn" {
  value = var.create_github_oidc ? aws_iam_role.github_actions[0].arn : ""
}
