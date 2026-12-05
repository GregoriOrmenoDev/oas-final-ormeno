# AndesBloom · Arquitectura Cloud en AWS (S13 · AP10)

Práctica calificada final del curso **OAS – Orquestadores y Automatización de
Software**: caso de negocio propio, microservicios en contenedores, Amazon EKS,
RDS PostgreSQL privado y frontend estático (S3 + CloudFront en el diseño; EKS +
ALB en el laboratorio Vocareum por bloqueo de CloudFront), todo con Terraform,
GitHub Actions, HPA y monitoreo con CloudWatch/SNS.

- **Estudiante:** Gregori Mitchel Ormeño Sánchez
- **Código de estudiante:** _completar (dato del aula)_
- **Caso:** AndesBloom, floristería online en Lima
- **Región:** `us-east-1`
- **Clúster EKS:** `andesbloom-eks`
- **Repositorio:** https://github.com/GregoriOrmenoDev/oas-final-ormeno
- **Video (6–8 min):** _pegar aquí el enlace de YouTube no listado o Drive_
- **Informe:** [`docs/informe.pdf`](docs/informe.pdf)
- **Diagrama:** [`docs/arquitectura.png`](docs/arquitectura.png) · [`docs/arquitectura.drawio`](docs/arquitectura.drawio)
- **Caso y ADR:** [`docs/caso.md`](docs/caso.md) · [`docs/adr/`](docs/adr/) · [`docs/costos.md`](docs/costos.md)

## Arquitectura

![Diagrama de arquitectura](docs/arquitectura.png)

```
Usuarios ──HTTPS──> CloudFront (OAC) ──/api/*──> ALB (Ingress) ──> EKS
                         │                                        ├─ catalog-service  ─┐
                         └── web estática ──> S3 privado          ├─ order-service ────┼─> RDS PostgreSQL (privado)
                                                                  └─ payment-service ──┘      catalog / orders / payments
GitHub Actions ──OIDC──> ECR ──pull──> EKS        Secrets Manager ──ESO──> Secret K8s
                                          └──> CloudWatch (alarmas) ──> SNS ──> correo
```

| Componente | Servicio AWS | Por qué |
|---|---|---|
| Dominio único y caché | CloudFront + OAC | HTTPS y un solo origen para web y API; S3 queda privado |
| Entrada a la API | Application Load Balancer (Ingress) | Enruta por path a cada Service con health checks |
| Orquestación | Amazon EKS + managed node group | Contenedores, rolling updates, HPA y PDB |
| Microservicios | 3 Deployments + Services | Catálogo, pedidos y pagos con responsabilidad única |
| Base de datos | RDS PostgreSQL 16, privada | Persistencia administrada, un esquema por servicio |
| Imágenes | Amazon ECR | Versiones inmutables por commit (`sha-xxxxxxx`) |
| Secretos | AWS Secrets Manager + External Secrets Operator | Credenciales fuera del código y de Git |
| Frontend | S3 privado + CloudFront | Estático, barato y distribuido |
| CI/CD | GitHub Actions + OIDC | Build, push y deploy sin llaves |
| Monitoreo | CloudWatch + SNS | Alarmas de CPU/almacenamiento/conexiones RDS y 5XX del ALB |
| Red | VPC 2 AZ, subredes públicas/privadas, 1 NAT | Aislamiento de nodos y RDS |
| Costos | AWS Budget (10 USD) | Alerta temprana de consumo |

## Estructura del repositorio

```
oas-final-ormeno/
├── services/
│   ├── catalog-service/      # Node.js + Express + pg, Dockerfile multi-stage non-root
│   ├── order-service/        # orquesta catálogo y pagos por Service de K8s
│   └── payment-service/      # pagos simulados
├── frontend/                 # HTML/CSS/JS estático + nginx (solo para local)
├── docker-compose.yml        # PostgreSQL + 3 servicios + frontend
├── infra/                    # Terraform: VPC, EKS, RDS, ECR, S3/CloudFront, SNS, alarmas
├── k8s/                      # Deployments, Services, ConfigMap, ESO, HPA, PDB, Ingress
├── .github/workflows/        # pipeline OIDC build → ECR → EKS
├── scripts/                  # bootstrap, build-push, install-addons, deploy, teardown
├── load-test/                # prueba de carga para el HPA (Node, sin dependencias)
├── docs/                     # caso, costos, diagrama, 3 ADR, informe PDF
└── README.md
```

