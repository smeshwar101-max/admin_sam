const express = require('express');
const crypto = require('crypto');
const { Pool } = require('pg');

const app = express();
app.use(express.json({ limit: '2mb' }));

const DATABASE_URL = process.env.DATABASE_URL;
if (!DATABASE_URL) {
  console.error('Missing DATABASE_URL environment variable.');
  process.exit(1);
}

const isLocalDb =
  DATABASE_URL.includes('localhost') ||
  DATABASE_URL.includes('127.0.0.1') ||
  DATABASE_URL.includes('sslmode=disable');

const pool = new Pool({
  connectionString: DATABASE_URL,
  ssl: isLocalDb ? false : { rejectUnauthorized: false },
});

const IS_PROD = process.env.NODE_ENV === 'production';
const JWT_SECRET = process.env.JWT_SECRET;

if (!JWT_SECRET || (IS_PROD && JWT_SECRET === 'dev_secret_change_me_in_prod')) {
  console.error('FATAL: JWT_SECRET must be set to a strong secret in environment variables.');
  process.exit(1);
}

const EFFECTIVE_JWT_SECRET = JWT_SECRET;
const ALLOW_DEV_HEADERS = process.env.ALLOW_DEV_HEADERS === 'true' && !IS_PROD;

// Rate limiter for login attempts
const loginAttempts = new Map();
const LOGIN_WINDOW_MS = 15 * 60 * 1000;
const MAX_LOGIN_ATTEMPTS = 10;

function rateLimitLogin(req, res, next) {
  const ip = req.ip || req.socket?.remoteAddress || 'unknown';
  const now = Date.now();
  const entry = loginAttempts.get(ip) || { count: 0, resetAt: now + LOGIN_WINDOW_MS };

  if (now > entry.resetAt) {
    entry.count = 0;
    entry.resetAt = now + LOGIN_WINDOW_MS;
  }

  entry.count += 1;
  loginAttempts.set(ip, entry);

  if (entry.count > MAX_LOGIN_ATTEMPTS) {
    return res.status(429).json({ error: 'تم تجاوز الحد المسموح لمحاولات الدخول. حاول لاحقاً.' });
  }
  return next();
}

function timingSafeEqualStr(a, b) {
  const bufA = Buffer.from(String(a || ''), 'utf8');
  const bufB = Buffer.from(String(b || ''), 'utf8');
  if (bufA.length !== bufB.length) return false;
  return crypto.timingSafeEqual(bufA, bufB);
}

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
    .createHmac('sha256', EFFECTIVE_JWT_SECRET)
    .update(`${headerB64}.${payloadB64}`)
    .digest('base64url');
  return `${headerB64}.${payloadB64}.${sigB64}`;
}

