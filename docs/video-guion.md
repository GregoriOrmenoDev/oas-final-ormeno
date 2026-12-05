# Guion del video · AndesBloom (S13 AP10)

Duración objetivo: **7 minutos** (rango permitido 6–8). Graba la pantalla en
horizontal, con tu voz, sin música que tape la explicación. Ten a mano:

- `docs/arquitectura.png` abierto.
- Consola AWS en `us-east-1` (EKS, RDS, CloudFront, CloudWatch, SNS).
- GitHub: repositorio y pestaña **Actions**.
- Terminal en `oas-final-ormeno/` con AWS CLI y kubectl autenticados.
- La URL del ALB: `http://andesbloom-alb-1159928490.us-east-1.elb.amazonaws.com`.

> Regla de oro: cada cosa que digas debe verse en pantalla. Si algo no se ve,
> no lo menciones. En el laboratorio Vocareum CloudFront está bloqueado: el
> frontend se sirve por el **ALB** y así se demuestra. 

---

## 0:00–0:35 · Presentación

- "Buenos días, soy **Gregori Mitchel Ormeño Sánchez** y este es mi caso
  **AndesBloom** para la práctica S13 AP10."
- “AndesBloom es una floristería online en Lima. El problema es que hoy los
  pedidos se toman por WhatsApp, el stock se descuadra y no hay forma de saber
  qué se vendió. La solución es una tienda web con catálogo, pedidos y pagos
  simulados sobre una arquitectura de microservicios en AWS.”
- Muestra `docs/arquitectura.png` a pantalla completa.

## 0:35–2:00 · Recorrido del diagrama con componentes reales

Recorre con el cursor, en este orden, y muestra al lado la consola real:

1. **Usuarios** → navegador.
2. **CloudFront + OAC** → muestra `infra/frontend.tf` y explica: el diseño usa
   S3 privado + CloudFront con OAC, pero Vocareum deniega
   `cloudfront:CreateDistribution`; por eso la demo usa el ALB y el código queda
   listo con `enable_cloudfront = true`.
3. **S3 privado** → consola S3: bloqueo de acceso público activo (el bucket
   existe aunque CloudFront esté desactivado).
4. **VPC 2 AZ** → consola VPC: subredes públicas y privadas en `us-east-1a` y
   `us-east-1b`, un NAT Gateway.
5. **EKS `andesbloom-eks`** → consola EKS y luego terminal:
   `kubectl -n andesbloom get deploy,pods,svc,hpa,ingress`.
   Nombra los tres Deployments reales: `catalog-service`, `order-service`,
   `payment-service`, más el `frontend`.
6. **RDS PostgreSQL** → consola RDS: `andesbloom-db`, “Publicly accessible: No”,
   subred privada, 20 GB gp3, Single-AZ.
7. **ECR** → cuatro repositorios `andesbloom/catalog-service`, `order-service`,
   `payment-service` y `frontend` con la imagen `v1.0.0`.
8. **Secrets Manager** → secreto `ap10/andesbloom/db` (no muestres el valor).
9. **CloudWatch + SNS** → cuatro alarmas y el tema `ap10-andesbloom-alerts` con tu
   correo confirmado.

## 2:00–3:00 · Pipeline CI/CD

- Abre GitHub → **Actions** → ejecución en verde. Muestra los jobs:
  `Preflight`, matriz de build, push a ECR y deploy.
- Abre `.github/workflows/deploy.yml` y señala:
  `permissions: id-token: write` (OIDC, sin llaves),
  `aws-actions/configure-aws-credentials`, `docker build/push`, `kubectl set image`.
- Explica la limitación de Vocareum: “la cuenta del laboratorio no permite crear
  el proveedor OIDC ni el rol, por eso el preflight deja el repo en verde y el
  despliegue se hizo con los scripts equivalentes `build-push.ps1` y
  `deploy.ps1`, que ejecutan los mismos pasos”.
- Muestra en ECR que la imagen es la misma que corre en EKS
  (`kubectl -n andesbloom get deploy -o wide`).

## 3:00–4:15 · Casos de uso en la URL de CloudFront

