const express = require('express');
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');

let Pool = null;
try {
  ({ Pool } = require('pg'));
} catch (_) {
  Pool = null;
}

const app = express();
app.disable('x-powered-by');
app.use(express.json({ limit: '1mb' }));

const ALLOWED_ORIGINS = String(process.env.CORS_ORIGINS || '')
  .split(',')
  .map((s) => s.trim())
  .filter(Boolean);

app.use((req, res, next) => {
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('X-Frame-Options', 'DENY');
  res.setHeader('Referrer-Policy', 'no-referrer');
  const origin = req.headers.origin;
  if (origin && (ALLOWED_ORIGINS.length === 0 || ALLOWED_ORIGINS.includes(origin))) {
    res.setHeader('Access-Control-Allow-Origin', origin);
    res.setHeader('Vary', 'Origin');
    res.setHeader('Access-Control-Allow-Headers', 'Authorization, Content-Type, X-User-Role, X-User-Id, X-Store-Id');
    res.setHeader('Access-Control-Allow-Methods', 'GET, POST, PATCH, DELETE, OPTIONS');
  }
  if (req.method === 'OPTIONS') return res.status(204).end();
  return next();
});

const PORT = Number(process.env.PORT || 3000);
const ALLOW_DEV_HEADERS = String(process.env.ALLOW_DEV_HEADERS || 'false').toLowerCase() === 'true';
const ENFORCE_HTTPS = String(process.env.ENFORCE_HTTPS || 'false').toLowerCase() === 'true';
const STATE_FILE = process.env.STATE_FILE || path.join(__dirname, 'data_state.json');

if (ENFORCE_HTTPS) {
  app.use((req, res, next) => {
    const proto = String(req.headers['x-forwarded-proto'] || '').toLowerCase();
    if (proto && proto !== 'https') {
      return res.status(426).json({ error: 'HTTPS مطلوب للاتصال بالخادم.' });
    }
    return next();
  });
}

const JWT_SECRET = process.env.JWT_SECRET;
if (!JWT_SECRET || JWT_SECRET.trim().length < 16) {
  if (String(process.env.NODE_ENV || '').toLowerCase() === 'production') {
    console.error('FATAL: JWT_SECRET must be set (min 16 chars) in production.');
    process.exit(1);
  }
}
const EFFECTIVE_JWT_SECRET =
  JWT_SECRET && JWT_SECRET.trim().length >= 16
    ? JWT_SECRET.trim()
    : crypto.createHash('sha256').update('local-dev-only-secret').digest('hex');

const VALID_ROLES = new Set(['super_admin', 'admin', 'supervisor', 'store', 'user', 'customer']);
const VALID_ORDER_STATUSES = new Set(['pending', 'approved', 'rejected', 'completed']);
const RATE_LIMIT_WINDOW_MS = 15 * 60 * 1000;
const RATE_LIMIT_MAX = 10;
const loginAttempts = new Map();

const cleanupTimer = setInterval(() => {
  const now = Date.now();
  for (const [key, entry] of loginAttempts.entries()) {
    if (!entry || now > entry.resetAt) loginAttempts.delete(key);
  }
  db.passwordResets = db.passwordResets.filter((r) => !r.used_at && now < r.expires_at_ms);
}, 10 * 60 * 1000);
if (typeof cleanupTimer.unref === 'function') cleanupTimer.unref();

function hashPassword(password) {
  const salt = crypto.randomBytes(16).toString('hex');
  const derived = crypto.scryptSync(String(password), salt, 64).toString('hex');
  return `${salt}:${derived}`;
}

function verifyPassword(password, storedHash) {
  if (!storedHash || !storedHash.includes(':')) return false;
  const [salt, keyHex] = storedHash.split(':');
  const keyBuf = Buffer.from(keyHex, 'hex');
  const derived = crypto.scryptSync(String(password), salt, 64);
  if (derived.length !== keyBuf.length) return false;
  return crypto.timingSafeEqual(derived, keyBuf);
}

