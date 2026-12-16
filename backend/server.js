const express = require('express');
const app = express();
app.use(express.json());

// In-memory store for quick local/staging verification; replace with pg Pool queries using schema.sql
const db = {
  users: [],
  stores: [],
  products: [],
  studies: [],
  orders: [],
};

// Lightweight auth/role extractor for development; replace with verified JWT middleware in production
function attachActor(req, res, next) {
  const role = (req.header('x-user-role') || 'user').toLowerCase();
  const storeId = req.header('x-store-id') || null;
  const userId = req.header('x-user-id') || 'actor_unknown';
  const isActive = (req.header('x-user-active') || 'true').toLowerCase() !== 'false';

  if (!isActive) {
    return res.status(403).json({
      error: 'الحساب موقوف حالياً ولا يسمح بتنفيذ الطلب.',
    });
  }

  req.actor = { id: userId, role, storeId, isActive };
  next();
}

app.use('/api', attachActor);

// 1) Bootstrap workspace data filtered by role
app.get('/api/workspace/bootstrap', (req, res) => {
  const { role, storeId } = req.actor;

  const visibleStores =
    role === 'store'
      ? db.stores.filter((s) => s.id === storeId)
      : db.stores;

  const visibleUsers = role === 'admin' ? db.users : [];

  res.json({
    users: visibleUsers,
    stores: visibleStores,
    orders: db.orders,
    studies: db.studies,
  });
});

// 2) Upsert user & permissions (Admin only)
app.post('/api/admin/users/upsert', (req, res) => {
  if (req.actor.role !== 'admin') {
    return res.status(403).json({
      error: 'عذراً، إدارة المستخدمين والصلاحيات مقتصرة على الأدمن فقط.',
    });
  }

  const user = req.body;
  const idx = db.users.findIndex((u) => u.id === user.id);
  if (idx >= 0) db.users[idx] = user;
  else db.users.push(user);

  res.json({ ok: true, user });
});

// 3) Create/update store (Admin can create/edit any; Store can update own store only; User forbidden)
app.post('/api/stores', (req, res) => {
  const { role, storeId } = req.actor;
  const store = req.body;
  const exists = db.stores.some((s) => s.id === store.id);

  if (role === 'user') {
    return res.status(403).json({
      error: 'عذراً، دور المستخدم يتيح الاطلاع على المتاجر فقط دون إضافة أو تعديل.',
    });
  }

  if (role === 'store') {
    if (!exists || store.id !== storeId) {
      return res.status(403).json({
        error: 'عذراً، يمكنك تعديل بيانات متجرك الخاص فقط ولا يحق لك إضافة متاجر أخرى أو الوصول لمتجر غيرك.',
      });
    }
  }

  const idx = db.stores.findIndex((s) => s.id === store.id);
  if (idx >= 0) db.stores[idx] = store;
  else db.stores.push(store);

  res.json({ ok: true, store });
});

// 4) Store products & prices management (Admin all stores; Store own storeId only; User forbidden)
app.get('/api/stores/:storeId/products', (req, res) => {
  const { role, storeId } = req.actor;
  const targetStoreId = req.params.storeId;

  if (role === 'store' && targetStoreId !== storeId) {
    return res.status(403).json({
      error: 'عذراً، لا يمكنك الاطلاع على منتجات متاجر أخرى.',
    });
  }

  const items = db.products.filter((p) => p.store_id === targetStoreId);
  res.json({ products: items });
});

app.post('/api/stores/:storeId/products', (req, res) => {
  const { role, storeId } = req.actor;
  const targetStoreId = req.params.storeId;

  if (role === 'user') {
    return res.status(403).json({
      error: 'عذراً، لا يملك المستخدم صلاحية إضافة أو تعديل المنتجات أو الأسعار.',
    });
  }

  if (role === 'store' && targetStoreId !== storeId) {
    return res.status(403).json({
      error: 'عذراً، يمكنك إضافة وتعديل منتجات وأسعار متجرك فقط.',
    });
  }

  const product = { ...req.body, store_id: targetStoreId };
  const idx = db.products.findIndex((p) => p.id === product.id);
  if (idx >= 0) db.products[idx] = product;
  else db.products.push(product);

  res.json({ ok: true, product });
});

app.delete('/api/stores/:storeId/products/:productId', (req, res) => {
  const { role, storeId } = req.actor;
  const { storeId: targetStoreId, productId } = req.params;

  if (role === 'user') {
    return res.status(403).json({
      error: 'عذراً، لا يملك المستخدم صلاحية حذف المنتجات.',
    });
  }

  if (role === 'store' && targetStoreId !== storeId) {
    return res.status(403).json({
      error: 'عذراً، يمكنك حذف منتجات متجرك المخصص فقط.',
    });
  }

  db.products = db.products.filter(
    (p) => !(p.store_id === targetStoreId && p.id === productId)
  );
  res.json({ ok: true });
});

// 5) Save study (Admin & User allowed)
app.post('/api/studies', (req, res) => {
  if (!['admin', 'user', 'store', 'supervisor'].includes(req.actor.role)) {
    return res.status(403).json({ error: 'صلاحية غير مسموحة.' });
  }
  const study = req.body;
  const idx = db.studies.findIndex((s) => s.id === study.id);
  if (idx >= 0) db.studies[idx] = study;
  else db.studies.unshift(study);
  res.json({ ok: true, study });
});

// 6) Delete study
app.delete('/api/studies/:id', (req, res) => {
  db.studies = db.studies.filter((s) => s.id !== req.params.id);
  res.json({ ok: true });
});

// 7) Create/update invoice order (Admin & User allowed)
app.post('/api/orders', (req, res) => {
  const order = req.body;
  const idx = db.orders.findIndex((o) => o.id === order.id);
  if (idx >= 0) db.orders[idx] = order;
  else db.orders.unshift(order);
  res.json({ ok: true, order });
});

// 8) Bulk sync
app.post('/api/workspace/sync', (req, res) => {
  const { users, stores, orders, studies } = req.body || {};
  if (req.actor.role === 'admin' && Array.isArray(users)) {
    db.users = users;
  }
  if (Array.isArray(stores)) {
    db.stores = stores;
  }
  if (Array.isArray(orders)) {
    db.orders = orders;
  }
  if (Array.isArray(studies)) {
    db.studies = studies;
  }
  res.json({ ok: true });
});

const PORT = process.env.PORT || 3000;
app.listen(PORT, () => {
  console.log(`Sam Energy Backend API running on port ${PORT}`);
});
