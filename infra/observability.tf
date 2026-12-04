# ---------------------------------------------------------------------------
# Monitoreo: SNS + alarmas CloudWatch + AWS Budget.
# ---------------------------------------------------------------------------
resource "aws_sns_topic" "alerts" {
  name = "ap10-andesbloom-alerts"

  tags = merge(local.common_tags, { Name = "ap10-andesbloom-alerts" })
}

resource "aws_sns_topic_subscription" "email" {
  count = var.alert_email != "" ? 1 : 0

  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# Alarma 1: CPU de RDS por encima del 70%.
resource "aws_cloudwatch_metric_alarm" "rds_cpu" {
  alarm_name          = "ap10-andesbloom-rds-cpu-alta"
  alarm_description   = "CPU de RDS PostgreSQL mayor al 70% durante 5 minutos"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "CPUUtilization"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = 70
  treat_missing_data  = "notBreaching"

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.this.identifier
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]

  tags = local.common_tags
}

# Alarma 2: almacenamiento libre de RDS menor a 2 GB.
resource "aws_cloudwatch_metric_alarm" "rds_storage" {
  alarm_name          = "ap10-andesbloom-rds-storage-bajo"
  alarm_description   = "Quedan menos de 2 GB libres en RDS PostgreSQL"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 1
  metric_name         = "FreeStorageSpace"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = 2000000000
  treat_missing_data  = "notBreaching"

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.this.identifier
  }

  alarm_actions = [aws_sns_topic.alerts.arn]

  tags = local.common_tags
}

# Alarma 3: conexiones a RDS por encima de 80.
resource "aws_cloudwatch_metric_alarm" "rds_connections" {
  alarm_name          = "ap10-andesbloom-rds-conexiones-altas"
  alarm_description   = "Mas de 80 conexiones simultaneas a RDS PostgreSQL"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "DatabaseConnections"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = 80
  treat_missing_data  = "notBreaching"

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.this.identifier
  }

  alarm_actions = [aws_sns_topic.alerts.arn]

  tags = local.common_tags
}

# Alarma 4: errores 5XX del ALB (se crea cuando el Ingress ya existe).
resource "aws_cloudwatch_metric_alarm" "alb_5xx" {
  count = var.alb_arn_suffix != "" ? 1 : 0

  alarm_name          = "ap10-andesbloom-alb-5xx"
  alarm_description   = "Errores 5XX del ALB en el ultimo minuto"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "HTTPCode_ELB_5XX_Count"
  namespace           = "AWS/ApplicationELB"
  period              = 60
  statistic           = "Sum"
  threshold           = 5
  treat_missing_data  = "notBreaching"

  dimensions = {
    LoadBalancer = var.alb_arn_suffix
  }

  alarm_actions = [aws_sns_topic.alerts.arn]

  tags = local.common_tags
}

# AWS Budget de 10 USD con alerta al 80%.
resource "aws_budgets_budget" "monthly" {
  count = var.enable_budget ? 1 : 0

  name         = "ap10-andesbloom-10usd"
  budget_type  = "COST"
  limit_amount = "10"
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 80
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = var.alert_email != "" ? [var.alert_email] : []
  }
}