function base64UrlEncode(input) {
  return Buffer.from(input)
    .toString('base64')
    .replace(/=/g, '')
    .replace(/\+/g, '-')
    .replace(/\//g, '_');
}

function signJwt(payload, expiresInSec = 60 * 60 * 24 * 7) {
  const header = { alg: 'HS256', typ: 'JWT' };
  const now = Math.floor(Date.now() / 1000);
  const body = { ...payload, iat: now, exp: now + expiresInSec };
  const encodedHeader = base64UrlEncode(JSON.stringify(header));
  const encodedPayload = base64UrlEncode(JSON.stringify(body));
  const data = `${encodedHeader}.${encodedPayload}`;
  const sig = crypto
    .createHmac('sha256', EFFECTIVE_JWT_SECRET)
    .update(data)
    .digest('base64')
    .replace(/=/g, '')
    .replace(/\+/g, '-')
    .replace(/\//g, '_');
  return `${data}.${sig}`;
}

function verifyJwt(token) {
  try {
    const parts = String(token || '').split('.');
    if (parts.length !== 3) return null;
    const [encodedHeader, encodedPayload, sig] = parts;
    if (!encodedHeader || !encodedPayload || !sig) return null;
    const data = `${encodedHeader}.${encodedPayload}`;
    const expectedSig = crypto
      .createHmac('sha256', EFFECTIVE_JWT_SECRET)
      .update(data)
      .digest('base64')
      .replace(/=/g, '')
      .replace(/\+/g, '-')
      .replace(/\//g, '_');
    const sigBuf = Buffer.from(sig);
    const expBuf = Buffer.from(expectedSig);
    if (sigBuf.length !== expBuf.length || !crypto.timingSafeEqual(sigBuf, expBuf)) {
      return null;
    }
    const decodedJson = Buffer.from(
      encodedPayload.replace(/-/g, '+').replace(/_/g, '/'),
      'base64'
    ).toString('utf8');
    const payload = JSON.parse(decodedJson);
    if (!payload || typeof payload !== 'object') return null;
    const now = Math.floor(Date.now() / 1000);
    if (payload.exp && now > payload.exp) return null;
    return payload;
  } catch (_) {
    return null;
  }
}

const db = {
  users: [],
  stores: [],
  products: [],
  studies: [],
  orders: [],
  passwordResets: [],
  auditLogs: [],
};

let pgPool = null;
let saveQueue = Promise.resolve();

function persistStateToDisk() {
  try {
    const snapshot = {
      users: db.users,
      stores: db.stores,
      products: db.products,
      studies: db.studies,
      orders: db.orders,
      passwordResets: db.passwordResets,
      auditLogs: db.auditLogs.slice(-500),
    };
    const tmpFile = `${STATE_FILE}.tmp`;
    fs.writeFileSync(tmpFile, JSON.stringify(snapshot, null, 2), 'utf8');
    fs.renameSync(tmpFile, STATE_FILE);
  } catch (err) {
    console.error('State disk persist error:', err.message);
  }
}

function loadStateFromDisk() {
  try {
    if (!fs.existsSync(STATE_FILE)) return;
    const raw = JSON.parse(fs.readFileSync(STATE_FILE, 'utf8'));
    if (Array.isArray(raw.users)) db.users = raw.users;
    if (Array.isArray(raw.stores)) db.stores = raw.stores;
    if (Array.isArray(raw.products)) db.products = raw.products;
    if (Array.isArray(raw.studies)) db.studies = raw.studies;
    if (Array.isArray(raw.orders)) db.orders = raw.orders;
    if (Array.isArray(raw.passwordResets)) db.passwordResets = raw.passwordResets;
    if (Array.isArray(raw.auditLogs)) db.auditLogs = raw.auditLogs;
  } catch (err) {
    console.error('State disk load error:', err.message);
  }
}

async function ensureRelationalTables() {
  if (!pgPool) return;
  await pgPool.query(`
    CREATE TABLE IF NOT EXISTS app_kv_state (
      key TEXT PRIMARY KEY,
      payload JSONB NOT NULL,
      updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    );
    CREATE TABLE IF NOT EXISTS stores (
      id VARCHAR(64) PRIMARY KEY,
      name VARCHAR(160) NOT NULL,
      city_or_branch VARCHAR(160) NOT NULL DEFAULT '',
      manager_name VARCHAR(160) NOT NULL DEFAULT '',
      is_active BOOLEAN NOT NULL DEFAULT TRUE,
      orders_count INTEGER NOT NULL DEFAULT 0,
      updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    );
    CREATE TABLE IF NOT EXISTS users (
      id VARCHAR(64) PRIMARY KEY,
      name VARCHAR(160) NOT NULL,
      phone_or_email VARCHAR(160) NOT NULL UNIQUE,
      email VARCHAR(160) DEFAULT '',
      phone VARCHAR(64) DEFAULT '',
      source VARCHAR(32) NOT NULL DEFAULT 'admin_sam',
      password_hash TEXT NOT NULL DEFAULT '',
      role VARCHAR(32) NOT NULL,
      is_active BOOLEAN NOT NULL DEFAULT TRUE,
      token_version INTEGER NOT NULL DEFAULT 1,
      permissions JSONB NOT NULL DEFAULT '[]'::jsonb,
      store_id VARCHAR(64),
      updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    );
    CREATE TABLE IF NOT EXISTS store_products (
      id VARCHAR(64) PRIMARY KEY,
      store_id VARCHAR(64) NOT NULL,
      name VARCHAR(180) NOT NULL,
      category VARCHAR(64) NOT NULL DEFAULT 'general',
      price NUMERIC(14, 2) NOT NULL DEFAULT 0,
      stock INTEGER NOT NULL DEFAULT 0,
      is_active BOOLEAN NOT NULL DEFAULT TRUE,
      updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    );
    CREATE TABLE IF NOT EXISTS studies (
      id VARCHAR(64) PRIMARY KEY,
      title VARCHAR(200) NOT NULL,
      study_type VARCHAR(32) NOT NULL DEFAULT 'home',
      estimated_total NUMERIC(14, 2) NOT NULL DEFAULT 0,
      notes TEXT NOT NULL DEFAULT '',
      created_by VARCHAR(64),
      created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    );
    CREATE TABLE IF NOT EXISTS orders (
      id VARCHAR(64) PRIMARY KEY,
      store_id VARCHAR(64) NOT NULL,
      store_name VARCHAR(160) NOT NULL,
      requester_name VARCHAR(160) NOT NULL,
      linked_study_id VARCHAR(64),
      total_amount NUMERIC(14, 2) NOT NULL DEFAULT 0,
      status VARCHAR(32) NOT NULL DEFAULT 'pending',
      created_by VARCHAR(64),
      created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    );
    CREATE TABLE IF NOT EXISTS password_reset_tokens (
      token_hash VARCHAR(128) PRIMARY KEY,
      user_id VARCHAR(64) NOT NULL,
      expires_at TIMESTAMPTZ NOT NULL,
      used_at TIMESTAMPTZ,
      created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    );
    CREATE TABLE IF NOT EXISTS audit_logs (
      id VARCHAR(64) PRIMARY KEY,
      app_name VARCHAR(64) NOT NULL DEFAULT 'admin_sam',
      actor_id VARCHAR(64),
      actor_name VARCHAR(160),
      actor_role VARCHAR(32),
      action_type VARCHAR(64) NOT NULL,
      summary TEXT NOT NULL,
      target_id VARCHAR(64),
      success BOOLEAN NOT NULL DEFAULT TRUE,
      created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    );
  `);
}

async function syncRelationalTablesTx(snapshot) {
  if (!pgPool) return;
  const client = await pgPool.connect();
  try {
    await client.query('BEGIN');
    await client.query(
      `INSERT INTO app_kv_state (key, payload, updated_at)
       VALUES ('main', $1::jsonb, NOW())
       ON CONFLICT (key) DO UPDATE SET payload = EXCLUDED.payload, updated_at = NOW()`,
      [JSON.stringify(snapshot)]
    );
    for (const s of snapshot.stores) {
      await client.query(
        `INSERT INTO stores (id, name, city_or_branch, manager_name, is_active, orders_count, updated_at)
         VALUES ($1,$2,$3,$4,$5,$6,NOW())
         ON CONFLICT (id) DO UPDATE SET name=EXCLUDED.name, city_or_branch=EXCLUDED.city_or_branch, manager_name=EXCLUDED.manager_name, is_active=EXCLUDED.is_active, orders_count=EXCLUDED.orders_count, updated_at=NOW()`,
        [s.id, s.name, s.city_or_branch || '', s.manager_name || '', s.is_active !== false, Number(s.orders_count || 0)]
      );
    }
    for (const u of snapshot.users) {
      await client.query(
        `INSERT INTO users (id, name, phone_or_email, email, phone, source, password_hash, role, is_active, token_version, permissions, store_id, updated_at)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11::jsonb,$12,NOW())
         ON CONFLICT (id) DO UPDATE SET name=EXCLUDED.name, source=EXCLUDED.source, password_hash=EXCLUDED.password_hash, role=EXCLUDED.role, is_active=EXCLUDED.is_active, token_version=EXCLUDED.token_version, permissions=EXCLUDED.permissions, store_id=EXCLUDED.store_id, updated_at=NOW()`,
        [u.id, u.name, u.phone_or_email, u.email || '', u.phone || '', u.source || 'admin_sam', u.password_hash || '', u.role || 'user', u.is_active !== false, Number(u.token_version || 1), JSON.stringify(u.permissions || []), u.store_id || null]
      );
    }
    for (const p of snapshot.products) {
      await client.query(
        `INSERT INTO store_products (id, store_id, name, category, price, stock, is_active, updated_at)
         VALUES ($1,$2,$3,$4,$5,$6,$7,NOW())
         ON CONFLICT (id) DO UPDATE SET name=EXCLUDED.name, category=EXCLUDED.category, price=EXCLUDED.price, stock=EXCLUDED.stock, is_active=EXCLUDED.is_active, updated_at=NOW()`,
        [p.id, p.store_id, p.name, p.category || 'general', Number(p.price || 0), Number(p.stock || 0), p.is_active !== false]
      );
    }
    for (const st of snapshot.studies) {
      await client.query(
        `INSERT INTO studies (id, title, study_type, estimated_total, notes, created_by, created_at)
         VALUES ($1,$2,$3,$4,$5,$6,NOW())
         ON CONFLICT (id) DO UPDATE SET title=EXCLUDED.title, study_type=EXCLUDED.study_type, estimated_total=EXCLUDED.estimated_total, notes=EXCLUDED.notes`,
        [st.id, st.title, st.study_type || 'home', Number(st.estimated_total || 0), st.notes || '', st.created_by || null]
      );
    }
    for (const o of snapshot.orders) {
      await client.query(
        `INSERT INTO orders (id, store_id, store_name, requester_name, linked_study_id, total_amount, status, created_by, created_at, updated_at)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,NOW(),NOW())
         ON CONFLICT (id) DO UPDATE SET status=EXCLUDED.status, total_amount=EXCLUDED.total_amount, updated_at=NOW()`,
        [o.id, o.store_id, o.store_name, o.requester_name, o.linked_study_id || null, Number(o.total_amount || 0), o.status || 'pending', o.created_by || null]
      );
    }
    for (const r of snapshot.passwordResets || []) {
      await client.query(
        `INSERT INTO password_reset_tokens (token_hash, user_id, expires_at, used_at)
         VALUES ($1,$2,to_timestamp($3/1000.0),$4)
         ON CONFLICT (token_hash) DO UPDATE SET used_at=EXCLUDED.used_at`,
        [r.token_hash, r.user_id, Number(r.expires_at_ms || Date.now()), r.used_at || null]
      );
    }
    for (const l of (snapshot.auditLogs || []).slice(-200)) {
      await client.query(
        `INSERT INTO audit_logs (id, app_name, actor_id, actor_name, actor_role, action_type, summary, target_id, success)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9)
         ON CONFLICT (id) DO NOTHING`,
        [l.id, l.app_name || 'admin_sam', l.actor_id || null, l.actor_name || 'system', l.actor_role || 'anonymous', l.action_type || 'event', l.summary || '', l.target_id || null, l.success !== false]
      );
    }
    await client.query('COMMIT');
  } catch (err) {
    await client.query('ROLLBACK').catch(() => {});
    console.error('PostgreSQL transaction failed:', err.message);
  } finally {
    client.release();
  }
}

async function initStorage() {
  loadStateFromDisk();
  if (process.env.DATABASE_URL && Pool) {
    pgPool = new Pool({
      connectionString: process.env.DATABASE_URL,
      ssl: process.env.PGSSL === 'false' ? false : { rejectUnauthorized: false },
    });
    try {
      await ensureRelationalTables();
      const res = await pgPool.query("SELECT payload FROM app_kv_state WHERE key = 'main'");
      if (res.rows.length > 0 && res.rows[0].payload) {
        const p = res.rows[0].payload;
        if (Array.isArray(p.users) && p.users.length > 0) db.users = p.users;
        if (Array.isArray(p.stores)) db.stores = p.stores;
        if (Array.isArray(p.products)) db.products = p.products;
        if (Array.isArray(p.studies)) db.studies = p.studies;
        if (Array.isArray(p.orders)) db.orders = p.orders;
        if (Array.isArray(p.passwordResets)) db.passwordResets = p.passwordResets;
        if (Array.isArray(p.auditLogs)) db.auditLogs = p.auditLogs;
      }
      console.log('PostgreSQL relational + KV persistence enabled.');
    } catch (err) {
      console.error('PostgreSQL init failed, falling back to disk/memory:', err.message);
      pgPool = null;
    }
  }
  seedSuperAdmin();
  await saveAllState();
}

function saveAllState() {
  saveQueue = saveQueue.then(async () => {
    persistStateToDisk();
    if (pgPool) {
      const snapshot = {
        users: db.users,
        stores: db.stores,
        products: db.products,
        studies: db.studies,
        orders: db.orders,
        passwordResets: db.passwordResets,
        auditLogs: db.auditLogs.slice(-500),
      };
      await syncRelationalTablesTx(snapshot);
    }
  });
  return saveQueue;
}

function seedSuperAdmin() {
  const email = String(process.env.SEED_SUPER_ADMIN_EMAIL || 'admin@samenergy.local').trim().toLowerCase();
  const pass = process.env.SEED_SUPER_ADMIN_PASSWORD || 'SamAdmin@2026';
  const exists = db.users.some((u) => String(u.phone_or_email || '').toLowerCase() === email);
  if (!exists) {
    db.users.push({
      id: 'usr_super_admin',
      name: 'Super Admin',
      phone_or_email: email,
      email,
      phone: '',
      source: 'admin_sam',
      password_hash: hashPassword(pass),
      role: 'super_admin',
      is_active: true,
      token_version: 1,
      permissions: ['manage_users', 'manage_stores', 'manage_products', 'manage_orders', 'view_studies', 'view_audit'],
      store_id: null,
      updated_at: new Date().toISOString(),
    });
  }
}

function sanitizeUser(user) {
  const copy = { ...user };
  delete copy.password_hash;
  return {
    ...copy,
    token_version: Number(copy.token_version || 1),
    source: copy.source || (copy.role === 'customer' ? 'sam_calc' : 'admin_sam'),
  };
}

function isSuperAdmin(actor) {
  return actor && actor.role === 'super_admin';
}

function isAdminOrAbove(actor) {
  return actor && (actor.role === 'super_admin' || actor.role === 'admin');
}

function hasPerm(actor, perm) {
  if (!actor || !actor.isActive) return false;
  if (isAdminOrAbove(actor)) return true;
  return Array.isArray(actor.permissions) && actor.permissions.includes(perm);
}

function recordAudit({ appName = 'admin_sam', actor = null, actionType, summary, targetId = null, success = true }) {
  db.auditLogs.unshift({
    id: `aud_${crypto.randomBytes(6).toString('hex')}`,
    app_name: appName,
    actor_id: actor ? actor.id : null,
    actor_name: actor ? actor.name : 'system',
    actor_role: actor ? actor.role : 'anonymous',
    action_type: actionType,
    summary: String(summary || '').slice(0, 400),
    target_id: targetId,
    success: Boolean(success),
    created_at: new Date().toISOString(),
  });
  if (db.auditLogs.length > 500) db.auditLogs.length = 500;
}

function checkLoginRateLimit(key) {
  const now = Date.now();
  const entry = loginAttempts.get(key) || { count: 0, resetAt: now + RATE_LIMIT_WINDOW_MS };
  if (now > entry.resetAt) {
    entry.count = 0;
    entry.resetAt = now + RATE_LIMIT_WINDOW_MS;
  }
  if (entry.count >= RATE_LIMIT_MAX) return false;
  entry.count += 1;
  loginAttempts.set(key, entry);
  return true;
}

async function attachActor(req, res, next) {
  const authHeader = String(req.headers.authorization || '');
  if (authHeader.startsWith('Bearer ')) {
    const token = authHeader.slice(7).trim();
    const payload = verifyJwt(token);
    if (!payload || !payload.sub) {
      return res.status(401).json({ error: 'رمز الجلسة غير صالح أو منتهي.' });
    }
    const dbUser = db.users.find((u) => u.id === payload.sub);
    if (!dbUser) {
      return res.status(401).json({ error: 'المستخدم غير موجود.' });
    }
    if (dbUser.is_active === false) {
      return res.status(403).json({ error: 'الحساب موقوف حالياً.' });
    }
    const expectedVer = Number(dbUser.token_version || 1);
    const tokenVer = Number(payload.tv || 1);
    if (tokenVer !== expectedVer) {
      return res.status(401).json({ error: 'تم إبطال الجلسة، يرجى إعادة تسجيل الدخول.' });
    }
    req.actor = {
      id: dbUser.id,
      name: dbUser.name,
      role: String(dbUser.role || 'user').toLowerCase(),
      storeId: dbUser.store_id || null,
      permissions: Array.isArray(dbUser.permissions) ? dbUser.permissions : [],
      isActive: true,
    };
    return next();
  }

  if (ALLOW_DEV_HEADERS) {
    const role = String(req.header('x-user-role') || 'user').toLowerCase();
    const safeRole = VALID_ROLES.has(role) ? role : 'user';
    req.actor = {
      id: String(req.header('x-user-id') || 'dev_actor'),
      name: 'Dev Actor',
      role: safeRole,
      storeId: req.header('x-store-id') || null,
      permissions: [],
      isActive: true,
    };
    return next();
  }

  return res.status(401).json({ error: 'يلزم تسجيل الدخول وتمرير رمز Bearer JWT.' });
}

app.get('/health', (req, res) => {
  res.json({ ok: true, persistence: pgPool ? 'postgresql_relational_kv' : 'disk_json' });
});

app.post('/api/auth/register', async (req, res) => {
  const { name, phone, email, password } = req.body || {};
  const cleanName = String(name || '').trim();
  const cleanPhone = String(phone || '').trim();
  const cleanEmail = String(email || '').trim().toLowerCase();
  const identifier = cleanEmail || cleanPhone.toLowerCase();

  if (!cleanName || !identifier || !password || String(password).length < 8) {
    return res.status(400).json({
      error: 'يرجى إدخال الاسم الكامل والبريد أو الهاتف وكلمة مرور لا تقل عن 8 أحرف.',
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
    phone_or_email: identifier,
    email: cleanEmail,
    phone: cleanPhone,
    source: 'sam_calc',
    password_hash: hashPassword(String(password)),
    role: 'customer',
    is_active: true,
    token_version: 1,
    permissions: ['create_study', 'submit_order'],
    store_id: null,
    updated_at: new Date().toISOString(),
  };
  db.users.push(newUser);
  recordAudit({
    appName: 'sam_calc',
    actor: { id: newUser.id, name: newUser.name, role: newUser.role },
    actionType: 'register',
    summary: `تسجيل حساب جديد من حاسبة سام: ${newUser.name}`,
    targetId: newUser.id,
  });
  await saveAllState();

  const token = signJwt({ sub: newUser.id, role: newUser.role, tv: newUser.token_version });
  return res.status(201).json({ token, user: sanitizeUser(newUser) });
});

app.post('/api/auth/login', async (req, res) => {
  const { phone_or_email, password } = req.body || {};
  const identifier = String(phone_or_email || '').trim().toLowerCase();
  const rateKey = `${req.ip || 'unknown'}:${identifier}`;
  if (!checkLoginRateLimit(rateKey)) {
    return res.status(429).json({ error: 'تم تجاوز الحد المسموح لمحاولات الدخول، حاول لاحقاً.' });
  }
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

  const tv = Number(user.token_version || 1);
  const token = signJwt({ sub: user.id, role: user.role, tv });
  recordAudit({
    actor: { id: user.id, name: user.name, role: user.role },
    actionType: 'login_success',
    summary: `تسجيل دخول ناجح: ${user.name} (${user.role})`,
    targetId: user.id,
  });
  await saveAllState();
  return res.json({ token, user: sanitizeUser(user) });
});

let nodemailer = null;
try {
  nodemailer = require('nodemailer');
} catch (_) {
  nodemailer = null;
}

async function sendPasswordResetEmail({ toEmail, userName, resetToken }) {
  const cleanTo = String(toEmail || '').trim().toLowerCase();
  if (!cleanTo || !cleanTo.includes('@')) {
    return { delivered: false, channel: 'email', reason: 'missing_email' };
  }

  const subject = 'رمز استعادة كلمة المرور - Sam Energy';
  const textBody =
    `مرحباً ${userName || 'مستخدمنا'}،\n\n` +
    `تم استلام طلب لاستعادة كلمة المرور الخاصة بحسابك.\n` +
    `رمز الاستعادة (صالح لمدة 30 دقيقة): ${resetToken}\n\n` +
    `إذا لم تطلب ذلك، يمكنك تجاهل هذه الرسالة.`;

  // Option A: HTTP Email API (e.g., Resend / Brevo / custom mail relay)
  const webhookUrl = String(process.env.EMAIL_WEBHOOK_URL || '').trim();
  if (webhookUrl && typeof fetch === 'function') {
    const resp = await fetch(webhookUrl, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        ...(process.env.EMAIL_API_KEY
          ? { Authorization: `Bearer ${process.env.EMAIL_API_KEY}` }
          : {}),
      },
      body: JSON.stringify({
        from: process.env.SMTP_FROM || 'no-reply@samenergy.local',
        to: cleanTo,
        subject,
        text: textBody,
      }),
    });
    if (!resp.ok) {
      throw new Error(`Email webhook failed with status ${resp.status}`);
    }
    return { delivered: true, channel: 'email_webhook' };
  }

  // Option B: SMTP via nodemailer
  const smtpHost = String(process.env.SMTP_HOST || '').trim();
  if (smtpHost && nodemailer) {
    const transporter = nodemailer.createTransport({
      host: smtpHost,
      port: Number(process.env.SMTP_PORT || 587),
      secure: String(process.env.SMTP_SECURE || 'false').toLowerCase() === 'true',
      auth: process.env.SMTP_USER
        ? {
            user: process.env.SMTP_USER,
            pass: process.env.SMTP_PASS || '',
          }
        : undefined,
    });
    await transporter.sendMail({
      from: process.env.SMTP_FROM || process.env.SMTP_USER || 'no-reply@samenergy.local',
      to: cleanTo,
      subject,
      text: textBody,
    });
    return { delivered: true, channel: 'smtp' };
  }

  return { delivered: false, channel: 'email', reason: 'not_configured' };
}

app.post('/api/auth/forgot-password', async (req, res) => {
  const rawInput = String(
    (req.body && (req.body.email || req.body.phone_or_email)) || ''
  ).trim().toLowerCase();
  if (!rawInput) {
    return res.status(400).json({ error: 'يرجى إدخال البريد الإلكتروني.' });
  }
  const user = db.users.find((u) => {
    const uEmail = String(u.email || '').trim().toLowerCase();
    const uIdent = String(u.phone_or_email || '').trim().toLowerCase();
    return uEmail === rawInput || uIdent === rawInput;
  });
  if (!user) {
    return res.json({
      ok: true,
      channel: 'email',
      message: 'إذا كان الحساب مرتبطاً ببريد إلكتروني تم إرسال رمز الاستعادة.',
    });
  }
  const targetEmail = String(user.email || (user.phone_or_email && user.phone_or_email.includes('@') ? user.phone_or_email : '') || '').trim().toLowerCase();
  if (!targetEmail) {
    return res.status(400).json({
      error: 'هذا الحساب لا يملك بريداً إلكترونياً مسجلاً لاستعادة كلمة المرور.',
    });
  }
  const rawToken = crypto.randomBytes(24).toString('hex');
  const tokenHash = crypto.createHash('sha256').update(rawToken).digest('hex');
  db.passwordResets.push({
    user_id: user.id,
    token_hash: tokenHash,
    expires_at_ms: Date.now() + 30 * 60 * 1000,
    used_at: null,
  });
  await saveAllState();

  let mailStatus = { delivered: false, channel: 'email' };
  try {
    mailStatus = await sendPasswordResetEmail({
      toEmail: targetEmail,
      userName: user.name,
      resetToken: rawToken,
    });
  } catch (err) {
    console.error('Password reset email error:', err.message);
  }

  return res.json({
    ok: true,
    channel: 'email',
    email_delivered: Boolean(mailStatus.delivered),
    message: mailStatus.delivered
      ? 'تم إرسال رمز الاستعادة إلى بريدك الإلكتروني (صالح لمدة 30 دقيقة).'
      : 'تم إنشاء رمز الاستعادة؛ اضبط إعدادات البريد (SMTP/Webhook) لإرساله تلقائياً.',
    reset_token: process.env.EXPOSE_RESET_TOKEN === 'true' ? rawToken : undefined,
  });
});

app.post('/api/auth/reset-password', async (req, res) => {
  const { token, new_password } = req.body || {};
  if (!token || !new_password || String(new_password).length < 8) {
    return res.status(400).json({ error: 'رمز الاستعادة وكلمة المرور الجديدة (8 أحرف فأكثر) مطلوبة.' });
  }
  const tokenHash = crypto.createHash('sha256').update(String(token)).digest('hex');
  const rec = db.passwordResets.find((r) => r.token_hash === tokenHash && !r.used_at && Date.now() < r.expires_at_ms);
  if (!rec) {
    return res.status(400).json({ error: 'رمز الاستعادة غير صالح أو منتهي.' });
  }
  const user = db.users.find((u) => u.id === rec.user_id);
  if (!user) {
    return res.status(404).json({ error: 'المستخدم غير موجود.' });
  }
  user.password_hash = hashPassword(String(new_password));
  user.token_version = Number(user.token_version || 1) + 1;
  user.updated_at = new Date().toISOString();
  rec.used_at = new Date().toISOString();
  await saveAllState();
  return res.json({ ok: true, message: 'تم تحديث كلمة المرور وإبطال الجلسات السابقة.' });
});

app.use('/api', attachActor);

app.post('/api/auth/logout', async (req, res) => {
  const user = db.users.find((u) => u.id === req.actor.id);
  if (user) {
    user.token_version = Number(user.token_version || 1) + 1;
    user.updated_at = new Date().toISOString();
    await saveAllState();
  }
  return res.json({ ok: true });
});

app.get('/api/workspace/bootstrap', (req, res) => {
  const { role, storeId, id: actorId } = req.actor;
  const visibleStores =
    role === 'store' ? db.stores.filter((s) => s.id === storeId) : db.stores;
  const visibleUsers = isAdminOrAbove(req.actor) ? db.users.map(sanitizeUser) : [];
  const visibleOrders = isAdminOrAbove(req.actor)
    ? db.orders
    : role === 'store'
      ? db.orders.filter((o) => o.store_id === storeId)
      : db.orders.filter((o) => o.created_by === actorId);
  const visibleStudies = isAdminOrAbove(req.actor)
    ? db.studies
    : db.studies.filter((s) => s.created_by === actorId);

  res.json({
    users: visibleUsers,
    stores: visibleStores,
    orders: visibleOrders,
    studies: visibleStudies,
  });
});

app.post('/api/admin/users/upsert', async (req, res) => {
  if (!isAdminOrAbove(req.actor)) {
    return res.status(403).json({ error: 'إدارة المستخدمين مقتصرة على الأدمن والسوبر أدمن.' });
  }
  const incoming = req.body || {};
  const targetRole = String(incoming.role || 'user').toLowerCase();
  if (!VALID_ROLES.has(targetRole)) {
    return res.status(400).json({ error: 'دور المستخدم غير صالح.' });
  }
  const existing = db.users.find((u) => u.id === incoming.id);
  if (!isSuperAdmin(req.actor)) {
    if (
      targetRole === 'super_admin' ||
      targetRole === 'admin' ||
      (existing && (existing.role === 'super_admin' || existing.role === 'admin'))
    ) {
      return res.status(403).json({ error: 'تعديل حسابات admin أو super_admin مقتصر على السوبر أدمن.' });
    }
  }
  const nextActive = incoming.is_active !== undefined ? Boolean(incoming.is_active) : (existing ? existing.is_active !== false : true);
  const roleOrActiveChanged = existing && (existing.role !== targetRole || existing.is_active !== nextActive);
  const record = {
    ...(existing || {}),
    id: incoming.id || (existing ? existing.id : `usr_${crypto.randomBytes(6).toString('hex')}`),
    name: String(incoming.name || (existing && existing.name) || '').trim(),
    phone_or_email: String(incoming.phone_or_email || (existing && existing.phone_or_email) || '').trim().toLowerCase(),
    email: String(incoming.email || (existing && existing.email) || '').trim().toLowerCase(),
    phone: String(incoming.phone || (existing && existing.phone) || '').trim(),
    source: incoming.source || (existing && existing.source) || (targetRole === 'customer' ? 'sam_calc' : 'admin_sam'),
    role: targetRole,
    is_active: nextActive,
    token_version: roleOrActiveChanged ? Number(existing.token_version || 1) + 1 : Number((existing && existing.token_version) || 1),
    permissions: Array.isArray(incoming.permissions) ? incoming.permissions.map(String) : (existing ? existing.permissions : []),
    store_id: incoming.store_id !== undefined ? (incoming.store_id || null) : (existing ? existing.store_id : null),
    password_hash: incoming.password
      ? hashPassword(String(incoming.password))
      : (existing ? existing.password_hash : hashPassword(crypto.randomBytes(12).toString('hex'))),
    updated_at: new Date().toISOString(),
  };
  if (!record.name || !record.phone_or_email) {
    return res.status(400).json({ error: 'الاسم والبريد/الهاتف مطلوبان.' });
  }
  const idx = db.users.findIndex((u) => u.id === record.id);
  if (idx >= 0) db.users[idx] = record;
  else db.users.push(record);
  recordAudit({
    actor: req.actor,
    actionType: 'user_upsert',
    summary: `تحديث/إضافة مستخدم ${record.name} بدور ${record.role}`,
    targetId: record.id,
  });
  await saveAllState();
  return res.json({ ok: true, user: sanitizeUser(record) });
});

app.patch('/api/admin/users/:id/role', async (req, res) => {
  if (!isAdminOrAbove(req.actor)) {
    return res.status(403).json({ error: 'إدارة الصلاحيات مقتصرة على الأدمن والسوبر أدمن.' });
  }
  const existing = db.users.find((u) => u.id === String(req.params.id || ''));
  if (!existing) return res.status(404).json({ error: 'المستخدم غير موجود.' });
  const body = req.body || {};
  const nextRole = String(body.role || existing.role || 'user').toLowerCase();
  if (!VALID_ROLES.has(nextRole)) {
    return res.status(400).json({ error: 'الدور غير صالح.' });
  }
  if (!isSuperAdmin(req.actor) && (nextRole === 'super_admin' || nextRole === 'admin' || existing.role === 'super_admin' || existing.role === 'admin')) {
    return res.status(403).json({ error: 'تعديل صلاحيات admin أو super_admin مقتصر على السوبر أدمن.' });
  }
  const prevRole = existing.role;
  const prevActive = existing.is_active;
  existing.role = nextRole;
  if (Array.isArray(body.permissions)) existing.permissions = body.permissions.map(String);
  if (typeof body.is_active === 'boolean') existing.is_active = body.is_active;
  if (body.store_id !== undefined) existing.store_id = body.store_id || null;
  if (prevRole !== existing.role || prevActive !== existing.is_active) {
    existing.token_version = Number(existing.token_version || 1) + 1;
  }
  existing.updated_at = new Date().toISOString();
  recordAudit({
    actor: req.actor,
    actionType: 'user_role_updated',
    summary: `تغيير صلاحيات ${existing.name} إلى ${existing.role}`,
    targetId: existing.id,
  });
  await saveAllState();
  return res.json({ ok: true, user: sanitizeUser(existing) });
});

app.post('/api/stores', async (req, res) => {
  const { role, storeId } = req.actor;
  if (!isAdminOrAbove(req.actor) && !hasPerm(req.actor, 'manage_stores')) {
    return res.status(403).json({ error: 'لا تملك صلاحية إدارة المتاجر.' });
  }
  const store = req.body || {};
  if (!store.id || !store.name) {
    return res.status(400).json({ error: 'معرّف المتجر واسمه مطلوبان.' });
  }
  if (role === 'store' && store.id !== storeId) {
    return res.status(403).json({ error: 'يمكن لمدير المتجر تعديل متجره فقط.' });
  }
  const record = {
    id: String(store.id),
    name: String(store.name).trim(),
    city_or_branch: String(store.city_or_branch || store.city || '').trim(),
    manager_name: String(store.manager_name || '').trim(),
    is_active: store.is_active !== false,
    orders_count: Number(store.orders_count || 0),
    updated_at: new Date().toISOString(),
  };
  const idx = db.stores.findIndex((s) => s.id === record.id);
  if (idx >= 0) db.stores[idx] = { ...db.stores[idx], ...record };
  else db.stores.push(record);
  await saveAllState();
  return res.json({ ok: true, store: record });
});

app.delete('/api/stores/:storeId', async (req, res) => {
  if (!isAdminOrAbove(req.actor)) {
    return res.status(403).json({ error: 'حذف المتاجر مقتصر على الأدمن والسوبر أدمن.' });
  }
  const targetId = String(req.params.storeId || '');
  const idx = db.stores.findIndex((s) => s.id === targetId);
  if (idx < 0) return res.status(404).json({ error: 'المتجر غير موجود.' });
  const hasLinkedOrders = db.orders.some((o) => o.store_id === targetId);
  if (hasLinkedOrders && String(req.query.force || '') !== 'true') {
    return res.status(409).json({
      error: 'لا يمكن حذف متجر مرتبط بطلبات. أوقف المتجر أو مرّر ?force=true للأدمن فقط.',
    });
  }
  db.stores.splice(idx, 1);
  await saveAllState();
  return res.json({ ok: true });
});

app.get('/api/stores/:storeId/products', (req, res) => {
  const targetStoreId = String(req.params.storeId || '');
  if (req.actor.role === 'store' && req.actor.storeId !== targetStoreId) {
    return res.status(403).json({ error: 'غير مصرح بالوصول لمنتجات متجر آخر.' });
  }
  const products = db.products.filter((p) => p.store_id === targetStoreId);
  return res.json({ products });
});

app.post('/api/stores/:storeId/products', async (req, res) => {
  const targetStoreId = String(req.params.storeId || '');
  if (!isAdminOrAbove(req.actor) && !(req.actor.role === 'store' && req.actor.storeId === targetStoreId)) {
    return res.status(403).json({ error: 'غير مصرح بإضافة أو تعديل منتجات هذا المتجر.' });
  }
  const body = req.body || {};
  const prodId = String(body.id || `prd_${crypto.randomBytes(5).toString('hex')}`);
  const existing = db.products.find((p) => p.id === prodId);
  if (existing && existing.store_id !== targetStoreId) {
    return res.status(409).json({ error: 'معرّف المنتج مستخدم في متجر آخر.' });
  }
  const price = Number(body.price);
  const stock = Number(body.stock ?? 0);
  if (!Number.isFinite(price) || price < 0 || !Number.isFinite(stock) || stock < 0) {
    return res.status(400).json({ error: 'السعر والمخزون يجب أن يكونا أرقاما غير سالبة.' });
  }
  const record = {
    id: prodId,
    store_id: targetStoreId,
    name: String(body.name || '').trim(),
    category: String(body.category || 'general').trim(),
    price,
    stock: Math.floor(stock),
    is_active: body.is_active !== false,
    updated_at: new Date().toISOString(),
  };
  const idx = db.products.findIndex((p) => p.id === prodId);
  if (idx >= 0) db.products[idx] = record;
  else db.products.push(record);
  await saveAllState();
  return res.json({ ok: true, product: record });
});

app.get('/api/orders', (req, res) => {
  const { role, storeId, id: actorId } = req.actor;
  if (isAdminOrAbove(req.actor)) return res.json({ orders: db.orders });
  if (role === 'store') {
    return res.json({ orders: db.orders.filter((o) => o.store_id === storeId) });
  }
  return res.json({ orders: db.orders.filter((o) => o.created_by === actorId) });
});

app.post('/api/orders', async (req, res) => {
  const body = req.body || {};
  const orderId = String(body.id || '').trim();
  const existingIdx = orderId ? db.orders.findIndex((o) => o.id === orderId) : -1;

  if (existingIdx >= 0) {
    const existing = db.orders[existingIdx];
    const canModify =
      isAdminOrAbove(req.actor) ||
      (req.actor.role === 'store' && existing.store_id === req.actor.storeId);
    if (!canModify) {
      return res.status(403).json({ error: 'لا تملك صلاحية تعديل هذا الطلب.' });
    }
    const nextStatus = String(body.status || existing.status).toLowerCase();
    if (!VALID_ORDER_STATUSES.has(nextStatus)) {
      return res.status(400).json({ error: 'حالة الطلب غير صالحة.' });
    }
    existing.status = nextStatus;
    existing.updated_at = new Date().toISOString();
    await saveAllState();
    return res.json({ ok: true, order: existing });
  }

  const storeId = String(body.store_id || '').trim();
  const store = db.stores.find((s) => s.id === storeId);
  if (!store) {
    return res.status(400).json({ error: 'المتجر المحدد غير موجود.' });
  }

  let computedTotal = 0;
  if (Array.isArray(body.items) && body.items.length > 0) {
    for (const item of body.items) {
      const qty = Math.max(1, Number(item.qty || 1));
      const prod = db.products.find((p) => p.id === item.product_id && p.store_id === storeId);
      if (prod) {
        computedTotal += Number(prod.price) * qty;
      } else {
        const fallbackUnit = Math.max(0, Number(item.unit_price || 0));
        computedTotal += fallbackUnit * qty;
      }
    }
  } else {
    computedTotal = Math.max(0, Number(body.total_amount || 0));
  }

  const record = {
    id: orderId || `ord_${crypto.randomBytes(6).toString('hex')}`,
    store_id: store.id,
    store_name: store.name,
    requester_name: String(body.requester_name || req.actor.name || '').trim(),
    linked_study_id: body.linked_study_id ? String(body.linked_study_id) : null,
    total_amount: computedTotal,
    status: 'pending',
    created_by: req.actor.id,
    created_at: new Date().toISOString(),
    updated_at: new Date().toISOString(),
  };
  db.orders.unshift(record);
  store.orders_count = Number(store.orders_count || 0) + 1;
  await saveAllState();
  return res.status(201).json({ ok: true, order: record });
});

app.delete('/api/orders/:orderId', async (req, res) => {
  if (!isAdminOrAbove(req.actor)) {
    return res.status(403).json({ error: 'حذف الطلبات مقتصر على الأدمن والسوبر أدمن.' });
  }
  const targetId = String(req.params.orderId || '');
  const idx = db.orders.findIndex((o) => o.id === targetId);
  if (idx < 0) return res.status(404).json({ error: 'الطلب غير موجود.' });
  const order = db.orders[idx];
  if (order.status === 'completed' && String(req.query.force || '') !== 'true') {
    return res.status(409).json({
      error: 'لا يمكن حذف طلب مكتمل إلا بتمرير ?force=true للأدمن.',
    });
  }
  db.orders.splice(idx, 1);
  await saveAllState();
  return res.json({ ok: true });
});

app.get('/api/studies', (req, res) => {
  if (isAdminOrAbove(req.actor)) return res.json({ studies: db.studies });
  return res.json({ studies: db.studies.filter((s) => s.created_by === req.actor.id) });
});

app.post('/api/studies', async (req, res) => {
  const body = req.body || {};
  const id = String(body.id || `study_${Date.now()}`);
  const notes = String(body.notes ?? body.summary_notes ?? '').trim();
  const record = {
    id,
    title: String(body.title || 'دراسة منظومة شمسية').trim(),
    study_type: String(body.study_type || 'home').trim(),
    estimated_total: Math.max(0, Number(body.estimated_total || 0)),
    notes,
    created_by: req.actor.id,
    created_at: new Date().toISOString(),
  };
  const idx = db.studies.findIndex((s) => s.id === id);
  if (idx >= 0) {
    if (!isAdminOrAbove(req.actor) && db.studies[idx].created_by !== req.actor.id) {
      return res.status(403).json({ error: 'لا تملك صلاحية تعديل هذه الدراسة.' });
    }
    db.studies[idx] = { ...db.studies[idx], ...record };
  } else {
    db.studies.unshift(record);
  }
  await saveAllState();
  return res.status(201).json({ ok: true, study: record });
});

app.delete('/api/studies/:studyId', async (req, res) => {
  const idx = db.studies.findIndex((s) => s.id === String(req.params.studyId || ''));
  if (idx < 0) return res.status(404).json({ error: 'الدراسة غير موجودة.' });
  if (!isAdminOrAbove(req.actor) && db.studies[idx].created_by !== req.actor.id) {
    return res.status(403).json({ error: 'لا تملك صلاحية حذف هذه الدراسة.' });
  }
  db.studies.splice(idx, 1);
  await saveAllState();
  return res.json({ ok: true });
});

app.post('/api/workspace/sync', async (req, res) => {
  if (!isAdminOrAbove(req.actor)) {
    return res.status(403).json({ error: 'المزامنة مقتصرة على الأدمن والسوبر أدمن.' });
  }
  const { stores, orders, studies } = req.body || {};
  if (Array.isArray(stores) && stores.length > 0) {
    for (const s of stores) {
      if (!s || !s.id) continue;
      const idx = db.stores.findIndex((x) => x.id === s.id);
      if (idx >= 0) db.stores[idx] = { ...db.stores[idx], ...s };
      else db.stores.push(s);
    }
  }
  if (Array.isArray(orders) && orders.length > 0) {
    for (const o of orders) {
      if (!o || !o.id) continue;
      const idx = db.orders.findIndex((x) => x.id === o.id);
      if (idx >= 0) db.orders[idx] = { ...db.orders[idx], ...o };
      else db.orders.push(o);
    }
  }
  if (Array.isArray(studies) && studies.length > 0) {
    for (const st of studies) {
      if (!st || !st.id) continue;
      const idx = db.studies.findIndex((x) => x.id === st.id);
      if (idx >= 0) db.studies[idx] = { ...db.studies[idx], ...st };
      else db.studies.push(st);
    }
  }
  await saveAllState();
  return res.json({ ok: true });
});

app.get('/api/audit-logs', (req, res) => {
  if (!isAdminOrAbove(req.actor)) {
    return res.status(403).json({ error: 'عرض سجل العمليات مقتصر على الإدارة.' });
  }
  const limit = Math.min(500, Math.max(1, Number(req.query.limit || 150)));
  const appName = String(req.query.app_name || '');
  const list = appName && appName !== 'all'
    ? db.auditLogs.filter((l) => l.app_name === appName)
    : db.auditLogs;
  return res.json({ logs: list.slice(0, limit) });
});

app.post('/api/audit-logs', async (req, res) => {
  const b = req.body || {};
  const actionType = String(b.action_type || 'event').slice(0, 64);
  const summary = String(b.summary || '').trim();
  if (!summary) return res.status(400).json({ error: 'ملخص العملية مطلوب.' });
  const allowedApp = b.app_name === 'sam_calc' ? 'sam_calc' : 'admin_sam';
  recordAudit({
    appName: allowedApp,
    actor: req.actor,
    actionType,
    summary,
    targetId: b.target_id ? String(b.target_id).slice(0, 64) : null,
    success: b.success !== false,
  });
  await saveAllState();
  return res.status(201).json({ ok: true });
});

if (require.main === module) {
  initStorage().then(() => {
    app.listen(PORT, () => {
      console.log(`Sam Energy Backend listening on port ${PORT}`);
    });
  });
}

module.exports = { app, initStorage, db, signJwt, verifyJwt };