## Probar en local (sin costo)

Requisitos: Docker Desktop con Compose.

```powershell
docker compose up --build -d
docker compose ps
# Frontend: http://localhost:8080
# Catálogo: http://localhost:3001/api/products
# Pedidos:  http://localhost:3002/api/orders
# Pagos:    http://localhost:3003/api/payments
```

Crear un pedido de prueba:

```powershell
Invoke-RestMethod -Method Post http://localhost:8080/api/orders `
  -ContentType "application/json" `
  -Body '{"customer_name":"Ana","customer_email":"ana@example.com","items":[{"product_id":1,"quantity":2}]}'
```

Apagar y limpiar:

```powershell
docker compose down -v
```

## Desplegar en AWS

Requisitos: AWS CLI v2 autenticado, Terraform ≥ 1.10, Docker, kubectl, Helm 3.
La cuenta del laboratorio usa roles precreados (`LabRole`), por lo que
`create_iam_roles = false` por defecto.

```powershell
# 0) Variables de Terraform
Copy-Item infra/terraform.tfvars.example infra/terraform.tfvars
# editar alert_email y, si aplica, create_iam_roles / enable_irsa / create_github_oidc

# 1) Buckets S3 (estado remoto y frontend) + backend.hcl
.\scripts\bootstrap.ps1

# 2) Infraestructura base (VPC, EKS, RDS, ECR, S3, SNS, alarmas)
Push-Location infra
terraform plan -out=tfplan
terraform apply tfplan
Pop-Location

# 3) Addons del clúster (metrics-server, ALB Controller, External Secrets)
.\scripts\install-addons.ps1

# 4) Imágenes versionadas en ECR
.\scripts\build-push.ps1 -Tag v1.0.0

# 5) Manifiestos + CloudFront + frontend
.\scripts\deploy.ps1 -Tag v1.0.0
```

Al finalizar, `deploy.ps1` imprime la URL `https://<id>.cloudfront.net`. Todas
las rutas `/api/*` salen por el ALB hacia los Services.

### Pipeline de CI/CD

Configurar en GitHub (Settings → Variables):

| Variable | Valor |
|---|---|
| `AWS_ROLE_ARN` | ARN del rol OIDC que asume GitHub Actions |
| `FRONTEND_BUCKET` | Bucket del frontend (output `frontend_bucket`) |
| `CLOUDFRONT_DISTRIBUTION_ID` | ID de la distribución |

El workflow `.github/workflows/deploy.yml` se dispara con cada push a `main`:
construye las 3 imágenes con tag `sha-<7>`, las sube a ECR, actualiza los
Deployments y espera el rollout. Si `AWS_ROLE_ARN` no está configurado, el job
de preflight termina con un aviso y el repositorio queda en verde (no hay
llaves ni despliegues accidentales).

> **Nota sobre Vocareum:** si la cuenta no permite crear el proveedor OIDC ni
> el rol, el diseño del pipeline se mantiene y se documenta la limitación en el
> informe. En una cuenta propia, `create_github_oidc = true` crea el proveedor,
> el rol y el acceso al clúster automáticamente.

## Demostración de casos de uso

Con la URL del ALB
`http://andesbloom-alb-1159928490.us-east-1.elb.amazonaws.com` (en una cuenta con
CloudFront habilitado, la misma UI se sirve por `https://<id>.cloudfront.net`):

1. **Catálogo:** abrir la página principal y ver productos/precios/stock.
2. **Pedido:** agregar productos al carrito, completar nombre y correo, confirmar.
   El pedido queda `paid` y el stock baja.
