import { describe, expect, it } from 'vitest';
import { createApp } from '../src/index.js';
import { Env } from '../src/types.js';
import { createTestDatabase, TestDbOptions } from './sqlite_test_db.js';

function createHarness(dbOptions: TestDbOptions = {}) {
  const db = createTestDatabase(dbOptions);
  const app = createApp(() => db);
  const env = {
    DB: {} as D1Database,
    SYNC_TOKEN: 'sync-secret-token-123456',
    MCP_TOKEN: 'mcp-secret-token-abcdef',
  } satisfies Env;

  async function req(
    pathname: string,
    init: { method?: string; token?: string; body?: unknown } = {},
  ) {
    const headers: Record<string, string> = {};
    if (init.body !== undefined) {
      headers['Content-Type'] = 'application/json';
    }
    if (init.token) {
      headers['Authorization'] = `Bearer ${init.token}`;
    }
    const request = new Request(`https://lumi-test.workers.dev${pathname}`, {
      method: init.method ?? 'GET',
      headers,
      body: init.body !== undefined ? JSON.stringify(init.body) : undefined,
    });
    const res = await app.fetch(request, env);
    const text = await res.text();
    const json = text ? JSON.parse(text) : null;
    return { status: res.status, json, headers: res.headers };
  }

  async function mcpRpc(
    method: string,
    params?: Record<string, unknown>,
    opts: { usePathToken?: boolean; token?: string } = {},
  ) {
    const path = opts.usePathToken
      ? `/mcp/${opts.token ?? env.MCP_TOKEN}`
      : '/mcp';
    return req(path, {
      method: 'POST',
      token: opts.usePathToken ? undefined : (opts.token ?? env.MCP_TOKEN),
      body: { jsonrpc: '2.0', id: 1, method, params },
    });
  }

  return { req, mcpRpc, env, db };
}

