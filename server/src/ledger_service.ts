import { SqlDatabase, SqlStatement } from './db.js';
import { isUniqueConstraintError, SyncValidationError } from './errors.js';
import {
  AccountRow,
  AccountType,
  BootstrapPayload,
  CategoryRow,
  GoalTrackingMode,
  SavingsGoalRow,
  SyncOpInput,
  TransactionRow,
  TransactionType,
} from './types.js';

export function addMoney(a: number, b: number): number {
  return Math.round((a + b) * 100) / 100;
}

const DEFAULT_TZ_OFFSET_MS = 8 * 60 * 60 * 1000; // Asia/Shanghai (+08:00)

const INC_SEQ_SQL =
  `UPDATE sync_meta SET value = CAST(CAST(value AS INTEGER) + 1 AS TEXT) WHERE key = 'current_seq'`;
const CUR_SEQ_EXPR =
  `(SELECT CAST(value AS INTEGER) FROM sync_meta WHERE key = 'current_seq')`;

/**
 * Parse a date string in user's local timezone (defaults to UTC+8 when no offset is provided).
 */
export function parseUserDate(value: unknown, fallback?: Date): Date {
  if (value === undefined || value === null || value === '') {
    if (fallback) return fallback;
    throw new SyncValidationError('缺少日期参数', 'INVALID_DATE');
  }
  const raw = String(value).trim();
  const dateOnly = /^(\d{4})-(\d{2})-(\d{2})$/.exec(raw);
  if (dateOnly) {
    const year = Number(dateOnly[1]);
    const month = Number(dateOnly[2]);
    const day = Number(dateOnly[3]);
    const d = new Date(Date.UTC(year, month - 1, day, 0, 0, 0, 0) - DEFAULT_TZ_OFFSET_MS);
    if (
      Number.isNaN(d.getTime()) ||
      month < 1 ||
      month > 12 ||
      day < 1 ||
      day > 31
    ) {
      throw new SyncValidationError(`日期格式无效：${raw}`, 'INVALID_DATE');
    }
    return d;
  }
  const hasZone = /([Zz]|[+-]\d{2}:?\d{2})$/.test(raw);
  const parsed = new Date(hasZone ? raw : `${raw}+08:00`);
  if (Number.isNaN(parsed.getTime())) {
    throw new SyncValidationError(`日期格式无效：${raw}`, 'INVALID_DATE');
  }
  return parsed;
}

function toShiftedUtc8(date: Date): Date {
  return new Date(date.getTime() + DEFAULT_TZ_OFFSET_MS);
}

export function getPeriodBounds(
  period: 'day' | 'week' | 'month',
  anchorInput?: unknown,
  now: Date = new Date(),
): { start: Date; endExclusive: Date } {
  const anchor = parseUserDate(anchorInput, now);
  const s = toShiftedUtc8(anchor);
  const y = s.getUTCFullYear();
  const m = s.getUTCMonth();
  const d = s.getUTCDate();

  if (period === 'day') {
    const start = new Date(Date.UTC(y, m, d, 0, 0, 0, 0) - DEFAULT_TZ_OFFSET_MS);
    const endExclusive = new Date(start.getTime() + 24 * 60 * 60 * 1000);
    return { start, endExclusive };
  }
  if (period === 'week') {
    const weekday = s.getUTCDay(); // 0 = Sun, 1 = Mon ... 6 = Sat
    const diffToMon = weekday === 0 ? 6 : weekday - 1;
    const start = new Date(Date.UTC(y, m, d - diffToMon, 0, 0, 0, 0) - DEFAULT_TZ_OFFSET_MS);
    const endExclusive = new Date(start.getTime() + 7 * 24 * 60 * 60 * 1000);
    return { start, endExclusive };
  }
  const start = new Date(Date.UTC(y, m, 1, 0, 0, 0, 0) - DEFAULT_TZ_OFFSET_MS);
  const endExclusive = new Date(Date.UTC(y, m + 1, 1, 0, 0, 0, 0) - DEFAULT_TZ_OFFSET_MS);
  return { start, endExclusive };
}

function asPositiveAmount(value: unknown, label = '金额'): number {
  const n = typeof value === 'number' ? value : Number(value);
  if (!Number.isFinite(n) || n <= 0) {
    throw new SyncValidationError(`${label}必须是正数`, 'INVALID_AMOUNT');
  }
  return addMoney(n, 0);
}

function asFiniteNumber(value: unknown, label = '数值'): number {
  const n = typeof value === 'number' ? value : Number(value);
  if (!Number.isFinite(n)) {
    throw new SyncValidationError(`${label}无效`, 'INVALID_NUMBER');
  }
  return addMoney(n, 0);
}

function accountRowToJson(a: AccountRow): Record<string, unknown> {
  return {
    id: a.id,
    name: a.name,
    type: a.type,
    balance: a.balance,
    colorHex: a.color_hex,
    iconKey: a.icon_key,
    sortOrder: a.sort_order,
    isSeed: a.is_seed === 1,
    createdAt: a.created_at,
    updatedAt: a.updated_at,
    deletedAt: a.deleted_at,
    syncStatus: a.sync_status,
  };
}

function categoryRowToJson(c: CategoryRow): Record<string, unknown> {
  return {
    id: c.id,
    name: c.name,
    isFood: c.is_food === 1,
    isIncome: c.is_income === 1,
    iconKey: c.icon_key,
    colorHex: c.color_hex,
    themeKey: c.theme_key,
    sortOrder: c.sort_order,
    isSystem: c.is_system === 1,
    createdAt: c.created_at,
    updatedAt: c.updated_at,
    deletedAt: c.deleted_at,
    syncStatus: c.sync_status,
  };
}

function txRowToJson(t: TransactionRow): Record<string, unknown> {
  return {
    id: t.id,
    type: t.type,
    amount: t.amount,
    currency: t.currency,
    originalAmount: t.original_amount,
    originalCurrency: t.original_currency,
    categoryId: t.category_id,
    accountId: t.account_id,
    toAccountId: t.to_account_id,
    occurredAt: t.occurred_at,
    merchant: t.merchant,
    note: t.note,
    source: t.source,
    createdAt: t.created_at,
    updatedAt: t.updated_at,
    deletedAt: t.deleted_at,
    syncStatus: t.sync_status,
  };
}

function goalRowToJson(g: SavingsGoalRow): Record<string, unknown> {
  return {
    id: g.id,
    name: g.name,
    targetAmount: g.target_amount,
    currentManualAmount: g.current_manual_amount,
    trackingMode: g.tracking_mode,
    linkedAccountId: g.linked_account_id,
    colorHex: g.color_hex,
    iconKey: g.icon_key,
    deadline: g.deadline,
    isSeed: g.is_seed === 1,
    createdAt: g.created_at,
    updatedAt: g.updated_at,
    deletedAt: g.deleted_at,
    syncStatus: g.sync_status,
  };
}

export class LedgerService {
  constructor(
    private readonly db: SqlDatabase,
    private readonly clock: () => Date = () => new Date(),
  ) {}

  private nowIso(): string {
    return this.clock().toISOString();
  }

  private incSeqStmt(): SqlStatement {
    return this.db.prepare(INC_SEQ_SQL);
  }

  private insertAppliedOpStmt(opId: string, deviceId: string, opType: string, nowIso: string): SqlStatement {
    return this.db
      .prepare(
        `INSERT INTO applied_ops (op_id, device_id, op_type, applied_at) VALUES (?, ?, ?, ?)`,
      )
      .bind(opId, deviceId, opType, nowIso);
  }

  private balanceDeltaStmt(
    accountId: string,
    delta: number,
    nowIso: string,
    guardActiveTxId?: string,
  ): SqlStatement {
    if (guardActiveTxId) {
      return this.db
        .prepare(
          `UPDATE accounts
           SET balance = ROUND((balance + ?) * 100.0) / 100.0,
               updated_at = ?,
               sync_status = 'synced',
               server_seq = ${CUR_SEQ_EXPR}
           WHERE id = ? AND deleted_at IS NULL
             AND EXISTS (SELECT 1 FROM transactions WHERE id = ? AND deleted_at IS NULL)`,
        )
        .bind(delta, nowIso, accountId, guardActiveTxId);
    }
    return this.db
      .prepare(
        `UPDATE accounts
         SET balance = ROUND((balance + ?) * 100.0) / 100.0,
             updated_at = ?,
             sync_status = 'synced',
             server_seq = ${CUR_SEQ_EXPR}
         WHERE id = ? AND deleted_at IS NULL`,
      )
      .bind(delta, nowIso, accountId);
  }

