import { GetSecretValueCommand, SecretsManagerClient } from '@aws-sdk/client-secrets-manager';

export interface BackendConfig {
  stage: string;
  awsRegion: string;
  auth0Domain: string;
  auth0Audience: string;
  auth0M2mSecretArn?: string;
  stripeSecretArn?: string;
  appleSecretArn?: string;
  dbHost: string;
  dbPort: number;
  dbName: string;
  dbSecretArn?: string;
  dbUser?: string;
  dbPassword?: string;
  dbSslCaPath?: string;
  assetsBucketName: string;
  kmsKeyId?: string;
  webPortalOrigin: string;
  sesSenderEmail: string;
  appleBundleId: string;
  appleEnvironment: 'PRODUCTION' | 'SANDBOX';
}

export function loadConfigFromEnv(env: NodeJS.ProcessEnv = process.env): BackendConfig {
  return {
    stage: env.SUMMON_STAGE ?? 'dev',
    awsRegion: env.AWS_REGION ?? 'us-east-1',
    auth0Domain: env.AUTH0_DOMAIN ?? 'auth.getsummon.app',
    auth0Audience: env.AUTH0_AUDIENCE ?? 'https://api.getsummon.app',
    auth0M2mSecretArn: env.AUTH0_M2M_SECRET_ARN,
    stripeSecretArn: env.STRIPE_SECRET_ARN,
    appleSecretArn: env.APPLE_SECRET_ARN,
    dbHost: env.DB_HOST ?? '127.0.0.1',
    dbPort: Number(env.DB_PORT ?? 5432),
    dbName: env.DB_NAME ?? 'summon',
    dbSecretArn: env.DB_SECRET_ARN,
    dbUser: env.DB_USER,
    dbPassword: env.DB_PASSWORD,
    dbSslCaPath: env.DB_SSL_CA_PATH,
    assetsBucketName: env.ASSETS_BUCKET_NAME ?? 'summon-sync-assets-dev',
    kmsKeyId: env.KMS_KEY_ID,
    webPortalOrigin: env.WEB_PORTAL_ORIGIN ?? 'https://account.getsummon.app',
    sesSenderEmail: env.SES_SENDER_EMAIL ?? 'no-reply@getsummon.app',
    appleBundleId: env.APPLE_BUNDLE_ID ?? 'com.summon.app',
    appleEnvironment: env.APPLE_ENVIRONMENT === 'PRODUCTION' ? 'PRODUCTION' : 'SANDBOX'
  };
}

const secretCache = new Map<string, { value: unknown; expiresAt: number }>();

/**
 * Fetches and caches a JSON secret from AWS Secrets Manager in Lambda container RAM for 5 minutes.
 */
export async function loadJsonSecret<T extends object>(
  secretArn: string,
  region: string,
  client?: SecretsManagerClient
): Promise<T> {
  const cached = secretCache.get(secretArn);
  if (cached && cached.expiresAt > Date.now()) {
    return cached.value as T;
  }

  const sm = client ?? new SecretsManagerClient({ region });
  const response = await sm.send(new GetSecretValueCommand({ SecretId: secretArn }));
  if (!response.SecretString) {
    throw new Error(`Secret ${secretArn} did not contain a SecretString payload.`);
  }
  const parsed = JSON.parse(response.SecretString) as T;
  secretCache.set(secretArn, { value: parsed, expiresAt: Date.now() + 5 * 60_000 });
  return parsed;
}
