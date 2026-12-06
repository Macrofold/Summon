export interface WorkerEnv {
  ASSETS_BUCKET?: R2Bucket;
  DATABASE_URL?: string;
  SUMMON_STAGE?: string;
  AUTH0_DOMAIN?: string;
  AUTH0_CANONICAL_DOMAIN?: string;
  AUTH0_AUDIENCE?: string;
  AUTH0_M2M_CLIENT_ID?: string;
  AUTH0_M2M_CLIENT_SECRET?: string;
  TOKEN_ENCRYPTION_KEY_BASE64?: string;
  WEB_PORTAL_ORIGIN?: string;
  EMAIL_FROM?: string;
  RESEND_API_KEY?: string;
  R2_ACCOUNT_ID?: string;
  R2_ACCESS_KEY_ID?: string;
  R2_SECRET_ACCESS_KEY?: string;
  R2_BUCKET_NAME?: string;
  STRIPE_SECRET_KEY?: string;
  STRIPE_WEBHOOK_SECRET?: string;
  STRIPE_PRO_LIFETIME_PRICE_ID?: string;
  STRIPE_CLOUD_SYNC_MONTHLY_PRICE_ID?: string;
  STRIPE_CLOUD_SYNC_ANNUAL_PRICE_ID?: string;
  STRIPE_BILLING_PORTAL_CONFIG_ID?: string;
  STRIPE_AUTOMATIC_TAX_ENABLED?: string;
  APPLE_BUNDLE_ID?: string;
  APPLE_ENVIRONMENT?: string;
  APPLE_REVOCATION_CREDENTIALS_JSON?: string;
  APPLE_STOREKIT_CONFIG_JSON?: string;
}

export interface BackendConfig {
  stage: string;
  databaseUrl: string;
  auth0Domain: string;
  auth0CanonicalDomain: string;
  auth0Audience: string;
  auth0M2mClientId?: string;
  auth0M2mClientSecret?: string;
  tokenEncryptionKeyBase64?: string;
  webPortalOrigin: string;
  allowedOrigins: string[];
  emailFrom: string;
  resendApiKey?: string;
  r2AccountId?: string;
  r2AccessKeyId?: string;
  r2SecretAccessKey?: string;
  r2BucketName: string;
  stripeSecretKey: string;
  stripeWebhookSecret: string;
  stripeProLifetimePriceId: string;
  stripeCloudSyncMonthlyPriceId: string;
  stripeCloudSyncAnnualPriceId: string;
  stripeBillingPortalConfigId: string;
  stripeAutomaticTaxEnabled: boolean;
  appleBundleId: string;
  appleEnvironment: 'PRODUCTION' | 'SANDBOX';
  appleRevocationCredentialsJson?: string;
  appleStorekitConfigJson?: string;
}

/**
 * Loads backend configuration from Cloudflare Worker bindings (`env`) or `process.env` in tests.
 * Secret keys (`DATABASE_URL`, `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`, etc.) come exclusively
 * from encrypted runtime secrets (`wrangler secret put` / `.dev.vars`) and never ship in Git.
 */
export function loadConfigFromEnv(
  env: Partial<WorkerEnv> | NodeJS.ProcessEnv = process.env
): BackendConfig {
  const stage = env.SUMMON_STAGE ?? 'dev';
  const webPortalOrigin = (env.WEB_PORTAL_ORIGIN ?? 'https://account.getsummon.app').replace(/\/+$/, '');
  const allowedOrigins =
    stage === 'prod'
      ? [webPortalOrigin]
      : Array.from(new Set([webPortalOrigin, 'http://localhost:5173', 'http://127.0.0.1:5173']));

  return {
    stage,
    databaseUrl: env.DATABASE_URL ?? '',
    auth0Domain: env.AUTH0_DOMAIN ?? 'auth.getsummon.app',
    auth0CanonicalDomain:
      (env.AUTH0_CANONICAL_DOMAIN || env.AUTH0_DOMAIN || 'auth.getsummon.app')
        .replace(/^https?:\/\//, '')
        .replace(/\/+$/, ''),
    auth0Audience: env.AUTH0_AUDIENCE ?? 'https://api.getsummon.app',
    auth0M2mClientId: env.AUTH0_M2M_CLIENT_ID,
    auth0M2mClientSecret: env.AUTH0_M2M_CLIENT_SECRET,
    tokenEncryptionKeyBase64: env.TOKEN_ENCRYPTION_KEY_BASE64,
    webPortalOrigin,
    allowedOrigins,
    emailFrom: env.EMAIL_FROM ?? 'Summon <no-reply@getsummon.app>',
    resendApiKey: env.RESEND_API_KEY,
    r2AccountId: env.R2_ACCOUNT_ID,
    r2AccessKeyId: env.R2_ACCESS_KEY_ID,
    r2SecretAccessKey: env.R2_SECRET_ACCESS_KEY,
    r2BucketName: env.R2_BUCKET_NAME ?? 'summon-sync-assets-dev',
    stripeSecretKey: env.STRIPE_SECRET_KEY ?? 'sk_test_unconfigured',
    stripeWebhookSecret: env.STRIPE_WEBHOOK_SECRET ?? 'whsec_unconfigured',
    stripeProLifetimePriceId:
      env.STRIPE_PRO_LIFETIME_PRICE_ID ?? 'price_1UiRmc7SewKYT3PX1Bgl15PX',
    stripeCloudSyncMonthlyPriceId:
      env.STRIPE_CLOUD_SYNC_MONTHLY_PRICE_ID ?? 'price_1UiRmh7SewKYT3PX02h04Bxe',
    stripeCloudSyncAnnualPriceId:
      env.STRIPE_CLOUD_SYNC_ANNUAL_PRICE_ID ?? 'price_1UiSEB7SewKYT3PX7eivFXt8',
    stripeBillingPortalConfigId:
      env.STRIPE_BILLING_PORTAL_CONFIG_ID ?? 'bpc_1UiRn47SewKYT3PXOUGWVCOL',
    stripeAutomaticTaxEnabled: env.STRIPE_AUTOMATIC_TAX_ENABLED === 'true',
    appleBundleId: env.APPLE_BUNDLE_ID ?? 'com.summon.app',
    appleEnvironment: env.APPLE_ENVIRONMENT === 'PRODUCTION' ? 'PRODUCTION' : 'SANDBOX',
    appleRevocationCredentialsJson: env.APPLE_REVOCATION_CREDENTIALS_JSON,
    appleStorekitConfigJson: env.APPLE_STOREKIT_CONFIG_JSON
  };
}
