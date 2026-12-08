import { corsHeaders, extractBearerToken, jsonResponse, verifyToken } from './auth.js';
import { LedgerService } from './ledger_service.js';
import { Env } from './types.js';

interface JsonRpcRequest {
  jsonrpc?: string;
  id?: string | number | null;
  method?: string;
  params?: Record<string, unknown>;
}

interface McpToolDef {
  name: string;
  description: string;
  inputSchema: Record<string, unknown>;
  annotations: {
    readOnlyHint?: boolean;
    destructiveHint?: boolean;
    idempotentHint?: boolean;
  };
}

const SERVER_INSTRUCTIONS = `琉璃账本 (LumiLedger) 个人人民币账本远程 MCP 服务。
使用规范：
1. 新增/修改账单前，如不确定账户或分类名称，请先调用 list_accounts_and_categories 核对准确名称。
2. delete_transaction、update_transaction、calibrate_balance 属于高影响或破坏性操作：在调用这些工具前，务必先在对话中向用户说明具体目标并征求口头确认，用户确认后再执行。
3. add_transaction、create_account、create_category、create_savings_goal、update_savings_goal 在用户明确表达意图时可直接写入账本。
4. 所有无时区的日期参数默认按北京时间 (UTC+8) 理解。`;

export const MCP_TOOLS: McpToolDef[] = [
  {
    name: 'list_accounts_and_categories',
    description: '列出所有可用资金账户（含当前余额）和收支分类（含是否计入饮食支出）。',
    inputSchema: { type: 'object', properties: {}, additionalProperties: false },
    annotations: { readOnlyHint: true },
  },
  {
    name: 'query_transactions',
    description: '按起止日期、关键词、分类名、账户名或交易类型查询账单明细（起止日期均含当天）。',
    inputSchema: {
      type: 'object',
      properties: {
        start_date: { type: 'string', description: '开始日期，例如 2026-12-01' },
        end_date: { type: 'string', description: '结束日期（含当天），例如 2026-12-08' },
        keyword: { type: 'string', description: '商户或备注关键词' },
        category_name: { type: 'string', description: '精确分类名称' },
        account_name: { type: 'string', description: '精确账户名称' },
        type: { type: 'string', enum: ['expense', 'income', 'transfer'] },
        limit: { type: 'integer', minimum: 1, maximum: 100, description: '返回条数上限，默认 30' },
      },
      additionalProperties: false,
    },
    annotations: { readOnlyHint: true },
  },
  {
    name: 'get_summary',
    description: '按自然日(day)、周一至周日(week)或自然月(month)汇总饮食支出、其他支出、总支出与总收入。',
    inputSchema: {
      type: 'object',
      properties: {
        period: { type: 'string', enum: ['day', 'week', 'month'] },
        date: { type: 'string', description: '锚点日期（YYYY-MM-DD 或 ISO 时间），不传则默认今天' },
      },
      required: ['period'],
      additionalProperties: false,
    },
    annotations: { readOnlyHint: true },
  },
  {
    name: 'get_category_breakdown',
    description: '按分类统计消费或收入排行及占比，用于月度/周度复盘分析。',
    inputSchema: {
      type: 'object',
      properties: {
        period: { type: 'string', enum: ['day', 'week', 'month'], description: '默认 month' },
        date: { type: 'string', description: '锚点日期，不传则默认今天' },
        start_date: { type: 'string', description: '自定义起始日期（优先级高于 period）' },
        end_date: { type: 'string', description: '自定义结束日期（含当天）' },
        type: { type: 'string', enum: ['expense', 'income'], description: '默认 expense' },
      },
      additionalProperties: false,
    },
    annotations: { readOnlyHint: true },
  },
  {
    name: 'get_wallet_overview',
    description: '查看当前总资产余额、所有账户余额及储蓄目标进度。',
    inputSchema: { type: 'object', properties: {}, additionalProperties: false },
    annotations: { readOnlyHint: true },
  },
  {
    name: 'add_transaction',
    description: '直接记一笔新账单（支出/收入/转账），自动原子更新账户余额并标记为 MCP 来源。',
    inputSchema: {
      type: 'object',
      properties: {
        type: { type: 'string', enum: ['expense', 'income', 'transfer'] },
        amount: { type: 'number', exclusiveMinimum: 0 },
        account_name: { type: 'string', description: '支出/收入账户或转出账户名称' },
        to_account_name: { type: 'string', description: '仅转账时填写转入账户名称' },
        category_name: { type: 'string', description: '收支分类名称（转账可省略）' },
        merchant: { type: 'string', description: '商户或消费对象' },
        occurred_at: { type: 'string', description: '发生时间（YYYY-MM-DD 或 ISO 时间），默认当前时间' },
        note: { type: 'string', description: '备注' },
      },
      required: ['type', 'amount', 'account_name'],
      additionalProperties: false,
    },
    annotations: { readOnlyHint: false, destructiveHint: false },
  },
  {
    name: 'update_transaction',
    description: '修改已有账单并重算账户余额。调用前请先向用户确认修改细节。',
    inputSchema: {
      type: 'object',
      properties: {
        transaction_id: { type: 'string' },
        amount: { type: 'number', exclusiveMinimum: 0 },
        category_name: { type: 'string' },
        account_name: { type: 'string' },
        to_account_name: { type: 'string' },
        merchant: { type: 'string' },
        occurred_at: { type: 'string' },
        note: { type: 'string' },
      },
      required: ['transaction_id'],
      additionalProperties: false,
    },
    annotations: { readOnlyHint: false, destructiveHint: true },
  },
  {
    name: 'delete_transaction',
    description: '删除指定账单并自动回滚对应账户余额。调用前务必先在对话中向用户确认。',
    inputSchema: {
      type: 'object',
      properties: {
        transaction_id: { type: 'string' },
        reason: { type: 'string' },
      },
      required: ['transaction_id'],
      additionalProperties: false,
    },
    annotations: { readOnlyHint: false, destructiveHint: true },
  },
  {
    name: 'update_savings_goal',
    description: '调整储蓄目标：支持手动存钱罐增减存款（可指定从某账户扣款）或修改目标金额。',
    inputSchema: {
      type: 'object',
      properties: {
        goal_name: { type: 'string' },
        delta_amount: { type: 'number', description: '手动存钱罐增减额（正数存入，负数取出）' },
        from_account_name: { type: 'string', description: '可选：同步扣减/返还资金的账户名称' },
        new_target_amount: { type: 'number', exclusiveMinimum: 0 },
      },
      required: ['goal_name'],
      additionalProperties: false,
    },
    annotations: { readOnlyHint: false, destructiveHint: false },
  },
  {
    name: 'calibrate_balance',
    description: '直接校准指定账户的当前实际余额（不计入收支流水）。调用前请向用户确认校准金额。',
    inputSchema: {
      type: 'object',
      properties: {
        account_name: { type: 'string' },
        new_balance: { type: 'number' },
      },
      required: ['account_name', 'new_balance'],
      additionalProperties: false,
    },
    annotations: { readOnlyHint: false, destructiveHint: true, idempotentHint: true },
  },
  {
    name: 'create_account',
    description: '新建资金账户（微信、支付宝、银行卡、现金或其他）。',
    inputSchema: {
      type: 'object',
      properties: {
        name: { type: 'string' },
        type: { type: 'string', enum: ['wechat', 'alipay', 'bankCard', 'cash', 'other'] },
        initial_balance: { type: 'number', description: '初始余额，默认 0' },
      },
      required: ['name', 'type'],
      additionalProperties: false,
    },
    annotations: { readOnlyHint: false, destructiveHint: false },
  },
  {
    name: 'create_category',
    description: '新建自定义收支分类，可指定是否计入饮食支出。',
    inputSchema: {
      type: 'object',
      properties: {
        name: { type: 'string' },
        is_income: { type: 'boolean', description: '是否为收入分类，默认 false' },
        is_food: { type: 'boolean', description: '支出分类是否计入当日饮食支出，默认 false' },
        icon_key: { type: 'string', description: '可选图标键名，如 restaurant / local_cafe / shopping_bag' },
      },
      required: ['name'],
      additionalProperties: false,
    },
    annotations: { readOnlyHint: false, destructiveHint: false },
  },
  {
    name: 'create_savings_goal',
    description: '新建储蓄目标（支持 totalBalance 总余额联动、linkedAccount 绑定单卡、manual 独立存钱罐）。',
    inputSchema: {
      type: 'object',
      properties: {
        name: { type: 'string' },
        target_amount: { type: 'number', exclusiveMinimum: 0 },
        tracking_mode: { type: 'string', enum: ['totalBalance', 'linkedAccount', 'manual'] },
        linked_account_name: { type: 'string', description: 'tracking_mode 为 linkedAccount 时必填' },
        initial_amount: { type: 'number', description: 'manual 模式初始存入金额，默认 0' },
        deadline: { type: 'string', description: '可选截止日期 YYYY-MM-DD' },
      },
      required: ['name', 'target_amount', 'tracking_mode'],
      additionalProperties: false,
    },
    annotations: { readOnlyHint: false, destructiveHint: false },
  },
];

