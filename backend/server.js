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

// Password hashing & verification using Node built-in scrypt (no external bcrypt required)
function hashPassword(password) {
  const salt = crypto.randomBytes(16).toString('hex');
  const derived = crypto.scryptSync(password, salt, 64).toString('hex');
  return `scrypt:${salt}:${derived}`;
}

function verifyPassword(password, storedHash) {
  if (!storedHash || typeof storedHash !== 'string') return false;
  if (storedHash.startsWith('scrypt:')) {
    const [, salt, keyHex] = storedHash.split(':');
    if (!salt || !keyHex) return false;
    const derived = crypto.scryptSync(password, salt, 64);
    const keyBuf = Buffer.from(keyHex, 'hex');
    if (derived.length !== keyBuf.length) return false;
    return crypto.timingSafeEqual(derived, keyBuf);
  }
  return false;
}

// HS256 JWT signing & verification
function signJwt(payload, expiresInSeconds = 60 * 60 * 24 * 7) {
  const headerB64 = Buffer.from(JSON.stringify({ alg: 'HS256', typ: 'JWT' })).toString('base64url');
  const body = { ...payload, exp: Math.floor(Date.now() / 1000) + expiresInSeconds };
  const payloadB64 = Buffer.from(JSON.stringify(body)).toString('base64url');
  const sigB64 = crypto
    .createHmac('sha256', JWT_SECRET)
    .update(`${headerB64}.${payloadB64}`)
    .digest('base64url');
  return `${headerB64}.${payloadB64}.${sigB64}`;
}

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

function sanitizeUser(u) {
  const copy = { ...u };
  delete copy.password_hash;
  return copy;
}

// Seed initial Super Admin ONLY when environment variables are provided
if (process.env.SEED_SUPER_ADMIN_EMAIL && process.env.SEED_SUPER_ADMIN_PASSWORD) {
  const email = process.env.SEED_SUPER_ADMIN_EMAIL.trim().toLowerCase();
  if (!db.users.some((u) => (u.phone_or_email || '').toLowerCase() === email)) {
    db.users.push({
      id: 'usr_super_admin_01',
      name: process.env.SEED_SUPER_ADMIN_NAME || 'Super Admin',
      phone_or_email: email,
      password_hash: hashPassword(process.env.SEED_SUPER_ADMIN_PASSWORD),
      role: 'super_admin',
      is_active: true,
      permissions: [
        'manage_users',
        'manage_stores',
        'create_store',
        'manage_orders',
        'manage_products',
        'manage_own_products',
        'edit_prices',
        'create_study',
        'submit_order',
      ],
      store_id: null,
    });
  }
}

// Public route: Register customer account (does NOT require Bearer token; forces role = 'customer')
app.post('/api/auth/register', (req, res) => {
  const { name, phone, email, password } = req.body || {};
  const cleanName = String(name || '').trim();
  const cleanPhone = String(phone || '').trim();
  const cleanEmail = String(email || '').trim().toLowerCase();
  const identifier = cleanEmail || cleanPhone.toLowerCase();

  if (!cleanName || !identifier || !password || String(password).length < 4) {
    return res.status(400).json({
      error: 'يرجى إدخال الاسم الكامل والبريد أو الهاتف وكلمة مرور صالحة.',
    });
  }

  const exists = db.users.some((u) => {
    const uIdent = String(u.phone_or_email || '').trim().toLowerCase();
    const uEmail = String(u.email || '').trim().toLowerCase();
    const uPhone = String(u.phone || '').trim();
    return (
      uIdent === identifier ||
      (cleanEmail && (uEmail === cleanEmail || uIdent === cleanEmail)) ||
      (cleanPhone && (uPhone === cleanPhone || uIdent === cleanPhone.toLowerCase()))
    );
  });

  if (exists) {
    return res.status(409).json({ error: 'هذا الحساب مسجل مسبقاً.' });
  }

  const newUser = {
    id: `usr_${crypto.randomBytes(6).toString('hex')}`,
    name: cleanName,
    phone: cleanPhone,
    email: cleanEmail,
    phone_or_email: identifier,
    password_hash: hashPassword(String(password)),
    role: 'customer',
    is_active: true,
    permissions: ['create_study', 'submit_order'],
    source: 'sam_calc',
    store_id: null,
    created_at: new Date().toISOString(),
  };

  db.users.push(newUser);

  const token = signJwt({
    sub: newUser.id,
    role: newUser.role,
    storeId: null,
    isActive: true,
  });

  return res.status(201).json({
    token,
    user: sanitizeUser(newUser),
  });
});

