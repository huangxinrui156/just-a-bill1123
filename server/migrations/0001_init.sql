-- LumiLedger Cloud D1 Initial Schema (v1.2.0)

CREATE TABLE IF NOT EXISTS accounts (
  id TEXT PRIMARY KEY NOT NULL,
  name TEXT NOT NULL,
  type TEXT NOT NULL,
  balance REAL NOT NULL,
  color_hex INTEGER NOT NULL,
  icon_key TEXT NOT NULL,
  sort_order INTEGER NOT NULL,
  is_seed INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  deleted_at TEXT,
  sync_status TEXT NOT NULL DEFAULT 'synced',
  server_seq INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS categories (
  id TEXT PRIMARY KEY NOT NULL,
  name TEXT NOT NULL,
  is_food INTEGER NOT NULL DEFAULT 0,
  is_income INTEGER NOT NULL DEFAULT 0,
  icon_key TEXT NOT NULL,
  color_hex INTEGER NOT NULL,
  theme_key TEXT NOT NULL,
  sort_order INTEGER NOT NULL,
  is_system INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  deleted_at TEXT,
  sync_status TEXT NOT NULL DEFAULT 'synced',
  server_seq INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS transactions (
  id TEXT PRIMARY KEY NOT NULL,
  type TEXT NOT NULL,
  amount REAL NOT NULL,
  currency TEXT NOT NULL DEFAULT 'CNY',
  original_amount REAL,
  original_currency TEXT,
  category_id TEXT,
  account_id TEXT NOT NULL,
  to_account_id TEXT,
  occurred_at TEXT NOT NULL,
  merchant TEXT NOT NULL DEFAULT '',
  note TEXT NOT NULL DEFAULT '',
  source TEXT NOT NULL DEFAULT 'manual',
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  deleted_at TEXT,
  sync_status TEXT NOT NULL DEFAULT 'synced',
  server_seq INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS savings_goals (
  id TEXT PRIMARY KEY NOT NULL,
  name TEXT NOT NULL,
  target_amount REAL NOT NULL,
  current_manual_amount REAL NOT NULL DEFAULT 0,
  tracking_mode TEXT NOT NULL,
  linked_account_id TEXT,
  color_hex INTEGER NOT NULL,
  icon_key TEXT NOT NULL,
  deadline TEXT,
  is_seed INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  deleted_at TEXT,
  sync_status TEXT NOT NULL DEFAULT 'synced',
  server_seq INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS applied_ops (
  op_id TEXT PRIMARY KEY NOT NULL,
  device_id TEXT NOT NULL,
  op_type TEXT NOT NULL,
  applied_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS sync_meta (
  key TEXT PRIMARY KEY NOT NULL,
  value TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_accounts_seq ON accounts(server_seq);
CREATE INDEX IF NOT EXISTS idx_categories_seq ON categories(server_seq);
CREATE INDEX IF NOT EXISTS idx_transactions_seq ON transactions(server_seq);
CREATE INDEX IF NOT EXISTS idx_transactions_occurred ON transactions(occurred_at);
CREATE INDEX IF NOT EXISTS idx_goals_seq ON savings_goals(server_seq);

INSERT OR IGNORE INTO sync_meta (key, value) VALUES ('current_seq', '0');

INSERT OR IGNORE INTO categories (id, name, is_food, is_income, icon_key, color_hex, theme_key, sort_order, is_system, created_at, updated_at, deleted_at, sync_status, server_seq) VALUES
  ('category-1',  '餐饮',     1, 0, 'restaurant',         4293820511, 'food',          1,  1, '2020-01-01T00:00:00.000Z', '2020-01-01T00:00:00.000Z', NULL, 'synced', 0),
  ('category-2',  '早餐',     1, 0, 'restaurant',         4293820511, 'food',          2,  1, '2020-01-01T00:00:00.000Z', '2020-01-01T00:00:00.000Z', NULL, 'synced', 0),
  ('category-3',  '午餐',     1, 0, 'restaurant',         4293820511, 'food',          3,  1, '2020-01-01T00:00:00.000Z', '2020-01-01T00:00:00.000Z', NULL, 'synced', 0),
  ('category-4',  '晚餐',     1, 0, 'restaurant',         4293820511, 'food',          4,  1, '2020-01-01T00:00:00.000Z', '2020-01-01T00:00:00.000Z', NULL, 'synced', 0),
  ('category-5',  '奶茶零食', 1, 0, 'local_cafe',         4289426777, 'coffee',        5,  1, '2020-01-01T00:00:00.000Z', '2020-01-01T00:00:00.000Z', NULL, 'synced', 0),
  ('category-6',  '买菜生鲜', 1, 0, 'eco',                4285834345, 'food',          6,  1, '2020-01-01T00:00:00.000Z', '2020-01-01T00:00:00.000Z', NULL, 'synced', 0),
  ('category-7',  '交通出行', 0, 0, 'directions_transit', 4283005632, 'transport',     7,  1, '2020-01-01T00:00:00.000Z', '2020-01-01T00:00:00.000Z', NULL, 'synced', 0),
  ('category-8',  '购物消费', 0, 0, 'shopping_bag',       4291590038, 'shopping',      8,  1, '2020-01-01T00:00:00.000Z', '2020-01-01T00:00:00.000Z', NULL, 'synced', 0),
  ('category-9',  '日用百货', 0, 0, 'shopping_bag',       4291590038, 'shopping',      9,  1, '2020-01-01T00:00:00.000Z', '2020-01-01T00:00:00.000Z', NULL, 'synced', 0),
  ('category-10', '休闲娱乐', 0, 0, 'sports_esports',     4288248256, 'entertainment', 10, 1, '2020-01-01T00:00:00.000Z', '2020-01-01T00:00:00.000Z', NULL, 'synced', 0),
  ('category-11', '数码订阅', 0, 0, 'subscriptions',      4285036477, 'subscription',  11, 1, '2020-01-01T00:00:00.000Z', '2020-01-01T00:00:00.000Z', NULL, 'synced', 0),
  ('category-12', '住房水电', 0, 0, 'home',               4289629015, 'housing',       12, 1, '2020-01-01T00:00:00.000Z', '2020-01-01T00:00:00.000Z', NULL, 'synced', 0),
  ('category-13', '医疗健康', 0, 0, 'category',           4284780177, 'other',         13, 1, '2020-01-01T00:00:00.000Z', '2020-01-01T00:00:00.000Z', NULL, 'synced', 0),
  ('category-14', '其他支出', 0, 0, 'category',           4284780177, 'other',         14, 1, '2020-01-01T00:00:00.000Z', '2020-01-01T00:00:00.000Z', NULL, 'synced', 0),
  ('category-15', '工资收入', 0, 1, 'payments',           4283015554, 'salary',        15, 1, '2020-01-01T00:00:00.000Z', '2020-01-01T00:00:00.000Z', NULL, 'synced', 0),
  ('category-16', '兼职理财', 0, 1, 'payments',           4283015554, 'salary',        16, 1, '2020-01-01T00:00:00.000Z', '2020-01-01T00:00:00.000Z', NULL, 'synced', 0),
  ('category-17', '红包退款', 0, 1, 'payments',           4283015554, 'salary',        17, 1, '2020-01-01T00:00:00.000Z', '2020-01-01T00:00:00.000Z', NULL, 'synced', 0),
  ('category-18', '其他收入', 0, 1, 'payments',           4283015554, 'salary',        18, 1, '2020-01-01T00:00:00.000Z', '2020-01-01T00:00:00.000Z', NULL, 'synced', 0);