  private txBalanceDeltaStmts(
    tx: Pick<TransactionRow, 'type' | 'amount' | 'account_id' | 'to_account_id'>,
    direction: 1 | -1,
    nowIso: string,
    guardActiveTxId?: string,
  ): SqlStatement[] {
    const signed = addMoney(direction * tx.amount, 0);
    if (tx.type === 'transfer') {
      if (!tx.to_account_id || tx.to_account_id === tx.account_id) {
        throw new SyncValidationError('转账必须指定不同的转出与转入账户', 'INVALID_TRANSFER');
      }
      return [
        this.balanceDeltaStmt(tx.to_account_id, signed, nowIso, guardActiveTxId),
        this.balanceDeltaStmt(tx.account_id, -signed, nowIso, guardActiveTxId),
      ];
    }
    const delta = tx.type === 'income' ? signed : -signed;
    return [this.balanceDeltaStmt(tx.account_id, delta, nowIso, guardActiveTxId)];
  }

  private async getAccountOrThrow(id: string): Promise<AccountRow> {
    const row = await this.db
      .prepare(`SELECT * FROM accounts WHERE id = ?`)
      .bind(id)
      .first<AccountRow>();
    if (!row || row.deleted_at !== null) {
      throw new SyncValidationError(`未找到有效账户：${id}`, 'ACCOUNT_NOT_FOUND');
    }
    return row;
  }

  private async validateTransactionFields(
    type: TransactionType,
    amount: number,
    accountId: string,
    toAccountId: string | null,
    categoryId: string | null,
  ): Promise<void> {
    if (!['expense', 'income', 'transfer'].includes(type)) {
      throw new SyncValidationError('交易类型无效，仅支持 expense / income / transfer', 'INVALID_TYPE');
    }
    if (!Number.isFinite(amount) || amount <= 0) {
      throw new SyncValidationError('金额必须是正数', 'INVALID_AMOUNT');
    }
    await this.getAccountOrThrow(accountId);
    if (type === 'transfer') {
      if (!toAccountId || toAccountId === accountId) {
        throw new SyncValidationError('转账必须填写不同的转出与转入账户', 'INVALID_TRANSFER');
      }
      await this.getAccountOrThrow(toAccountId);
    } else if (toAccountId !== null) {
      throw new SyncValidationError('仅转账可填写转入账户', 'INVALID_TRANSFER');
    }
    if (categoryId !== null) {
      const cat = await this.db
        .prepare(`SELECT * FROM categories WHERE id = ?`)
        .bind(categoryId)
        .first<CategoryRow>();
      if (!cat || cat.deleted_at !== null) {
        throw new SyncValidationError(`无效的分类：${categoryId}`, 'CATEGORY_NOT_FOUND');
      }
      if (type !== 'transfer' && (cat.is_income === 1) !== (type === 'income')) {
        throw new SyncValidationError('分类与收支类型不匹配', 'CATEGORY_TYPE_MISMATCH');
      }
    }
  }

  async getStatus(): Promise<{
    serverSeq: number;
    serverTime: string;
    counts: { accounts: number; categories: number; transactions: number; goals: number };
  }> {
    const results = await this.db.batch([
      this.db.prepare(`SELECT value FROM sync_meta WHERE key = 'current_seq'`),
      this.db.prepare(`SELECT COUNT(*) AS cnt FROM accounts WHERE deleted_at IS NULL`),
      this.db.prepare(`SELECT COUNT(*) AS cnt FROM categories WHERE deleted_at IS NULL`),
      this.db.prepare(`SELECT COUNT(*) AS cnt FROM transactions WHERE deleted_at IS NULL`),
      this.db.prepare(`SELECT COUNT(*) AS cnt FROM savings_goals WHERE deleted_at IS NULL`),
    ]);
    const seqRow = results[0]?.results[0] as { value: string } | undefined;
    return {
      serverSeq: seqRow ? Number(seqRow.value) || 0 : 0,
      serverTime: this.nowIso(),
      counts: {
        accounts: Number((results[1]?.results[0] as { cnt: number } | undefined)?.cnt ?? 0),
        categories: Number((results[2]?.results[0] as { cnt: number } | undefined)?.cnt ?? 0),
        transactions: Number((results[3]?.results[0] as { cnt: number } | undefined)?.cnt ?? 0),
        goals: Number((results[4]?.results[0] as { cnt: number } | undefined)?.cnt ?? 0),
      },
    };
  }

  async applyBootstrap(bootstrap: BootstrapPayload): Promise<boolean> {
    const stmts: SqlStatement[] = [];

    for (const raw of bootstrap.categories ?? []) {
      const id = String(raw['id']);
      const incomingUpdated = parseUserDate(raw['updatedAt'], this.clock()).toISOString();
      const createdAt = parseUserDate(raw['createdAt'] ?? incomingUpdated, this.clock()).toISOString();
      const deletedAt = raw['deletedAt'] != null ? parseUserDate(raw['deletedAt']).toISOString() : null;
      const existing = await this.db
        .prepare(`SELECT updated_at FROM categories WHERE id = ?`)
        .bind(id)
        .first<{ updated_at: string }>();
      if (!existing || incomingUpdated > existing.updated_at) {
        stmts.push(this.incSeqStmt());
        stmts.push(
          this.db
            .prepare(
              `INSERT OR REPLACE INTO categories
               (id, name, is_food, is_income, icon_key, color_hex, theme_key, sort_order, is_system, created_at, updated_at, deleted_at, sync_status, server_seq)
               VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'synced', ${CUR_SEQ_EXPR})`,
            )
            .bind(
              id,
              String(raw['name']),
              raw['isFood'] ? 1 : 0,
              raw['isIncome'] ? 1 : 0,
              String(raw['iconKey'] ?? 'category'),
              Number(raw['colorHex'] ?? 0xff648e91),
              String(raw['themeKey'] ?? 'other'),
              Number(raw['sortOrder'] ?? 0),
              raw['isSystem'] ? 1 : 0,
              createdAt,
              incomingUpdated,
              deletedAt,
            ),
        );
      }
    }

    for (const raw of bootstrap.accounts ?? []) {
      if (raw['isSeed'] === true) continue;
      const id = String(raw['id']);
      const incomingUpdated = parseUserDate(raw['updatedAt'], this.clock()).toISOString();
      const createdAt = parseUserDate(raw['createdAt'] ?? incomingUpdated, this.clock()).toISOString();
      const deletedAt = raw['deletedAt'] != null ? parseUserDate(raw['deletedAt']).toISOString() : null;
      const balance = asFiniteNumber(raw['balance'], '账户余额');
      const existing = await this.db
        .prepare(`SELECT updated_at FROM accounts WHERE id = ?`)
        .bind(id)
        .first<{ updated_at: string }>();
      if (!existing || incomingUpdated > existing.updated_at) {
        stmts.push(this.incSeqStmt());
        stmts.push(
          this.db
            .prepare(
              `INSERT OR REPLACE INTO accounts
               (id, name, type, balance, color_hex, icon_key, sort_order, is_seed, created_at, updated_at, deleted_at, sync_status, server_seq)
               VALUES (?, ?, ?, ?, ?, ?, ?, 0, ?, ?, ?, 'synced', ${CUR_SEQ_EXPR})`,
            )
            .bind(
              id,
              String(raw['name']),
              String(raw['type']) as AccountType,
              balance,
              Number(raw['colorHex'] ?? 0xff568f96),
              String(raw['iconKey'] ?? 'wallet'),
              Number(raw['sortOrder'] ?? 0),
              createdAt,
              incomingUpdated,
              deletedAt,
            ),
        );
      }
    }

    for (const raw of bootstrap.transactions ?? []) {
      if (raw['source'] === 'seed') continue;
      const id = String(raw['id']);
      const incomingUpdated = parseUserDate(raw['updatedAt'], this.clock()).toISOString();
      const createdAt = parseUserDate(raw['createdAt'] ?? incomingUpdated, this.clock()).toISOString();
      const deletedAt = raw['deletedAt'] != null ? parseUserDate(raw['deletedAt']).toISOString() : null;
      const occurredAt = parseUserDate(raw['occurredAt']).toISOString();
      const amount = asPositiveAmount(raw['amount']);
      const existing = await this.db
        .prepare(`SELECT updated_at FROM transactions WHERE id = ?`)
        .bind(id)
        .first<{ updated_at: string }>();
      if (!existing || incomingUpdated > existing.updated_at) {
        stmts.push(this.incSeqStmt());
        stmts.push(
          this.db
            .prepare(
              `INSERT OR REPLACE INTO transactions
               (id, type, amount, currency, original_amount, original_currency, category_id, account_id, to_account_id, occurred_at, merchant, note, source, created_at, updated_at, deleted_at, sync_status, server_seq)
               VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'synced', ${CUR_SEQ_EXPR})`,
            )
            .bind(
              id,
              String(raw['type']) as TransactionType,
              amount,
              String(raw['currency'] ?? 'CNY'),
              raw['originalAmount'] != null ? Number(raw['originalAmount']) : null,
              raw['originalCurrency'] != null ? String(raw['originalCurrency']) : null,
              raw['categoryId'] != null ? String(raw['categoryId']) : null,
              String(raw['accountId']),
              raw['toAccountId'] != null ? String(raw['toAccountId']) : null,
              occurredAt,
              String(raw['merchant'] ?? ''),
              String(raw['note'] ?? ''),
              String(raw['source'] ?? 'manual'),
              createdAt,
              incomingUpdated,
              deletedAt,
            ),
        );
      }
    }

    for (const raw of bootstrap.savingsGoals ?? []) {
      if (raw['isSeed'] === true) continue;
      const id = String(raw['id']);
      const incomingUpdated = parseUserDate(raw['updatedAt'], this.clock()).toISOString();
      const createdAt = parseUserDate(raw['createdAt'] ?? incomingUpdated, this.clock()).toISOString();
      const deletedAt = raw['deletedAt'] != null ? parseUserDate(raw['deletedAt']).toISOString() : null;
      const deadline = raw['deadline'] != null ? parseUserDate(raw['deadline']).toISOString() : null;
      const targetAmount = asPositiveAmount(raw['targetAmount'], '目标金额');
      const currentManualAmount = asFiniteNumber(raw['currentManualAmount'] ?? 0, '已存金额');
      const existing = await this.db
        .prepare(`SELECT updated_at FROM savings_goals WHERE id = ?`)
        .bind(id)
        .first<{ updated_at: string }>();
      if (!existing || incomingUpdated > existing.updated_at) {
        stmts.push(this.incSeqStmt());
        stmts.push(
          this.db
            .prepare(
              `INSERT OR REPLACE INTO savings_goals
               (id, name, target_amount, current_manual_amount, tracking_mode, linked_account_id, color_hex, icon_key, deadline, is_seed, created_at, updated_at, deleted_at, sync_status, server_seq)
               VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?, ?, ?, 'synced', ${CUR_SEQ_EXPR})`,
            )
            .bind(
              id,
              String(raw['name']),
              targetAmount,
              currentManualAmount,
              String(raw['trackingMode']) as GoalTrackingMode,
              raw['linkedAccountId'] != null ? String(raw['linkedAccountId']) : null,
              Number(raw['colorHex'] ?? 0xff638cc7),
              String(raw['iconKey'] ?? 'savings'),
              deadline,
              createdAt,
              incomingUpdated,
              deletedAt,
            ),
        );
      }
    }

    if (stmts.length > 0) {
      await this.db.batch(stmts);
    }
    return true;
  }

