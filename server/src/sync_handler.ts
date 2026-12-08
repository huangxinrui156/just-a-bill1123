import { extractBearerToken, jsonResponse, verifyToken } from './auth.js';
import { SyncValidationError } from './errors.js';
import { LedgerService } from './ledger_service.js';
import { Env, SyncRequestPayload } from './types.js';

export async function handleSyncRequest(
  request: Request,
  env: Env,
  service: LedgerService,
  pathname: string,
): Promise<Response> {
  if (pathname === '/api/health') {
    return jsonResponse({
      ok: true,
      service: 'lumi-ledger-cloud',
      version: '1.2.0',
      time: new Date().toISOString(),
    });
  }

  const token = extractBearerToken(request);
  if (!verifyToken(token, env.SYNC_TOKEN)) {
    return jsonResponse({ ok: false, error: '同步密钥无效或缺失' }, 401);
  }

  if (pathname === '/api/sync/status' && request.method === 'GET') {
    const status = await service.getStatus();
    return jsonResponse({ ok: true, ...status });
  }

  if (pathname === '/api/sync' && request.method === 'POST') {
    let payload: SyncRequestPayload;
    try {
      payload = (await request.json()) as SyncRequestPayload;
    } catch {
      return jsonResponse({ ok: false, error: '请求体 JSON 解析失败' }, 400);
    }

    if (!payload || typeof payload.deviceId !== 'string' || payload.deviceId.trim().length === 0) {
      return jsonResponse({ ok: false, error: '缺少有效的 deviceId' }, 400);
    }

    const sinceSeq =
      typeof payload.sinceSeq === 'number' && Number.isFinite(payload.sinceSeq)
        ? Math.max(0, Math.trunc(payload.sinceSeq))
        : 0;

    let bootstrapApplied = false;
    if (payload.bootstrap) {
      try {
        bootstrapApplied = await service.applyBootstrap(payload.bootstrap);
      } catch (err) {
        if (err instanceof SyncValidationError) {
          return jsonResponse({ ok: false, error: err.message, code: err.code }, 400);
        }
        return jsonResponse(
          {
            ok: false,
            retryable: true,
            error: '云端数据库临时繁忙，请稍后重试',
          },
          503,
        );
      }
    }

    const ackedOpIds: string[] = [];
    const rejectedOps: Array<{ opId: string; code: string; error: string; retryable: boolean }> = [];

    for (const op of payload.ops ?? []) {
      if (!op?.opId || !op?.opType) continue;
      try {
        await service.applySyncOp(payload.deviceId, op);
        ackedOpIds.push(op.opId);
      } catch (err) {
        if (err instanceof SyncValidationError) {
          rejectedOps.push({
            opId: op.opId,
            code: err.code,
            error: err.message,
            retryable: false,
          });
        } else {
          // Transient DB / runtime failure: abort with 503 so client keeps unacked ops and retries!
          return jsonResponse(
            {
              ok: false,
              retryable: true,
              error: '云端临时写入失败，本地变更已保留待重试',
            },
            503,
          );
        }
      }
    }

    const changes = await service.pullChanges(sinceSeq);
    return jsonResponse({
      ok: true,
      bootstrapApplied,
      ackedOpIds,
      rejectedOps,
      ...changes,
    });
  }

  return jsonResponse({ ok: false, error: '接口不存在' }, 404);
}
