export interface ErrorEnvelope {
  error: {
    code: string;
    message: string;
    retryAfterSeconds: number | null;
  };
}

export class AppError extends Error {
  public readonly statusCode: number;
  public readonly code: string;
  public readonly retryAfterSeconds: number | null;

  constructor(
    statusCode: number,
    code: string,
    message: string,
    retryAfterSeconds: number | null = null
  ) {
    super(message);
    this.name = 'AppError';
    this.statusCode = statusCode;
    this.code = code;
    this.retryAfterSeconds = retryAfterSeconds;
  }

  toEnvelope(): ErrorEnvelope {
    return {
      error: {
        code: this.code,
        message: this.message,
        retryAfterSeconds: this.retryAfterSeconds
      }
    };
  }
}

export const Errors = {
  badRequest: (code: string, message: string) => new AppError(400, code, message),
  unauthorized: (code = 'UNAUTHORIZED', message = 'Authentication required.') =>
    new AppError(401, code, message),
  sessionRevoked: () =>
    new AppError(401, 'SESSION_REVOKED', 'This device session has been signed out. Sign in again to resume Sync.'),
  freshAuthRequired: () =>
    new AppError(401, 'FRESH_AUTH_REQUIRED', 'Please re-authenticate within the last 5 minutes to perform this action.'),
  proRequired: (message = 'Upgrade to Pro to sync changes.') =>
    new AppError(402, 'PRO_REQUIRED', message),
  emailUnverified: () =>
    new AppError(403, 'EMAIL_UNVERIFIED', 'Verify your email address to activate Cloud Sync.'),
  forbidden: (code = 'FORBIDDEN', message = 'You do not have access to this resource.') =>
    new AppError(403, code, message),
  notFound: (code = 'NOT_FOUND', message = 'Resource not found.') =>
    new AppError(404, code, message),
  conflict: (code: string, message: string) => new AppError(409, code, message),
  quotaExceeded: (message: string) => new AppError(413, 'QUOTA_EXCEEDED', message),
  rateLimited: (retryAfterSeconds: number, message = 'Too many requests. Please try again shortly.') =>
    new AppError(429, 'RATE_LIMITED', message, retryAfterSeconds),
  internal: (message = 'An unexpected server error occurred.') =>
    new AppError(500, 'INTERNAL_ERROR', message)
};

export function toErrorResponse(err: unknown): { statusCode: number; body: ErrorEnvelope } {
  if (err instanceof AppError) {
    return { statusCode: err.statusCode, body: err.toEnvelope() };
  }
  return {
    statusCode: 500,
    body: Errors.internal().toEnvelope()
  };
}