async function executeMcpTool(
  service: LedgerService,
  name: string,
  args: Record<string, unknown>,
): Promise<Record<string, unknown>> {
  switch (name) {
    case 'list_accounts_and_categories':
      return service.listAccountsAndCategories();
    case 'query_transactions':
      return service.queryTransactions(args);
    case 'get_summary':
      return service.getSummary(args);
    case 'get_category_breakdown':
      return service.getCategoryBreakdown(args);
    case 'get_wallet_overview':
      return service.getWalletOverview();
    case 'add_transaction':
      return service.mcpAddTransaction(args);
    case 'update_transaction':
      return service.mcpUpdateTransaction(args);
    case 'delete_transaction':
      return service.mcpDeleteTransaction(args);
    case 'update_savings_goal':
      return service.mcpUpdateSavingsGoal(args);
    case 'calibrate_balance':
      return service.mcpCalibrateBalance(args);
    case 'create_account':
      return service.mcpCreateAccount(args);
    case 'create_category':
      return service.mcpCreateCategory(args);
    case 'create_savings_goal':
      return service.mcpCreateSavingsGoal(args);
    default:
      throw new Error(`未知 MCP 工具：${name}`);
  }
}

async function processRpcMessage(
  msg: JsonRpcRequest,
  service: LedgerService,
): Promise<Record<string, unknown> | null> {
  const id = msg.id ?? null;
  const method = msg.method ?? '';

  if (method.startsWith('notifications/')) {
    return null;
  }

  if (method === 'initialize') {
    const clientVersion =
      typeof msg.params?.['protocolVersion'] === 'string'
        ? msg.params['protocolVersion']
        : '2025-03-26';
    return {
      jsonrpc: '2.0',
      id,
      result: {
        protocolVersion: clientVersion,
        capabilities: {
          tools: { listChanged: false },
        },
        serverInfo: {
          name: 'lumi-ledger-mcp',
          version: '1.2.0',
        },
        instructions: SERVER_INSTRUCTIONS,
      },
    };
  }

  if (method === 'ping') {
    return { jsonrpc: '2.0', id, result: {} };
  }

  if (method === 'tools/list') {
    return {
      jsonrpc: '2.0',
      id,
      result: { tools: MCP_TOOLS },
    };
  }

  if (method === 'tools/call') {
    const toolName = String(msg.params?.['name'] ?? '');
    const args = (msg.params?.['arguments'] as Record<string, unknown> | undefined) ?? {};
    try {
      const result = await executeMcpTool(service, toolName, args);
      return {
        jsonrpc: '2.0',
        id,
        result: {
          content: [{ type: 'text', text: JSON.stringify(result, null, 2) }],
          structuredContent: result,
          isError: false,
        },
      };
    } catch (err) {
      const message = err instanceof Error ? err.message : String(err);
      return {
        jsonrpc: '2.0',
        id,
        result: {
          content: [{ type: 'text', text: `错误：${message}` }],
          isError: true,
        },
      };
    }
  }

  return {
    jsonrpc: '2.0',
    id,
    error: { code: -32601, message: `Method not found: ${method}` },
  };
}

