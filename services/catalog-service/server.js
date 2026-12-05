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

prom.collectDefaultMetrics({ prefix: "catalog_" });
const requests = new prom.Counter({
  name: "catalog_http_requests_total",
  help: "Solicitudes HTTP del catalogo",
  labelNames: ["method", "route", "status"],
});
app.use((req, res, next) => {
  res.on("finish", () =>
    requests.inc({ method: req.method, route: req.path, status: res.statusCode })
  );
  next();
});

async function initDb() {
  // Lock de asesor para que 2 replicas no creen/dupliquen el seed a la vez.
  const client = await pool.connect();
  try {
    await client.query("SELECT pg_advisory_lock(42001)");
    await client.query("CREATE SCHEMA IF NOT EXISTS catalog");
    await client.query(`
      CREATE TABLE IF NOT EXISTS catalog.products (
        id SERIAL PRIMARY KEY,
        name TEXT NOT NULL,
        description TEXT,
        price NUMERIC(10,2) NOT NULL CHECK (price >= 0),
        stock INTEGER NOT NULL DEFAULT 0 CHECK (stock >= 0),
        created_at TIMESTAMPTZ NOT NULL DEFAULT now()
      )
    `);
    const { rows } = await client.query("SELECT COUNT(*)::int AS n FROM catalog.products");
    if (rows[0].n === 0) {
      await client.query(`
        INSERT INTO catalog.products (name, description, price, stock) VALUES
        ('Ramo de rosas rojas', '12 rosas rojas con follaje', 89.90, 25),
        ('Arreglo primaveral', 'Girasoles y margaritas', 119.90, 15),
        ('Orquídea en maceta', 'Phalaenopsis blanca', 149.90, 10),
        ('Caja de tulipanes', 'Tulipanes surtidos', 99.90, 20)
      `);
    }
  } finally {
    try { await client.query("SELECT pg_advisory_unlock(42001)"); } catch (_) {}
    client.release();
  }
}

app.get("/health", async (_req, res) => {
  try {
    await pool.query("SELECT 1");
    res.json({ status: "ok", service: "catalog-service" });
  } catch (err) {
    res.status(503).json({ status: "error", service: "catalog-service", error: err.message });
  }
});

app.get("/metrics", async (_req, res) => {
  res.set("Content-Type", prom.register.contentType);
  res.end(await prom.register.metrics());
});

app.get("/api/version", (_req, res) => {
  res.json({
    service: "catalog-service",
    version: process.env.APP_VERSION || "v1.0.0",
    pod: process.env.HOSTNAME || "local",
  });
});

app.get("/api/products", async (_req, res, next) => {
  try {
    const { rows } = await pool.query(
      "SELECT id, name, description, price::float8 AS price, stock, created_at FROM catalog.products ORDER BY id"
    );
    res.json({ value: rows, Count: rows.length });
  } catch (err) {
    next(err);
  }
});

app.get("/api/products/:id", async (req, res, next) => {
  try {
    const { rows } = await pool.query(
      "SELECT id, name, description, price::float8 AS price, stock, created_at FROM catalog.products WHERE id = $1",
      [req.params.id]
    );
    if (rows.length === 0) return res.status(404).json({ error: "Producto no encontrado" });
    res.json(rows[0]);
  } catch (err) {
    next(err);
  }
});

app.post("/api/products", async (req, res, next) => {
  try {
    const { name, description = "", price, stock = 0 } = req.body;
    if (!name || price === undefined) {
      return res.status(400).json({ error: "name y price son obligatorios" });
    }
    const { rows } = await pool.query(
      `INSERT INTO catalog.products (name, description, price, stock)
       VALUES ($1,$2,$3,$4)
       RETURNING id, name, description, price::float8 AS price, stock, created_at`,
      [name, description, price, stock]
    );
    res.status(201).json(rows[0]);
  } catch (err) {
    next(err);
  }
});

app.put("/api/products/:id/stock", async (req, res, next) => {
  try {
    const { stock } = req.body;
    if (stock === undefined || stock < 0) {
      return res.status(400).json({ error: "stock invalido" });
    }
    const { rows } = await pool.query(
      `UPDATE catalog.products SET stock = $1 WHERE id = $2
       RETURNING id, name, description, price::float8 AS price, stock, created_at`,
      [stock, req.params.id]
    );
    if (rows.length === 0) return res.status(404).json({ error: "Producto no encontrado" });
    res.json(rows[0]);
  } catch (err) {
    next(err);
  }
});

app.use((err, _req, res, _next) => {
  console.error(err);
  res.status(500).json({ error: "Error interno del catalogo" });
});

initDb()
  .then(() => {
    app.listen(PORT, () => console.log(`catalog-service escuchando en ${PORT}`));
  })
  .catch((err) => {
    console.error("No se pudo inicializar la base de datos:", err);
    process.exit(1);
  });
