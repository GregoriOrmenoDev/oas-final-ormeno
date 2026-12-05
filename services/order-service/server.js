const express = require("express");
const { Pool } = require("pg");
const prom = require("prom-client");

const app = express();
app.use(express.json());

const PORT = Number(process.env.PORT || 3000);
const CATALOG_URL = process.env.CATALOG_URL || "http://catalog-service:80";
const PAYMENT_URL = process.env.PAYMENT_URL || "http://payment-service:80";

const pool = new Pool({
  host: process.env.DB_HOST || "localhost",
  port: Number(process.env.DB_PORT || 5432),
  database: process.env.DB_NAME || "andesbloom",
  user: process.env.DB_USER || "andes",
  password: process.env.DB_PASSWORD || "andes_local",
  ssl: process.env.DB_SSL === "true" ? { rejectUnauthorized: false } : false,
  max: 10,
  idleTimeoutMillis: 30000,
});

prom.collectDefaultMetrics({ prefix: "order_" });
const requests = new prom.Counter({
  name: "order_http_requests_total",
  help: "Solicitudes HTTP de pedidos",
  labelNames: ["method", "route", "status"],
});
app.use((req, res, next) => {
  res.on("finish", () =>
    requests.inc({ method: req.method, route: req.path, status: res.statusCode })
  );
  next();
});

async function initDb() {
  const client = await pool.connect();
  try {
    await client.query("SELECT pg_advisory_lock(42002)");
    await client.query("CREATE SCHEMA IF NOT EXISTS orders");
    await client.query(`
      CREATE TABLE IF NOT EXISTS orders.orders (
        id SERIAL PRIMARY KEY,
        customer_name TEXT NOT NULL,
        customer_email TEXT,
        total NUMERIC(10,2) NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'pending',
        created_at TIMESTAMPTZ NOT NULL DEFAULT now()
      )
    `);
    await client.query(`
      CREATE TABLE IF NOT EXISTS orders.order_items (
        id SERIAL PRIMARY KEY,
        order_id INTEGER NOT NULL REFERENCES orders.orders(id) ON DELETE CASCADE,
        product_id INTEGER NOT NULL,
        product_name TEXT NOT NULL,
        unit_price NUMERIC(10,2) NOT NULL,
        quantity INTEGER NOT NULL CHECK (quantity > 0)
      )
    `);
  } finally {
    try { await client.query("SELECT pg_advisory_unlock(42002)"); } catch (_) {}
    client.release();
  }
}

async function getProduct(id) {
  const resp = await fetch(`${CATALOG_URL}/api/products/${id}`);
  if (!resp.ok) return null;
  return resp.json();
}

async function decreaseStock(id, quantity, currentStock) {
  await fetch(`${CATALOG_URL}/api/products/${id}/stock`, {
    method: "PUT",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ stock: currentStock - quantity }),
  });
}

async function charge(orderId, amount) {
  const resp = await fetch(`${PAYMENT_URL}/api/payments`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ order_id: orderId, amount, method: "simulated" }),
  });
  if (!resp.ok) return { status: "failed" };
  return resp.json();
}

app.get("/health", async (_req, res) => {
  try {
    await pool.query("SELECT 1");
    res.json({ status: "ok", service: "order-service" });
  } catch (err) {
    res.status(503).json({ status: "error", service: "order-service", error: err.message });
  }
});

app.get("/metrics", async (_req, res) => {
  res.set("Content-Type", prom.register.contentType);
  res.end(await prom.register.metrics());
});

app.get("/api/orders", async (_req, res, next) => {
  try {
    const { rows } = await pool.query(
      `SELECT id, customer_name, customer_email, total::float8 AS total, status, created_at
       FROM orders.orders ORDER BY id DESC`
    );
    res.json({ value: rows, Count: rows.length });
  } catch (err) {
    next(err);
  }
});

app.get("/api/orders/:id", async (req, res, next) => {
  try {
    const order = await pool.query(
      `SELECT id, customer_name, customer_email, total::float8 AS total, status, created_at
       FROM orders.orders WHERE id = $1`,
      [req.params.id]
    );
    if (order.rows.length === 0) return res.status(404).json({ error: "Pedido no encontrado" });
    const items = await pool.query(
      `SELECT product_id, product_name, unit_price::float8 AS unit_price, quantity
       FROM orders.order_items WHERE order_id = $1`,
      [req.params.id]
    );
    res.json({ ...order.rows[0], items: items.rows });
  } catch (err) {
    next(err);
  }
});

app.post("/api/orders", async (req, res, next) => {
  let client;
  try {
    const { customer_name, customer_email = "", items } = req.body;
    if (!customer_name || !Array.isArray(items) || items.length === 0) {
      return res.status(400).json({ error: "customer_name e items son obligatorios" });
    }

    const resolved = [];
    for (const item of items) {
      const product = await getProduct(item.product_id);
      if (!product) {
        return res.status(400).json({ error: `Producto ${item.product_id} no existe` });
      }
      const quantity = Number(item.quantity || 1);
      if (!Number.isInteger(quantity) || quantity < 1) {
        return res.status(400).json({ error: "quantity debe ser un entero mayor a 0" });
      }
      if (product.stock < quantity) {
        return res.status(409).json({ error: `Stock insuficiente para ${product.name}` });
      }
      resolved.push({ product, quantity });
    }

    const total = resolved.reduce((acc, r) => acc + Number(r.product.price) * r.quantity, 0);

    client = await pool.connect();
    await client.query("BEGIN");
    const orderRes = await client.query(
      `INSERT INTO orders.orders (customer_name, customer_email, total, status)
       VALUES ($1,$2,$3,'pending') RETURNING id, created_at`,
      [customer_name, customer_email, total]
    );
    const orderId = orderRes.rows[0].id;

    for (const r of resolved) {
      await client.query(
        `INSERT INTO orders.order_items (order_id, product_id, product_name, unit_price, quantity)
         VALUES ($1,$2,$3,$4,$5)`,
        [orderId, r.product.id, r.product.name, r.product.price, r.quantity]
      );
    }
    await client.query("COMMIT");

    // Comunicacion sincrona con catalog-service y payment-service via Service de Kubernetes.
    let payment = { status: "failed" };
    try {
      for (const r of resolved) {
        await decreaseStock(r.product.id, r.quantity, r.product.stock);
      }
      payment = await charge(orderId, total);
    } catch (callErr) {
      console.error("Fallo la comunicacion con otro microservicio:", callErr.message);
    }

    const status = payment.status === "approved" ? "paid" : "payment_failed";
    await client.query("UPDATE orders.orders SET status = $1 WHERE id = $2", [status, orderId]);

    const created = await client.query(
      `SELECT id, customer_name, customer_email, total::float8 AS total, status, created_at
       FROM orders.orders WHERE id = $1`,
      [orderId]
    );
    res.status(201).json({ ...created.rows[0], items: resolved.map((r) => ({
      product_id: r.product.id,
      product_name: r.product.name,
      unit_price: r.product.price,
      quantity: r.quantity,
    })), payment });
  } catch (err) {
    if (client) {
      try { await client.query("ROLLBACK"); } catch (_) {}
    }
    next(err);
  } finally {
    if (client) client.release();
  }
});

app.use((err, _req, res, _next) => {
  console.error(err);
  res.status(500).json({ error: "Error interno de pedidos" });
});

initDb()
  .then(() => {
    app.listen(PORT, () => console.log(`order-service escuchando en ${PORT}`));
  })
  .catch((err) => {
    console.error("No se pudo inicializar la base de datos:", err);
    process.exit(1);
  });
