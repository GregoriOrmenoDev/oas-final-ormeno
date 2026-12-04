# ADR-003 · Exposición de servicios y estrategia de CI/CD

**Estado:** aceptado · **Fecha:** 2026-12-04

## Contexto

El frontend es estático y debe servirse por **S3 + CloudFront (OAC)**, pero
también debe consumir los microservicios. El enunciado pide exponerlos con un
**Ingress (ALB)** y que todo funcione bajo la URL `*.cloudfront.net`. El
pipeline debe construir, subir a **ECR** y desplegar al menos un microservicio
en cada push a `main`. En el laboratorio las credenciales de AWS son temporales
y la creación de roles IAM puede estar restringida.

## Opciones evaluadas

1. **Un ALB por microservicio con hostnames separados.** Aislamiento, pero tres
   ALB cuestan ~50 USD/mes y obligan a configurar CORS y tres certificados.
2. **Un solo Ingress ALB con rutas por path** (`/api/products`, `/api/orders`,
   `/api/payments`) y **CloudFront delante**, con un comportamiento `/api/*`
   hacia el ALB y el resto hacia S3. Un dominio, sin CORS.
3. **API Gateway o NLB.** Válidos, pero el enunciado pide Ingress/ALB y
   agregan costo o complejidad innecesaria para tres servicios pequeños.

## Decisión

Se elige la **opción 2**:

- Un **AWS Load Balancer Controller** crea un único ALB público (`internet-facing`,
  `target-type: ip`) a partir del Ingress `andesbloom-ingress`, con health check
  `/health` y rutas por prefijo hacia cada Service.
- **CloudFront** tiene dos orígenes: el bucket S3 privado (con **OAC**) para la
  web y el ALB para `/api/*` (cache deshabilitado, AllViewer). El usuario ve un
  solo dominio HTTPS; el bucket no es público.
- **CI/CD con GitHub Actions y OIDC:** el workflow `build-and-deploy` asume un
  rol mediante `AWS_ROLE_ARN` (sin llaves), construye las 3 imágenes con el SHA
  del commit, las sube a ECR y actualiza los Deployments con `kubectl set image`.
  Un job de *preflight* deja el repositorio en verde si el rol OIDC aún no está
  configurado, sin exponer credenciales.
- El despliegue inicial de infraestructura y manifiestos se hace con Terraform
  y `scripts/deploy.ps1`; el pipeline se encarga de las actualizaciones de
  imagen.

## Consecuencias y costo

**Positivas:** un solo dominio y un solo ALB (~16 USD/mes); sin CORS; el
frontend y la API comparten HTTPS; el pipeline no guarda llaves de AWS y cada
commit queda trazado por el tag `sha-<7>`. El health check del ALB y las probes
de Kubernetes comparten el mismo endpoint `/health`, lo que simplifica el
diagnóstico.

**Negativas:** el ALB es un punto único de entrada (mitigado con 2 AZ y probes);
CloudFront con `origin_protocol_policy = http-only` hacia el ALB es aceptable
para la práctica, pero en producción se usaría HTTPS con ACM. El OIDC requiere
permisos IAM que Vocareum puede bloquear; en ese caso se documenta la limitación
y se usa el mecanismo temporal del laboratorio, manteniendo el workflow con OIDC
como diseño objetivo.

**Costo:** ALB ~16.43 USD/mes + CloudFront ~0.60 USD/mes. Evita tres ALB y
certificados adicionales. La alternativa OIDC no tiene costo; las llaves de
acceso estáticas, en cambio, tienen un costo de seguridad alto.
