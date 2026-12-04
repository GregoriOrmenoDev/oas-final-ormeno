# ADR-002 · Base de datos y reparto de datos

**Estado:** aceptado · **Fecha:** 2026-12-04

## Contexto

Los tres microservicios necesitan persistencia. El enunciado exige al menos una
base **Amazon RDS PostgreSQL o MySQL privada**, que cada microservicio sea dueño
de sus tablas y que ninguno lea directamente los datos de otro. También fija
límites de costo: `db.t4g.micro`, 20 GB gp3 y Single-AZ. La sesión de AWS es
efímera y debe poder destruirse por completo.

## Opciones evaluadas

1. **Una instancia RDS por microservicio (3 instancias).** Aislamiento máximo,
   pero triplica el costo fijo y la complejidad de backups/credenciales.
2. **Una instancia RDS compartida con un esquema por servicio.** Un solo
   recurso facturado, con fronteras lógicas claras (`catalog`, `orders`,
   `payments`) y una sola credencial administrada por Secrets Manager.
3. **Una instancia con una sola base y tablas compartidas.** El más barato,
   pero rompe la propiedad del dato: cualquier servicio podría leer tablas
   ajenas y se acopla el esquema.

## Decisión

Se elige la **opción 2**: una instancia **RDS PostgreSQL 16** privada
(`db.t4g.micro`, 20 GB gp3, Single-AZ) con **tres esquemas**:

- `catalog.products` — solo la usa `catalog-service`.
- `orders.orders` y `orders.order_items` — solo las usa `order-service`.
- `payments.payments` — solo la usa `payment-service`.

Cada servicio crea y migra su esquema al arrancar (con un lock de asesor de
PostgreSQL para que las réplicas no dupliquen el seed). El servicio de pedidos
**no consulta** las tablas de catálogo ni de pagos: para validar stock y cobrar
usa las APIs HTTP de los otros servicios. La instancia vive en subredes
privadas, sin acceso público, y su security group solo acepta el puerto 5432
desde el security group del clúster EKS.

## Consecuencias y costo

**Positivas:** una sola instancia y una sola rotación de credenciales; las
fronteras se reflejan en el esquema y en el código; el respaldo y el destroy son
simples. El costo de RDS es el mínimo permitido (~11.68 USD/mes + 2.30 USD de
almacenamiento).

**Negativas:** es un punto único de falla y un cuello de botella compartido; no
hay aislamiento físico entre servicios. Si un servicio necesita escalar la base
por separado, habrá que migrar a instancias dedicadas. La propiedad del dato se
garantiza por convención de código y esquemas, no por permisos de base de datos
separados; una mejora futura es crear un rol PostgreSQL por servicio con
privilegios solo sobre su esquema.

**Costo:** una instancia en lugar de tres ahorra ~23 USD/mes y evita tres
security groups y tres secretos. Es el equilibrio correcto para una práctica
académica con créditos limitados.