3. **Consulta:** en “Pedidos”, buscar por ID y ver ítems y pago.
4. **Stock:** `PUT /api/products/1/stock` con `{"stock": 50}` (operadora).
5. **Versión:** la insignia superior muestra `catalog · vX.Y.Z` desde
   `GET /api/version`; demuestra el cambio desplegado por el pipeline.

## Prueba de carga y HPA

```powershell
# 3 minutos, 60 workers concurrentes (probado: 2→5 réplicas)
node load-test/load.js http://andesbloom-alb-1159928490.us-east-1.elb.amazonaws.com 180 60
kubectl -n andesbloom get hpa -w
```

El HPA de `catalog-service` escala de 2 a 5 réplicas al 60 % de CPU y el de
`order-service` de 1 a 3. Con dos nodos t3.small el límite práctico es de 22 pods
(11 por nodo), por eso las réplicas base se ajustaron para dejar espacio al HPA.

## Alarmas y SNS

Terraform crea un tema SNS y cuatro alarmas de CloudWatch:

- `ap10-andesbloom-rds-cpu-alta` (CPU RDS > 70 %)
- `ap10-andesbloom-rds-storage-bajo` (< 2 GB libres)
- `ap10-andesbloom-rds-conexiones-altas` (> 80 conexiones)
- `ap10-andesbloom-alb-5xx` (≥ 5 errores 5XX/min, se crea al existir el ALB)

Suscribir el correo en `alert_email` y confirmar el enlace de SNS. Para
provocar una alarma sin esperar carga real se puede bajar el umbral de CPU de
RDS temporalmente o generar errores 404/500 contra el ALB; la evidencia es el
correo recibido.

## Destruir todo

```powershell
.\scripts\teardown.ps1 -Yes          # ALB, EKS, RDS, NAT, CloudFront, ECR...
.\scripts\teardown.ps1 -Yes -Full    # además, el bucket de estado remoto
```

El script elimina primero el Ingress para que el ALB se borre, ejecuta
`terraform destroy` y verifica que no queden ALB, NAT Gateway, RDS ni
distribuciones de CloudFront. **No dejar infraestructura encendida.**

## Seguridad

- Sin llaves AWS, `.tfstate`, `terraform.tfvars` ni contraseñas en Git
  (ver `.gitignore`). El estado vive en S3 con cifrado y `use_lockfile = true`.
- Credenciales de RDS generadas por Terraform y guardadas en **Secrets Manager**;
  el clúster las recibe vía **External Secrets Operator**.
- Imágenes multi-stage, usuario no root, `readOnlyRootFilesystem`,
  `allowPrivilegeEscalation: false` y `capabilities.drop: ALL`.
- RDS privado; su security group solo acepta 5432 desde el clúster.
- Bucket del frontend privado, accesible solo por CloudFront con OAC.

## Créditos

Caso, código, infraestructura, diagrama, informe y video elaborados por
**Gregori Mitchel Ormeño Sánchez** para la práctica S13 · AP10. Se reutilizaron
patrones propios de la AP7 del mismo curso (Terraform, scripts de despliegue y
estructura de documentación).

## Limitacion del laboratorio (Vocareum): CloudFront

La cuenta de Vocareum de este curso deniega `cloudfront:CreateDistribution`,
`cloudfront:CreateOriginAccessControl` y `cloudfront:CreateCloudFrontOriginAccessIdentity`.
Por eso el despliegue real del laboratorio usa **fallback**: el mismo frontend
estatico se sirve desde EKS (`frontend` Deployment + Service) detras del **ALB Ingress**,
que enruta `/` al frontend y `/api/*` a los microservicios. La infraestructura
Terraform de **S3 privado + CloudFront con OAC** esta completa en
`infra/frontend.tf` y se activa con `enable_cloudfront = true` en una cuenta con
permisos; en el laboratorio queda en `false` y la limitacion se explica en el informe.
