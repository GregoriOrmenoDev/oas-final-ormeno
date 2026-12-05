# Guion de grabación — AndesBloom (S13 AP10)

> **No empieces desde cero.** La infraestructura ya está desplegada y funcionando.
> Volver a hacer `terraform apply` tardaría 20–30 minutos y podría fallar en vivo.
> El video muestra el sistema **ya desplegado**, el pipeline, el escalado, la
> alarma y termina con `terraform destroy`. Las 6 fases ya están en el informe.

Duración objetivo: **7–8 minutos** (mínimo 6). Graba en horizontal, con tu voz.

---

## Antes de darle grabar (5 minutos)

Abre estas pestañas y déjalas cargadas:

1. `docs/arquitectura.png` a pantalla completa.
2. Navegador: `http://andesbloom-alb-1159928490.us-east-1.elb.amazonaws.com`
3. Consola AWS → **EKS** → clúster `andesbloom-eks`.
4. Consola AWS → **RDS** → `andesbloom-db`.
5. Consola AWS → **VPC** → subredes de `andesbloom-eks`.
6. Consola AWS → **ECR** → repositorios `andesbloom/*`.
7. Consola AWS → **Secrets Manager** → `ap10/andesbloom/db` (no abras el valor).
8. Consola AWS → **CloudWatch** → Alarmas → `ap10-andesbloom-*`.
9. Consola AWS → **SNS** → `ap10-andesbloom-alerts` (suscripción confirmada).
10. GitHub → repo → **Actions** → ejecución en verde.
11. Tu correo con el mensaje de SNS de la alarma (búscalo antes de grabar).
12. Dos terminales en `C:\Users\Mitchel\Downloads\Nueva carpeta\oas-final-ormeno`.

En **ambas** terminales ejecuta primero (no lo grabes, para no mostrar nada raro):

```powershell
cd "C:\Users\Mitchel\Downloads\Nueva carpeta\oas-final-ormeno"
& 'C:\Users\Mitchel\AppData\Local\Temp\opencode\aws-env.ps1'
& 'C:\Users\Mitchel\AppData\Local\Temp\opencode\tf-path.ps1'
```

Prueba rápida antes de grabar (debe responder `200` y 4 productos):

```powershell
$b='http://andesbloom-alb-1159928490.us-east-1.elb.amazonaws.com'
(Invoke-WebRequest -UseBasicParsing "$b/").StatusCode
(Invoke-RestMethod "$b/api/products").value.Count
kubectl -n andesbloom get pods
```

---

## 0:00–0:30 — Presentación

**Muestra:** tu cara o el diagrama. Empieza con el diagrama.

**Di algo así:**
> “Buenos días, soy Gregori Mitchel Ormeño Sánchez y este es mi caso **AndesBloom**
> para la práctica S13 AP10. AndesBloom es una floristería online para Lima que
> resuelve la venta por WhatsApp y el stock en cuadernos: hoy los pedidos se
> pierden y no hay trazabilidad. La solución es una tienda web con catálogo,
> pedidos y pagos simulados sobre microservicios en AWS.”

**Qué debe salir:** el diagrama con el título AndesBloom.

---

## 0:30–2:00 — Diagrama + componentes reales

**Muestra el diagrama y ve señalando con el cursor, en este orden. Muestra la
consola real al lado cuando lo menciones.**

**Di algo así:**
> “El usuario entra por el ALB. Diseñé el frontend en S3 + CloudFront con OAC,
> pero la cuenta de Vocareum bloquea la creación de CloudFront; por eso la demo
> usa el mismo frontend como contenedor nginx en EKS, servido por el ALB. El
> código de CloudFront queda listo en `infra/frontend.tf` y se activa con
> `enable_cloudfront = true`.”

Luego, en orden:

1. **VPC** → “VPC con dos zonas de disponibilidad, subredes públicas y privadas,
   y un solo NAT Gateway para controlar costos.”
2. **EKS** → “Clúster `andesbloom-eks`, versión 1.33, con dos nodos `t3.small`.”
3. **Terminal** (pestaña 1):
   ```powershell
   kubectl -n andesbloom get deploy,pods,svc,hpa,ingress,pdb
   ```
   **Debe salir:** 4 deployments (`catalog-service`, `order-service`,
   `payment-service`, `frontend`), 5 pods Running, 4 services ClusterIP, 2 HPA,
   1 ingress con la dirección `andesbloom-alb-...` y 3 PDB.
   > “Cada microservicio tiene su propio Deployment y Service. El Ingress del ALB
   > enruta `/api/products`, `/api/orders`, `/api/payments` y `/` al frontend.”
