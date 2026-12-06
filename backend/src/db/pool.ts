import { Pool, neon } from '@neondatabase/serverless';

export interface QueryResultLike<T = Record<string, unknown>> {
  rows: T[];
  rowCount: number;
}

export interface QueryExecutor {
  query<T = Record<string, unknown>>(
    sql: string,
    params?: unknown[]
  ): Promise<QueryResultLike<T>>;
}

export interface DbPool extends QueryExecutor {
  withTransaction<T>(fn: (tx: QueryExecutor) => Promise<T>): Promise<T>;
  close(): Promise<void>;
}

/**
 * Serializes concurrent per-user sync mutations within a PostgreSQL transaction so interleaved
 * pushes, Trash restores, and revision edits cannot lose updates or interleave `sync_changes`.
 */
export async function acquireUserSyncLock(tx: QueryExecutor, userId: string): Promise<void> {
  await tx.query(
    `/* query:locks.userSync */
     SELECT pg_advisory_xact_lock(hashtext($1::text))`,
    [userId]
  );
}

/**
 * Request-scoped Neon Serverless PostgreSQL pool for Cloudflare Workers.
 * Uses 1-RTT HTTP (`neon()`) for single-statement queries and opens a short-lived WebSocket `Pool`
 * strictly for multi-statement transactions (`withTransaction`), always closed via `ctx.waitUntil(db.close())`
 * so open sockets never cross Worker request boundaries.
 */
export class NeonDbPool implements DbPool {
  private readonly connectionString: string;
  private sqlHttp: ReturnType<typeof neon<false, true>> | null = null;
  private wsPool: Pool | null = null;

  constructor(connectionString: string) {
    this.connectionString = connectionString;
  }

  private requireConnectionString(): string {
    if (!this.connectionString) {
      throw new Error('DATABASE_URL is not configured.');
    }
    return this.connectionString;
  }

  async query<T = Record<string, unknown>>(
    sql: string,
    params: unknown[] = []
  ): Promise<QueryResultLike<T>> {
    this.sqlHttp ??= neon(this.requireConnectionString(), { fullResults: true });
    const res = await this.sqlHttp.query(sql, params);
    const rows = (res.rows ?? []) as unknown as T[];
    return {
      rows,
      rowCount: res.rowCount ?? rows.length
    };
  }

  async withTransaction<T>(fn: (tx: QueryExecutor) => Promise<T>): Promise<T> {
    this.wsPool ??= new Pool({ connectionString: this.requireConnectionString(), max: 1 });
    const client = await this.wsPool.connect();
    try {
      await client.query('BEGIN');
      const executor: QueryExecutor = {
        query: async <R = Record<string, unknown>>(
          sql: string,
          params: unknown[] = []
        ): Promise<QueryResultLike<R>> => {
          const res = await client.query(sql, params);
          return {
            rows: res.rows as unknown as R[],
            rowCount: res.rowCount ?? res.rows.length
          };
        }
      };
      const result = await fn(executor);
      await client.query('COMMIT');
      return result;
    } catch (error) {
      await client.query('ROLLBACK');
      throw error;
    } finally {
      client.release();
    }
  }

  async close(): Promise<void> {
    if (this.wsPool) {
      const poolToClose = this.wsPool;
      this.wsPool = null;
      await poolToClose.end();
    }
  }
}
