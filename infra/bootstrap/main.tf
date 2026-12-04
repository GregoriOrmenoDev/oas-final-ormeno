# ---------------------------------------------------------------------------
# Bootstrap del bucket de estado remoto.
#
# IMPORTANTE: este directorio ya no se aplica con Terraform en AWS Academy /
# Vocareum. El SCP del laboratorio bloquea
# s3:GetBucketObjectLockConfiguration y el proveedor aws no puede leer ningun
# recurso aws_s3_bucket, ni siquiera recien creado.
#
# El bucket (versionado, cifrado AES256 y acceso publico bloqueado) lo crea
# scripts/bootstrap.ps1 usando la API de S3. El resto de la infraestructura
# (VPC, EKS, RDS, ECR, CloudFront, alarmas, secretos) si es 100 % Terraform.
#
# Para una cuenta AWS con permisos completos se puede restaurar el recurso
# aws_s3_bucket equivalente en este archivo y ejecutar:
#   terraform -chdir=infra/bootstrap init && terraform -chdir=infra/bootstrap apply
# ---------------------------------------------------------------------------