4. **RDS** → “PostgreSQL 16, `db.t4g.micro`, 20 GB gp3, Single-AZ, **no pública**;
   solo acepta conexiones desde el security group del clúster.”
5. **ECR** → “Cuatro repositorios con la imagen `v1.0.0`: catálogo, pedidos, pagos
   y frontend.”
6. **Secrets Manager** → “La contraseña de RDS vive aquí; el clúster la recibe con
   External Secrets. No hay credenciales en el código ni en Git.”
7. **CloudWatch + SNS** → “Cuatro alarmas y un tema SNS con mi correo confirmado.”

---

## 2:00–3:00 — Pipeline CI/CD

**Muestra:** GitHub → Actions → la ejecución en verde (`build-and-deploy`).

**Di algo así:**
> “El pipeline está en `.github/workflows/deploy.yml`. Usa `id-token: write` para
> OIDC, sin llaves estáticas: asume un rol, construye las imágenes, las sube a ECR
> y actualiza los Deployments. En Vocareum no puedo crear el rol OIDC, entonces
> el job de preflight detecta que falta `AWS_ROLE_ARN`, termina en verde y omite
> los jobs de AWS para no fallar. El mismo build y despliegue lo ejecuté con los
> scripts `build-push.ps1` y `deploy.ps1`, que hacen exactamente los mismos pasos.”

**Muestra también:**
```powershell
kubectl -n andesbloom get deploy -o wide
```
> “Las imágenes que corren en EKS son las mismas `v1.0.0` que están en ECR.”

**Qué debe salir:** ejecución `success`, jobs `Preflight` en verde y los de AWS
como `skipped`; en la terminal, los deployments con sus imágenes de ECR.

> No digas que el pipeline desplegó si los jobs están skipped. La honestidad suma:
> explica la limitación y muestra el equivalente ejecutado.

---

## 3:00–4:15 — Casos de uso en vivo (lo más importante)

**Muestra:** la URL del ALB en el navegador.

**Di algo así:**
> “Este es el frontend real. El catálogo lo sirve `catalog-service` desde RDS.”

Haz esto **despacio**, narrndo:

1. **Catálogo:** muestra los 4 productos con precio y stock.
   > “Cada producto viene de `GET /api/products`.”
2. **Pedido:** pulsa *Agregar* en 2 productos, escribe tu nombre y correo, pulsa
   *Confirmar pedido*.
   > “El pedido entra por `/api/orders`. `order-service` consulta el stock a
   > `catalog-service` y cobra en `payment-service`; por eso este caso atraviesa
   > los tres microservicios.”
   **Debe salir:** pedido confirmado, estado **pagado**, total y un ID.
3. **Consulta:** ve a *Pedidos*, busca el ID y muestra ítems, total y pago.
4. **Stock:** vuelve al catálogo y muestra que bajó el stock.
5. **Versión:** señala la insignia `catalog · v1.0.0`.
   > “La versión viene de `/api/version` y demuestra qué imagen está desplegada.”

**Opcional (si quieres mostrar API directo):**
```powershell
$b='http://andesbloom-alb-1159928490.us-east-1.elb.amazonaws.com'
Invoke-RestMethod "$b/api/version" | ConvertTo-Json
```

---

## 4:15–5:15 — HPA y disponibilidad

**Terminal 1:** lanza la carga (solo lecturas para no vaciar el stock):
```powershell
node load-test/load.js http://andesbloom-alb-1159928490.us-east-1.elb.amazonaws.com 120 80 read
```

**Terminal 2:** observa el escalado:
```powershell
kubectl -n andesbloom get hpa -w
```

**Di algo así:**
> “El HPA de `catalog-service` tiene mínimo 2 y máximo 5 réplicas, con objetivo de
> 60 % de CPU; el de pedidos va de 1 a 3. Al meter carga, el CPU sube y Kubernetes
> crea réplicas nuevas. También hay PDB con `minAvailable: 1`, así que un
> `kubectl drain` no deja el servicio sin pods.”

**Qué debe salir:** `TARGETS` subiendo por encima de `60%` y `REPLICAS` pasando de
2 a 3, 4 o 5. Puede tardar 30–60 segundos: sigue hablando mientras esperas.
Cuando termine la carga, `Ctrl+C` en el watch.

> Si no sube: revisa que la carga esté corriendo y espera un minuto más. El HPA
> reacciona cada 15–30 s.

---

