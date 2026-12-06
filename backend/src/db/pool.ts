import * as fs from 'node:fs';
import { Pool, type PoolClient } from 'pg';
import { loadJsonSecret, type BackendConfig } from '../config';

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
 * Production PostgreSQL connection pool sized for AWS Lambda (`max: 2` per container)
 * with TLS enforcement matching RDS `rds.force_ssl = 1`.
 */
export class PostgresDbPool implements DbPool {
  private readonly pool: Pool;

  constructor(pool: Pool) {
    this.pool = pool;
  }

  static async create(config: BackendConfig): Promise<PostgresDbPool> {
    let user = config.dbUser ?? 'summon_admin';
    let password = config.dbPassword ?? '';
    let host = config.dbHost;
    let port = config.dbPort;
    let database = config.dbName;

    if (config.dbSecretArn) {
      const secret = await loadJsonSecret<{
        username?: string;
        password?: string;
        host?: string;
        port?: number;
        dbname?: string;
      }>(config.dbSecretArn, config.awsRegion);
      user = secret.username ?? user;
      password = secret.password ?? password;
      host = secret.host ?? host;
      port = secret.port ?? port;
      database = secret.dbname ?? database;
    }

    const sslConfig =
      host === '127.0.0.1' || host === 'localhost'
        ? false
        : config.dbSslCaPath
          ? { rejectUnauthorized: true, ca: fs.readFileSync(config.dbSslCaPath, 'utf8') }
          : { rejectUnauthorized: true };

    const pool = new Pool({
      host,
      port,
      database,
      user,
      password,
      max: 2,
      idleTimeoutMillis: 30_000,
      connectionTimeoutMillis: 10_000,
      ssl: sslConfig
    });

    return new PostgresDbPool(pool);
  }

  async query<T = Record<string, unknown>>(
    sql: string,
    params: unknown[] = []
  ): Promise<QueryResultLike<T>> {
    const res = await this.pool.query(sql, params);
    return {
      rows: res.rows as unknown as T[],
      rowCount: res.rowCount ?? res.rows.length
    };
  }

  async withTransaction<T>(fn: (tx: QueryExecutor) => Promise<T>): Promise<T> {
    const client: PoolClient = await this.pool.connect();
    try {
      await client.query('BEGIN');
      const executor: QueryExecutor = {
        query: async <R = Record<string, unknown>>(
          sql: string,
          params: unknown[] = []
        ): Promise<QueryResultLike<R>> => {
          const res = await client.query(sql, params);
          return { rows: res.rows as unknown as R[], rowCount: res.rowCount ?? res.rows.length };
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
    await this.pool.end();
  }
}
