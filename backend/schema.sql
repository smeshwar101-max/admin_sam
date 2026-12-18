-- Sam Energy (سام إنرجي) Backend Database Schema (PostgreSQL)
-- Supports super_admin, admin, supervisor, store, and user roles.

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
  role VARCHAR(32) NOT NULL CHECK (role IN ('super_admin', 'admin', 'supervisor', 'store', 'user')),
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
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

CREATE TABLE IF NOT EXISTS orders (
  id VARCHAR(64) PRIMARY KEY,
  store_id VARCHAR(64) NOT NULL REFERENCES stores(id) ON DELETE RESTRICT,
  store_name VARCHAR(160) NOT NULL,
  requester_name VARCHAR(160) NOT NULL,
  linked_study_id VARCHAR(64) REFERENCES studies(id) ON DELETE SET NULL,
  total_amount NUMERIC(14, 2) NOT NULL DEFAULT 0,
  status VARCHAR(32) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'confirmed', 'completed', 'cancelled')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Initial Super Admin seed example (replace password_hash with a real bcrypt/argon2 hash before production):
-- INSERT INTO users (id, name, phone_or_email, password_hash, role, is_active, permissions)
-- VALUES (
--   'usr_super_admin_01',
--   'Super Admin',
--   'superadmin@samenergy.local',
--   '<BCRYPT_HASH_HERE>',
--   'super_admin',
--   TRUE,
--   '["manage_users","manage_stores","create_store","manage_orders","manage_products","manage_own_products","edit_prices","create_study","submit_order"]'::jsonb
-- )
-- ON CONFLICT (id) DO NOTHING;
