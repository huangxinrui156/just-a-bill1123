export type AccountType = 'wechat' | 'alipay' | 'bankCard' | 'cash' | 'other';
export type TransactionType = 'expense' | 'income' | 'transfer';
export type GoalTrackingMode = 'totalBalance' | 'linkedAccount' | 'manual';

export interface AccountRow {
  id: string;
  name: string;
  type: AccountType;
  balance: number;
  color_hex: number;
  icon_key: string;
  sort_order: number;
  is_seed: number;
  created_at: string;
  updated_at: string;
  deleted_at: string | null;
  sync_status: string;
  server_seq: number;
}

export interface CategoryRow {
  id: string;
  name: string;
  is_food: number;
  is_income: number;
  icon_key: string;
  color_hex: number;
  theme_key: string;
  sort_order: number;
  is_system: number;
  created_at: string;
  updated_at: string;
  deleted_at: string | null;
  sync_status: string;
  server_seq: number;
}

export interface TransactionRow {
  id: string;
  type: TransactionType;
  amount: number;
  currency: string;
  original_amount: number | null;
  original_currency: string | null;
  category_id: string | null;
  account_id: string;
  to_account_id: string | null;
  occurred_at: string;
  merchant: string;
  note: string;
  source: string;
  created_at: string;
  updated_at: string;
  deleted_at: string | null;
  sync_status: string;
  server_seq: number;
}

export interface SavingsGoalRow {
  id: string;
  name: string;
  target_amount: number;
  current_manual_amount: number;
  tracking_mode: GoalTrackingMode;
  linked_account_id: string | null;
  color_hex: number;
  icon_key: string;
  deadline: string | null;
  is_seed: number;
  created_at: string;
  updated_at: string;
  deleted_at: string | null;
  sync_status: string;
  server_seq: number;
}

export interface SyncOpInput {
  opId: string;
  opType: string;
  payload: Record<string, unknown>;
  createdAt?: string;
}

export interface BootstrapPayload {
  accounts?: Array<Record<string, unknown>>;
  categories?: Array<Record<string, unknown>>;
  transactions?: Array<Record<string, unknown>>;
  savingsGoals?: Array<Record<string, unknown>>;
}

export interface SyncRequestPayload {
  deviceId: string;
  sinceSeq: number;
  ops?: SyncOpInput[];
  bootstrap?: BootstrapPayload;
}

export interface Env {
  DB: D1Database;
  SYNC_TOKEN: string;
  MCP_TOKEN: string;
}
