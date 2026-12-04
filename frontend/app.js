const state = {
  products: [],
  cart: new Map(), // product_id -> quantity
};

const els = {
  products: document.getElementById("products"),
  cartItems: document.getElementById("cart-items"),
  cartCount: document.getElementById("cart-count"),
  cartTotal: document.getElementById("cart-total"),
  orders: document.getElementById("orders"),
  version: document.getElementById("version"),
  toast: document.getElementById("toast"),
  checkoutForm: document.getElementById("checkout-form"),
  checkoutMessage: document.getElementById("checkout-message"),
  customerName: document.getElementById("customer-name"),
  customerEmail: document.getElementById("customer-email"),
};

const money = new Intl.NumberFormat("es-PE", { style: "currency", currency: "PEN" });

function escapeHtml(value) {
  return String(value).replace(/[&<>"']/g, (ch) => ({
    "&": "&amp;",
    "<": "&lt;",
    ">": "&gt;",
    '"': "&quot;",
    "'": "&#39;",
  }[ch]));
}

function flowerFor(name) {
  const n = String(name).toLowerCase();
  if (n.includes("rosa")) return "🌹";
  if (n.includes("tulip")) return "🌷";
  if (n.includes("girasol")) return "🌻";
  if (n.includes("orquídea") || n.includes("orquidea")) return "🌺";
  if (n.includes("margarita")) return "🌼";
  if (n.includes("primaver")) return "💐";
  return "🌸";
}

let toastTimer = null;
function toast(message, kind = "") {
  els.toast.textContent = message;
  els.toast.className = `toast show ${kind}`.trim();
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => {
    els.toast.className = "toast";
  }, 3200);
}

async function api(path, options = {}) {
  const res = await fetch(path, { cache: "no-store", ...options });
  const text = await res.text();
  let data = null;
  try {
    data = text ? JSON.parse(text) : null;
  } catch {
    data = text;
  }
  if (!res.ok) {
    const message = (data && data.error) || `HTTP ${res.status}`;
    throw new Error(message);
  }
  return data;
}

async function loadVersion() {
  try {
    const data = await api("/api/version");
    els.version.textContent = `${data.service || "catalog"} · ${data.version || "v?"}`;
  } catch {
    els.version.textContent = "sin conexión";
  }
}

async function loadProducts() {
  els.products.innerHTML = '<p class="empty">Cargando catálogo…</p>';
  try {
    const data = await api("/api/products");
    state.products = Array.isArray(data?.value) ? data.value : [];
    if (state.products.length === 0) {
      els.products.innerHTML = '<p class="empty">El catálogo está vacío.</p>';
      return;
    }
    els.products.innerHTML = state.products.map((p) => {
      const stock = Number(p.stock);
      const stockClass = stock === 0 ? "out" : stock < 5 ? "low" : "";
      const stockLabel = stock === 0 ? "Agotado" : `${stock} disponibles`;
      return `
        <article class="product" data-id="${p.id}">
          <span class="product-emoji" aria-hidden="true">${flowerFor(p.name)}</span>
          <h3>${escapeHtml(p.name)}</h3>
          <p>${escapeHtml(p.description || "")}</p>
          <div class="product-meta">
            <span class="price">${money.format(Number(p.price))}</span>
            <span class="stock ${stockClass}">${stockLabel}</span>
          </div>
          <button class="btn small" type="button" data-add="${p.id}" ${stock === 0 ? "disabled" : ""}>
            Agregar
          </button>
        </article>
      `;
    }).join("");
  } catch (err) {
    els.products.innerHTML = `<p class="empty">No se pudo cargar el catálogo: ${escapeHtml(err.message)}</p>`;
  }
}

function productById(id) {
  return state.products.find((p) => Number(p.id) === Number(id));
}

function cartRows() {
  const rows = [];
  for (const [id, quantity] of state.cart.entries()) {
    const product = productById(id);
    if (product && quantity > 0) rows.push({ product, quantity });
  }
  return rows;
}

function renderCart() {
  const rows = cartRows();
  const total = rows.reduce((acc, r) => acc + Number(r.product.price) * r.quantity, 0);
  const count = rows.reduce((acc, r) => acc + r.quantity, 0);
  els.cartCount.textContent = String(count);
  els.cartTotal.textContent = money.format(total);

  if (rows.length === 0) {
    els.cartItems.innerHTML = '<li class="empty">Tu carrito está vacío.</li>';
    return;
  }

  els.cartItems.innerHTML = rows.map(({ product, quantity }) => `
    <li class="cart-item">
      <div class="cart-item-info">
        <span>${flowerFor(product.name)} ${escapeHtml(product.name)}</span>
        <small>${money.format(Number(product.price))} c/u</small>
      </div>
      <div class="qty">
        <button type="button" data-dec="${product.id}" aria-label="Quitar uno">−</button>
        <span>${quantity}</span>
        <button type="button" data-inc="${product.id}" aria-label="Agregar uno">+</button>
      </div>
    </li>
  `).join("");
}

