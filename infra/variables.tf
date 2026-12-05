variable "aws_region" {
  description = "Region AWS de la practica"
  type        = string
  default     = "us-east-1"
}

variable "cluster_name" {
  description = "Nombre del cluster EKS (unico en la cuenta)"
  type        = string
  default     = "andesbloom-eks"
}

variable "kubernetes_version" {
  description = "Version de Kubernetes soportada por EKS"
  type        = string
  default     = "1.33"
}

variable "project" {
  description = "Etiqueta Proyecto"
  type        = string
  default     = "AP10"
}

variable "owner" {
  description = "Etiqueta Alumno (apellido-nombre)"
  type        = string
  default     = "Ormeno-Sanchez-Gregori-Mitchel"
}

variable "vpc_cidr" {
  description = "CIDR de la VPC"
  type        = string
  default     = "10.20.0.0/16"
}

variable "public_subnet_cidrs" {
  description = "CIDR de las 2 subredes publicas"
  type        = list(string)
  default     = ["10.20.1.0/24", "10.20.2.0/24"]
}

variable "private_subnet_cidrs" {
  description = "CIDR de las 2 subredes privadas"
  type        = list(string)
  default     = ["10.20.11.0/24", "10.20.12.0/24"]
}

variable "create_iam_roles" {
  description = "true en una cuenta propia; false usa los roles precreados del laboratorio (LabRole)"
  type        = bool
  default     = false
}

variable "cluster_role_name" {
  description = "Rol de EKS. Vacio = autodescubrir LabEksClusterRole en el laboratorio"
  type        = string
  default     = ""
}

variable "node_role_name" {
  description = "Rol de los nodos en modo laboratorio"
  type        = string
  default     = "LabRole"
}

variable "node_instance_type" {
  description = "Tipo de instancia de los nodos"
  type        = string
  default     = "t3.small"
}

variable "node_desired_size" {
  type    = number
  default = 2
}

variable "node_min_size" {
  type    = number
  default = 2
}

variable "node_max_size" {
  type    = number
  default = 4
}

variable "db_instance_class" {
  description = "Clase de RDS elegible en la capa gratuita"
  type        = string
  default     = "db.t4g.micro"
}

variable "db_name" {
  type    = string
  default = "andesbloom"
}

variable "db_username" {
  type      = string
  default   = "andes_admin"
  sensitive = true
}

variable "alert_email" {
  description = "Correo que recibe las alarmas de CloudWatch (se confirma por SNS)"
  type        = string
  default     = ""
}

variable "enable_budget" {
  description = "Crear AWS Budget de 10 USD (puede no estar permitido en el laboratorio)"
  type        = bool
  default     = false
}

variable "create_github_oidc" {
  description = "Crear proveedor OIDC y rol para GitHub Actions (requiere permisos IAM)"
  type        = bool
  default     = false
}

variable "github_repo" {
  description = "Repositorio GitHub que puede asumir el rol OIDC (owner/repo)"
  type        = string
  default     = "GregoriOrmenoDev/oas-final-ormeno"
}

variable "enable_irsa" {
  description = "Crear roles IRSA para AWS Load Balancer Controller y External Secrets"
  type        = bool
  default     = false
}

variable "alb_dns_name" {
  description = "DNS del ALB creado por el Ingress (fase 2). Vacio = no crear CloudFront"
  type        = string
  default     = ""
}

variable "enable_cloudfront" {
  description = "Crear CloudFront + OAC frontend (false en laboratorios que bloquean cloudfront:Create*)"
  type        = bool
  default     = true
}

variable "alb_arn_suffix" {
  description = "Sufijo ARN del ALB para la alarma 5XX (fase 2)"
  type        = string
  default     = ""
}

variable "frontend_bucket_name" {
  description = "Nombre del bucket del frontend. Vacio = andesbloom-frontend-<account>"
  type        = string
  default     = ""
}