  async applySyncOp(deviceId: string, op: SyncOpInput): Promise<void> {
    const already = await this.db
      .prepare(`SELECT op_id FROM applied_ops WHERE op_id = ?`)
      .bind(op.opId)
      .first<{ op_id: string }>();
    if (already) return;

    const now = this.nowIso();
    const p = op.payload;
    const stmts: SqlStatement[] = [
      this.insertAppliedOpStmt(op.opId, deviceId, op.opType, now),
    ];

    switch (op.opType) {
      case 'upsert_account': {
        const acc = (p['account'] as Record<string, unknown>) ?? p;
        if (acc['isSeed'] === true) break;
        const id = String(acc['id']);
        const balance = asFiniteNumber(acc['balance'] ?? 0, '余额');
        const type = String(acc['type']) as AccountType;
        if (!['wechat', 'alipay', 'bankCard', 'cash', 'other'].includes(type)) {
          throw new SyncValidationError('账户类型无效', 'INVALID_ACCOUNT_TYPE');
        }
        const createdAt = parseUserDate(acc['createdAt'] ?? now, this.clock()).toISOString();
        const updatedAt = parseUserDate(acc['updatedAt'] ?? now, this.clock()).toISOString();
        const deletedAt = acc['deletedAt'] != null ? parseUserDate(acc['deletedAt']).toISOString() : null;

        stmts.push(this.incSeqStmt());
        stmts.push(
          this.db
            .prepare(
              `INSERT INTO accounts
               (id, name, type, balance, color_hex, icon_key, sort_order, is_seed, created_at, updated_at, deleted_at, sync_status, server_seq)
               VALUES (?, ?, ?, ?, ?, ?, ?, 0, ?, ?, ?, 'synced', ${CUR_SEQ_EXPR})
               ON CONFLICT(id) DO UPDATE SET
                 name = excluded.name,
                 type = excluded.type,
                 color_hex = excluded.color_hex,
                 icon_key = excluded.icon_key,
                 sort_order = excluded.sort_order,
                 is_seed = 0,
                 updated_at = excluded.updated_at,
                 deleted_at = COALESCE(excluded.deleted_at, accounts.deleted_at),
                 sync_status = 'synced',
                 server_seq = ${CUR_SEQ_EXPR}`,
            )
            .bind(
              id,
              String(acc['name']),
              type,
              balance,
              Number(acc['colorHex'] ?? 0xff568f96),
              String(acc['iconKey'] ?? 'wallet'),
              Number(acc['sortOrder'] ?? 0),
              createdAt,
              updatedAt,
              deletedAt,
            ),
        );
        break;
      }

      case 'calibrate_account': {
        const id = String(p['accountId']);
        const newBalance = asFiniteNumber(p['newBalance'], '校准余额');
        const updatedAt = parseUserDate(p['updatedAt'] ?? now, this.clock()).toISOString();
        await this.getAccountOrThrow(id);
        stmts.push(this.incSeqStmt());
        stmts.push(
          this.db
            .prepare(
              `UPDATE accounts
               SET balance = ?, updated_at = ?, sync_status = 'synced', server_seq = ${CUR_SEQ_EXPR}
               WHERE id = ? AND deleted_at IS NULL`,
            )
            .bind(newBalance, updatedAt, id),
        );
        break;
      }

      case 'delete_account': {
        const id = String(p['id']);
        const deletedAt = parseUserDate(p['deletedAt'] ?? now, this.clock()).toISOString();
        const updatedAt = parseUserDate(p['updatedAt'] ?? now, this.clock()).toISOString();
        stmts.push(this.incSeqStmt());
        stmts.push(
          this.db
            .prepare(
              `UPDATE accounts
               SET deleted_at = ?, updated_at = ?, sync_status = 'synced', server_seq = ${CUR_SEQ_EXPR}
               WHERE id = ? AND deleted_at IS NULL`,
            )
            .bind(deletedAt, updatedAt, id),
        );
        break;
      }

      case 'upsert_category': {
        const cat = (p['category'] as Record<string, unknown>) ?? p;
        const id = String(cat['id']);
        const createdAt = parseUserDate(cat['createdAt'] ?? now, this.clock()).toISOString();
        const updatedAt = parseUserDate(cat['updatedAt'] ?? now, this.clock()).toISOString();
        const deletedAt = cat['deletedAt'] != null ? parseUserDate(cat['deletedAt']).toISOString() : null;
        stmts.push(this.incSeqStmt());
        stmts.push(
          this.db
            .prepare(
              `INSERT INTO categories
               (id, name, is_food, is_income, icon_key, color_hex, theme_key, sort_order, is_system, created_at, updated_at, deleted_at, sync_status, server_seq)
               VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'synced', ${CUR_SEQ_EXPR})
               ON CONFLICT(id) DO UPDATE SET
                 name = excluded.name,
                 is_food = excluded.is_food,
                 is_income = excluded.is_income,
                 icon_key = excluded.icon_key,
                 color_hex = excluded.color_hex,
                 theme_key = excluded.theme_key,
                 sort_order = excluded.sort_order,
                 is_system = excluded.is_system,
                 updated_at = excluded.updated_at,
                 deleted_at = excluded.deleted_at,
                 sync_status = 'synced',
                 server_seq = ${CUR_SEQ_EXPR}`,
            )
            .bind(
              id,
              String(cat['name']),
              cat['isFood'] ? 1 : 0,
              cat['isIncome'] ? 1 : 0,
              String(cat['iconKey'] ?? 'category'),
              Number(cat['colorHex'] ?? 0xff648e91),
              String(cat['themeKey'] ?? 'other'),
              Number(cat['sortOrder'] ?? 0),
              cat['isSystem'] ? 1 : 0,
              createdAt,
              updatedAt,
              deletedAt,
            ),
        );
        break;
      }

      case 'delete_category': {
        const id = String(p['id']);
        const deletedAt = parseUserDate(p['deletedAt'] ?? now, this.clock()).toISOString();
        const updatedAt = parseUserDate(p['updatedAt'] ?? now, this.clock()).toISOString();
        stmts.push(this.incSeqStmt());
        stmts.push(
          this.db
            .prepare(
              `UPDATE categories
               SET deleted_at = ?, updated_at = ?, sync_status = 'synced', server_seq = ${CUR_SEQ_EXPR}
               WHERE id = ? AND deleted_at IS NULL`,
            )
            .bind(deletedAt, updatedAt, id),
        );
        break;
      }

      case 'add_transaction': {
        const raw = (p['transaction'] as Record<string, unknown>) ?? p;
        if (raw['source'] === 'seed') break;
        const id = String(raw['id']);
        const existing = await this.db
          .prepare(`SELECT id FROM transactions WHERE id = ?`)
          .bind(id)
          .first<{ id: string }>();
        if (existing) break; // Already imported (e.g. bootstrap), record applied_ops only.

        const type = String(raw['type']) as TransactionType;
        const amount = asPositiveAmount(raw['amount']);
        const accountId = String(raw['accountId']);
        const toAccountId = raw['toAccountId'] != null ? String(raw['toAccountId']) : null;
        const categoryId = raw['categoryId'] != null ? String(raw['categoryId']) : null;
        const occurredAt = parseUserDate(raw['occurredAt']).toISOString();
        const createdAt = parseUserDate(raw['createdAt'] ?? now, this.clock()).toISOString();
        const updatedAt = parseUserDate(raw['updatedAt'] ?? now, this.clock()).toISOString();

        await this.validateTransactionFields(type, amount, accountId, toAccountId, categoryId);

        const row: TransactionRow = {
          id,
          type,
          amount,
          currency: String(raw['currency'] ?? 'CNY'),
          original_amount: raw['originalAmount'] != null ? Number(raw['originalAmount']) : null,
          original_currency: raw['originalCurrency'] != null ? String(raw['originalCurrency']) : null,
          category_id: categoryId,
          account_id: accountId,
          to_account_id: toAccountId,
          occurred_at: occurredAt,
          merchant: String(raw['merchant'] ?? ''),
          note: String(raw['note'] ?? ''),
          source: String(raw['source'] ?? 'manual'),
          created_at: createdAt,
          updated_at: updatedAt,
          deleted_at: null,
          sync_status: 'synced',
          server_seq: 0,
        };

        stmts.push(this.incSeqStmt());
        stmts.push(
          this.db
            .prepare(
              `INSERT INTO transactions
               (id, type, amount, currency, original_amount, original_currency, category_id, account_id, to_account_id, occurred_at, merchant, note, source, created_at, updated_at, deleted_at, sync_status, server_seq)
               VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NULL, 'synced', ${CUR_SEQ_EXPR})`,
            )
            .bind(
              row.id,
              row.type,
              row.amount,
              row.currency,
              row.original_amount,
              row.original_currency,
              row.category_id,
              row.account_id,
              row.to_account_id,
              row.occurred_at,
              row.merchant,
              row.note,
              row.source,
              row.created_at,
              row.updated_at,
            ),
        );
        stmts.push(...this.txBalanceDeltaStmts(row, 1, now));
        break;
      }

      case 'update_transaction': {
        const raw = (p['transaction'] as Record<string, unknown>) ?? p;
        const id = String(raw['id']);
        const old = await this.db
          .prepare(`SELECT * FROM transactions WHERE id = ?`)
          .bind(id)
          .first<TransactionRow>();
        if (!old || old.deleted_at !== null) {
          throw new SyncValidationError(`待修改账单不存在或已删除：${id}`, 'TX_NOT_FOUND');
        }
        const type = String(raw['type']) as TransactionType;
        const amount = asPositiveAmount(raw['amount']);
        const accountId = String(raw['accountId']);
        const toAccountId = raw['toAccountId'] != null ? String(raw['toAccountId']) : null;
        const categoryId = raw['categoryId'] != null ? String(raw['categoryId']) : null;
        const occurredAt = parseUserDate(raw['occurredAt']).toISOString();
        const updatedAt = parseUserDate(raw['updatedAt'] ?? now, this.clock()).toISOString();

        await this.validateTransactionFields(type, amount, accountId, toAccountId, categoryId);

        const nextTx = { type, amount, account_id: accountId, to_account_id: toAccountId };
        stmts.push(this.incSeqStmt());
        stmts.push(...this.txBalanceDeltaStmts(old, -1, now, id));
        stmts.push(...this.txBalanceDeltaStmts(nextTx, 1, now, id));
        stmts.push(
          this.db
            .prepare(
              `UPDATE transactions
               SET type = ?, amount = ?, currency = ?, original_amount = ?, original_currency = ?,
                   category_id = ?, account_id = ?, to_account_id = ?, occurred_at = ?,
                   merchant = ?, note = ?, updated_at = ?, sync_status = 'synced', server_seq = ${CUR_SEQ_EXPR}
               WHERE id = ? AND deleted_at IS NULL`,
            )
            .bind(
              type,
              amount,
              String(raw['currency'] ?? old.currency),
              raw['originalAmount'] != null ? Number(raw['originalAmount']) : null,
              raw['originalCurrency'] != null ? String(raw['originalCurrency']) : null,
              categoryId,
              accountId,
              toAccountId,
              occurredAt,
              String(raw['merchant'] ?? ''),
              String(raw['note'] ?? ''),
              updatedAt,
              id,
            ),
        );
        break;
      }

      case 'delete_transaction': {
        const id = String(p['id']);
        const old = await this.db
          .prepare(`SELECT * FROM transactions WHERE id = ?`)
          .bind(id)
          .first<TransactionRow>();
        if (old && old.deleted_at === null) {
          const deletedAt = parseUserDate(p['deletedAt'] ?? now, this.clock()).toISOString();
          const updatedAt = parseUserDate(p['updatedAt'] ?? now, this.clock()).toISOString();
          stmts.push(this.incSeqStmt());
          stmts.push(...this.txBalanceDeltaStmts(old, -1, now, id));
          stmts.push(
            this.db
              .prepare(
                `UPDATE transactions
                 SET deleted_at = ?, updated_at = ?, sync_status = 'synced', server_seq = ${CUR_SEQ_EXPR}
                 WHERE id = ? AND deleted_at IS NULL`,
              )
              .bind(deletedAt, updatedAt, id),
          );
        }
        break;
      }

      case 'upsert_goal': {
        const g = (p['goal'] as Record<string, unknown>) ?? p;
        if (g['isSeed'] === true) break;
        const id = String(g['id']);
        const targetAmount = asPositiveAmount(g['targetAmount'], '目标金额');
        const currentManualAmount = asFiniteNumber(g['currentManualAmount'] ?? 0, '已存金额');
        const mode = String(g['trackingMode']) as GoalTrackingMode;
        if (!['totalBalance', 'linkedAccount', 'manual'].includes(mode)) {
          throw new SyncValidationError('目标追踪模式无效', 'INVALID_GOAL_MODE');
        }
        const linkedAccountId = g['linkedAccountId'] != null ? String(g['linkedAccountId']) : null;
        if (mode === 'linkedAccount' && linkedAccountId) {
          await this.getAccountOrThrow(linkedAccountId);
        }
        const deadline = g['deadline'] != null ? parseUserDate(g['deadline']).toISOString() : null;
        const createdAt = parseUserDate(g['createdAt'] ?? now, this.clock()).toISOString();
        const updatedAt = parseUserDate(g['updatedAt'] ?? now, this.clock()).toISOString();
        const deletedAt = g['deletedAt'] != null ? parseUserDate(g['deletedAt']).toISOString() : null;

        stmts.push(this.incSeqStmt());
        stmts.push(
          this.db
            .prepare(
              `INSERT INTO savings_goals
               (id, name, target_amount, current_manual_amount, tracking_mode, linked_account_id, color_hex, icon_key, deadline, is_seed, created_at, updated_at, deleted_at, sync_status, server_seq)
               VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?, ?, ?, 'synced', ${CUR_SEQ_EXPR})
               ON CONFLICT(id) DO UPDATE SET
                 name = excluded.name,
                 target_amount = excluded.target_amount,
                 tracking_mode = excluded.tracking_mode,
                 linked_account_id = excluded.linked_account_id,
                 color_hex = excluded.color_hex,
                 icon_key = excluded.icon_key,
                 deadline = excluded.deadline,
                 is_seed = 0,
                 updated_at = excluded.updated_at,
                 deleted_at = COALESCE(excluded.deleted_at, savings_goals.deleted_at),
                 sync_status = 'synced',
                 server_seq = ${CUR_SEQ_EXPR}`,
            )
            .bind(
              id,
              String(g['name']),
              targetAmount,
              currentManualAmount,
              mode,
              linkedAccountId,
              Number(g['colorHex'] ?? 0xff638cc7),
              String(g['iconKey'] ?? 'savings'),
              deadline,
              createdAt,
              updatedAt,
              deletedAt,
            ),
        );
        break;
      }

      case 'adjust_goal': {
        const id = String(p['goalId']);
        const g = await this.db
          .prepare(`SELECT * FROM savings_goals WHERE id = ?`)
          .bind(id)
          .first<SavingsGoalRow>();
        if (!g || g.deleted_at !== null) {
          throw new SyncValidationError(`未找到储蓄目标：${id}`, 'GOAL_NOT_FOUND');
        }
        const delta = p['deltaAmount'] != null ? asFiniteNumber(p['deltaAmount'], '调整金额') : null;
        const newTarget = p['newTargetAmount'] != null ? asPositiveAmount(p['newTargetAmount'], '目标金额') : null;
        const fromAccountId = p['fromAccountId'] != null ? String(p['fromAccountId']) : null;
        if (delta === null && newTarget === null) {
          throw new SyncValidationError('请提供目标调整金额或新目标额', 'INVALID_GOAL_ADJUST');
        }
        if (delta !== null) {
          if (g.tracking_mode !== 'manual') {
            throw new SyncValidationError('仅独立存钱罐模式支持调整存款', 'INVALID_GOAL_MODE');
          }
          if (addMoney(g.current_manual_amount, delta) < 0) {
            throw new SyncValidationError('调整后存钱罐余额不能为负数', 'INVALID_GOAL_BALANCE');
          }
          if (fromAccountId) {
            await this.getAccountOrThrow(fromAccountId);
          }
        }
        const updatedAt = parseUserDate(p['updatedAt'] ?? now, this.clock()).toISOString();
        stmts.push(this.incSeqStmt());
        if (delta !== null && fromAccountId) {
          stmts.push(this.balanceDeltaStmt(fromAccountId, -delta, now));
        }
        stmts.push(
          this.db
            .prepare(
              `UPDATE savings_goals
               SET current_manual_amount = ROUND((current_manual_amount + ?) * 100.0) / 100.0,
                   target_amount = COALESCE(?, target_amount),
                   updated_at = ?,
                   sync_status = 'synced',
                   server_seq = ${CUR_SEQ_EXPR}
               WHERE id = ? AND deleted_at IS NULL
                 AND ROUND((current_manual_amount + ?) * 100.0) / 100.0 >= 0`,
            )
            .bind(delta ?? 0, newTarget, updatedAt, id, delta ?? 0),
        );
        break;
      }

      case 'delete_goal': {
        const id = String(p['id']);
        const deletedAt = parseUserDate(p['deletedAt'] ?? now, this.clock()).toISOString();
        const updatedAt = parseUserDate(p['updatedAt'] ?? now, this.clock()).toISOString();
        stmts.push(this.incSeqStmt());
        stmts.push(
          this.db
            .prepare(
              `UPDATE savings_goals
               SET deleted_at = ?, updated_at = ?, sync_status = 'synced', server_seq = ${CUR_SEQ_EXPR}
               WHERE id = ? AND deleted_at IS NULL`,
            )
            .bind(deletedAt, updatedAt, id),
        );
        break;
      }

      default:
        throw new SyncValidationError(`未知同步操作类型：${op.opType}`, 'UNKNOWN_OP_TYPE');
    }

    try {
      await this.db.batch(stmts);
    } catch (err) {
      if (isUniqueConstraintError(err, 'applied_ops')) {
        // Concurrent duplicate opId rolled back cleanly; treat as idempotent success.
        return;
      }
      if (op.opType === 'add_transaction' && isUniqueConstraintError(err, 'transactions')) {
        // Same transaction id concurrently inserted; record opId idempotently without double-deducting.
        await this.db
          .prepare(`INSERT OR IGNORE INTO applied_ops (op_id, device_id, op_type, applied_at) VALUES (?, ?, ?, ?)`)
          .bind(op.opId, deviceId, op.opType, now)
          .run();
        return;
      }
      throw err;
    }
  }

