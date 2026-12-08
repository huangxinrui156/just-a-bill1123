# LumiLedger Cloud — Cloudflare Workers + D1 部署与使用指南

本目录 (`server/`) 为 **琉璃账本 (`LumiLedger`) v1.2.0** 的 0 成本云端同步与远程 MCP Server 后端，运行在 **Cloudflare Workers + D1 (SQLite)** 上。

## 一、核心能力

1. **客户端云端同步 (`/api/sync`, `/api/sync/status`, `/api/health`)**
   - 鉴权方式：`Authorization: Bearer <SYNC_TOKEN>`
   - 采用操作日志 (`ops`) + 服务端单调递增 `serverSeq` 增量拉取：离线记账与外部 AI 记账并发时余额自动叠加，不会互相覆盖，并严格过滤客户端预置演示数据 (`isSeed` / `source='seed'`)。
2. **远程 MCP Server (Streamable HTTP)**
   - **标准接入点**：`POST /mcp` + 请求头 `Authorization: Bearer <MCP_TOKEN>`
   - **免 Header 兼容接入点**：`POST /mcp/<MCP_TOKEN>`（适用于仅支持填写单个网址的手机端 AI 客户端，如部分 DSH Go / Dot / Muse 配置场景）
   - 共提供 **13 个工具**：
     - 只读分析（5 个）：`list_accounts_and_categories`、`query_transactions`、`get_summary`、`get_category_breakdown`、`get_wallet_overview`
     - 账本写入（8 个）：`add_transaction`、`update_transaction`、`delete_transaction`、`update_savings_goal`、`calibrate_balance`、`create_account`、`create_category`、`create_savings_goal`

## 二、本地开发与测试

```powershell
cd server
pnpm install --registry=https://registry.npmmirror.com
pnpm run typecheck
pnpm test
```

## 三、部署到 Cloudflare 免费套餐

```powershell
cd server

# 1. 登录免费 Cloudflare 账号（会打开浏览器授权）
npx wrangler login

# 2. 创建 D1 云数据库，并将返回的 database_id 填入 server/wrangler.toml
npx wrangler d1 create lumi-ledger-db

# 3. 执行远程数据库建表与 18 个默认分类初始化
npx wrangler d1 migrations apply lumi-ledger-db --remote

# 4. 分别写入两把高熵密钥（不要提交到 Git）
npx wrangler secret put SYNC_TOKEN
npx wrangler secret put MCP_TOKEN

# 5. 部署上线
npx wrangler deploy
```

> **提示**：`*.workers.dev` 在国内通常需要开启代理/梯子访问。手机 App 平时无需开代理即可离线记账，联网开启代理后打开 App 或在设置页点「立即同步」即可自动合并。
