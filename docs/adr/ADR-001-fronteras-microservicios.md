# ADR-001 · Fronteras de los microservicios

**Estado:** aceptado · **Fecha:** 2026-12-04

## Contexto

AndesBloom necesita pasar de una operación por WhatsApp a una vitrina web con
pedidos y pagos simulados. El enunciado exige al menos 3 microservicios con una
sola responsabilidad, API REST propia (2 endpoints + `/health`) y al menos una
llamada entre servicios por su Service de Kubernetes. El equipo es una sola
persona y la infraestructura es efímera: la solución debe ser simple de operar y
suficientemente desacoplada para demostrar el estilo arquitectónico.

## Opciones evaluadas

1. **Un monolito con tres módulos internos.** Menor costo operativo, pero no
   cumple el mínimo de microservicios ni demuestra comunicación por red.
2. **Dos servicios (catálogo y “todo lo demás”).** Cumple poco más que el
   mínimo y mezcla pedidos con pagos, dos ritmos de cambio distintos.
3. **Tres servicios por capacidad de negocio:** catálogo/stock, pedidos y pagos.
   Cada uno con su propia base y su propio ciclo de despliegue.

## Decisión

Se adoptan **tres microservicios alineados a capacidades del negocio**:

- `catalog-service`: dueño del catálogo y del stock. Es la fuente de verdad de
  productos y precios.
- `order-service`: dueño del ciclo de vida del pedido. Orquesta la validación
  de stock (llamando a catálogo) y el cobro (llamando a pagos).
- `payment-service`: dueño de los pagos simulados. No conoce pedidos ni
  catálogo; solo recibe `order_id`, monto y método.

La frontera se eligió por **responsabilidad y ritmo de cambio**, no por capas
técnicas. `order-service` es el único que conoce el flujo completo; los otros
dos pueden evolucionar o reiniciarse sin saber que existe un pedido.

## Consecuencias y costo

**Positivas:** despliegues y escalado independientes (HPA por servicio),
fallas aisladas, API clara y demostrable de punta a punta, y una llamada real
`order → catalog` + `order → payment` por los Services de Kubernetes.

**Negativas:** mayor complejidad operativa que un monolito (3 Deployments, 3
Services, 3 repositorios ECR), latencia de red entre servicios y consistencia
eventual: si el pago falla después de descontar stock, el pedido queda
`payment_failed` y requiere compensación manual o una saga (fuera de alcance).

**Costo:** 3 imágenes y 3 conjuntos de réplicas sobre los mismos 2 nodos
t3.small; no agrega infraestructura dedicada. El sobrecosto es principalmente
de operación y de líneas de código, no de AWS.
