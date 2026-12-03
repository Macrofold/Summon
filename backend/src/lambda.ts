import { SesEmailNotificationService } from './account/deleteAccountHandler';
import { ProductionAuth0ManagementService } from './auth/auth0Management';
import { createAuth0JwtVerifier } from './auth/jwtVerifier';
import { StoreKitSignedDataVerifier } from './billing/appleStoreKit';
import { ProductionStripeGateway, type StripeSecretConfig } from './billing/stripeBilling';
import { loadConfigFromEnv, loadJsonSecret } from './config';
import { PostgresDbPool } from './db/pool';
import { createApiRouter, type ApiDependencies, type HttpRequest, type HttpResponse } from './http/router';
import { runNightlyCleanup, type NightlyCleanupSummary } from './jobs/nightlyCleanup';
import { S3ObjectStorageService } from './sync/assetsHandler';

interface ApiGatewayHttpEventV2 {
  rawPath?: string;
  rawQueryString?: string;
  queryStringParameters?: Record<string, string | undefined>;
  headers?: Record<string, string | undefined>;
  body?: string;
  isBase64Encoded?: boolean;
  requestContext?: {
    http?: {
      method?: string;
      path?: string;
    };
  };
}

let cachedDepsPromise: Promise<ApiDependencies> | null = null;
let cachedRouterPromise: Promise<(req: HttpRequest) => Promise<HttpResponse>> | null = null;

async function getDependencies(): Promise<ApiDependencies> {
  if (!cachedDepsPromise) {
    cachedDepsPromise = (async () => {
      const config = loadConfigFromEnv();
      const db = await PostgresDbPool.create(config);
      const storage = new S3ObjectStorageService(config);
      const auth0 = new ProductionAuth0ManagementService(config);
      const verifyJwt = createAuth0JwtVerifier(config);
      const email = new SesEmailNotificationService(config);

      const stripeCreds: StripeSecretConfig = config.stripeSecretArn
        ? await loadJsonSecret<StripeSecretConfig>(config.stripeSecretArn, config.awsRegion)
        : {
            secretKey: process.env.STRIPE_SECRET_KEY ?? 'sk_test_unconfigured',
            webhookSecret: process.env.STRIPE_WEBHOOK_SECRET ?? 'whsec_unconfigured',
            proLifetimePriceId: process.env.STRIPE_PRO_LIFETIME_PRICE_ID,
            proMonthlyPriceId: process.env.STRIPE_PRO_MONTHLY_PRICE_ID ?? 'price_monthly',
            proAnnualPriceId: process.env.STRIPE_PRO_ANNUAL_PRICE_ID ?? 'price_annual'
          };
      const stripe = new ProductionStripeGateway(stripeCreds);

      const appleSecret = config.appleSecretArn
        ? await loadJsonSecret<{ appAppleId?: number; rootCAsBase64?: string[] }>(
            config.appleSecretArn,
            config.awsRegion
          )
        : {};
      const appleRootCAs = (appleSecret.rootCAsBase64 ?? []).map((b64) => Buffer.from(b64, 'base64'));
      const appleBilling = new StoreKitSignedDataVerifier({
        appleRootCAs,
        environment: config.appleEnvironment,
        bundleId: config.appleBundleId,
        appAppleId: appleSecret.appAppleId
      });

      return {
        config,
        db,
        verifyJwt,
        auth0,
        storage,
        appleBilling,
        stripe,
        email
      };
    })().catch((err) => {
      cachedDepsPromise = null;
      throw err;
    });
  }
  return cachedDepsPromise;
}

async function getRouter(): Promise<(req: HttpRequest) => Promise<HttpResponse>> {
  if (!cachedRouterPromise) {
    cachedRouterPromise = getDependencies()
      .then((deps) => createApiRouter(deps))
      .catch((err) => {
        cachedRouterPromise = null;
        throw err;
      });
  }
  return cachedRouterPromise;
}

/**
 * AWS Lambda entrypoint for API Gateway HTTP API v2 (`api.getsummon.app`).
 */
export async function handler(event: ApiGatewayHttpEventV2): Promise<HttpResponse> {
  const router = await getRouter();
  const rawBody = event.body
    ? event.isBase64Encoded
      ? Buffer.from(event.body, 'base64').toString('utf8')
      : event.body
    : undefined;

  return router({
    method: event.requestContext?.http?.method ?? 'GET',
    path: event.rawPath ?? event.requestContext?.http?.path ?? '/',
    headers: event.headers ?? {},
    query: event.queryStringParameters ?? {},
    rawBody
  });
}

/**
 * AWS Lambda entrypoint for EventBridge scheduled nightly cleanup (`04:00 UTC`).
 */
export async function nightlyCleanupHandler(): Promise<NightlyCleanupSummary> {
  const deps = await getDependencies();
  return runNightlyCleanup({
    db: deps.db,
    storage: deps.storage
  });
}