Abre `http://andesbloom-alb-1159928490.us-east-1.elb.amazonaws.com` y demuestra
**de punta a punta**:

1. **Catálogo:** se ven productos, precios y stock (llamada `GET /api/products`).
2. **Crear pedido:** agrega 2 productos, completa nombre y correo, confirma.
   El pedido queda **pagado**; muestra el ID.
3. **Consultar pedido:** pestaña “Pedidos”, busca el ID y muestra ítems, total y
   pago.
4. **Actualizar stock:** en terminal,
   `Invoke-RestMethod -Method Put http://andesbloom-alb-1159928490.us-east-1.elb.amazonaws.com/api/products/1/stock -ContentType application/json -Body '{"stock":25}'`
   y refresca el catálogo.
5. **Versión:** señala la insignia `catalog · v1.0.0` que viene de
   `GET /api/version`.

> Este caso atraviesa los tres microservicios: navegador → ALB →
> `order-service` → `catalog-service` y `payment-service` → RDS. En una cuenta
> con CloudFront habilitado, el mismo flujo entra por `*.cloudfront.net`.

## 4:15–5:15 · HPA y disponibilidad

- En una terminal: `kubectl -n andesbloom get hpa`.
- Lanza la carga (solo lecturas, no consume stock):
  `node load-test/load.js http://andesbloom-alb-1159928490.us-east-1.elb.amazonaws.com 120 80 read`.
- En otra terminal: `kubectl -n andesbloom get hpa -w` y muestra cómo suben las
  réplicas de `catalog-service` y `order-service`.
- Menciona el PDB: `kubectl -n andesbloom get pdb` (`minAvailable: 1`) y que un
  `kubectl drain` no corta el servicio.

## 5:15–6:00 · Alarma provocada y correo

- Consola CloudWatch → alarmas `ap10-andesbloom-*`.
- Provoca una: `aws cloudwatch set-alarm-state --alarm-name ap10-andesbloom-rds-cpu-alta --state-value ALARM --state-reason "Prueba controlada AP10"`.
- Muestra la alarma en estado **ALARM** y luego el **correo de AWS SNS** en tu
  bandeja con el asunto de la alarma.
- Vuelve a ponerla en OK:
  `aws cloudwatch set-alarm-state --alarm-name ap10-andesbloom-rds-cpu-alta --state-value OK --state-reason "Fin de prueba"`.

## 6:00–6:40 · Costos y decisiones

- Abre `docs/costos.md`: 2 nodos `t3.small`, RDS `db.t4g.micro` 20 GB gp3,
  Single-AZ, un NAT, etiquetas `Proyecto=AP10` y `Alumno=...`, presupuesto 10 USD.
- Menciona en una frase los 3 ADR: fronteras por capacidad de negocio, una RDS
  con tres esquemas y un solo ALB/CloudFront con CI/CD OIDC.

## 6:40–7:30 · Destrucción y consola vacía

- Terminal: `.\scripts\teardown.ps1 -Yes`.
- Muestra el `Destroy complete!` y la verificación final sin ALB, NAT, RDS,
  clúster EKS ni distribución CloudFront.
- Consola AWS: EKS sin clústeres, RDS sin bases, VPC sin la de AP10,
  CloudFront sin distribuciones.
- Cierra: “Con esto queda demostrado el ciclo completo: infraestructura como
  código, despliegue automatizado, escalado, monitoreo y limpieza total. Gracias.”

---

## Checklist antes de publicar

- [ ] Duración entre 6:00 y 8:00.
- [ ] Se ve tu nombre y el nombre **AndesBloom**.
- [ ] Se ve la URL del ALB (`...elb.amazonaws.com`) en la barra del navegador y
      se explica la limitación de CloudFront en Vocareum.
- [ ] Se ve el pipeline y el tag de imagen real.
- [ ] Se ve el HPA con más de 2 réplicas.
- [ ] Se ve la alarma y el correo de SNS.
- [ ] Se ve `Destroy complete!` y la consola vacía.
- [ ] Audio claro y voz propia.
- [ ] Subir a YouTube como **no listado** o a Drive con permiso de lectura y
      pegar el enlace en `README.md`.