// Public route: Login (does NOT require Bearer token)
app.post('/api/auth/login', (req, res) => {
  const { phone_or_email, password } = req.body || {};
  const identifier = String(phone_or_email || '').trim().toLowerCase();
  if (!identifier || !password) {
    return res.status(400).json({ error: 'يرجى إدخال البريد/الهاتف وكلمة المرور.' });
  }

  const user = db.users.find((u) => {
    const uIdent = String(u.phone_or_email || '').trim().toLowerCase();
    const uEmail = String(u.email || '').trim().toLowerCase();
    const uPhone = String(u.phone || '').trim().toLowerCase();
    return uIdent === identifier || uEmail === identifier || uPhone === identifier;
  });

  if (!user || !verifyPassword(String(password), user.password_hash)) {
    return res.status(401).json({ error: 'بيانات الدخول غير صحيحة.' });
  }

  if (user.is_active === false) {
    return res.status(403).json({ error: 'الحساب موقوف حالياً ولا يسمح بتسجيل الدخول.' });
  }

  const token = signJwt({
    sub: user.id,
    role: user.role,
    storeId: user.store_id || null,
    isActive: true,
  });

  return res.json({ token, user: { ...sanitizeUser(user), source: user.source || (user.role === 'customer' ? 'sam_calc' : 'admin_sam') } });
});

// Auth middleware for all protected /api routes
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

  const visibleUsers = isAdminOrAbove(req.actor) ? db.users.map(sanitizeUser) : [];

  const visibleOrders =
    role === 'store' ? db.orders.filter((o) => o.store_id === storeId) : db.orders;

  res.json({
    users: visibleUsers,
    stores: visibleStores,
    orders: visibleOrders,
    studies: db.studies,
  });
});

// 2) Upsert user & permissions
app.post('/api/admin/users/upsert', (req, res) => {
  if (!isAdminOrAbove(req.actor)) {
    return res.status(403).json({
      error: 'عذراً، إدارة المستخدمين والصلاحيات مقتصرة على الأدمن والسوبر أدمن فقط.',
    });
  }

  const incoming = req.body || {};
  const targetRole = String(incoming.role || 'user').toLowerCase();
  const existing = db.users.find((u) => u.id === incoming.id);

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

  const record = {
    ...(existing || {}),
    ...incoming,
    password_hash: incoming.password
      ? hashPassword(String(incoming.password))
      : (existing ? existing.password_hash : ''),
  };
  delete record.password;

  const idx = db.users.findIndex((u) => u.id === record.id);
  if (idx >= 0) db.users[idx] = record;
  else db.users.push(record);

  res.json({ ok: true, user: sanitizeUser(record) });
});

