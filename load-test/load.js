// Prueba de carga sin dependencias: Node 18+ (fetch nativo).
// Uso: node load-test/load.js http://<alb-o-cloudfront> 180 20 [mixed|read]
//   duracionSegundos=180, concurrencia=20
//   modo "read" = solo GET /api/products (no consume stock); "mixed" (default)
//   agrega 30% de POST /api/orders para ejercitar catalog -> order -> payment.
const base = (process.argv[2] || "http://localhost:8080").replace(/\/$/, "");
const duration = Number(process.argv[3] || 180);
const concurrency = Number(process.argv[4] || 20);
const mode = (process.argv[5] || "mixed").toLowerCase();
const endAt = Date.now() + duration * 1000;

let ok = 0;
let failed = 0;
let requests = 0;
const latencies = [];

async function timed(url, options) {
  const start = performance.now();
  try {
    const res = await fetch(url, options);
    const ms = performance.now() - start;
    latencies.push(ms);
    requests++;
    if (res.ok) ok++; else failed++;
    await res.arrayBuffer();
  } catch {
    failed++;
    requests++;
  }
}

async function catalogWorker() {
  while (Date.now() < endAt) {
    await timed(`${base}/api/products`);
  }
}

async function orderWorker() {
  while (Date.now() < endAt) {
    await timed(`${base}/api/orders`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        customer_name: "Carga AP10",
        customer_email: "carga@example.com",
        items: [{ product_id: 1, quantity: 1 }],
      }),
    });
  }
}

function percentile(p) {
  if (latencies.length === 0) return 0;
  const sorted = [...latencies].sort((a, b) => a - b);
  return sorted[Math.min(sorted.length - 1, Math.floor((p / 100) * sorted.length))];
}

const started = Date.now();
console.log(`Carga ${base} durante ${duration}s con ${concurrency} workers (modo ${mode})`);

const workers = [];
for (let i = 0; i < concurrency; i++) {
  // 70% lecturas, 30% pedidos (los pedidos recorren 2 microservicios).
  workers.push(mode === "read" || i % 10 < 7 ? catalogWorker() : orderWorker());
}

const timer = setInterval(() => {
  const elapsed = Math.round((Date.now() - started) / 1000);
  console.log(`t=${elapsed}s req=${requests} ok=${ok} fail=${failed} p95=${percentile(95).toFixed(0)}ms`);
}, 15000);

Promise.all(workers).then(() => {
  clearInterval(timer);
  console.log("---- Resultado ----");
  console.log(`Duracion   : ${Math.round((Date.now() - started) / 1000)}s`);
  console.log(`Requests   : ${requests}`);
  console.log(`OK / Fallos: ${ok} / ${failed}`);
  console.log(`p50 / p95  : ${percentile(50).toFixed(0)}ms / ${percentile(95).toFixed(0)}ms`);
  process.exit(failed > requests * 0.1 ? 1 : 0);
});
