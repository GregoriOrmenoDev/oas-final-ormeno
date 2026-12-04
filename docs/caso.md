# AndesBloom · Caso de negocio

## El problema

AndesBloom es una floristería de Lima que vende ramos, arreglos y plantas por
encargo. Su operación actual depende de WhatsApp y de una hoja de cálculo: los
clientes preguntan por catálogo, disponibilidad y precio uno por uno; la dueña
anota los pedidos a mano y coordina el pago por transferencia. En campañas como
Día de la Madre o San Valentín, el volumen se multiplica, los mensajes se
pierden y se venden flores que ya no hay en stock.

**Usuarios:**

- **Clientes finales (B2C):** personas de 20 a 55 años en Lima que compran flores
  para regalo. Necesitan ver un catálogo actualizado, conocer el precio y
  armar un pedido en pocos minutos desde el celular, sin conversar con nadie.
- **Operadora de la floristería:** revisa stock, actualiza cantidades y
  consulta los pedidos del día para prepararlos.
- **Dueña / administradora:** necesita saber cuánto se vendió, qué pedidos
  quedaron sin pago y si el servicio está disponible en temporada alta.

**Qué necesita el sistema:** una vitrina web pública y rápida, un registro
confiable de pedidos, un pago simulado que confirme el total y una operación
que resista picos de tráfico sin intervención manual. La información debe
quedar privada: credenciales fuera del código y la base de datos sin acceso
desde Internet.

## Alcance del caso

AndesBloom se implementa con **tres microservicios** independientes y un
**frontend estático**, todos desplegados en **Amazon EKS** y publicados por un
único dominio de **CloudFront**:

| Microservicio | Responsabilidad | Endpoints principales | Datos que posee |
|---|---|---|---|
| `catalog-service` | Catálogo y stock de productos | `GET /api/products`, `GET /api/products/:id`, `POST /api/products`, `PUT /api/products/:id/stock`, `GET /api/version`, `GET /health` | Esquema `catalog`: tabla `products` |
| `order-service` | Registro y consulta de pedidos | `GET /api/orders`, `GET /api/orders/:id`, `POST /api/orders`, `GET /health` | Esquemas `orders`: tablas `orders`, `order_items` |
| `payment-service` | Pago simulado y consulta de pagos | `GET /api/payments`, `GET /api/payments/:id`, `POST /api/payments`, `GET /health` | Esquema `payments`: tabla `payments` |

`order-service` llama a `catalog-service` y a `payment-service` por sus
**Services de Kubernetes** (`http://catalog-service:80` y
`http://payment-service:80`). Ningún servicio lee las tablas de otro: cada uno
es dueño de su esquema dentro de la misma instancia RDS.

## Casos de uso (5, todos demostrables)

1. **Explorar el catálogo.** El cliente abre la URL de CloudFront, ve los
   productos con precio y stock. Flujo: CloudFront → ALB → `catalog-service` →
   RDS. *Microservicios: 1.*
2. **Crear un pedido.** El cliente elige productos y confirma. `order-service`
   valida cada producto contra `catalog-service`, descuenta stock y solicita
   el cobro a `payment-service`; el pedido queda en estado `paid`. Flujo:
   CloudFront → ALB → `order-service` → `catalog-service` + `payment-service` →
   RDS. *Microservicios: 3 (cumple el mínimo de atravesar 2).*
3. **Consultar un pedido.** El cliente busca su pedido por ID y ve el detalle
   de ítems, total, estado y pago asociado. *Microservicios: 1.*
4. **Actualizar stock.** La operadora registra nuevas unidades de un producto;
   el catálogo refleja el cambio y los pedidos posteriores lo respetan.
   *Microservicios: 1.*
5. **Verificar la versión desplegada.** El cliente (o el docente) abre la
   insignia de versión del frontend, que consulta `GET /api/version`; permite
   demostrar que un cambio del pipeline llegó a producción. *Microservicios: 1.*

## Fuera de alcance

Pago real con pasarela, facturación electrónica, autenticación de clientes y
envío de correos. El enunciado permite simular pagos y servicios externos; el
foco es la arquitectura y su despliegue.
