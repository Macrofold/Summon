import { ResendEmailNotificationService } from './account/deleteAccountHandler';
import { ProductionAuth0ManagementService } from './auth/auth0Management';
import { createAuth0JwtVerifier, type JwtTokenVerifier } from './auth/jwtVerifier';
import { StoreKitSignedDataVerifier, type AppleBillingVerifier } from './billing/appleStoreKit';
import { ProductionStripeGateway, type StripeGateway } from './billing/stripeBilling';
import { loadConfigFromEnv, type BackendConfig, type WorkerEnv } from './config';
import { NeonDbPool } from './db/pool';
import { createApiRouter, type HttpRequest } from './http/router';
import { runNightlyCleanup } from './jobs/nightlyCleanup';
import { R2ObjectStorageService } from './sync/assetsHandler';

interface StatelessRuntime {
  config: BackendConfig;
  verifyJwt: JwtTokenVerifier;
  auth0: ProductionAuth0ManagementService;
  stripe: StripeGateway;
  appleBilling: AppleBillingVerifier;
  email: ResendEmailNotificationService;
}

let cachedStatelessKey = '';
let cachedStateless: StatelessRuntime | null = null;

function buildAppleVerifier(config: BackendConfig): AppleBillingVerifier {
  let rootCAs: Buffer[] = [];
  let appAppleId: number | undefined;
  if (config.appleStorekitConfigJson) {
    const parsed = JSON.parse(config.appleStorekitConfigJson) as {
      appAppleId?: number;
      rootCAsBase64?: string[];
    };
    appAppleId = parsed.appAppleId;
    rootCAs = (parsed.rootCAsBase64 ?? []).map((b64) => Buffer.from(b64, 'base64'));
  }
  return new StoreKitSignedDataVerifier({
    appleRootCAs: rootCAs,
    environment: config.appleEnvironment,
    bundleId: config.appleBundleId,
    appAppleId
  });
}

/**
 * Caches stateless edge clients (JWKS verifier, Stripe Fetch gateway, Auth0 M2M, Resend) per isolate.
 * Database sockets (`NeonDbPool`) and `R2Bucket` bindings remain strictly request-scoped per Worker rules.
 */
function getStatelessRuntime(env: WorkerEnv): StatelessRuntime {
  const cacheKey = `${env.SUMMON_STAGE ?? ''}|${env.AUTH0_DOMAIN ?? ''}|${env.STRIPE_PRO_LIFETIME_PRICE_ID ?? ''}|${env.STRIPE_AUTOMATIC_TAX_ENABLED ?? ''}`;
  if (cachedStateless && cachedStatelessKey === cacheKey) {
    return cachedStateless;
  }

  const config = loadConfigFromEnv(env);
  cachedStateless = {
    config,
    verifyJwt: createAuth0JwtVerifier(config),
    auth0: new ProductionAuth0ManagementService(config),
    stripe: new ProductionStripeGateway({
      secretKey: config.stripeSecretKey,
      webhookSecret: config.stripeWebhookSecret,
      proLifetimePriceId: config.stripeProLifetimePriceId,
      cloudSyncMonthlyPriceId: config.stripeCloudSyncMonthlyPriceId,
      cloudSyncAnnualPriceId: config.stripeCloudSyncAnnualPriceId,
      billingPortalConfigId: config.stripeBillingPortalConfigId,
      automaticTaxEnabled: config.stripeAutomaticTaxEnabled
    }),
    appleBilling: buildAppleVerifier(config),
    email: new ResendEmailNotificationService(config)
  };
  cachedStatelessKey = cacheKey;
  return cachedStateless;
}

function toHttpRequest(request: Request, rawBody?: string): HttpRequest {
  const url = new URL(request.url);
  const headers: Record<string, string | undefined> = {};
  request.headers.forEach((value, key) => {
    headers[key.toLowerCase()] = value;
  });
  const query: Record<string, string | undefined> = {};
  url.searchParams.forEach((value, key) => {
    query[key] = value;
  });
  return {
    method: request.method,
    path: url.pathname,
    headers,
    query,
    rawBody
  };
}

export default {
  async fetch(request: Request, env: WorkerEnv, ctx: ExecutionContext): Promise<Response> {
    const stateless = getStatelessRuntime(env);
    const db = new NeonDbPool(stateless.config.databaseUrl);
    const storage = new R2ObjectStorageService(stateless.config, env.ASSETS_BUCKET);
    const router = createApiRouter({
      config: stateless.config,
      db,
      verifyJwt: stateless.verifyJwt,
      auth0: stateless.auth0,
      storage,
      appleBilling: stateless.appleBilling,
      stripe: stateless.stripe,
      email: stateless.email
    });

    try {
      const hasBody = request.method !== 'GET' && request.method !== 'HEAD' && request.method !== 'OPTIONS';
      const rawBody = hasBody ? await request.text() : undefined;
      const result = await router(toHttpRequest(request, rawBody));
      const responseBody =
        result.statusCode === 204 || result.statusCode === 304 ? null : result.body;
      return new Response(responseBody, {
        status: result.statusCode,
        headers: result.headers
      });
    } finally {
      ctx.waitUntil(db.close());
    }
  },

  async scheduled(
    _controller: ScheduledController,
    env: WorkerEnv,
    ctx: ExecutionContext
  ): Promise<void> {
    const stateless = getStatelessRuntime(env);
    const db = new NeonDbPool(stateless.config.databaseUrl);
    const storage = new R2ObjectStorageService(stateless.config, env.ASSETS_BUCKET);
    ctx.waitUntil(
      runNightlyCleanup({ db, storage }).finally(async () => {
        await db.close();
      })
    );
  }
};