  async pullChanges(sinceSeq: number): Promise<{
    serverSeq: number;
    serverTime: string;
    hasRealData: boolean;
    accounts: Record<string, unknown>[];
    categories: Record<string, unknown>[];
    transactions: Record<string, unknown>[];
    savingsGoals: Record<string, unknown>[];
  }> {
    // Single batch guarantees a consistent point-in-time snapshot across seq + all 4 tables.
    const results = await this.db.batch([
      this.db.prepare(`SELECT value FROM sync_meta WHERE key = 'current_seq'`),
      this.db.prepare(`SELECT 1 AS ok FROM accounts WHERE deleted_at IS NULL AND is_seed = 0 LIMIT 1`),
      this.db.prepare(`SELECT 1 AS ok FROM transactions WHERE deleted_at IS NULL AND source != 'seed' LIMIT 1`),
      this.db.prepare(`SELECT * FROM accounts WHERE server_seq > ? ORDER BY server_seq ASC`).bind(sinceSeq),
      this.db.prepare(`SELECT * FROM categories WHERE server_seq > ? ORDER BY server_seq ASC`).bind(sinceSeq),
      this.db.prepare(`SELECT * FROM transactions WHERE server_seq > ? ORDER BY server_seq ASC`).bind(sinceSeq),
      this.db.prepare(`SELECT * FROM savings_goals WHERE server_seq > ? ORDER BY server_seq ASC`).bind(sinceSeq),
    ]);

    const seqRow = results[0]?.results[0] as { value: string } | undefined;
    const serverSeq = seqRow ? Number(seqRow.value) || 0 : 0;
    const hasRealAcc = (results[1]?.results.length ?? 0) > 0;
    const hasRealTx = (results[2]?.results.length ?? 0) > 0;

    return {
      serverSeq,
      serverTime: this.nowIso(),
      hasRealData: hasRealAcc || hasRealTx,
      accounts: (results[3]?.results as unknown as AccountRow[] ?? []).map(accountRowToJson),
      categories: (results[4]?.results as unknown as CategoryRow[] ?? []).map(categoryRowToJson),
      transactions: (results[5]?.results as unknown as TransactionRow[] ?? []).map(txRowToJson),
      savingsGoals: (results[6]?.results as unknown as SavingsGoalRow[] ?? []).map(goalRowToJson),
    };
  }

