const express = require("express");
const { Pool } = require("pg");
const prom = require("prom-client");

const app = express();
app.use(express.json());

const PORT = Number(process.env.PORT || 3000);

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

prom.collectDefaultMetrics({ prefix: "payment_" });
const requests = new prom.Counter({
  name: "payment_http_requests_total",
  help: "Solicitudes HTTP de pagos",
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
    await client.query("SELECT pg_advisory_lock(42003)");
    await client.query("CREATE SCHEMA IF NOT EXISTS payments");
    await client.query(`
      CREATE TABLE IF NOT EXISTS payments.payments (
        id SERIAL PRIMARY KEY,
        order_id INTEGER NOT NULL,
        amount NUMERIC(10,2) NOT NULL CHECK (amount >= 0),
        method TEXT NOT NULL DEFAULT 'simulated',
        status TEXT NOT NULL DEFAULT 'approved',
        created_at TIMESTAMPTZ NOT NULL DEFAULT now()
      )
    `);
  } finally {
    try { await client.query("SELECT pg_advisory_unlock(42003)"); } catch (_) {}
    client.release();
  }
}

app.get("/health", async (_req, res) => {
  try {
    await pool.query("SELECT 1");
    res.json({ status: "ok", service: "payment-service" });
  } catch (err) {
    res.status(503).json({ status: "error", service: "payment-service", error: err.message });
  }
});

app.get("/metrics", async (_req, res) => {
  res.set("Content-Type", prom.register.contentType);
  res.end(await prom.register.metrics());
});

app.get("/api/payments", async (_req, res, next) => {
  try {
    const { rows } = await pool.query(
      `SELECT id, order_id, amount::float8 AS amount, method, status, created_at
       FROM payments.payments ORDER BY id DESC`
    );
    res.json({ value: rows, Count: rows.length });
  } catch (err) {
    next(err);
  }
});

app.get("/api/payments/:id", async (req, res, next) => {
  try {
    const { rows } = await pool.query(
      `SELECT id, order_id, amount::float8 AS amount, method, status, created_at
       FROM payments.payments WHERE id = $1`,
      [req.params.id]
    );
    if (rows.length === 0) return res.status(404).json({ error: "Pago no encontrado" });
    res.json(rows[0]);
  } catch (err) {
    next(err);
  }
});

app.post("/api/payments", async (req, res, next) => {
  try {
    const { order_id, amount, method = "simulated" } = req.body;
    if (!order_id || amount === undefined) {
      return res.status(400).json({ error: "order_id y amount son obligatorios" });
    }
    // Pago simulado: se aprueba si el monto es positivo.
    const status = Number(amount) > 0 ? "approved" : "rejected";
    const { rows } = await pool.query(
      `INSERT INTO payments.payments (order_id, amount, method, status)
       VALUES ($1,$2,$3,$4)
       RETURNING id, order_id, amount::float8 AS amount, method, status, created_at`,
      [order_id, amount, method, status]
    );
    res.status(201).json(rows[0]);
  } catch (err) {
    next(err);
  }
});

app.use((err, _req, res, _next) => {
  console.error(err);
  res.status(500).json({ error: "Error interno de pagos" });
});

initDb()
  .then(() => {
    app.listen(PORT, () => console.log(`payment-service escuchando en ${PORT}`));
  })
  .catch((err) => {
    console.error("No se pudo inicializar la base de datos:", err);
    process.exit(1);
  });
