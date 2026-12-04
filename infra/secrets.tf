# ---------------------------------------------------------------------------
# Credenciales en AWS Secrets Manager (nada en el codigo ni en Git).
# ---------------------------------------------------------------------------
resource "aws_secretsmanager_secret" "db" {
  name                    = "ap10/andesbloom/db"
  description             = "Credenciales de RDS PostgreSQL para AndesBloom"
  recovery_window_in_days = 0

  tags = merge(local.common_tags, { Name = "ap10/andesbloom/db" })
}

resource "aws_secretsmanager_secret_version" "db" {
  secret_id = aws_secretsmanager_secret.db.id

  secret_string = jsonencode({
    username = var.db_username
    password = random_password.db.result
    host     = aws_db_instance.this.address
    port     = 5432
    dbname   = var.db_name
    engine   = "postgres"
  })
}