  // ---- MCP Read & Analysis Helpers ----

  private async activeAccounts(): Promise<AccountRow[]> {
    return (
      await this.db
        .prepare(`SELECT * FROM accounts WHERE deleted_at IS NULL ORDER BY sort_order ASC, created_at ASC`)
        .all<AccountRow>()
    ).results;
  }

  private async activeCategories(): Promise<CategoryRow[]> {
    return (
      await this.db
        .prepare(`SELECT * FROM categories WHERE deleted_at IS NULL ORDER BY sort_order ASC, created_at ASC`)
        .all<CategoryRow>()
    ).results;
  }

  private async activeGoals(): Promise<SavingsGoalRow[]> {
    return (
      await this.db
        .prepare(`SELECT * FROM savings_goals WHERE deleted_at IS NULL ORDER BY created_at ASC`)
        .all<SavingsGoalRow>()
    ).results;
  }

  private async findUniqueAccountByName(name: string): Promise<AccountRow> {
    const accounts = (await this.activeAccounts()).filter((a) => a.name === name);
    if (accounts.length !== 1) {
      throw new SyncValidationError(`无法唯一匹配账户：${name}`, 'ACCOUNT_NOT_FOUND');
    }
    return accounts[0]!;
  }

  private async findUniqueCategoryByName(name: string): Promise<CategoryRow> {
    const categories = (await this.activeCategories()).filter((c) => c.name === name);
    if (categories.length !== 1) {
      throw new SyncValidationError(`无法唯一匹配分类：${name}`, 'CATEGORY_NOT_FOUND');
    }
    return categories[0]!;
  }

