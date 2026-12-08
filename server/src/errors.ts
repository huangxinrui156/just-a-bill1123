export class SyncValidationError extends Error {
  constructor(
    message: string,
    public readonly code: string = 'VALIDATION_ERROR',
  ) {
    super(message);
    this.name = 'SyncValidationError';
  }
}

export function isUniqueConstraintError(err: unknown, fragment?: string): boolean {
  const msg = err instanceof Error ? err.message : String(err);
  if (!/UNIQUE constraint failed|SQLITE_CONSTRAINT_UNIQUE|SQLITE_CONSTRAINT_PRIMARYKEY/i.test(msg)) {
    return false;
  }
  return fragment ? msg.includes(fragment) : true;
}