// 3) Create/update store
app.post('/api/stores', (req, res) => {
  const { role, storeId } = req.actor;
  const store = req.body || {};
  const exists = db.stores.some((s) => s.id === store.id);

  if (role === 'user' || role === 'customer' || role === 'supervisor') {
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

  if (role === 'user' || role === 'customer' || role === 'supervisor') {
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

// 5) Orders (Invoices)
app.get('/api/orders', (req, res) => {
  const { role, storeId } = req.actor;
  const visible =
    role === 'store' ? db.orders.filter((o) => o.store_id === storeId) : db.orders;
  res.json({ orders: visible });
});

app.post('/api/orders', (req, res) => {
  const order = req.body || {};
  const storeId = order.store_id || order.storeId;
  if (!order.id || !storeId) {
    return res.status(400).json({ error: 'بيانات الطلب غير مكتملة (id و store_id مطلوبان).' });
  }

  if (req.actor.role === 'store' && storeId !== req.actor.storeId) {
    return res.status(403).json({ error: 'لا يمكنك تعديل طلبات متجر آخر.' });
  }

  const normalized = {
    ...order,
    store_id: storeId,
    status: order.status || 'pending',
    created_at: order.created_at || new Date().toISOString(),
  };

  const idx = db.orders.findIndex((o) => o.id === normalized.id);
  if (idx >= 0) db.orders[idx] = normalized;
  else db.orders.push(normalized);

  res.json({ ok: true, order: normalized });
});

// 6) Studies
app.get('/api/studies', (req, res) => {
  res.json({ studies: db.studies });
});

app.post('/api/studies', (req, res) => {
  const study = req.body || {};
  if (!study.id) {
    return res.status(400).json({ error: 'معرّف الدراسة (id) مطلوب.' });
  }

  const normalized = {
    ...study,
    created_by: study.created_by || req.actor.id,
    created_at: study.created_at || new Date().toISOString(),
  };

  const idx = db.studies.findIndex((st) => st.id === normalized.id);
  if (idx >= 0) db.studies[idx] = normalized;
  else db.studies.push(normalized);

  res.json({ ok: true, study: normalized });
});

app.delete('/api/studies/:studyId', (req, res) => {
  const targetId = req.params.studyId;
  const idx = db.studies.findIndex((st) => st.id === targetId);
  if (idx < 0) {
    return res.status(404).json({ error: 'الدراسة غير موجودة.' });
  }
  const existing = db.studies[idx];
  if (!isAdminOrAbove(req.actor) && existing.created_by !== req.actor.id) {
    return res.status(403).json({ error: 'لا تملك صلاحية حذف هذه الدراسة.' });
  }
  db.studies.splice(idx, 1);
  res.json({ ok: true });
});

// 7) Full workspace sync (Admin/Super Admin only)

// Direct role & permissions assignment endpoint (compatible with /api/admin/users/upsert)
app.patch('/api/admin/users/:id/role', (req, res) => {
  if (!isAdminOrAbove(req.actor)) {
    return res.status(403).json({
      error: 'عذراً، إدارة المستخدمين والصلاحيات مقتصرة على الأدمن والسوبر أدمن فقط.',
    });
  }
  const userId = String(req.params.id || '');
  const existing = db.users.find((u) => u.id === userId);
  if (!existing) {
    return res.status(404).json({ error: 'المستخدم غير موجود.' });
  }
  const body = req.body || {};
  const nextRole = String(body.role || existing.role || 'user').toLowerCase();
  if (!isSuperAdmin(req.actor) && (nextRole === 'super_admin' || nextRole === 'admin' || existing.role === 'super_admin' || existing.role === 'admin')) {
    return res.status(403).json({
      error: 'عذراً، تعديل صلاحيات super_admin أو admin مقتصر على السوبر أدمن فقط.',
    });
  }
  existing.role = nextRole;
  if (Array.isArray(body.permissions)) {
    existing.permissions = body.permissions.map((p) => String(p));
  }
  if (typeof body.is_active === 'boolean') {
    existing.is_active = body.is_active;
  }
  if (body.store_id !== undefined) {
    existing.store_id = body.store_id || null;
  }
  existing.updated_at = new Date().toISOString();
  return res.json({ ok: true, user: sanitizeUser(existing) });
});

app.post('/api/workspace/sync', (req, res) => {
  if (!isAdminOrAbove(req.actor)) {
    return res.status(403).json({ error: 'المزامنة الكاملة مقتصرة على الأدمن والسوبر أدمن.' });
  }
  const { stores, orders, studies } = req.body || {};
  if (Array.isArray(stores)) db.stores = stores;
  if (Array.isArray(orders)) db.orders = orders;
  if (Array.isArray(studies)) db.studies = studies;
  res.json({ ok: true });
});

const PORT = process.env.PORT || 4000;
app.listen(PORT, () => {
  console.log(`Sam Energy API listening on port ${PORT}`);
});