  private computeGoalCurrentAmount(goal: SavingsGoalRow, accounts: AccountRow[]): number {
    if (goal.tracking_mode === 'totalBalance') {
      return accounts.reduce((acc, a) => addMoney(acc, a.balance), 0);
    }
    if (goal.tracking_mode === 'linkedAccount') {
      const linked = accounts.find((a) => a.id === goal.linked_account_id);
      return linked ? linked.balance : 0;
    }
    return goal.current_manual_amount;
  }

  async listAccountsAndCategories(): Promise<Record<string, unknown>> {
    const results = await this.db.batch([
      this.db.prepare(`SELECT * FROM accounts WHERE deleted_at IS NULL ORDER BY sort_order ASC, created_at ASC`),
      this.db.prepare(`SELECT * FROM categories WHERE deleted_at IS NULL ORDER BY sort_order ASC, created_at ASC`),
    ]);
    return {
      accounts: ((results[0]?.results ?? []) as unknown as AccountRow[]).map(accountRowToJson),
      categories: ((results[1]?.results ?? []) as unknown as CategoryRow[]).map(categoryRowToJson),
    };
  }

  async queryTransactions(args: Record<string, unknown>): Promise<Record<string, unknown>> {
    const limitRaw = args['limit'] != null ? Number(args['limit']) : 30;
    const limit = Math.min(Math.max(Math.trunc(limitRaw) || 30, 1), 100);
    const startBound = args['start_date']
      ? getPeriodBounds('day', args['start_date'], this.clock()).start
      : null;
    const endBound = args['end_date']
      ? getPeriodBounds('day', args['end_date'], this.clock()).endExclusive
      : null;

    let categoryId: string | null = null;
    if (args['category_name']) {
      categoryId = (await this.findUniqueCategoryByName(String(args['category_name']))).id;
    }

    let accountId: string | null = null;
    if (args['account_name']) {
      accountId = (await this.findUniqueAccountByName(String(args['account_name']))).id;
    }

    const keyword = args['keyword'] ? String(args['keyword']).trim().toLowerCase() : null;
    const typeFilter = args['type'] ? String(args['type']) : null;

    const all = (
      await this.db
        .prepare(`SELECT * FROM transactions WHERE deleted_at IS NULL ORDER BY occurred_at DESC`)
        .all<TransactionRow>()
    ).results;

    const matched = all.filter((t) => {
      const tMs = parseUserDate(t.occurred_at, this.clock()).getTime();
      if (startBound && tMs < startBound.getTime()) return false;
      if (endBound && tMs >= endBound.getTime()) return false;
      if (categoryId && t.category_id !== categoryId) return false;
      if (accountId && t.account_id !== accountId && t.to_account_id !== accountId) return false;
      if (typeFilter && t.type !== typeFilter) return false;
      if (keyword) {
        const hay = `${t.merchant} ${t.note}`.toLowerCase();
        if (!hay.includes(keyword)) return false;
      }
      return true;
    });

    return {
      count: matched.length,
      transactions: matched.slice(0, limit).map(txRowToJson),
    };
  }

  async getSummary(args: Record<string, unknown>): Promise<Record<string, unknown>> {
    const period = String(args['period']) as 'day' | 'week' | 'month';
    if (!['day', 'week', 'month'].includes(period)) {
      throw new SyncValidationError('统计周期无效，仅支持 day / week / month', 'INVALID_PERIOD');
    }
    const { start, endExclusive } = getPeriodBounds(period, args['date'], this.clock());
    const results = await this.db.batch([
      this.db.prepare(`SELECT * FROM categories WHERE deleted_at IS NULL ORDER BY sort_order ASC, created_at ASC`),
      this.db.prepare(`SELECT * FROM transactions WHERE deleted_at IS NULL`),
    ]);
    const categories = (results[0]?.results ?? []) as unknown as CategoryRow[];
    const allTx = (results[1]?.results ?? []) as unknown as TransactionRow[];

    const catById = new Map(categories.map((c) => [c.id, c]));
    let foodExpense = 0;
    let otherExpense = 0;
    let totalIncome = 0;
    let transactionCount = 0;

    for (const t of allTx) {
      const ms = parseUserDate(t.occurred_at, this.clock()).getTime();
      if (ms < start.getTime() || ms >= endExclusive.getTime()) continue;
      transactionCount++;
      if (t.type === 'expense') {
        const isFood = t.category_id ? catById.get(t.category_id)?.is_food === 1 : false;
        if (isFood) {
          foodExpense = addMoney(foodExpense, t.amount);
        } else {
          otherExpense = addMoney(otherExpense, t.amount);
        }
      } else if (t.type === 'income') {
        totalIncome = addMoney(totalIncome, t.amount);
      }
    }

    return {
      start: start.toISOString(),
      endExclusive: endExclusive.toISOString(),
      foodExpense,
      otherExpense,
      totalExpense: addMoney(foodExpense, otherExpense),
      totalIncome,
      transactionCount,
    };
  }

  async getCategoryBreakdown(args: Record<string, unknown>): Promise<Record<string, unknown>> {
    const type = (args['type'] ? String(args['type']) : 'expense') as 'expense' | 'income';
    if (type !== 'expense' && type !== 'income') {
      throw new SyncValidationError('分类排行 type 仅支持 expense 或 income', 'INVALID_TYPE');
    }

    let start: Date;
    let endExclusive: Date;
    if (args['start_date'] || args['end_date']) {
      start = args['start_date']
        ? getPeriodBounds('day', args['start_date'], this.clock()).start
        : new Date(0);
      endExclusive = args['end_date']
        ? getPeriodBounds('day', args['end_date'], this.clock()).endExclusive
        : new Date(8640000000000000);
    } else {
      const period = (args['period'] ? String(args['period']) : 'month') as 'day' | 'week' | 'month';
      if (!['day', 'week', 'month'].includes(period)) {
        throw new SyncValidationError('统计周期无效，仅支持 day / week / month', 'INVALID_PERIOD');
      }
      ({ start, endExclusive } = getPeriodBounds(period, args['date'], this.clock()));
    }

    const results = await this.db.batch([
      this.db.prepare(`SELECT * FROM categories WHERE deleted_at IS NULL ORDER BY sort_order ASC, created_at ASC`),
      this.db.prepare(`SELECT * FROM transactions WHERE deleted_at IS NULL AND type = ?`).bind(type),
    ]);
    const categories = (results[0]?.results ?? []) as unknown as CategoryRow[];
    const allTx = (results[1]?.results ?? []) as unknown as TransactionRow[];

    const catById = new Map(categories.map((c) => [c.id, c]));
    const buckets = new Map<
      string,
      { categoryId: string | null; categoryName: string; isFood: boolean; total: number; count: number }
    >();
    let grandTotal = 0;

    for (const t of allTx) {
      const ms = parseUserDate(t.occurred_at, this.clock()).getTime();
      if (ms < start.getTime() || ms >= endExclusive.getTime()) continue;
      grandTotal = addMoney(grandTotal, t.amount);
      const cat = t.category_id ? catById.get(t.category_id) : undefined;
      const key = cat?.id ?? '__uncategorized__';
      const entry = buckets.get(key) ?? {
        categoryId: cat?.id ?? null,
        categoryName: cat?.name ?? '未分类',
        isFood: cat?.is_food === 1,
        total: 0,
        count: 0,
      };
      entry.total = addMoney(entry.total, t.amount);
      entry.count += 1;
      buckets.set(key, entry);
    }

    const breakdown = [...buckets.values()]
      .sort((a, b) => b.total - a.total)
      .map((item) => ({
        ...item,
        ratio: grandTotal > 0 ? Math.round((item.total / grandTotal) * 10000) / 10000 : 0,
      }));

    return {
      type,
      start: start.toISOString(),
      endExclusive: endExclusive.toISOString(),
      totalAmount: grandTotal,
      breakdown,
    };
  }

