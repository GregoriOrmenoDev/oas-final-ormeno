# Registro de créditos y estimación de costos

## Estimación mensual (24/7) — AWS Pricing Calculator, us-east-1

| Componente | Configuración | Costo mensual aprox. (USD) |
|---|---|---|
| Amazon EKS (plano de control) | 1 clúster, 730 h × 0.10 USD/h | 73.00 |
| Nodos EKS | 2 × t3.small on-demand, 730 h × 0.0208 USD/h | 30.37 |
| NAT Gateway | 1 × 730 h × 0.045 USD/h | 32.85 |
| NAT Gateway (datos) | ~10 GB × 0.045 USD/GB | 0.45 |
| Amazon RDS PostgreSQL | db.t4g.micro, Single-AZ, 730 h × 0.016 USD/h | 11.68 |
| RDS almacenamiento | 20 GB gp3 × 0.115 USD/GB-mes | 2.30 |
| Application Load Balancer | 1 ALB, 730 h × 0.0225 USD/h + LCU | 16.43 |
| CloudFront | 5 GB transferencia + 100k requests (PriceClass 100) | ~0.60 |
| S3 (frontend + estado) | < 1 GB, requests | ~0.10 |
| ECR | 3 repositorios, < 2 GB | ~0.20 |
| Secrets Manager | 1 secreto | 0.40 |
| CloudWatch | 4 alarmas + métricas básicas | ~0.40 |
| SNS | correos de alarma | ~0.00 |
| **Total estimado 24/7** | | **≈ 178.78** |

**Costo por jornada:** ≈ 5.88 USD/día. Una sesión de 4 horas con todo
encendido cuesta ≈ 1.0 USD (el plano de EKS y RDS se facturan por hora).

> Los valores son referenciales y pueden variar por redondeo, tipo de cambio
> y consumo real de datos. La estimación se validó con la calculadora de AWS
> y con el costo mostrado en AWS Cost Explorer durante las sesiones.

## Registro de sesiones en AWS

Completar al final de cada sesión con el saldo real de Vocareum/AWS.

| # | Fecha | Hora inicio | Hora fin | Horas | Créditos inicio | Créditos fin | Consumo | Actividad |
|---|---|---|---|---|---|---|---|---|
| 1 | 2026-12-04 | | | | | | | `terraform apply` inicial, build/push ECR, despliegue EKS |
| 2 | 2026-12-04 | | | | | | | Evidencias, prueba de carga, alarma, pipeline, video |
| 3 | 2026-12-04 | | | | | | | `terraform destroy` y verificación de consola vacía |

**Total de horas encendido:** ____ h
**Créditos consumidos:** ____ USD

## Recursos que más cuestan (y cómo se controlan)

- **NAT Gateway:** es fijo por hora. Se usa uno solo para toda la VPC y se
  destruye junto con la infraestructura al terminar la demostración.
- **EKS:** el plano de control cuesta 0.10 USD/h incluso sin cargas. El clúster
  se crea solo para la sesión de evidencias.
- **Nodos:** 2 × t3.small (mínimo solicitado) con máximo 4 para el HPA; el
  node group se destruye con el clúster.
- **RDS:** db.t4g.micro, 20 GB gp3, Single-AZ, sin backups automáticos
  (`backup_retention_period = 0`) y sin Performance Insights.
- **CloudFront/S3/ECR:** se mantienen en la capa gratuita o con consumo mínimo;
  las imágenes se limitan a 10 por repositorio con una lifecycle policy.

## AWS Budget

El presupuesto de **10 USD mensuales** con alerta al 80 % se define con
`enable_budget = true` en `infra/terraform.tfvars`. En el laboratorio Vocareum
la creación de presupuestos puede estar restringida; en ese caso se configura
manualmente en **AWS Billing → Budgets** con el mismo umbral y se documenta en
el informe.
