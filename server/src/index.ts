import { corsHeaders, jsonResponse } from './auth.js';
import { SqlDatabase, wrapD1 } from './db.js';
import { LedgerService } from './ledger_service.js';
import { handleMcpRequest } from './mcp_handler.js';
import { handleSyncRequest } from './sync_handler.js';
import { Env } from './types.js';

export function createApp(dbFactory?: (env: Env) => SqlDatabase) {
  return {
    async fetch(request: Request, env: Env): Promise<Response> {
      if (request.method === 'OPTIONS') {
        return new Response(null, { status: 204, headers: corsHeaders() });
      }

      const url = new URL(request.url);
      const pathname = url.pathname.replace(/\/+$/, '') || '/';
      const db = dbFactory ? dbFactory(env) : wrapD1(env.DB);
      const service = new LedgerService(db);

      if (pathname === '/mcp') {
        return handleMcpRequest(request, env, service, null);
      }

      const mcpTokenPrefix = '/mcp/';
      if (pathname.startsWith(mcpTokenPrefix)) {
        const pathToken = decodeURIComponent(pathname.slice(mcpTokenPrefix.length));
        if (!pathToken || pathToken.includes('/')) {
          return jsonResponse({ error: '无效的 MCP 路径' }, 404);
        }
        return handleMcpRequest(request, env, service, pathToken);
      }

      if (pathname.startsWith('/api/')) {
        return handleSyncRequest(request, env, service, pathname);
      }

      return jsonResponse({ ok: false, error: 'Not Found' }, 404);
    },
  };
}

export default createApp();