function verifyJwt(token) {
  if (!token || typeof token !== 'string') return null;
  const parts = token.split('.');
  if (parts.length !== 3) return null;
  const [headerB64, payloadB64, sigB64] = parts;
  try {
    const header = JSON.parse(Buffer.from(headerB64, 'base64url').toString('utf8'));
    if (header.alg !== 'HS256') return null;
    const expectedSig = crypto
      .createHmac('sha256', EFFECTIVE_JWT_SECRET)
      .update(`${headerB64}.${payloadB64}`)
      .digest('base64url');
    if (!timingSafeEqualStr(sigB64, expectedSig)) return null;
    const payload = JSON.parse(Buffer.from(payloadB64, 'base64url').toString('utf8'));
    if (payload.exp && Math.floor(Date.now() / 1000) >= payload.exp) return null;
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

function normalizePermissions(perms) {
  if (Array.isArray(perms)) return perms.map(String);
  if (typeof perms === 'string') {
    try {
      const parsed = JSON.parse(perms);
      return Array.isArray(parsed) ? parsed.map(String) : [];
    } catch {
      return [];
    }
  }
  return [];
}

function mapUserRow(row) {
  return {
    id: row.id,
    name: row.name,
    phone_or_email: row.phone_or_email,
    password_hash: row.password_hash,
    role: row.role,
    is_active: Boolean(row.is_active),
    token_version: Number(row.token_version || 0),
    permissions: normalizePermissions(row.permissions),
    store_id: row.store_id || null,
    updated_at: row.updated_at,
  };
}

function mapStoreRow(row) {
  return {
    id: row.id,
    name: row.name,
    city_or_branch: row.city_or_branch,
    manager_name: row.manager_name,
    is_active: Boolean(row.is_active),
    orders_count: Number(row.orders_count || 0),
    updated_at: row.updated_at,
  };
}

function mapProductRow(row) {
  return {
    id: row.id,
    store_id: row.store_id,
    name: row.name,
    category: row.category,
    price: Number(row.price || 0),
    stock: Number(row.stock || 0),
    is_active: Boolean(row.is_active),
    updated_at: row.updated_at,
  };
}

function mapStudyRow(row) {
  return {
    id: row.id,
    title: row.title,
    study_type: row.study_type,
    estimated_total: Number(row.estimated_total || 0),
    notes: row.notes || '',
    created_by: row.created_by || null,
    created_at: row.created_at,
  };
}

function mapOrderRow(row) {
  return {
    id: row.id,
    store_id: row.store_id,
    store_name: row.store_name,
    requester_id: row.requester_id || null,
    requester_name: row.requester_name,
    linked_study_id: row.linked_study_id || null,
    total_amount: Number(row.total_amount || 0),
    status: row.status || 'pending',
    created_at: row.created_at,
  };
}

function mapAuditLogRow(row) {
  return {
    id: row.id,
    timestamp: row.created_at,
    app_name: row.app_name,
    actor_id: row.actor_id,
    actor_name: row.actor_name,
    actor_role: row.actor_role,
    action_type: row.action_type,
    summary: row.summary,
    target_id: row.target_id || null,
    success: Boolean(row.success),
  };
}

async function recordAuditLog({
  appName,
  actorId,
  actorName,
  actorRole,
  actionType,
  summary,
  targetId = null,
  success = true,
  timestamp = null,
}) {
  const id = `log_${Date.now()}_${crypto.randomBytes(4).toString('hex')}`;
  const createdAt =
    timestamp && !Number.isNaN(Date.parse(timestamp))
      ? new Date(timestamp).toISOString()
      : new Date().toISOString();

  const res = await pool.query(
    `INSERT INTO audit_logs
       (id, created_at, app_name, actor_id, actor_name, actor_role, action_type, summary, target_id, success)
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)
     RETURNING *`,
    [
      id,
      createdAt,
      String(appName || 'backend').slice(0, 40),
      String(actorId || 'unknown').slice(0, 64),
      String(actorName || 'مستخدم غير معروف').slice(0, 160),
      String(actorRole || 'unknown').slice(0, 32),
      String(actionType || 'event').slice(0, 64),
      String(summary || '').slice(0, 500),
      targetId ? String(targetId).slice(0, 120) : null,
      Boolean(success),
    ]
  );
  return mapAuditLogRow(res.rows[0]);
}

async function initDatabase() {
  await pool.query(`
    CREATE TABLE IF NOT EXISTS stores (
      id VARCHAR(64) PRIMARY KEY,
      name VARCHAR(160) NOT NULL,
      city_or_branch VARCHAR(160) NOT NULL,
      manager_name VARCHAR(160) NOT NULL,
      is_active BOOLEAN NOT NULL DEFAULT TRUE,
      orders_count INTEGER NOT NULL DEFAULT 0,
      updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    );

    CREATE TABLE IF NOT EXISTS users (
      id VARCHAR(64) PRIMARY KEY,
      name VARCHAR(160) NOT NULL,
      phone_or_email VARCHAR(160) NOT NULL UNIQUE,
      password_hash TEXT NOT NULL DEFAULT '',
      role VARCHAR(32) NOT NULL CHECK (role IN ('super_admin', 'admin', 'supervisor', 'store', 'user', 'customer')),
      is_active BOOLEAN NOT NULL DEFAULT TRUE,
      token_version INTEGER NOT NULL DEFAULT 0,
      permissions JSONB NOT NULL DEFAULT '[]'::jsonb,
      store_id VARCHAR(64) REFERENCES stores(id) ON DELETE SET NULL,
      updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    );

    CREATE INDEX IF NOT EXISTS idx_users_role ON users(role);
    CREATE INDEX IF NOT EXISTS idx_users_store_id ON users(store_id);

    CREATE TABLE IF NOT EXISTS store_products (
      id VARCHAR(64) PRIMARY KEY,
      store_id VARCHAR(64) NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
      name VARCHAR(180) NOT NULL,
      category VARCHAR(64) NOT NULL DEFAULT 'general',
      price NUMERIC(14, 2) NOT NULL CHECK (price >= 0),
      stock INTEGER NOT NULL DEFAULT 0 CHECK (stock >= 0),
      is_active BOOLEAN NOT NULL DEFAULT TRUE,
      updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    );

    CREATE INDEX IF NOT EXISTS idx_store_products_store_id ON store_products(store_id);

    CREATE TABLE IF NOT EXISTS studies (
      id VARCHAR(64) PRIMARY KEY,
      title VARCHAR(200) NOT NULL,
      study_type VARCHAR(32) NOT NULL,
      estimated_total NUMERIC(14, 2) NOT NULL DEFAULT 0,
      notes TEXT NOT NULL DEFAULT '',
      created_by VARCHAR(64) REFERENCES users(id) ON DELETE SET NULL,
      created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    );

    CREATE INDEX IF NOT EXISTS idx_studies_created_by ON studies(created_by);

    CREATE TABLE IF NOT EXISTS orders (
      id VARCHAR(64) PRIMARY KEY,
      store_id VARCHAR(64) NOT NULL REFERENCES stores(id) ON DELETE RESTRICT,
      store_name VARCHAR(160) NOT NULL,
      requester_id VARCHAR(64) REFERENCES users(id) ON DELETE SET NULL,
      requester_name VARCHAR(160) NOT NULL,
      linked_study_id VARCHAR(64) REFERENCES studies(id) ON DELETE SET NULL,
      total_amount NUMERIC(14, 2) NOT NULL DEFAULT 0,
      status VARCHAR(32) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'confirmed', 'completed', 'cancelled')),
      created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    );

    CREATE INDEX IF NOT EXISTS idx_orders_store_id ON orders(store_id);
    CREATE INDEX IF NOT EXISTS idx_orders_requester_id ON orders(requester_id);

    CREATE TABLE IF NOT EXISTS audit_logs (
      id VARCHAR(80) PRIMARY KEY,
      created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      app_name VARCHAR(40) NOT NULL,
      actor_id VARCHAR(64) NOT NULL,
      actor_name VARCHAR(160) NOT NULL,
      actor_role VARCHAR(32) NOT NULL,
      action_type VARCHAR(64) NOT NULL,
      summary TEXT NOT NULL,
      target_id VARCHAR(120),
      success BOOLEAN NOT NULL DEFAULT TRUE
    );

    CREATE INDEX IF NOT EXISTS idx_audit_logs_created_at ON audit_logs(created_at DESC);
    CREATE INDEX IF NOT EXISTS idx_audit_logs_app_created ON audit_logs(app_name, created_at DESC);
    CREATE INDEX IF NOT EXISTS idx_audit_logs_actor_id ON audit_logs(actor_id);
  `);

  await pool.query(`
    ALTER TABLE users ADD COLUMN IF NOT EXISTS token_version INTEGER NOT NULL DEFAULT 0;
    ALTER TABLE orders ADD COLUMN IF NOT EXISTS requester_id VARCHAR(64) REFERENCES users(id) ON DELETE SET NULL;
    ALTER TABLE users DROP CONSTRAINT IF EXISTS users_role_check;
    ALTER TABLE users ADD CONSTRAINT users_role_check
      CHECK (role IN ('super_admin', 'admin', 'supervisor', 'store', 'user', 'customer'));
  `);

  if (process.env.SEED_SUPER_ADMIN_EMAIL && process.env.SEED_SUPER_ADMIN_PASSWORD) {
    const email = String(process.env.SEED_SUPER_ADMIN_EMAIL).trim().toLowerCase();
    const existing = await pool.query(
      'SELECT id FROM users WHERE LOWER(phone_or_email) = $1 LIMIT 1',
      [email]
    );
    if (existing.rows.length === 0) {
      const permissions = [
        'manage_users',
        'manage_stores',
        'create_store',
        'manage_orders',
        'manage_products',
        'manage_own_products',
        'edit_prices',
        'create_study',
        'submit_order',
      ];
      await pool.query(
        `INSERT INTO users (id, name, phone_or_email, password_hash, role, is_active, permissions, store_id)
         VALUES ($1, $2, $3, $4, 'super_admin', TRUE, $5::jsonb, NULL)
         ON CONFLICT (id) DO NOTHING`,
        [
          'usr_super_admin_01',
          process.env.SEED_SUPER_ADMIN_NAME || 'Super Admin',
          email,
          hashPassword(String(process.env.SEED_SUPER_ADMIN_PASSWORD)),
          JSON.stringify(permissions),
        ]
      );
    }
  }
}

// Healthcheck (public)
app.get('/health', async (_req, res) => {
  try {
    await pool.query('SELECT 1');
    res.json({ ok: true, db: 'postgres' });
  } catch (err) {
    res.status(500).json({ ok: false, error: err.message });
  }
});

// Public route: Register customer account
app.post('/api/auth/register', rateLimitLogin, async (req, res) => {
  try {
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

    const candidates = [identifier];
    if (cleanEmail) candidates.push(cleanEmail);
    if (cleanPhone) candidates.push(cleanPhone.toLowerCase());

    const dup = await pool.query(
      'SELECT id FROM users WHERE LOWER(phone_or_email) = ANY($1::text[]) LIMIT 1',
      [candidates]
    );
    if (dup.rows.length > 0) {
      return res.status(409).json({ error: 'هذا الحساب مسجل مسبقاً.' });
    }

    const id = `usr_${crypto.randomBytes(6).toString('hex')}`;
    const permissions = ['create_study', 'submit_order'];
    const passwordHash = hashPassword(String(password));

    const inserted = await pool.query(
      `INSERT INTO users (id, name, phone_or_email, password_hash, role, is_active, permissions, store_id)
       VALUES ($1, $2, $3, $4, 'customer', TRUE, $5::jsonb, NULL)
       RETURNING *`,
      [id, cleanName, identifier, passwordHash, JSON.stringify(permissions)]
    );

    const user = mapUserRow(inserted.rows[0]);
    const token = signJwt({
      sub: user.id,
      role: user.role,
      storeId: null,
      tv: user.token_version,
    });

    try {
      await recordAuditLog({
        appName: 'sam_calculator',
        actorId: user.id,
        actorName: user.name,
        actorRole: user.role,
        actionType: 'registerSuccess',
        summary: `إنشاء حساب جديد (${user.phone_or_email}).`,
        targetId: user.id,
        success: true,
      });
    } catch (_) {}

    return res.status(201).json({
      token,
      user: sanitizeUser(user),
    });
  } catch (err) {
    console.error('Register error:', err);
    return res.status(500).json({ error: 'حدث خطأ أثناء إنشاء الحساب.' });
  }
});

// Public route: Login
app.post('/api/auth/login', rateLimitLogin, async (req, res) => {
  try {
    const { phone_or_email, password } = req.body || {};
    const identifier = String(phone_or_email || '').trim().toLowerCase();
    if (!identifier || !password) {
      return res.status(400).json({ error: 'يرجى إدخال البريد/الهاتف وكلمة المرور.' });
    }

    const result = await pool.query(
      'SELECT * FROM users WHERE LOWER(phone_or_email) = $1 LIMIT 1',
      [identifier]
    );
    if (result.rows.length === 0) {
      try {
        await recordAuditLog({
          appName: 'backend',
          actorId: identifier,
          actorName: identifier,
          actorRole: 'unauthenticated',
          actionType: 'loginFailed',
          summary: `محاولة دخول فاشلة لحساب غير موجود (${identifier}).`,
          targetId: identifier,
          success: false,
        });
      } catch (_) {}
      return res.status(401).json({ error: 'بيانات الدخول غير صحيحة.' });
    }

    const user = mapUserRow(result.rows[0]);
    if (!verifyPassword(String(password), user.password_hash)) {
      try {
        await recordAuditLog({
          appName: 'backend',
          actorId: user.id,
          actorName: user.name,
          actorRole: user.role,
          actionType: 'loginFailed',
          summary: `كلمة مرور غير صحيحة للحساب (${identifier}).`,
          targetId: user.id,
          success: false,
        });
      } catch (_) {}
      return res.status(401).json({ error: 'بيانات الدخول غير صحيحة.' });
    }

    if (!user.is_active) {
      try {
        await recordAuditLog({
          appName: 'backend',
          actorId: user.id,
          actorName: user.name,
          actorRole: user.role,
          actionType: 'loginFailed',
          summary: `محاولة دخول لحساب موقوف (${identifier}).`,
          targetId: user.id,
          success: false,
        });
      } catch (_) {}
      return res.status(403).json({ error: 'الحساب موقوف حالياً ولا يسمح بتسجيل الدخول.' });
    }

    const token = signJwt({
      sub: user.id,
      role: user.role,
      storeId: user.store_id || null,
      tv: user.token_version,
    });

    try {
      await recordAuditLog({
        appName: 'backend',
        actorId: user.id,
        actorName: user.name,
        actorRole: user.role,
        actionType: 'loginSuccess',
        summary: `تسجيل دخول ناجح (${user.phone_or_email}).`,
        targetId: user.id,
        success: true,
      });
    } catch (_) {}

    return res.json({ token, user: sanitizeUser(user) });
  } catch (err) {
    console.error('Login error:', err);
    return res.status(500).json({ error: 'حدث خطأ أثناء تسجيل الدخول.' });
  }
});

// Auth middleware for all protected /api routes
async function attachActor(req, res, next) {
  try {
    const authHeader = req.header('authorization') || '';
    if (authHeader.startsWith('Bearer ')) {
      const token = authHeader.slice(7).trim();
      const payload = verifyJwt(token);
      if (!payload || !payload.sub) {
        return res.status(401).json({ error: 'رمز الدخول (JWT) غير صالح أو منتهي الصلاحية.' });
      }

      const found = await pool.query(
        'SELECT id, name, phone_or_email, role, store_id, is_active, token_version FROM users WHERE id = $1 LIMIT 1',
        [String(payload.sub)]
      );
      if (found.rows.length === 0) {
        return res.status(401).json({ error: 'المستخدم غير موجود.' });
      }

      const dbUser = found.rows[0];
      if (!dbUser.is_active) {
        return res.status(403).json({ error: 'الحساب موقوف حالياً ولا يسمح بتنفيذ الطلب.' });
      }
      if (typeof payload.tv === 'number' && Number(dbUser.token_version || 0) !== payload.tv) {
        return res.status(401).json({ error: 'تم إبطال الجلسة. يرجى إعادة تسجيل الدخول.' });
      }

      req.actor = {
        id: String(dbUser.id),
        name: String(dbUser.name || dbUser.phone_or_email || 'مستخدم'),
        role: String(dbUser.role || 'customer').toLowerCase(),
        storeId: dbUser.store_id || null,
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
      req.actor = { id: userId, name: 'Dev Actor', role, storeId, isActive };
      return next();
    }

    return res.status(401).json({ error: 'يجب تسجيل الدخول وتمرير رمز Bearer JWT.' });
  } catch (err) {
    console.error('Auth middleware error:', err);
    return res.status(401).json({ error: 'فشل التحقق من الهوية.' });
  }
}

function isSuperAdmin(actor) {
  return actor.role === 'super_admin';
}

function isAdminOrAbove(actor) {
  return actor.role === 'super_admin' || actor.role === 'admin';
}

app.use('/api', attachActor);

// 0) Audit logs (POST from admin_sam / sam_calculator, GET for super_admin / admin)
app.post('/api/audit-logs', async (req, res) => {
  try {
    const body = req.body || {};
    const appName = String(body.app_name || body.appName || '').trim();
    const actionType = String(body.action_type || body.actionType || '').trim();
    const summary = String(body.summary || '').trim();

    if (!appName || !actionType || !summary) {
      return res.status(400).json({ error: 'حقول السجل مطلوبة (app_name, action_type, summary).' });
    }

    const entry = await recordAuditLog({
      appName,
      actorId: req.actor.id,
      actorName: req.actor.name,
      actorRole: req.actor.role,
      actionType,
      summary,
      targetId: body.target_id || body.targetId || null,
      success: body.success !== undefined ? Boolean(body.success) : true,
      timestamp: body.timestamp || null,
    });

    return res.status(201).json({ ok: true, entry });
  } catch (err) {
    console.error('Audit log POST error:', err);
    return res.status(500).json({ error: 'تعذر حفظ سجل العملية.' });
  }
});

app.get('/api/audit-logs', async (req, res) => {
  try {
    if (!isAdminOrAbove(req.actor)) {
      return res.status(403).json({ error: 'غير مصرح لك بقراءة سجل العمليات.' });
    }

    const limit = Math.min(Math.max(Number(req.query.limit) || 200, 1), 1000);
    const appName = String(req.query.app_name || req.query.appName || '').trim();

    const query = appName
      ? 'SELECT * FROM audit_logs WHERE app_name = $1 ORDER BY created_at DESC LIMIT $2'
      : 'SELECT * FROM audit_logs ORDER BY created_at DESC LIMIT $1';
    const params = appName ? [appName, limit] : [limit];

    const result = await pool.query(query, params);
    return res.json({ logs: result.rows.map(mapAuditLogRow) });
  } catch (err) {
    console.error('Audit log GET error:', err);
    return res.status(500).json({ error: 'تعذر جلب سجل العمليات.' });
  }
});

// 1) Bootstrap workspace data filtered by role & ownership
app.get('/api/workspace/bootstrap', async (req, res) => {
  try {
    const { id, role, storeId } = req.actor;
    const privileged = isAdminOrAbove(req.actor) || role === 'supervisor';

    const storesRes =
      role === 'store'
        ? await pool.query('SELECT * FROM stores WHERE id = $1 ORDER BY updated_at DESC', [storeId])
        : privileged
        ? await pool.query('SELECT * FROM stores ORDER BY updated_at DESC')
        : await pool.query('SELECT * FROM stores WHERE is_active = TRUE ORDER BY updated_at DESC');

    const usersRes = isAdminOrAbove(req.actor)
      ? await pool.query('SELECT * FROM users ORDER BY updated_at DESC')
      : { rows: [] };

    const ordersRes =
      role === 'store'
        ? await pool.query('SELECT * FROM orders WHERE store_id = $1 ORDER BY created_at DESC', [storeId])
        : privileged
        ? await pool.query('SELECT * FROM orders ORDER BY created_at DESC')
        : await pool.query('SELECT * FROM orders WHERE requester_id = $1 ORDER BY created_at DESC', [id]);

    const studiesRes = privileged
      ? await pool.query('SELECT * FROM studies ORDER BY created_at DESC')
      : await pool.query('SELECT * FROM studies WHERE created_by = $1 ORDER BY created_at DESC', [id]);

    res.json({
      users: usersRes.rows.map((r) => sanitizeUser(mapUserRow(r))),
      stores: storesRes.rows.map(mapStoreRow),
      orders: ordersRes.rows.map(mapOrderRow),
      studies: studiesRes.rows.map(mapStudyRow),
    });
  } catch (err) {
    console.error('Bootstrap error:', err);
    res.status(500).json({ error: 'تعذر تحميل بيانات مساحة العمل.' });
  }
});

// 2) Upsert user & permissions
app.post('/api/admin/users/upsert', async (req, res) => {
  try {
    if (!isAdminOrAbove(req.actor)) {
      return res.status(403).json({
        error: 'عذراً، إدارة المستخدمين والصلاحيات مقتصرة على الأدمن والسوبر أدمن فقط.',
      });
    }

    const incoming = req.body || {};
    if (!incoming.id || !incoming.name || !incoming.phone_or_email) {
      return res.status(400).json({ error: 'بيانات المستخدم غير مكتملة.' });
    }

    const targetRole = String(incoming.role || 'user').toLowerCase();
    const existingRes = await pool.query('SELECT * FROM users WHERE id = $1 LIMIT 1', [incoming.id]);
    const existing = existingRes.rows[0] ? mapUserRow(existingRes.rows[0]) : null;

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

    const passwordHash = incoming.password
      ? hashPassword(String(incoming.password))
      : existing
      ? existing.password_hash
      : '';

    const permissions = normalizePermissions(
      incoming.permissions !== undefined ? incoming.permissions : existing?.permissions || []
    );

    const isActive =
      incoming.is_active !== undefined
        ? Boolean(incoming.is_active)
        : incoming.isActive !== undefined
        ? Boolean(incoming.isActive)
        : existing
        ? existing.is_active
        : true;

    const bumpTokenVersion = existing && existing.is_active && !isActive ? 1 : 0;

    const storeId =
      incoming.store_id !== undefined
        ? incoming.store_id
        : incoming.storeId !== undefined
        ? incoming.storeId
        : existing?.store_id || null;

    const upserted = await pool.query(
      `INSERT INTO users (id, name, phone_or_email, password_hash, role, is_active, token_version, permissions, store_id, updated_at)
       VALUES ($1, $2, $3, $4, $5, $6, 0, $7::jsonb, $8, NOW())
       ON CONFLICT (id) DO UPDATE SET
         name = EXCLUDED.name,
         phone_or_email = EXCLUDED.phone_or_email,
         password_hash = CASE WHEN EXCLUDED.password_hash <> '' THEN EXCLUDED.password_hash ELSE users.password_hash END,
         role = EXCLUDED.role,
         is_active = EXCLUDED.is_active,
         token_version = users.token_version + $9,
         permissions = EXCLUDED.permissions,
         store_id = EXCLUDED.store_id,
         updated_at = NOW()
       RETURNING *`,
      [
        String(incoming.id),
        String(incoming.name).trim(),
        String(incoming.phone_or_email).trim().toLowerCase(),
        passwordHash,
        targetRole,
        isActive,
        JSON.stringify(permissions),
        storeId,
        bumpTokenVersion,
      ]
    );

    const saved = mapUserRow(upserted.rows[0]);
    res.json({ ok: true, user: sanitizeUser(saved) });
  } catch (err) {
    console.error('Upsert user error:', err);
    res.status(500).json({ error: 'تعذر حفظ بيانات المستخدم.' });
  }
});

// 3) Create/update store
app.post('/api/stores', async (req, res) => {
  try {
    const { role, storeId } = req.actor;
    const store = req.body || {};
    if (!store.id || !store.name) {
      return res.status(400).json({ error: 'معرّف واسم المتجر مطلوبان.' });
    }

    const existsRes = await pool.query('SELECT id FROM stores WHERE id = $1 LIMIT 1', [store.id]);
    const exists = existsRes.rows.length > 0;

    if (role === 'user' || role === 'customer' || role === 'supervisor') {
      return res.status(403).json({
        error: 'عذراً، هذا الدور يتيح الاطلاع على المتاجر فقط دون إضافة أو تعديل.',
      });
    }

    if (role === 'store' && (!exists || store.id !== storeId)) {
      return res.status(403).json({
        error: 'عذراً، يمكنك تعديل بيانات متجرك الخاص فقط.',
      });
    }

    const cityOrBranch = String(store.city_or_branch || store.city || 'غير محدد');
    const managerName = String(store.manager_name || store.managerName || 'غير محدد');
    const isActive =
      store.is_active !== undefined
        ? Boolean(store.is_active)
        : store.isActive !== undefined
        ? Boolean(store.isActive)
        : true;
    const ordersCount = Number(store.orders_count ?? store.ordersCount ?? 0);

    const upserted = await pool.query(
      `INSERT INTO stores (id, name, city_or_branch, manager_name, is_active, orders_count, updated_at)
       VALUES ($1, $2, $3, $4, $5, $6, NOW())
       ON CONFLICT (id) DO UPDATE SET
         name = EXCLUDED.name,
         city_or_branch = EXCLUDED.city_or_branch,
         manager_name = EXCLUDED.manager_name,
         is_active = EXCLUDED.is_active,
         orders_count = GREATEST(stores.orders_count, EXCLUDED.orders_count),
         updated_at = NOW()
       RETURNING *`,
      [String(store.id), String(store.name).trim(), cityOrBranch, managerName, isActive, ordersCount]
    );

    res.json({ ok: true, store: mapStoreRow(upserted.rows[0]) });
  } catch (err) {
    console.error('Upsert store error:', err);
    res.status(500).json({ error: 'تعذر حفظ بيانات المتجر.' });
  }
});

// 4) Store products & prices management
app.get('/api/stores/:storeId/products', async (req, res) => {
  try {
    const { role, storeId } = req.actor;
    const targetStoreId = req.params.storeId;

    if (role === 'store' && targetStoreId !== storeId) {
      return res.status(403).json({
        error: 'عذراً، لا يمكنك الاطلاع على منتجات متاجر أخرى.',
      });
    }

    const result = await pool.query(
      'SELECT * FROM store_products WHERE store_id = $1 ORDER BY updated_at DESC',
      [targetStoreId]
    );
    res.json({ products: result.rows.map(mapProductRow) });
  } catch (err) {
    console.error('Get products error:', err);
    res.status(500).json({ error: 'تعذر جلب منتجات المتجر.' });
  }
});

app.post('/api/stores/:storeId/products', async (req, res) => {
  try {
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

    const product = req.body || {};
    if (!product.id || !product.name) {
      return res.status(400).json({ error: 'معرّف واسم المنتج مطلوبان.' });
    }

    const existingProd = await pool.query(
      'SELECT store_id FROM store_products WHERE id = $1 LIMIT 1',
      [String(product.id)]
    );
    if (existingProd.rows.length > 0 && existingProd.rows[0].store_id !== targetStoreId) {
      return res.status(409).json({
        error: 'معرّف المنتج مستخدم في متجر آخر ولا يمكن نقله.',
      });
    }

    const upserted = await pool.query(
      `INSERT INTO store_products (id, store_id, name, category, price, stock, is_active, updated_at)
       VALUES ($1, $2, $3, $4, $5, $6, $7, NOW())
       ON CONFLICT (id) DO UPDATE SET
         name = EXCLUDED.name,
         category = EXCLUDED.category,
         price = EXCLUDED.price,
         stock = EXCLUDED.stock,
         is_active = EXCLUDED.is_active,
         updated_at = NOW()
       RETURNING *`,
      [
        String(product.id),
        targetStoreId,
        String(product.name).trim(),
        String(product.category || 'general'),
        Math.max(0, Number(product.price || 0)),
        Math.max(0, parseInt(product.stock ?? 0, 10) || 0),
        product.is_active !== undefined ? Boolean(product.is_active) : true,
      ]
    );

    res.json({ ok: true, product: mapProductRow(upserted.rows[0]) });
  } catch (err) {
    console.error('Upsert product error:', err);
    res.status(500).json({ error: 'تعذر حفظ بيانات المنتج.' });
  }
});

// 5) Orders (Invoices)
app.get('/api/orders', async (req, res) => {
  try {
    const { id, role, storeId } = req.actor;
    const privileged = isAdminOrAbove(req.actor) || role === 'supervisor';

    const result =
      role === 'store'
        ? await pool.query('SELECT * FROM orders WHERE store_id = $1 ORDER BY created_at DESC', [storeId])
        : privileged
        ? await pool.query('SELECT * FROM orders ORDER BY created_at DESC')
        : await pool.query('SELECT * FROM orders WHERE requester_id = $1 ORDER BY created_at DESC', [id]);

    res.json({ orders: result.rows.map(mapOrderRow) });
  } catch (err) {
    console.error('Get orders error:', err);
    res.status(500).json({ error: 'تعذر جلب الفواتير.' });
  }
});

app.post('/api/orders', async (req, res) => {
  try {
    const order = req.body || {};
    const storeId = order.store_id || order.storeId;
    if (!order.id || !storeId) {
      return res.status(400).json({ error: 'بيانات الطلب غير مكتملة (id و store_id مطلوبان).' });
    }

    const privileged = isAdminOrAbove(req.actor) || req.actor.role === 'supervisor';
    if (req.actor.role === 'store' && storeId !== req.actor.storeId) {
      return res.status(403).json({ error: 'لا يمكنك تعديل طلبات متجر آخر.' });
    }

    const existingRes = await pool.query('SELECT * FROM orders WHERE id = $1 LIMIT 1', [String(order.id)]);
    const existing = existingRes.rows[0] || null;
    const isNew = !existing;

    if (!isNew && !privileged) {
      const isOwner = existing.requester_id === req.actor.id;
      const isStoreOwner = req.actor.role === 'store' && existing.store_id === req.actor.storeId;
      if (!isOwner && !isStoreOwner) {
        return res.status(403).json({ error: 'لا تملك صلاحية تعديل هذا الطلب.' });
      }
    }

    const requestedStatus = String(order.status || 'pending');
    const allowedStatuses = ['pending', 'confirmed', 'completed', 'cancelled'];
    const safeStatus = allowedStatuses.includes(requestedStatus) ? requestedStatus : 'pending';
    const finalStatus =
      !privileged && isNew && safeStatus === 'completed'
        ? 'pending'
        : !privileged && existing
        ? existing.status
        : safeStatus;

    const requesterId = isNew ? req.actor.id : existing.requester_id || req.actor.id;
    const totalAmount = Math.max(0, Number(order.total_amount ?? order.totalAmount ?? 0));

    const upserted = await pool.query(
      `INSERT INTO orders (id, store_id, store_name, requester_id, requester_name, linked_study_id, total_amount, status, created_at)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, COALESCE($9::timestamptz, NOW()))
       ON CONFLICT (id) DO UPDATE SET
         store_id = EXCLUDED.store_id,
         store_name = EXCLUDED.store_name,
         requester_name = EXCLUDED.requester_name,
         linked_study_id = EXCLUDED.linked_study_id,
         total_amount = EXCLUDED.total_amount,
         status = EXCLUDED.status
       RETURNING *`,
      [
        String(order.id),
        String(storeId),
        String(order.store_name || order.storeName || 'متجر'),
        requesterId,
        String(order.requester_name || order.requesterName || 'عميل'),
        order.linked_study_id || order.linkedStudyId || null,
        totalAmount,
        finalStatus,
        order.created_at || null,
      ]
    );

    if (isNew) {
      await pool.query(
        'UPDATE stores SET orders_count = orders_count + 1, updated_at = NOW() WHERE id = $1',
        [String(storeId)]
      );
    }

    res.json({ ok: true, order: mapOrderRow(upserted.rows[0]) });
  } catch (err) {
    console.error('Upsert order error:', err);
    res.status(500).json({ error: 'تعذر حفظ الفاتورة.' });
  }
});

// 6) Studies
app.get('/api/studies', async (req, res) => {
  try {
    const privileged = isAdminOrAbove(req.actor) || req.actor.role === 'supervisor';
    const result = privileged
      ? await pool.query('SELECT * FROM studies ORDER BY created_at DESC')
      : await pool.query('SELECT * FROM studies WHERE created_by = $1 ORDER BY created_at DESC', [req.actor.id]);
    res.json({ studies: result.rows.map(mapStudyRow) });
  } catch (err) {
    console.error('Get studies error:', err);
    res.status(500).json({ error: 'تعذر جلب الدراسات.' });
  }
});

app.post('/api/studies', async (req, res) => {
  try {
    const study = req.body || {};
    if (!study.id) {
      return res.status(400).json({ error: 'معرّف الدراسة (id) مطلوب.' });
    }

    const existingRes = await pool.query('SELECT created_by FROM studies WHERE id = $1 LIMIT 1', [String(study.id)]);
    const privileged = isAdminOrAbove(req.actor) || req.actor.role === 'supervisor';
    if (existingRes.rows.length > 0 && !privileged && existingRes.rows[0].created_by !== req.actor.id) {
      return res.status(403).json({ error: 'لا تملك صلاحية تعديل هذه الدراسة.' });
    }

    const upserted = await pool.query(
      `INSERT INTO studies (id, title, study_type, estimated_total, notes, created_by, created_at)
       VALUES ($1, $2, $3, $4, $5, $6, COALESCE($7::timestamptz, NOW()))
       ON CONFLICT (id) DO UPDATE SET
         title = EXCLUDED.title,
         study_type = EXCLUDED.study_type,
         estimated_total = EXCLUDED.estimated_total,
         notes = EXCLUDED.notes
       RETURNING *`,
      [
        String(study.id),
        String(study.title || 'دراسة منظومة شمسية'),
        String(study.study_type || study.studyType || 'solar'),
        Math.max(0, Number(study.estimated_total ?? study.estimatedTotal ?? 0)),
        String(study.notes || ''),
        existingRes.rows.length > 0 ? existingRes.rows[0].created_by : req.actor.id,
        study.created_at || null,
      ]
    );

    res.json({ ok: true, study: mapStudyRow(upserted.rows[0]) });
  } catch (err) {
    console.error('Upsert study error:', err);
    res.status(500).json({ error: 'تعذر حفظ الدراسة.' });
  }
});

app.delete('/api/studies/:studyId', async (req, res) => {
  try {
    const targetId = req.params.studyId;
    const found = await pool.query('SELECT * FROM studies WHERE id = $1 LIMIT 1', [targetId]);
    if (found.rows.length === 0) {
      return res.status(404).json({ error: 'الدراسة غير موجودة.' });
    }
    const existing = found.rows[0];
    if (!isAdminOrAbove(req.actor) && existing.created_by !== req.actor.id) {
      return res.status(403).json({ error: 'لا تملك صلاحية حذف هذه الدراسة.' });
    }
    await pool.query('DELETE FROM studies WHERE id = $1', [targetId]);
    res.json({ ok: true });
  } catch (err) {
    console.error('Delete study error:', err);
    res.status(500).json({ error: 'تعذر حذف الدراسة.' });
  }
});

// 7) Full workspace sync (Admin/Super Admin only)
app.post('/api/workspace/sync', async (req, res) => {
  const client = await pool.connect();
  try {
    if (!isAdminOrAbove(req.actor)) {
      return res.status(403).json({ error: 'المزامنة الكاملة مقتصرة على الأدمن والسوبر أدمن.' });
    }

    const { stores, orders, studies } = req.body || {};
    await client.query('BEGIN');

    if (Array.isArray(stores)) {
      for (const s of stores) {
        if (!s || !s.id || !s.name) continue;
        await client.query(
          `INSERT INTO stores (id, name, city_or_branch, manager_name, is_active, orders_count, updated_at)
           VALUES ($1, $2, $3, $4, $5, $6, NOW())
           ON CONFLICT (id) DO UPDATE SET
             name = EXCLUDED.name,
             city_or_branch = EXCLUDED.city_or_branch,
             manager_name = EXCLUDED.manager_name,
             is_active = EXCLUDED.is_active,
             orders_count = GREATEST(stores.orders_count, EXCLUDED.orders_count),
             updated_at = NOW()`,
          [
            String(s.id),
            String(s.name).trim(),
            String(s.city_or_branch || s.city || 'غير محدد'),
            String(s.manager_name || s.managerName || 'غير محدد'),
            s.is_active !== undefined ? Boolean(s.is_active) : s.isActive !== undefined ? Boolean(s.isActive) : true,
            Number(s.orders_count ?? s.ordersCount ?? 0),
          ]
        );
      }
    }

    if (Array.isArray(studies)) {
      for (const st of studies) {
        if (!st || !st.id) continue;
        await client.query(
          `INSERT INTO studies (id, title, study_type, estimated_total, notes, created_by, created_at)
           VALUES ($1, $2, $3, $4, $5, $6, COALESCE($7::timestamptz, NOW()))
           ON CONFLICT (id) DO UPDATE SET
             title = EXCLUDED.title,
             study_type = EXCLUDED.study_type,
             estimated_total = EXCLUDED.estimated_total,
             notes = EXCLUDED.notes`,
          [
            String(st.id),
            String(st.title || 'دراسة منظومة شمسية'),
            String(st.study_type || st.studyType || 'solar'),
            Number(st.estimated_total ?? st.estimatedTotal ?? 0),
            String(st.notes || ''),
            st.created_by || req.actor.id,
            st.created_at || null,
          ]
        );
      }
    }

    if (Array.isArray(orders)) {
      for (const o of orders) {
        const storeId = o?.store_id || o?.storeId;
        if (!o || !o.id || !storeId) continue;
        await client.query(
          `INSERT INTO orders (id, store_id, store_name, requester_id, requester_name, linked_study_id, total_amount, status, created_at)
           VALUES ($1, $2, $3, $4, $5, $6, $7, $8, COALESCE($9::timestamptz, NOW()))
           ON CONFLICT (id) DO UPDATE SET
             store_id = EXCLUDED.store_id,
             store_name = EXCLUDED.store_name,
             requester_name = EXCLUDED.requester_name,
             linked_study_id = EXCLUDED.linked_study_id,
             total_amount = EXCLUDED.total_amount,
             status = EXCLUDED.status`,
          [
            String(o.id),
            String(storeId),
            String(o.store_name || o.storeName || 'متجر'),
            o.requester_id || req.actor.id,
            String(o.requester_name || o.requesterName || 'عميل'),
            o.linked_study_id || o.linkedStudyId || null,
            Number(o.total_amount ?? o.totalAmount ?? 0),
            String(o.status || 'pending'),
            o.created_at || null,
          ]
        );
      }
    }

    await client.query('COMMIT');
    res.json({ ok: true });
  } catch (err) {
    await client.query('ROLLBACK');
    console.error('Sync error:', err);
    res.status(500).json({ error: 'تعذر مزامنة البيانات مع قاعدة البيانات.' });
  } finally {
    client.release();
  }
});

const PORT = process.env.PORT || 4000;

initDatabase()
  .then(() => {
    app.listen(PORT, () => {
      console.log(`Sam Energy API (PostgreSQL) listening on port ${PORT}`);
    });
  })
  .catch((err) => {
    console.error('Failed to initialize PostgreSQL database:', err);
    process.exit(1);
  });
