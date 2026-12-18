const express = require('express');
const crypto = require('crypto');

const app = express();
app.use(express.json());

// Replace with PostgreSQL Pool queries using schema.sql in production
const db = {
  users: [],
  stores: [],
  products: [],
  studies: [],
  orders: [],
};

const JWT_SECRET = process.env.JWT_SECRET || 'dev_secret_change_me_in_prod';
const ALLOW_DEV_HEADERS = process.env.ALLOW_DEV_HEADERS === 'true';

// Minimal HS256 JWT verification (use 'jsonwebtoken' package in production if preferred)
function verifyJwt(token) {
  const parts = token.split('.');
  if (parts.length !== 3) return null;
  const [headerB64, payloadB64, sigB64] = parts;
  const expectedSig = crypto
    .createHmac('sha256', JWT_SECRET)
    .update(`${headerB64}.${payloadB64}`)
    .digest('base64url');
  if (sigB64 !== expectedSig) return null;
  try {
    const payload = JSON.parse(Buffer.from(payloadB64, 'base64url').toString('utf8'));
    if (payload.exp && Date.now() >= payload.exp * 1000) return null;
    return payload;
  } catch {
    return null;
  }
}

function attachActor(req, res, next) {
  const authHeader = req.header('authorization') || '';
  if (authHeader.startsWith('Bearer ')) {
    const token = authHeader.slice(7).trim();
    const payload = verifyJwt(token);
    if (!payload) {
      return res.status(401).json({ error: 'رمز الدخول (JWT) غير صالح أو منتهي الصلاحية.' });
    }
    if (payload.isActive === false) {
      return res.status(403).json({ error: 'الحساب موقوف حالياً ولا يسمح بتنفيذ الطلب.' });
    }
    req.actor = {
      id: payload.sub || payload.id || 'actor_unknown',
      role: String(payload.role || 'user').toLowerCase(),
      storeId: payload.storeId || null,
      isActive: true,
    };
    return next();
  }

  // Fallback for local testing ONLY when explicitly enabled
  if (ALLOW_DEV_HEADERS) {
    const role = (req.header('x-user-role') || 'user').toLowerCase();
    const storeId = req.header('x-store-id') || null;
    const userId = req.header('x-user-id') || 'actor_dev';
    const isActive = (req.header('x-user-active') || 'true').toLowerCase() !== 'false';
    if (!isActive) {
      return res.status(403).json({ error: 'الحساب موقوف حالياً ولا يسمح بتنفيذ الطلب.' });
    }
    req.actor = { id: userId, role, storeId, isActive };
    return next();
  }

  return res.status(401).json({ error: 'يجب تسجيل الدخول وتمرير رمز Bearer JWT.' });
}

function isSuperAdmin(actor) {
  return actor.role === 'super_admin';
}

function isAdminOrAbove(actor) {
  return actor.role === 'super_admin' || actor.role === 'admin';
}

app.use('/api', attachActor);

// 1) Bootstrap workspace data filtered by role
app.get('/api/workspace/bootstrap', (req, res) => {
  const { role, storeId } = req.actor;

  const visibleStores =
    role === 'store' ? db.stores.filter((s) => s.id === storeId) : db.stores;

  const visibleUsers = isAdminOrAbove(req.actor) ? db.users : [];

  res.json({
    users: visibleUsers,
    stores: visibleStores,
    orders: db.orders,
    studies: db.studies,
  });
});

// 2) Upsert user & permissions
// - super_admin: can create/update any role including super_admin & admin
// - admin: can manage supervisor, store, user only (cannot create/modify super_admin or admin)
app.post('/api/admin/users/upsert', (req, res) => {
  if (!isAdminOrAbove(req.actor)) {
    return res.status(403).json({
      error: 'عذراً، إدارة المستخدمين والصلاحيات مقتصرة على الأدمن والسوبر أدمن فقط.',
    });
  }

  const user = req.body || {};
  const targetRole = String(user.role || 'user').toLowerCase();
  const existing = db.users.find((u) => u.id === user.id);

  if (!isSuperAdmin(req.actor)) {
    if (
      targetRole === 'super_admin' ||
      targetRole === 'admin' ||
      (existing && (existing.role === 'super_admin' || existing.role === 'admin'))
    ) {
      return res.status(403).json({
        error: 'عذراً، إنشاء أو تعديل حسابات super_admin أو admin مقتصر على السوبر أدمن فقط.',
      });
    }
  }

  const idx = db.users.findIndex((u) => u.id === user.id);
  if (idx >= 0) db.users[idx] = user;
  else db.users.push(user);

  res.json({ ok: true, user });
});

// 3) Create/update store
app.post('/api/stores', (req, res) => {
  const { role, storeId } = req.actor;
  const store = req.body || {};
  const exists = db.stores.some((s) => s.id === store.id);

  if (role === 'user' || role === 'supervisor') {
    return res.status(403).json({
      error: 'عذراً، هذا الدور يتيح الاطلاع على المتاجر فقط دون إضافة أو تعديل.',
    });
  }

  if (role === 'store') {
    if (!exists || store.id !== storeId) {
      return res.status(403).json({
        error: 'عذراً، يمكنك تعديل بيانات متجرك الخاص فقط.',
      });
    }
  }

  const idx = db.stores.findIndex((s) => s.id === store.id);
  if (idx >= 0) db.stores[idx] = store;
  else db.stores.push(store);

  res.json({ ok: true, store });
});

// 4) Store products & prices management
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

  if (role === 'user' || role === 'supervisor') {
    return res.status(403).json({
      error: 'عذراً، لا يملك هذا الدور صلاحية إضافة أو تعديل المنتجات أو الأسعار.',
    });
  }

  if (role === 'store' && targetStoreId !== storeId) {
    return res.status(403).json({
      error: 'عذراً، يمكنك تعديل منتجات متجرك المخصص فقط.',
    });
  }

  const product = { ...(req.body || {}), store_id: targetStoreId };
  const idx = db.products.findIndex((p) => p.id === product.id);
  if (idx >= 0) db.products[idx] = product;
  else db.products.push(product);

  res.json({ ok: true, product });
});

const PORT = process.env.PORT || 4000;
app.listen(PORT, () => {
  console.log(`Sam Energy API listening on port ${PORT}`);
});