describe('LumiLedger Cloud Sync & Remote MCP', () => {
  it('initializes 18 default categories and enforces sync auth', async () => {
    const { req, env } = createHarness();

    const health = await req('/api/health');
    expect(health.status).toBe(200);
    expect(health.json.ok).toBe(true);

    const unauth = await req('/api/sync/status');
    expect(unauth.status).toBe(401);

    const wrong = await req('/api/sync/status', { token: 'wrong-token' });
    expect(wrong.status).toBe(401);

    const status = await req('/api/sync/status', { token: env.SYNC_TOKEN });
    expect(status.status).toBe(200);
    expect(status.json.counts.categories).toBe(18);
    expect(status.json.serverSeq).toBe(0);
  });

  it('P1-1 regression: overlapping concurrent writes (-25 MCP & -30 sync) atomically yield 945 and reject duplicate opId', async () => {
    const { req, mcpRpc, env } = createHarness({ yieldOnAsync: true });
    const now = '2026-12-08T10:00:00.000+08:00';

    const initSync = await req('/api/sync', {
      method: 'POST',
      token: env.SYNC_TOKEN,
      body: {
        deviceId: 'phone-1',
        sinceSeq: 0,
        ops: [
          {
            opId: 'op-acc-1',
            opType: 'upsert_account',
            payload: {
              id: 'acc-wechat',
              name: '微信零钱',
              type: 'wechat',
              balance: 1000,
              colorHex: 0xff5d8f7b,
              iconKey: 'chat_bubble',
              sortOrder: 1,
              isSeed: false,
              createdAt: now,
              updatedAt: now,
            },
          },
        ],
      },
    });
    expect(initSync.status).toBe(200);
    expect(initSync.json.ackedOpIds).toEqual(['op-acc-1']);

    // Fire MCP (-25) and Sync (-30) truly concurrently via Promise.all!
    const [mcpAdd, sync2] = await Promise.all([
      mcpRpc('tools/call', {
        name: 'add_transaction',
        arguments: {
          type: 'expense',
          amount: 25,
          account_name: '微信零钱',
          category_name: '奶茶零食',
          merchant: '瑞幸咖啡',
          occurred_at: '2026-12-08T12:30:00+08:00',
        },
      }),
      req('/api/sync', {
        method: 'POST',
        token: env.SYNC_TOKEN,
        body: {
          deviceId: 'phone-1',
          sinceSeq: initSync.json.serverSeq,
          ops: [
            {
              opId: 'op-tx-phone',
              opType: 'add_transaction',
              payload: {
                id: 'tx-phone-1',
                type: 'expense',
                amount: 30,
                currency: 'CNY',
                categoryId: 'category-3',
                accountId: 'acc-wechat',
                occurredAt: '2026-12-08T12:00:00+08:00',
                merchant: '黄焖鸡米饭',
                note: '午饭',
                source: 'manual',
                createdAt: now,
                updatedAt: now,
              },
            },
          ],
        },
      }),
    ]);

    expect(mcpAdd.status).toBe(200);
    expect(mcpAdd.json.result.isError).toBe(false);
    expect(sync2.status).toBe(200);
    expect(sync2.json.ackedOpIds).toEqual(['op-tx-phone']);
    expect(sync2.json.rejectedOps).toEqual([]);

    const overview = await mcpRpc('tools/call', { name: 'get_wallet_overview', arguments: {} });
    expect(overview.json.result.structuredContent.totalBalance).toBe(945);

    const txQuery = await mcpRpc('tools/call', { name: 'query_transactions', arguments: {} });
    expect(txQuery.json.result.structuredContent.count).toBe(2);

    // Concurrent replay of identical opId must remain strictly idempotent (balance stays 945)
    const [r1, r2] = await Promise.all([
      req('/api/sync', {
        method: 'POST',
        token: env.SYNC_TOKEN,
        body: {
          deviceId: 'phone-1',
          sinceSeq: sync2.json.serverSeq,
          ops: [
            {
              opId: 'op-tx-phone',
              opType: 'add_transaction',
              payload: {
                id: 'tx-phone-1',
                type: 'expense',
                amount: 30,
                currency: 'CNY',
                categoryId: 'category-3',
                accountId: 'acc-wechat',
                occurredAt: '2026-12-08T12:00:00+08:00',
                merchant: '黄焖鸡米饭',
                source: 'manual',
              },
            },
          ],
        },
      }),
      req('/api/sync', {
        method: 'POST',
        token: env.SYNC_TOKEN,
        body: {
          deviceId: 'phone-1',
          sinceSeq: sync2.json.serverSeq,
          ops: [
            {
              opId: 'op-tx-phone',
              opType: 'add_transaction',
              payload: {
                id: 'tx-phone-1',
                type: 'expense',
                amount: 30,
                currency: 'CNY',
                categoryId: 'category-3',
                accountId: 'acc-wechat',
                occurredAt: '2026-12-08T12:00:00+08:00',
                merchant: '黄焖鸡米饭',
                source: 'manual',
              },
            },
          ],
        },
      }),
    ]);
    expect(r1.status).toBe(200);
    expect(r2.status).toBe(200);
    const afterReplay = await mcpRpc('tools/call', { name: 'get_wallet_overview', arguments: {} });
    expect(afterReplay.json.result.structuredContent.totalBalance).toBe(945);
  });

  it('P1-2 regression: failed update_transaction (invalid date) rolls back completely without altering balance', async () => {
    const { mcpRpc } = createHarness();

    await mcpRpc('tools/call', {
      name: 'create_account',
      arguments: { name: '支付宝', type: 'alipay', initial_balance: 1000 },
    });

    const added = await mcpRpc('tools/call', {
      name: 'add_transaction',
      arguments: {
        type: 'expense',
        amount: 30,
        account_name: '支付宝',
        category_name: '午餐',
        merchant: '面馆',
        occurred_at: '2026-12-08T12:00:00+08:00',
      },
    });
    const txId = added.json.result.structuredContent.transaction.id as string;
    expect(added.json.result.structuredContent.accountBalance).toBe(970);

    // Attempt update with invalid date -> must fail AND leave balance at 970
    const badUpdate = await mcpRpc('tools/call', {
      name: 'update_transaction',
      arguments: {
        transaction_id: txId,
        amount: 50,
        occurred_at: 'not-a-valid-date',
      },
    });
    expect(badUpdate.json.result.isError).toBe(true);

    const overview = await mcpRpc('tools/call', { name: 'get_wallet_overview', arguments: {} });
    expect(overview.json.result.structuredContent.totalBalance).toBe(970);

    const query = await mcpRpc('tools/call', { name: 'query_transactions', arguments: {} });
    expect(query.json.result.structuredContent.transactions[0].amount).toBe(30);
  });

  it('P1-5 regression: transient DB error returns HTTP 503 instead of rejectedOps, while validation error returns rejectedOps', async () => {
    let throwTransient = false;
    const { req, env } = createHarness({
      onBeforeExecute(query) {
        if (throwTransient && query.includes('INSERT INTO applied_ops')) {
          throw new Error('SQLITE_BUSY: database is locked');
        }
      },
    });

    await req('/api/sync', {
      method: 'POST',
      token: env.SYNC_TOKEN,
      body: {
        deviceId: 'phone-1',
        sinceSeq: 0,
        ops: [
          {
            opId: 'op-acc',
            opType: 'upsert_account',
            payload: { id: 'acc-1', name: '现金', type: 'cash', balance: 500, isSeed: false },
          },
        ],
      },
    });

    // Transient DB failure -> HTTP 503 retryable
    throwTransient = true;
    const res503 = await req('/api/sync', {
      method: 'POST',
      token: env.SYNC_TOKEN,
      body: {
        deviceId: 'phone-1',
        sinceSeq: 1,
        ops: [
          {
            opId: 'op-tx-retry',
            opType: 'add_transaction',
            payload: {
              id: 'tx-retry',
              type: 'expense',
              amount: 20,
              accountId: 'acc-1',
              occurredAt: '2026-12-08T12:00:00+08:00',
              source: 'manual',
            },
          },
        ],
      },
    });
    expect(res503.status).toBe(503);
    expect(res503.json.retryable).toBe(true);

    // Clear transient fault and retry the same op -> succeeds!
    throwTransient = false;
    const resOk = await req('/api/sync', {
      method: 'POST',
      token: env.SYNC_TOKEN,
      body: {
        deviceId: 'phone-1',
        sinceSeq: 1,
        ops: [
          {
            opId: 'op-tx-retry',
            opType: 'add_transaction',
            payload: {
              id: 'tx-retry',
              type: 'expense',
              amount: 20,
              accountId: 'acc-1',
              occurredAt: '2026-12-08T12:00:00+08:00',
              source: 'manual',
            },
          },
        ],
      },
    });
    expect(resOk.status).toBe(200);
    expect(resOk.json.ackedOpIds).toEqual(['op-tx-retry']);

    // Deterministic validation error -> HTTP 200 with rejectedOps (non-retryable)
    const resBad = await req('/api/sync', {
      method: 'POST',
      token: env.SYNC_TOKEN,
      body: {
        deviceId: 'phone-1',
        sinceSeq: resOk.json.serverSeq,
        ops: [
          {
            opId: 'op-bad-1',
            opType: 'add_transaction',
            payload: {
              id: 'tx-bad-1',
              type: 'expense',
              amount: 20,
              accountId: 'non-existent-account',
              occurredAt: '2026-12-08T12:00:00+08:00',
              source: 'manual',
            },
          },
        ],
      },
    });
    expect(resBad.status).toBe(200);
    expect(resBad.json.rejectedOps).toHaveLength(1);
    expect(resBad.json.rejectedOps[0].opId).toBe('op-bad-1');
    expect(resBad.json.rejectedOps[0].retryable).toBe(false);
  });

  it('P2-6 regression: evening and month-end local timestamps (with or without offset) stay in correct UTC+8 day and month', async () => {
    const { req, mcpRpc, env } = createHarness();

    await req('/api/sync', {
      method: 'POST',
      token: env.SYNC_TOKEN,
      body: {
        deviceId: 'phone-tz',
        sinceSeq: 0,
        ops: [
          {
            opId: 'op-acc-tz',
            opType: 'upsert_account',
            payload: { id: 'acc-tz', name: '零钱', type: 'cash', balance: 1000, isSeed: false },
          },
          // Naive local timestamp at 20:00 (must NOT shift to Dec 9 in UTC!)
          {
            opId: 'op-tx-dec8-naive',
            opType: 'add_transaction',
            payload: {
              id: 'tx-dec8-naive',
              type: 'expense',
              amount: 40,
              categoryId: 'category-4',
              accountId: 'acc-tz',
              occurredAt: '2026-12-08T20:00:00.000',
              merchant: '晚餐A',
              source: 'manual',
            },
          },
          // Offset-aware timestamp at 20:30+08:00
          {
            opId: 'op-tx-dec8-offset',
            opType: 'add_transaction',
            payload: {
              id: 'tx-dec8-offset',
              type: 'expense',
              amount: 60,
              categoryId: 'category-4',
              accountId: 'acc-tz',
              occurredAt: '2026-12-08T20:30:00.000+08:00',
              merchant: '晚餐B',
              source: 'manual',
            },
          },
          // Month-end 23:15 naive local timestamp (must stay in Dec 2026, not Jan 2027)
          {
            opId: 'op-tx-dec31-naive',
            opType: 'add_transaction',
            payload: {
              id: 'tx-dec31-naive',
              type: 'expense',
              amount: 100,
              categoryId: 'category-8',
              accountId: 'acc-tz',
              occurredAt: '2026-12-31T23:15:00.000',
              merchant: '跨年购物',
              source: 'manual',
            },
          },
        ],
      },
    });

    const dec8Summary = await mcpRpc('tools/call', {
      name: 'get_summary',
      arguments: { period: 'day', date: '2026-12-08' },
    });
    expect(dec8Summary.json.result.structuredContent.foodExpense).toBe(100);
    expect(dec8Summary.json.result.structuredContent.transactionCount).toBe(2);

    const decMonthSummary = await mcpRpc('tools/call', {
      name: 'get_summary',
      arguments: { period: 'month', date: '2026-12-15' },
    });
    expect(decMonthSummary.json.result.structuredContent.totalExpense).toBe(200);
  });

  it('filters seed records during bootstrap without double-deducting balance', async () => {
    const { req, mcpRpc, env } = createHarness();
    const t = '2026-12-08T08:00:00.000+08:00';

    const res = await req('/api/sync', {
      method: 'POST',
      token: env.SYNC_TOKEN,
      body: {
        deviceId: 'phone-bootstrap',
        sinceSeq: 0,
        bootstrap: {
          accounts: [
            { id: 'seed-acc', name: '演示卡', type: 'cash', balance: 999, colorHex: 1, iconKey: 'wallet', sortOrder: 1, isSeed: true, createdAt: t, updatedAt: t },
            { id: 'real-acc', name: '招商银行', type: 'bankCard', balance: 5000, colorHex: 1, iconKey: 'credit_card', sortOrder: 2, isSeed: false, createdAt: t, updatedAt: t },
          ],
          transactions: [
            { id: 'seed-tx', type: 'expense', amount: 88, currency: 'CNY', accountId: 'seed-acc', occurredAt: t, merchant: '演示', note: '', source: 'seed', createdAt: t, updatedAt: t },
            { id: 'real-tx', type: 'expense', amount: 120, currency: 'CNY', categoryId: 'category-8', accountId: 'real-acc', occurredAt: t, merchant: '超市', note: '', source: 'manual', createdAt: t, updatedAt: t },
          ],
        },
      },
    });
    expect(res.status).toBe(200);
    expect(res.json.bootstrapApplied).toBe(true);

    const overview = await mcpRpc('tools/call', { name: 'get_wallet_overview', arguments: {} });
    const content = overview.json.result.structuredContent;
    expect(content.accounts).toHaveLength(1);
    expect(content.accounts[0].id).toBe('real-acc');
    expect(content.totalBalance).toBe(5000);
  });

  it('supports Streamable HTTP MCP via both Bearer header and /mcp/<token> across all 13 tools', async () => {
    const { req, mcpRpc } = createHarness();

    const unauth = await req('/mcp', { method: 'POST', body: { jsonrpc: '2.0', id: 1, method: 'ping' } });
    expect(unauth.status).toBe(401);

    const initRes = await mcpRpc('initialize', { protocolVersion: '2025-03-26' }, { usePathToken: true });
    expect(initRes.status).toBe(200);
    expect(initRes.json.result.serverInfo.name).toBe('lumi-ledger-mcp');

    const listRes = await mcpRpc('tools/list', {}, { usePathToken: true });
    expect(listRes.status).toBe(200);
    expect(listRes.json.result.tools).toHaveLength(13);

    await mcpRpc('tools/call', {
      name: 'create_account',
      arguments: { name: '支付宝', type: 'alipay', initial_balance: 2000 },
    });
    await mcpRpc('tools/call', {
      name: 'create_account',
      arguments: { name: '储蓄卡', type: 'bankCard', initial_balance: 8000 },
    });
    await mcpRpc('tools/call', {
      name: 'create_category',
      arguments: { name: '夜宵', is_food: true, is_income: false },
    });

    const addExp = await mcpRpc('tools/call', {
      name: 'add_transaction',
      arguments: {
        type: 'expense',
        amount: 48.5,
        account_name: '支付宝',
        category_name: '夜宵',
        merchant: '烧烤摊',
        occurred_at: '2026-12-08T22:00:00+08:00',
      },
    });
    const txId = addExp.json.result.structuredContent.transaction.id as string;
    expect(addExp.json.result.structuredContent.accountBalance).toBe(1951.5);

    const updExp = await mcpRpc('tools/call', {
      name: 'update_transaction',
      arguments: { transaction_id: txId, amount: 60 },
    });
    expect(updExp.json.result.isError).toBe(false);

    const summary = await mcpRpc('tools/call', {
      name: 'get_summary',
      arguments: { period: 'day', date: '2026-12-08' },
    });
    expect(summary.json.result.structuredContent.foodExpense).toBe(60);

    const breakdown = await mcpRpc('tools/call', {
      name: 'get_category_breakdown',
      arguments: { period: 'month', date: '2026-12-08', type: 'expense' },
    });
    expect(breakdown.json.result.structuredContent.totalAmount).toBe(60);

    const createGoal = await mcpRpc('tools/call', {
      name: 'create_savings_goal',
      arguments: { name: '日本旅行', target_amount: 10000, tracking_mode: 'manual', initial_amount: 500 },
    });
    expect(createGoal.json.result.isError).toBe(false);

    const updateGoal = await mcpRpc('tools/call', {
      name: 'update_savings_goal',
      arguments: { goal_name: '日本旅行', delta_amount: 300, from_account_name: '支付宝' },
    });
    expect(updateGoal.json.result.structuredContent.goal.currentManualAmount).toBe(800);

    await mcpRpc('tools/call', {
      name: 'calibrate_balance',
      arguments: { account_name: '储蓄卡', new_balance: 8500 },
    });

    await mcpRpc('tools/call', {
      name: 'delete_transaction',
      arguments: { transaction_id: txId, reason: '测试撤回' },
    });

    const wallet = await mcpRpc('tools/call', {
      name: 'get_wallet_overview',
      arguments: {},
    });
    expect(wallet.json.result.structuredContent.totalBalance).toBe(10200);
  });
});