  async getWalletOverview(): Promise<Record<string, unknown>> {
    const results = await this.db.batch([
      this.db.prepare(`SELECT * FROM accounts WHERE deleted_at IS NULL ORDER BY sort_order ASC, created_at ASC`),
      this.db.prepare(`SELECT * FROM savings_goals WHERE deleted_at IS NULL ORDER BY created_at ASC`),
    ]);
    const accounts = (results[0]?.results ?? []) as unknown as AccountRow[];
    const goals = (results[1]?.results ?? []) as unknown as SavingsGoalRow[];
    const totalBalance = accounts.reduce((acc, a) => addMoney(acc, a.balance), 0);
    return {
      totalBalance,
      accounts: accounts.map(accountRowToJson),
      goals: goals.map((g) => {
        const currentAmount = this.computeGoalCurrentAmount(g, accounts);
        const progress = g.target_amount > 0 ? Math.min(Math.max(currentAmount / g.target_amount, 0), 1) : 0;
        return {
          ...goalRowToJson(g),
          currentAmount,
          progress,
        };
      }),
    };
  }

  // ---- MCP Direct Mutations (Validate-Before-Write + Single Batch Transaction) ----

  async mcpAddTransaction(args: Record<string, unknown>): Promise<Record<string, unknown>> {
    const type = String(args['type']) as TransactionType;
    const amount = asPositiveAmount(args['amount']);
    const account = await this.findUniqueAccountByName(String(args['account_name']));
    const toAccount = args['to_account_name']
      ? await this.findUniqueAccountByName(String(args['to_account_name']))
      : null;
    const category = args['category_name']
      ? await this.findUniqueCategoryByName(String(args['category_name']))
      : null;

    await this.validateTransactionFields(type, amount, account.id, toAccount?.id ?? null, category?.id ?? null);

    const now = this.nowIso();
    const occurredAt = parseUserDate(args['occurred_at'], this.clock()).toISOString();
    const id = crypto.randomUUID();
    const row: TransactionRow = {
      id,
      type,
      amount,
      currency: 'CNY',
      original_amount: null,
      original_currency: null,
      category_id: category?.id ?? null,
      account_id: account.id,
      to_account_id: toAccount?.id ?? null,
      occurred_at: occurredAt,
      merchant: args['merchant'] ? String(args['merchant']) : '',
      note: args['note'] ? String(args['note']) : '',
      source: 'mcp',
      created_at: now,
      updated_at: now,
      deleted_at: null,
      sync_status: 'synced',
      server_seq: 0,
    };

    const stmts: SqlStatement[] = [
      this.incSeqStmt(),
      ...this.txBalanceDeltaStmts(row, 1, now),
      this.db
        .prepare(
          `INSERT INTO transactions
           (id, type, amount, currency, original_amount, original_currency, category_id, account_id, to_account_id, occurred_at, merchant, note, source, created_at, updated_at, deleted_at, sync_status, server_seq)
           VALUES (?, ?, ?, ?, NULL, NULL, ?, ?, ?, ?, ?, ?, 'mcp', ?, ?, NULL, 'synced', ${CUR_SEQ_EXPR})`,
        )
        .bind(
          row.id,
          row.type,
          row.amount,
          row.currency,
          row.category_id,
          row.account_id,
          row.to_account_id,
          row.occurred_at,
          row.merchant,
          row.note,
          row.created_at,
          row.updated_at,
        ),
      this.db.prepare(`SELECT * FROM transactions WHERE id = ?`).bind(id),
      this.db.prepare(`SELECT balance FROM accounts WHERE id = ?`).bind(account.id),
    ];

    const res = await this.db.batch(stmts);
    const savedTx = res[stmts.length - 2]?.results[0] as unknown as TransactionRow | undefined;
    const accRow = res[stmts.length - 1]?.results[0] as { balance: number } | undefined;

    return {
      ok: true,
      transaction: txRowToJson(savedTx ?? row),
      accountBalance: accRow?.balance ?? account.balance,
    };
  }

  async mcpUpdateTransaction(args: Record<string, unknown>): Promise<Record<string, unknown>> {
    const id = String(args['transaction_id']);
    const old = await this.db
      .prepare(`SELECT * FROM transactions WHERE id = ?`)
      .bind(id)
      .first<TransactionRow>();
    if (!old || old.deleted_at !== null) {
      throw new SyncValidationError(`未找到账单：${id}`, 'TX_NOT_FOUND');
    }

    // Validate & parse ALL fields BEFORE writing anything to the database.
    const amount = args['amount'] != null ? asPositiveAmount(args['amount']) : old.amount;
    const accountId = args['account_name']
      ? (await this.findUniqueAccountByName(String(args['account_name']))).id
      : old.account_id;
    const toAccountId = args['to_account_name']
      ? (await this.findUniqueAccountByName(String(args['to_account_name']))).id
      : old.to_account_id;
    const categoryId = args['category_name']
      ? (await this.findUniqueCategoryByName(String(args['category_name']))).id
      : old.category_id;
    const occurredAt = args['occurred_at'] !== undefined
      ? parseUserDate(args['occurred_at']).toISOString()
      : old.occurred_at;
    const merchant = args['merchant'] !== undefined ? String(args['merchant']) : old.merchant;
    const note = args['note'] !== undefined ? String(args['note']) : old.note;

    await this.validateTransactionFields(old.type, amount, accountId, toAccountId, categoryId);

    const now = this.nowIso();
    const nextTx = { type: old.type, amount, account_id: accountId, to_account_id: toAccountId };
    const stmts: SqlStatement[] = [
      this.incSeqStmt(),
      ...this.txBalanceDeltaStmts(old, -1, now, id),
      ...this.txBalanceDeltaStmts(nextTx, 1, now, id),
      this.db
        .prepare(
          `UPDATE transactions
           SET amount = ?, account_id = ?, to_account_id = ?, category_id = ?, occurred_at = ?,
               merchant = ?, note = ?, updated_at = ?, sync_status = 'synced', server_seq = ${CUR_SEQ_EXPR}
           WHERE id = ? AND deleted_at IS NULL`,
        )
        .bind(amount, accountId, toAccountId, categoryId, occurredAt, merchant, note, now, id),
      this.db.prepare(`SELECT * FROM transactions WHERE id = ?`).bind(id),
    ];

    const res = await this.db.batch(stmts);
    const updatedRow = res[stmts.length - 1]?.results[0] as unknown as TransactionRow;
    return { ok: true, transaction: txRowToJson(updatedRow) };
  }

  async mcpDeleteTransaction(args: Record<string, unknown>): Promise<Record<string, unknown>> {
    const id = String(args['transaction_id']);
    const old = await this.db
      .prepare(`SELECT * FROM transactions WHERE id = ?`)
      .bind(id)
      .first<TransactionRow>();
    if (!old || old.deleted_at !== null) {
      throw new SyncValidationError(`账单不存在或已删除：${id}`, 'TX_NOT_FOUND');
    }

    const now = this.nowIso();
    await this.db.batch([
      this.incSeqStmt(),
      ...this.txBalanceDeltaStmts(old, -1, now, id),
      this.db
        .prepare(
          `UPDATE transactions
           SET deleted_at = ?, updated_at = ?, sync_status = 'synced', server_seq = ${CUR_SEQ_EXPR}
           WHERE id = ? AND deleted_at IS NULL`,
        )
        .bind(now, now, id),
    ]);
    return { ok: true, deletedId: id, reason: args['reason'] ?? '' };
  }

  async mcpUpdateSavingsGoal(args: Record<string, unknown>): Promise<Record<string, unknown>> {
    const goalName = String(args['goal_name']);
    const goals = (await this.activeGoals()).filter((g) => g.name === goalName);
    if (goals.length !== 1) {
      throw new SyncValidationError(`无法唯一匹配储蓄目标：${goalName}`, 'GOAL_NOT_FOUND');
    }
    const g = goals[0]!;
    const delta = args['delta_amount'] != null ? asFiniteNumber(args['delta_amount'], '存款增减额') : null;
    const newTarget = args['new_target_amount'] != null ? asPositiveAmount(args['new_target_amount'], '目标金额') : null;
    if (delta === null && newTarget === null) {
      throw new SyncValidationError('请至少提供 delta_amount 或 new_target_amount', 'INVALID_GOAL_ADJUST');
    }

    let fromAccId: string | null = null;
    if (delta !== null) {
      if (g.tracking_mode !== 'manual') {
        throw new SyncValidationError('仅独立存钱罐模式支持调整存款', 'INVALID_GOAL_MODE');
      }
      if (addMoney(g.current_manual_amount, delta) < 0) {
        throw new SyncValidationError('存款调整后不能为负数', 'INVALID_GOAL_BALANCE');
      }
      if (args['from_account_name']) {
        fromAccId = (await this.findUniqueAccountByName(String(args['from_account_name']))).id;
      }
    }

    const now = this.nowIso();
    const stmts: SqlStatement[] = [this.incSeqStmt()];
    if (delta !== null && fromAccId) {
      stmts.push(this.balanceDeltaStmt(fromAccId, -delta, now));
    }
    stmts.push(
      this.db
        .prepare(
          `UPDATE savings_goals
           SET current_manual_amount = ROUND((current_manual_amount + ?) * 100.0) / 100.0,
               target_amount = COALESCE(?, target_amount),
               updated_at = ?,
               sync_status = 'synced',
               server_seq = ${CUR_SEQ_EXPR}
           WHERE id = ? AND deleted_at IS NULL
             AND ROUND((current_manual_amount + ?) * 100.0) / 100.0 >= 0`,
        )
        .bind(delta ?? 0, newTarget, now, g.id, delta ?? 0),
    );
    stmts.push(this.db.prepare(`SELECT * FROM savings_goals WHERE id = ?`).bind(g.id));

    const res = await this.db.batch(stmts);
    const updatedRow = res[stmts.length - 1]?.results[0] as unknown as SavingsGoalRow;
    return { ok: true, goal: goalRowToJson(updatedRow) };
  }