## 5:15–6:00 — Alarma provocada y correo SNS

**Muestra:** CloudWatch → Alarmas → `ap10-andesbloom-rds-cpu-alta`.

**Terminal:**
```powershell
aws cloudwatch set-alarm-state --alarm-name ap10-andesbloom-rds-cpu-alta --state-value ALARM --state-reason "Prueba controlada AP10"
```

**Di algo así:**
> “Para no esperar una subida real de CPU, fuerzo el estado de la alarma. CloudWatch
> publica en el tema SNS y SNS manda el correo a mi suscripción confirmada. Esto
> demuestra el camino de monitoreo completo.”

**Qué debe salir:** la alarma en estado **ALARM** y, en tu correo, el mensaje de
AWS SNS (asunto con el nombre de la alarma). **Muestra el correo.**

Luego devuélvela a OK:
```powershell
aws cloudwatch set-alarm-state --alarm-name ap10-andesbloom-rds-cpu-alta --state-value OK --state-reason "Fin de la prueba"
```

> Si el correo no aparece en 1 minuto, muestra la bandeja y di que SNS ya tiene la
> suscripción confirmada; el correo anterior de la misma alarma sirve como evidencia.

---

## 6:00–6:35 — Costos y decisiones

**Muestra:** `docs/costos.md` y `docs/arquitectura.png`.

**Di algo así:**
> “Para controlar costos usé dos nodos `t3.small`, RDS `db.t4g.micro` de 20 GB,
> Single-AZ y un solo NAT Gateway; todo etiquetado con `Proyecto=AP10` y mi nombre.
> La decisión principal fue separar por capacidad de negocio: catálogo, pedidos y
> pagos. Comparto una sola RDS con tres esquemas, uno por servicio, para reducir
> costo sin que un servicio lea las tablas de otro. Y expongo todo por un único
> ALB con rutas, para evitar CORS y tener un solo punto de entrada.”

---

## 6:35–7:30 — Destrucción y consola vacía

**Importante:** el destroy tarda 10–15 minutos. **No lo grabes completo en tiempo
real.** Graba el inicio, deja correr, y graba el final. Luego únelo en el editor
(o acelera el clip).

**Terminal:**
```powershell
.\scripts\teardown.ps1 -Yes
```

**Di algo así:**
> “Al terminar, elimino el Ingress para que AWS borre el ALB, luego el namespace y
> finalmente `terraform destroy` elimina VPC, EKS, RDS, NAT y ECR. Así no queda
> infraestructura encendida generando cobros.”

**Qué debe salir al final:** `Destroy complete! Resources: N destroyed.` y la
verificación del script con listas vacías.

Luego muestra la consola o consulta:
```powershell
aws eks list-clusters
aws rds describe-db-instances --query "DBInstances[].DBInstanceIdentifier"
aws elbv2 describe-load-balancers --query "LoadBalancers[].LoadBalancerName"
aws ec2 describe-nat-gateways --filter "Name=state,Values=available" --query "NatGateways[].NatGatewayId"
```

**Debe salir:** vacío (sin clúster, sin RDS, sin ALB, sin NAT). Cierra:
> “Con esto queda demostrado el ciclo completo: infraestructura como código,
> despliegue automatizado, escalado, monitoreo y limpieza total. Gracias.”

---

## Checklist final del video

- [ ] Duración entre 6:00 y 8:00.
- [ ] Se ve tu nombre y “AndesBloom”.
- [ ] Se ve la URL del ALB en la barra del navegador.
- [ ] Se ve el catálogo, un pedido pagado y la consulta del pedido.
- [ ] Se ve el pipeline en verde y explicas la limitación de Vocareum.
- [ ] Se ve el HPA con más de 2 réplicas.
- [ ] Se ve la alarma en ALARM y el correo de SNS.
- [ ] Se ve `Destroy complete!` y la consola sin recursos.
- [ ] Tu voz, audio claro, sin música que tape.
- [ ] Subido a YouTube **no listado** o Drive con permiso de lectura.

## Si algo falla durante la grabación

- **No hay internet o el ALB no responde:** espera 30 s y recarga. Si sigue, no
  sigas grabando: avísame.
- **El HPA no sube:** verifica que la carga esté corriendo; espera 1 minuto.
- **El correo de SNS no llega:** muestra el correo anterior o la suscripción
  confirmada en SNS; no esperes en silencio.
- **El pedido falla por stock:** el stock del producto 1 puede estar en 0; usa otro
  producto o pide que lo repongamos antes de grabar.
