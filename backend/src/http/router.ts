import {
  handleAccountExport,
  handleGetMe,
  handleListDevices,
  handlePatchMe,
  handleRegisterDevice,
  handleRenameDevice,
  handleResendVerificationEmail,
  handleRevokeDevice,
  handleRevokeOtherDevices
} from '../account/accountHandler';
import {
  handleDeleteAccount,
  type EmailNotificationService
} from '../account/deleteAccountHandler';
import { handleLinkIdentity, handleUnlinkIdentity } from '../account/linkingHandler';
import type { Auth0ManagementService } from '../auth/auth0Management';
import { authenticateRequest, type JwtTokenVerifier } from '../auth/jwtVerifier';
import {
  handleAppleVerifyTransaction,
  handleAppleWebhook,
  type AppleBillingVerifier
} from '../billing/appleStoreKit';
import {
  handleCreateStripeCheckout,
  handleCreateStripePortal,
  handleGetStripeProReceipt,
  handleStripeWebhook,
  type StripeGateway
} from '../billing/stripeBilling';
import type { BackendConfig } from '../config';
import type { DbPool } from '../db/pool';
import { Errors, toErrorResponse } from './errors';
import {
  handlePresignDownload,
  handlePresignUpload,
  type ObjectStorageService
} from '../sync/assetsHandler';
import { handleSyncPull } from '../sync/pullHandler';
import { handleSyncPush } from '../sync/pushHandler';
import {
  handleCreateCardRevision,
  handleGetRevision,
  handleListCardRevisions,
  handlePatchRevision
} from '../sync/revisionsHandler';
import {
  handleDeleteTrashItem,
  handleEmptyTrash,
  handleListTrash,
  handleListWorkspaceActivity,
  handleRestoreTrashItem
} from '../sync/trashHandler';

export interface HttpRequest {
  method: string;
  path: string;
  headers: Record<string, string | undefined>;
  query: Record<string, string | undefined>;
  rawBody?: string;
}

export interface HttpResponse {
  statusCode: number;
  headers: Record<string, string>;
  body: string;
}

export interface ApiDependencies {
  config: BackendConfig;
  db: DbPool;
  verifyJwt: JwtTokenVerifier;
  auth0: Auth0ManagementService;
  storage: ObjectStorageService;
  appleBilling: AppleBillingVerifier;
  stripe: StripeGateway;
  email: EmailNotificationService;
  now?: () => Date;
}

function getHeader(headers: Record<string, string | undefined>, name: string): string | undefined {
  const lower = name.toLowerCase();
  for (const [k, v] of Object.entries(headers)) {
    if (k.toLowerCase() === lower) {
      return v;
    }
  }
  return undefined;
}

function parseJsonBody(rawBody?: string): Record<string, unknown> {
  if (!rawBody || !rawBody.trim()) {
    return {};
  }
  try {
    const parsed = JSON.parse(rawBody);
    if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
      throw Errors.badRequest('INVALID_JSON', 'Request body must be a JSON object.');
    }
    return parsed as Record<string, unknown>;
  } catch (err) {
    if (err instanceof Error && err.name === 'AppError') {
      throw err;
    }
    throw Errors.badRequest('INVALID_JSON', 'Request body is not valid JSON.');
  }
}

function resolveCorsOrigin(
  requestOrigin: string | undefined,
  allowedOrigins: string[]
): string | null {
  if (requestOrigin && allowedOrigins.includes(requestOrigin)) {
    return requestOrigin;
  }
  return null;
}

function buildCorsHeaders(origin: string | null): Record<string, string> {
  const headers: Record<string, string> = {
    'Content-Type': 'application/json; charset=utf-8',
    'Access-Control-Allow-Methods': 'GET, POST, PATCH, PUT, DELETE, OPTIONS',
    'Access-Control-Allow-Headers': 'Authorization, Content-Type, X-Summon-Device-Id, Stripe-Signature',
    'Vary': 'Origin',
    'Cache-Control': 'no-store'
  };
  if (origin) {
    headers['Access-Control-Allow-Origin'] = origin;
  }
  return headers;
}

function jsonResponse(statusCode: number, data: unknown, origin: string | null): HttpResponse {
  return {
    statusCode,
    headers: buildCorsHeaders(origin),
    body: JSON.stringify(data)
  };
}

