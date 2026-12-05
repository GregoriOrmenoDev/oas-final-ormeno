# Correo de entrega (copiar y pegar)

**Para:** jean.simon@vallegrande.edu.pe
**Asunto:** S13 AP10 – Ormeño Sánchez, Gregori Mitchel

---

Estimado profesor Jean Simon:

Le envío la entrega de la práctica **S13 | AP10: Despliegue de Arquitectura
Cloud en AWS**.

- **Nombre completo:** Gregori Mitchel Ormeño Sánchez
- **Nombre del caso:** AndesBloom
- **Repositorio:** https://github.com/GregoriOrmenoDev/oas-final-ormeno
- **Video (6–8 min):** ____________________
- **Informe:** `docs/informe.pdf` dentro del repositorio

**Resumen del caso.** AndesBloom es una floristería online para Lima. Resuelve
la venta por WhatsApp y el stock en cuadernos con una tienda web que muestra
catálogo y stock, registra pedidos con pago simulado y permite consultarlos.

**Arquitectura.** Tres microservicios (`catalog-service`, `order-service` y
`payment-service`) en Amazon EKS 1.33, cada uno con su propio esquema en una
RDS PostgreSQL 16 privada (`db.t4g.micro`, 20 GB gp3, Single-AZ). Un ALB Ingress
expone `/api/products`, `/api/orders`, `/api/payments` y el frontend. Toda la
infraestructura está en Terraform con estado remoto en S3 y `use_lockfile = true`.
Las imágenes viven en ECR, los secretos en Secrets Manager, el escalado en HPA
y el monitoreo en CloudWatch con aviso por SNS. El pipeline de GitHub Actions usa
OIDC y un preflight para operar sin llaves.

**Nota del laboratorio.** La cuenta de Vocareum deniega `cloudfront:CreateDistribution`
y la creación de OAC/OAI. El código de S3 privado + CloudFront con OAC está
completo en `infra/frontend.tf` (se activa con `enable_cloudfront = true`), pero
en la demostración el frontend se sirve desde EKS a través del ALB. La limitación
está explicada en el README y en el informe.

**Limpieza.** Al finalizar el video se ejecuta `scripts/teardown.ps1 -Yes -Full`
y se verifica que no queden clúster, RDS, NAT, ALB ni buckets activos.

Quedo atento a cualquier observación.

Atentamente,
Gregori Mitchel Ormeño Sánchez
