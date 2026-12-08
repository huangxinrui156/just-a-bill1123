export interface SqlBatchResult<T = Record<string, unknown>> {
  results: T[];
  meta?: { changes?: number };
}

export interface SqlStatement {
  bind(...values: unknown[]): SqlStatement;
  first<T = Record<string, unknown>>(): Promise<T | null>;
  all<T = Record<string, unknown>>(): Promise<{ results: T[] }>;
  run(): Promise<{ meta?: { changes?: number } } | unknown>;
}

export interface SqlDatabase {
  prepare(query: string): SqlStatement;
  batch(statements: SqlStatement[]): Promise<SqlBatchResult[]>;
}

const RAW_D1_STMT = Symbol('RAW_D1_STMT');

type WrappedStatement = SqlStatement & { [RAW_D1_STMT]?: D1PreparedStatement };

export function wrapD1(d1: D1Database): SqlDatabase {
  const wrap = (s: D1PreparedStatement): WrappedStatement => ({
    [RAW_D1_STMT]: s,
    bind: (...values: unknown[]) => wrap(s.bind(...values)),
    first: <T = Record<string, unknown>>() => s.first<T>(),
    all: <T = Record<string, unknown>>() => s.all<T>(),
    run: () => s.run(),
  });

  return {
    prepare(query: string): SqlStatement {
      return wrap(d1.prepare(query));
    },
    async batch(statements: SqlStatement[]): Promise<SqlBatchResult[]> {
      if (statements.length === 0) return [];
      const raw = statements.map((s) => {
        const inner = (s as WrappedStatement)[RAW_D1_STMT];
        if (!inner) {
          throw new Error('Invalid D1 statement in batch');
        }
        return inner;
      });
      const results = await d1.batch(raw);
      return results.map((r) => ({
        results: (r.results ?? []) as Record<string, unknown>[],
        meta: { changes: r.meta?.changes },
      }));
    },
  };
}