/**
 * Dependency-injected HTTP router implementing Summon's `/v1/*` Personal Cloud Sync,
 * Accounts, Devices, Version History, Trash, and StoreKit 2 + Stripe Billing contract.
 */
export function createApiRouter(deps: ApiDependencies): (req: HttpRequest) => Promise<HttpResponse> {
  const getNow = deps.now ?? (() => new Date());

  return async (req: HttpRequest): Promise<HttpResponse> => {
    const allowedOrigins =
      deps.config.allowedOrigins && deps.config.allowedOrigins.length > 0
        ? deps.config.allowedOrigins
        : [deps.config.webPortalOrigin];
    const origin = resolveCorsOrigin(getHeader(req.headers, 'origin'), allowedOrigins);
    const method = req.method.toUpperCase();
    const cleanPath = req.path.replace(/\/+$/, '') || '/';

    if (method === 'OPTIONS') {
      return { statusCode: 204, headers: buildCorsHeaders(origin), body: '' };
    }

    try {
      if (method === 'GET' && cleanPath === '/health') {
        return jsonResponse(200, { ok: true, stage: deps.config.stage }, origin);
      }

      // Unauthenticated signed webhooks (verified cryptographically via Apple JWS / Stripe HMAC).
      if (method === 'POST' && cleanPath === '/v1/billing/webhooks/apple') {
        const result = await handleAppleWebhook({
          db: deps.db,
          verifier: deps.appleBilling,
          expectedBundleId: deps.config.appleBundleId,
          body: parseJsonBody(req.rawBody),
          now: getNow()
        });
        return jsonResponse(200, result, origin);
      }

      if (method === 'POST' && cleanPath === '/v1/billing/webhooks/stripe') {
        const result = await handleStripeWebhook({
          db: deps.db,
          stripe: deps.stripe,
          rawBody: req.rawBody ?? '',
          signatureHeader: getHeader(req.headers, 'stripe-signature'),
          now: getNow()
        });
        return jsonResponse(200, result, origin);
      }

      // All remaining `/v1/*` routes require a verified Auth0 JWT and non-revoked device session.
      const now = getNow();
      const ctx = await authenticateRequest({
        db: deps.db,
        verifyJwt: deps.verifyJwt,
        authorizationHeader: getHeader(req.headers, 'authorization'),
        deviceIdHeader: getHeader(req.headers, 'x-summon-device-id'),
        allowFreshDeviceReauth:
          (method === 'POST' && cleanPath === '/v1/devices/register') ||
          (method === 'DELETE' && cleanPath === '/v1/account'),
        now
      });

      // Account & Profile
      if (method === 'GET' && cleanPath === '/v1/me') {
        return jsonResponse(
          200,
          await handleGetMe({ db: deps.db, ctx, auth0: deps.auth0, now }),
          origin
        );
      }
      if (method === 'PATCH' && cleanPath === '/v1/me') {
        return jsonResponse(
          200,
          await handlePatchMe({ db: deps.db, ctx, body: parseJsonBody(req.rawBody), now }),
          origin
        );
      }
      if (method === 'POST' && cleanPath === '/v1/account/resend-verification') {
        return jsonResponse(
          200,
          await handleResendVerificationEmail({ auth0: deps.auth0, ctx }),
          origin
        );
      }
      if (method === 'GET' && cleanPath === '/v1/account/export') {
        const exportJson = await handleAccountExport({
          db: deps.db,
          storage: deps.storage,
          ctx,
          now
        });
        return jsonResponse(200, exportJson, origin);
      }
      if (method === 'DELETE' && cleanPath === '/v1/account') {
        const result = await handleDeleteAccount({
          db: deps.db,
          storage: deps.storage,
          auth0: deps.auth0,
          stripe: deps.stripe,
          email: deps.email,
          ctx,
          body: parseJsonBody(req.rawBody),
          now
        });
        return jsonResponse(200, result, origin);
      }

      // Identity Linking
      if (method === 'POST' && cleanPath === '/v1/account/link-identity') {
        const result = await handleLinkIdentity({
          db: deps.db,
          auth0: deps.auth0,
          verifyJwt: deps.verifyJwt,
          ctx,
          body: parseJsonBody(req.rawBody),
          now
        });
        return jsonResponse(200, result, origin);
      }
      const unlinkMatch = /^\/v1\/account\/identities\/([^/]+)\/(.+)$/.exec(cleanPath);
      if (method === 'DELETE' && unlinkMatch) {
        const result = await handleUnlinkIdentity({
          db: deps.db,
          auth0: deps.auth0,
          ctx,
          provider: decodeURIComponent(unlinkMatch[1]),
          providerSub: decodeURIComponent(unlinkMatch[2]),
          now
        });
        return jsonResponse(200, result, origin);
      }

      // Devices
      if (method === 'POST' && cleanPath === '/v1/devices/register') {
        return jsonResponse(
          200,
          await handleRegisterDevice({ db: deps.db, ctx, body: parseJsonBody(req.rawBody), now }),
          origin
        );
      }
      if (method === 'GET' && cleanPath === '/v1/devices') {
        return jsonResponse(200, await handleListDevices({ db: deps.db, ctx }), origin);
      }
      if (method === 'POST' && cleanPath === '/v1/devices/revoke-others') {
        const body = parseJsonBody(req.rawBody);
        const keepDeviceId =
          typeof body.keepDeviceId === 'string' ? body.keepDeviceId : ctx.deviceId;
        return jsonResponse(
          200,
          await handleRevokeOtherDevices({ db: deps.db, ctx, keepDeviceId, now }),
          origin
        );
      }
      const deviceMatch = /^\/v1\/devices\/([^/]+)$/.exec(cleanPath);
      if (deviceMatch) {
        const deviceId = decodeURIComponent(deviceMatch[1]);
        if (method === 'PATCH') {
          return jsonResponse(
            200,
            await handleRenameDevice({ db: deps.db, ctx, deviceId, body: parseJsonBody(req.rawBody) }),
            origin
          );
        }
        if (method === 'DELETE') {
          return jsonResponse(
            200,
            await handleRevokeDevice({ db: deps.db, ctx, deviceId, now }),
            origin
          );
        }
      }

      // Sync Push & Pull
      if (method === 'POST' && cleanPath === '/v1/sync/push') {
        return jsonResponse(
          200,
          await handleSyncPush({ db: deps.db, ctx, body: parseJsonBody(req.rawBody), now }),
          origin
        );
      }
      if (method === 'GET' && cleanPath === '/v1/sync/pull') {
        const cursor = Number(req.query.cursor ?? '0');
        const limit = Number(req.query.limit ?? '500');
        return jsonResponse(
          200,
          await handleSyncPull({ db: deps.db, ctx, cursor, limit, now }),
          origin
        );
      }

      // Assets
      if (method === 'POST' && cleanPath === '/v1/assets/presign-upload') {
        return jsonResponse(
          200,
          await handlePresignUpload({
            db: deps.db,
            storage: deps.storage,
            ctx,
            body: parseJsonBody(req.rawBody),
            now
          }),
          origin
        );
      }
      if (method === 'POST' && cleanPath === '/v1/assets/presign-download') {
        return jsonResponse(
          200,
          await handlePresignDownload({
            db: deps.db,
            storage: deps.storage,
            ctx,
            body: parseJsonBody(req.rawBody),
            now
          }),
          origin
        );
      }

      // Revisions
      const cardRevMatch = /^\/v1\/cards\/([^/]+)\/revisions$/.exec(cleanPath);
      if (cardRevMatch) {
        const cardId = decodeURIComponent(cardRevMatch[1]);
        if (method === 'GET') {
          const pinnedOnly = req.query.pinnedOnly === 'true' || req.query.pinnedOnly === '1';
          const limit = Number(req.query.limit ?? '50');
          const offset = Number(req.query.offset ?? '0');
          return jsonResponse(
            200,
            await handleListCardRevisions({ db: deps.db, ctx, cardId, pinnedOnly, limit, offset, now }),
            origin
          );
        }
        if (method === 'POST') {
          return jsonResponse(
            200,
            await handleCreateCardRevision({
              db: deps.db,
              ctx,
              cardId,
              body: parseJsonBody(req.rawBody),
              now
            }),
            origin
          );
        }
      }
      const singleRevMatch = /^\/v1\/revisions\/([^/]+)$/.exec(cleanPath);
      if (singleRevMatch) {
        const revisionId = decodeURIComponent(singleRevMatch[1]);
        if (method === 'GET') {
          return jsonResponse(
            200,
            await handleGetRevision({ db: deps.db, ctx, revisionId, now }),
            origin
          );
        }
        if (method === 'PATCH') {
          return jsonResponse(
            200,
            await handlePatchRevision({
              db: deps.db,
              ctx,
              revisionId,
              body: parseJsonBody(req.rawBody),
              now
            }),
            origin
          );
        }
      }

      // Trash & Workspace Activity
      if (method === 'GET' && cleanPath === '/v1/trash') {
        return jsonResponse(
          200,
          await handleListTrash({ db: deps.db, ctx, workspaceId: req.query.workspaceId, now }),
          origin
        );
      }
      if (method === 'POST' && cleanPath === '/v1/trash/empty') {
        return jsonResponse(200, await handleEmptyTrash({ db: deps.db, ctx, now }), origin);
      }
      const trashRestoreMatch = /^\/v1\/trash\/([^/]+)\/restore$/.exec(cleanPath);
      if (method === 'POST' && trashRestoreMatch) {
        const body = parseJsonBody(req.rawBody);
        return jsonResponse(
          200,
          await handleRestoreTrashItem({
            db: deps.db,
            ctx,
            itemId: decodeURIComponent(trashRestoreMatch[1]),
            targetWorkspaceId:
              typeof body.targetWorkspaceId === 'string' ? body.targetWorkspaceId : undefined,
            now
          }),
          origin
        );
      }
      const trashDeleteMatch = /^\/v1\/trash\/([^/]+)$/.exec(cleanPath);
      if (method === 'DELETE' && trashDeleteMatch) {
        return jsonResponse(
          200,
          await handleDeleteTrashItem({
            db: deps.db,
            ctx,
            itemId: decodeURIComponent(trashDeleteMatch[1]),
            now
          }),
          origin
        );
      }
      const activityMatch = /^\/v1\/workspaces\/([^/]+)\/activity$/.exec(cleanPath);
      if (method === 'GET' && activityMatch) {
        const limit = Number(req.query.limit ?? '50');
        return jsonResponse(
          200,
          await handleListWorkspaceActivity({
            db: deps.db,
            ctx,
            workspaceId: decodeURIComponent(activityMatch[1]),
            limit,
            now
          }),
          origin
        );
      }

      // Billing (Apple StoreKit 2 + Stripe)
      if (method === 'POST' && cleanPath === '/v1/billing/apple/verify') {
        return jsonResponse(
          200,
          await handleAppleVerifyTransaction({
            db: deps.db,
            verifier: deps.appleBilling,
            expectedBundleId: deps.config.appleBundleId,
            ctx,
            body: parseJsonBody(req.rawBody),
            now
          }),
          origin
        );
      }
      if (method === 'POST' && cleanPath === '/v1/billing/stripe/checkout') {
        return jsonResponse(
          200,
          await handleCreateStripeCheckout({
            db: deps.db,
            stripe: deps.stripe,
            config: deps.config,
            ctx,
            body: parseJsonBody(req.rawBody),
            now
          }),
          origin
        );
      }
      if (method === 'POST' && cleanPath === '/v1/billing/stripe/portal') {
        return jsonResponse(
          200,
          await handleCreateStripePortal({
            db: deps.db,
            stripe: deps.stripe,
            config: deps.config,
            ctx
          }),
          origin
        );
      }
      if (method === 'GET' && cleanPath === '/v1/billing/stripe/pro-receipt') {
        return jsonResponse(
          200,
          await handleGetStripeProReceipt({
            db: deps.db,
            stripe: deps.stripe,
            ctx
          }),
          origin
        );
      }

      throw Errors.notFound('ROUTE_NOT_FOUND', `Route ${method} ${cleanPath} not found.`);
    } catch (err) {
      const { statusCode, body } = toErrorResponse(err);
      return jsonResponse(statusCode, body, origin);
    }
  };
}