  async mcpCalibrateBalance(args: Record<string, unknown>): Promise<Record<string, unknown>> {
    const account = await this.findUniqueAccountByName(String(args['account_name']));
    const newBalance = asFiniteNumber(args['new_balance'], '校准余额');
    const now = this.nowIso();
    const res = await this.db.batch([
      this.incSeqStmt(),
      this.db
        .prepare(
          `UPDATE accounts
           SET balance = ?, updated_at = ?, sync_status = 'synced', server_seq = ${CUR_SEQ_EXPR}
           WHERE id = ? AND deleted_at IS NULL`,
        )
        .bind(newBalance, now, account.id),
      this.db.prepare(`SELECT * FROM accounts WHERE id = ?`).bind(account.id),
    ]);
    const updated = res[2]?.results[0] as unknown as AccountRow;
    return { ok: true, account: accountRowToJson(updated) };
  }

  async mcpCreateAccount(args: Record<string, unknown>): Promise<Record<string, unknown>> {
    const name = String(args['name']).trim();
    if (!name) throw new SyncValidationError('账户名称不能为空', 'INVALID_NAME');
    const existing = (await this.activeAccounts()).find((a) => a.name === name);
    if (existing) throw new SyncValidationError(`已存在同名账户：${name}`, 'DUPLICATE_NAME');

    const type = (args['type'] ? String(args['type']) : 'other') as AccountType;
    if (!['wechat', 'alipay', 'bankCard', 'cash', 'other'].includes(type)) {
      throw new SyncValidationError('账户类型无效，仅支持 wechat / alipay / bankCard / cash / other', 'INVALID_ACCOUNT_TYPE');
    }
    const balance = args['initial_balance'] != null ? asFiniteNumber(args['initial_balance'], '初始余额') : 0;
    const iconByType: Record<AccountType, string> = {
      wechat: 'chat_bubble',
      alipay: 'account_balance_wallet',
      bankCard: 'credit_card',
      cash: 'payments',
      other: 'wallet',
    };
    const colorByType: Record<AccountType, number> = {
      wechat: 0xff5d8f7b,
      alipay: 0xff587fa3,
      bankCard: 0xff53637f,
      cash: 0xffa88962,
      other: 0xff568f96,
    };
    const all = await this.activeAccounts();
    const now = this.nowIso();
    const id = crypto.randomUUID();
    const res = await this.db.batch([
      this.incSeqStmt(),
      this.db
        .prepare(
          `INSERT INTO accounts
           (id, name, type, balance, color_hex, icon_key, sort_order, is_seed, created_at, updated_at, deleted_at, sync_status, server_seq)
           VALUES (?, ?, ?, ?, ?, ?, ?, 0, ?, ?, NULL, 'synced', ${CUR_SEQ_EXPR})`,
        )
        .bind(id, name, type, balance, colorByType[type], iconByType[type], all.length + 1, now, now),
      this.db.prepare(`SELECT * FROM accounts WHERE id = ?`).bind(id),
    ]);
    const row = res[2]?.results[0] as unknown as AccountRow;
    return { ok: true, account: accountRowToJson(row) };
  }

  async mcpCreateCategory(args: Record<string, unknown>): Promise<Record<string, unknown>> {
    const name = String(args['name']).trim();
    if (!name) throw new SyncValidationError('分类名称不能为空', 'INVALID_NAME');
    const existing = (await this.activeCategories()).find((c) => c.name === name);
    if (existing) throw new SyncValidationError(`已存在同名分类：${name}`, 'DUPLICATE_NAME');

    const isIncome = Boolean(args['is_income']);
    const isFood = isIncome ? false : Boolean(args['is_food']);
    const all = await this.activeCategories();
    const now = this.nowIso();
    const id = crypto.randomUUID();
    const iconKey = args['icon_key']
      ? String(args['icon_key'])
      : isIncome
        ? 'payments'
        : isFood
          ? 'restaurant'
          : 'category';
    const colorHex = isIncome ? 0xff49a182 : isFood ? 0xffee805f : 0xff648e91;
    const themeKey = isIncome ? 'salary' : isFood ? 'food' : 'other';

    const res = await this.db.batch([
      this.incSeqStmt(),
      this.db
        .prepare(
          `INSERT INTO categories
           (id, name, is_food, is_income, icon_key, color_hex, theme_key, sort_order, is_system, created_at, updated_at, deleted_at, sync_status, server_seq)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, 0, ?, ?, NULL, 'synced', ${CUR_SEQ_EXPR})`,
        )
        .bind(id, name, isFood ? 1 : 0, isIncome ? 1 : 0, iconKey, colorHex, themeKey, all.length + 1, now, now),
      this.db.prepare(`SELECT * FROM categories WHERE id = ?`).bind(id),
    ]);
    const row = res[2]?.results[0] as unknown as CategoryRow;
    return { ok: true, category: categoryRowToJson(row) };
  }

  async mcpCreateSavingsGoal(args: Record<string, unknown>): Promise<Record<string, unknown>> {
    const name = String(args['name']).trim();
    if (!name) throw new SyncValidationError('目标名称不能为空', 'INVALID_NAME');
    const targetAmount = asPositiveAmount(args['target_amount'], '目标金额');
    const trackingMode = (args['tracking_mode'] ? String(args['tracking_mode']) : 'manual') as GoalTrackingMode;
    if (!['totalBalance', 'linkedAccount', 'manual'].includes(trackingMode)) {
      throw new SyncValidationError('追踪模式无效，仅支持 totalBalance / linkedAccount / manual', 'INVALID_GOAL_MODE');
    }

    let linkedAccountId: string | null = null;
    if (trackingMode === 'linkedAccount') {
      if (!args['linked_account_name']) {
        throw new SyncValidationError('绑定账户模式必须提供 linked_account_name', 'MISSING_LINKED_ACCOUNT');
      }
      linkedAccountId = (await this.findUniqueAccountByName(String(args['linked_account_name']))).id;
    }

    const currentManualAmount =
      trackingMode === 'manual' && args['initial_amount'] != null
        ? asFiniteNumber(args['initial_amount'], '初始存入金额')
        : 0;
    const deadline = args['deadline'] ? parseUserDate(args['deadline']).toISOString() : null;
    const now = this.nowIso();
    const id = crypto.randomUUID();
    const res = await this.db.batch([
      this.incSeqStmt(),
      this.db
        .prepare(
          `INSERT INTO savings_goals
           (id, name, target_amount, current_manual_amount, tracking_mode, linked_account_id, color_hex, icon_key, deadline, is_seed, created_at, updated_at, deleted_at, sync_status, server_seq)
           VALUES (?, ?, ?, ?, ?, ?, ?, 'savings', ?, 0, ?, ?, NULL, 'synced', ${CUR_SEQ_EXPR})`,
        )
        .bind(
          id,
          name,
          targetAmount,
          currentManualAmount,
          trackingMode,
          linkedAccountId,
          0xff638cc7,
          deadline,
          now,
          now,
        ),
      this.db.prepare(`SELECT * FROM savings_goals WHERE id = ?`).bind(id),
    ]);
    const row = res[2]?.results[0] as unknown as SavingsGoalRow;
    return { ok: true, goal: goalRowToJson(row) };
  }
}