function addToCart(id) {
  const product = productById(id);
  if (!product) return;
  const current = state.cart.get(Number(id)) || 0;
  if (current >= Number(product.stock)) {
    toast(`Solo quedan ${product.stock} unidades de ${product.name}.`, "error");
    return;
  }
  state.cart.set(Number(id), current + 1);
  renderCart();
}

function removeFromCart(id) {
  const current = state.cart.get(Number(id)) || 0;
  if (current <= 1) state.cart.delete(Number(id));
  else state.cart.set(Number(id), current - 1);
  renderCart();
}

function statusLabel(status) {
  const map = {
    paid: "Pagado",
    pending: "Pendiente",
    payment_failed: "Pago fallido",
  };
  return map[status] || status;
}

async function loadOrders() {
  els.orders.innerHTML = '<p class="empty">Cargando pedidos…</p>';
  try {
    const data = await api("/api/orders");
    const orders = Array.isArray(data?.value) ? data.value : [];
    if (orders.length === 0) {
      els.orders.innerHTML = '<p class="empty">Todavía no hay pedidos. ¡Crea el primero!</p>';
      return;
    }
    els.orders.innerHTML = orders.slice(0, 8).map((o) => `
      <article class="order">
        <div class="order-id">#${o.id}</div>
        <div class="order-main">
          <strong>${escapeHtml(o.customer_name)}</strong>
          <small>${new Date(o.created_at).toLocaleString("es-PE")} · ${escapeHtml(o.customer_email || "sin correo")}</small>
          <span class="status ${escapeHtml(o.status)}">${statusLabel(o.status)}</span>
        </div>
        <div class="order-total">
          <strong>${money.format(Number(o.total))}</strong>
          <small>${o.items ? `${o.items.length} ítems` : "pedido"}</small>
        </div>
      </article>
    `).join("");
  } catch (err) {
    els.orders.innerHTML = `<p class="empty">No se pudieron cargar los pedidos: ${escapeHtml(err.message)}</p>`;
  }
}

async function checkout(event) {
  event.preventDefault();
  const rows = cartRows();
  if (rows.length === 0) {
    toast("Agrega al menos un producto al carrito.", "error");
    return;
  }
  const customerName = els.customerName.value.trim();
  if (!customerName) {
    toast("Escribe tu nombre para confirmar el pedido.", "error");
    return;
  }

  const button = els.checkoutForm.querySelector("button[type=submit]");
  button.disabled = true;
  els.checkoutMessage.textContent = "Creando pedido y procesando pago simulado…";
  els.checkoutMessage.className = "message";

  try {
    const order = await api("/api/orders", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        customer_name: customerName,
        customer_email: els.customerEmail.value.trim(),
        items: rows.map((r) => ({ product_id: r.product.id, quantity: r.quantity })),
      }),
    });

    const payment = order.payment || null;
    const paymentText = payment
      ? ` · pago #${payment.id} ${payment.status}`
      : "";
    els.checkoutMessage.textContent = `Pedido #${order.id} creado por ${money.format(Number(order.total))}${paymentText}.`;
    els.checkoutMessage.className = order.status === "paid" ? "message ok" : "message error";
    toast(`Pedido #${order.id} confirmado.`, "ok");

    state.cart.clear();
    renderCart();
    els.checkoutForm.reset();
    await Promise.all([loadProducts(), loadOrders()]);
  } catch (err) {
    els.checkoutMessage.textContent = `Error: ${err.message}`;
    els.checkoutMessage.className = "message error";
    toast(err.message, "error");
  } finally {
    button.disabled = false;
  }
}

els.products.addEventListener("click", (event) => {
  const button = event.target.closest("button[data-add]");
  if (button) addToCart(button.dataset.add);
});

els.cartItems.addEventListener("click", (event) => {
  const inc = event.target.closest("button[data-inc]");
  const dec = event.target.closest("button[data-dec]");
  if (inc) addToCart(inc.dataset.inc);
  if (dec) removeFromCart(dec.dataset.dec);
});

els.checkoutForm.addEventListener("submit", checkout);
document.getElementById("refresh-products").addEventListener("click", loadProducts);
document.getElementById("refresh-orders").addEventListener("click", loadOrders);
document.getElementById("year").textContent = new Date().getFullYear();

loadVersion();
loadProducts();
loadOrders();
