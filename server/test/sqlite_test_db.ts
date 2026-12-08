import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { createRequire } from 'node:module';
import { SqlBatchResult, SqlDatabase, SqlStatement } from '../src/db.js';

interface NodeSqliteStatement {
  get(...params: unknown[]): Record<string, unknown> | undefined;
  all(...params: unknown[]): Array<Record<string, unknown>>;
  run(...params: unknown[]): { changes?: number };
}

interface NodeSqliteDatabase {
  exec(sql: string): void;
  prepare(sql: string): NodeSqliteStatement;
}

const require = createRequire(import.meta.url);
const { DatabaseSync } = require('node:sqlite') as {
  DatabaseSync: new (path: string) => NodeSqliteDatabase;
};

const RAW_SPEC = Symbol('RAW_SPEC');

interface StatementSpec {
  query: string;
  bound: unknown[];
}

export interface TestDbOptions {
  /** Yield a microtask before single-statement queries to simulate concurrent overlapping requests. */
  yieldOnAsync?: boolean;
  /** Optional hook to simulate transient DB errors or read/write interleaving. */
  onBeforeExecute?: (query: string) => void;
}

export function createTestDatabase(options: TestDbOptions = {}): SqlDatabase {
  const db = new DatabaseSync(':memory:');
  const here = path.dirname(fileURLToPath(import.meta.url));
  const migrationPath = path.resolve(here, '../migrations/0001_init.sql');
  const sql = fs.readFileSync(migrationPath, 'utf8');
  db.exec(sql);

  const maybeYield = async () => {
    if (options.yieldOnAsync) {
      await Promise.resolve();
    }
  };

  const makeStmt = (query: string, bound: unknown[] = []): SqlStatement => {
    const stmt: SqlStatement & { [RAW_SPEC]?: StatementSpec } = {
      [RAW_SPEC]: { query, bound },
      bind(...values: unknown[]): SqlStatement {
        return makeStmt(query, values);
      },
      async first<T = Record<string, unknown>>(): Promise<T | null> {
        await maybeYield();
        options.onBeforeExecute?.(query);
        const prepared = db.prepare(query);
        const row = prepared.get(...bound);
        return row ? ({ ...row } as T) : null;
      },
      async all<T = Record<string, unknown>>(): Promise<{ results: T[] }> {
        await maybeYield();
        options.onBeforeExecute?.(query);
        const prepared = db.prepare(query);
        const rows = prepared.all(...bound).map((r) => ({ ...r }) as T);
        return { results: rows };
      },
      async run(): Promise<{ meta?: { changes?: number } }> {
        await maybeYield();
        options.onBeforeExecute?.(query);
        const prepared = db.prepare(query);
        const info = prepared.run(...bound);
        return { meta: { changes: Number(info?.changes ?? 0) } };
      },
    };
    return stmt;
  };

  return {
    prepare(query: string): SqlStatement {
      return makeStmt(query);
    },
    async batch(statements: SqlStatement[]): Promise<SqlBatchResult[]> {
      await maybeYield();
      if (statements.length === 0) return [];
      db.exec('BEGIN IMMEDIATE');
      try {
        const results: SqlBatchResult[] = [];
        for (const s of statements) {
          const spec = (s as SqlStatement & { [RAW_SPEC]?: StatementSpec })[RAW_SPEC];
          if (!spec) throw new Error('Invalid test statement in batch');
          options.onBeforeExecute?.(spec.query);
          const prepared = db.prepare(spec.query);
          if (/^\s*SELECT\b/i.test(spec.query)) {
            const rows = prepared.all(...spec.bound).map((r) => ({ ...r }));
            results.push({ results: rows });
          } else {
            const info = prepared.run(...spec.bound);
            results.push({ results: [], meta: { changes: Number(info?.changes ?? 0) } });
          }
        }
        db.exec('COMMIT');
        return results;
      } catch (err) {
        try {
          db.exec('ROLLBACK');
        } catch {
          // ignore rollback error
        }
        throw err;
      }
    },
  };
}