export async function handleMcpRequest(
  request: Request,
  env: Env,
  service: LedgerService,
  pathToken: string | null,
): Promise<Response> {
  const token = pathToken ?? extractBearerToken(request);
  if (!verifyToken(token, env.MCP_TOKEN)) {
    return jsonResponse(
      {
        jsonrpc: '2.0',
        id: null,
        error: { code: -32001, message: 'MCP 密钥无效或缺失' },
      },
      401,
    );
  }

  if (request.method === 'DELETE') {
    return new Response(null, { status: 204, headers: corsHeaders() });
  }

  if (request.method === 'GET') {
    return jsonResponse(
      {
        ok: true,
        service: 'lumi-ledger-mcp',
        transport: 'streamable-http',
        message: '请使用 POST 发送 MCP JSON-RPC 请求',
      },
      405,
    );
  }

  if (request.method !== 'POST') {
    return jsonResponse({ error: 'Method not allowed' }, 405);
  }

  let body: unknown;
  try {
    body = await request.json();
  } catch {
    return jsonResponse(
      {
        jsonrpc: '2.0',
        id: null,
        error: { code: -32700, message: 'JSON parse error' },
      },
      400,
    );
  }

  if (Array.isArray(body)) {
    const responses: Record<string, unknown>[] = [];
    for (const item of body) {
      const res = await processRpcMessage(item as JsonRpcRequest, service);
      if (res !== null) responses.push(res);
    }
    if (responses.length === 0) {
      return new Response(null, { status: 202, headers: corsHeaders() });
    }
    return jsonResponse(responses);
  }

  const res = await processRpcMessage(body as JsonRpcRequest, service);
  if (res === null) {
    return new Response(null, { status: 202, headers: corsHeaders() });
  }
  return jsonResponse(res);
}
