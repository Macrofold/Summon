import { getAccessToken, isAuthConfigured } from '../auth/auth0Client';

export type BillingSku = 'pro_lifetime' | 'cloud_sync_monthly' | 'cloud_sync_annual';
export type PlanTier = 'free' | 'pro' | 'cloud_sync';

export interface AccountProfile {
  user: {
    id: string;
    email: string;
    emailVerified: boolean;
    displayName: string;
    createdAt: string;
  };
  identities: Array<{
    id: string;
    provider: string;
    providerSub: string;
    email: string | null;
    createdAt: string;
  }>;
  entitlement: {
    tier: PlanTier;
    hasLocalPro: boolean;
    hasCloudSync: boolean;
    proUnlockedPermanently: boolean;
    source: 'none' | 'apple_iap' | 'stripe';
    status: 'active' | 'grace_period' | 'lapsed' | 'inactive';
    billingInterval: 'monthly' | 'annual' | null;
    cancelAtPeriodEnd: boolean;
    isSyncAllowed: boolean;
    isCloudExportAllowed: boolean;
    currentPeriodEnd: string | null;
    cloudArchiveUntil: string | null;
    limits: {
      maxFreeWorkspaces: 1;
      maxFreeCards: 15;
    };
  };
  quota: {
    storageBytesUsed: number;
    storageBytesLimit: number;
    cardCount: number;
    cardLimit: number;
  };
  cloudWorkspaceCount: number;
  cloudCardCount: number;
  latestCursor: number;
}

export interface SignedInDevice {
  id: string;
  deviceName: string;
  platform: 'macos' | 'windows';
  edition: string;
  osVersion: string;
  appVersion: string;
  lastSyncedAt: string;
  createdAt: string;
  isCurrentDevice: boolean;
}

function normalizeApiBaseUrl(raw: string | undefined): string {
  const trimmed = (raw || 'https://api.getsummon.app/v1').trim().replace(/\/+$/, '');
  return trimmed.endsWith('/v1') ? trimmed : `${trimmed}/v1`;
}

export const API_BASE_URL = normalizeApiBaseUrl(
  import.meta.env.VITE_API_BASE_URL as string | undefined
);

export function isLiveApiMode(): boolean {
  return isAuthConfigured() && Boolean(getAccessToken());
}

/**
 * Local preview dataset rendered when running `web/` locally without live Auth0/API credentials.
 */
const DEMO_PROFILE: AccountProfile = {
  user: {
    id: 'PREVIEW-USER-0001',
    email: 'alex@example.com',
    emailVerified: true,
    displayName: 'Alex Mercer',
    createdAt: '2026-11-18T14:20:00Z'
  },
  identities: [
    {
      id: 'ID-1',
      provider: 'auth0',
      providerSub: 'auth0|preview-1',
      email: 'alex@example.com',
      createdAt: '2026-11-18T14:20:00Z'
    },
    {
      id: 'ID-2',
      provider: 'apple',
      providerSub: 'apple|preview-2',
      email: 'alex@privaterelay.appleid.com',
      createdAt: '2026-11-20T09:12:00Z'
    }
  ],
  entitlement: {
    tier: 'free',
    hasLocalPro: false,
    hasCloudSync: false,
    proUnlockedPermanently: false,
    source: 'none',
    status: 'inactive',
    billingInterval: null,
    cancelAtPeriodEnd: false,
    isSyncAllowed: false,
    isCloudExportAllowed: false,
    currentPeriodEnd: null,
    cloudArchiveUntil: null,
    limits: {
      maxFreeWorkspaces: 1,
      maxFreeCards: 15
    }
  },
  quota: {
    storageBytesUsed: 14_890_000,
    storageBytesLimit: 2 * 1024 * 1024 * 1024,
    cardCount: 48,
    cardLimit: 25_000
  },
  cloudWorkspaceCount: 3,
  cloudCardCount: 48,
  latestCursor: 412
};

const DEMO_DEVICES: SignedInDevice[] = [
  {
    id: 'DEV-MACBOOK-PRO',
    deviceName: "Alex's MacBook Pro",
    platform: 'macos',
    edition: 'Summon Direct',
    osVersion: 'macOS 15.7',
    appVersion: '1.5.0',
    lastSyncedAt: '2026-11-29T11:58:00Z',
    createdAt: '2026-11-18T14:20:00Z',
    isCurrentDevice: false
  },
  {
    id: 'DEV-WINDOWS-STUDIO',
    deviceName: 'Studio Workstation',
    platform: 'windows',
    edition: 'Summon Windows',
    osVersion: 'Windows 11',
    appVersion: '1.5.0',
    lastSyncedAt: '2026-11-29T09:40:00Z',
    createdAt: '2026-11-21T18:05:00Z',
    isCurrentDevice: false
  }
];

async function apiRequest<T>(path: string, init?: RequestInit): Promise<T> {
  const token = getAccessToken();
  const headers: Record<string, string> = {
    'Content-Type': 'application/json',
    ...(init?.headers as Record<string, string> | undefined)
  };
  if (token) {
    headers.Authorization = `Bearer ${token}`;
  }

  const res = await fetch(`${API_BASE_URL}${path}`, {
    ...init,
    headers
  });

  const text = await res.text();
  let data: Record<string, unknown> = {};
  if (text) {
    try {
      data = JSON.parse(text) as Record<string, unknown>;
    } catch {
      if (!res.ok) {
        throw new Error(`Request failed (${res.status})`);
      }
      throw new Error('Server returned an invalid JSON response.');
    }
  }

  if (!res.ok) {
    const errObj = data.error as { code?: string; message?: string } | undefined;
    throw new Error(errObj?.message || `Request failed (${res.status})`);
  }
  return data as T;
}

export const portalApi = {
  async getMe(): Promise<{ data: AccountProfile; isPreview: boolean }> {
    if (!isLiveApiMode()) {
      return { data: structuredClone(DEMO_PROFILE), isPreview: true };
    }
    const data = await apiRequest<AccountProfile>('/me');
    return { data, isPreview: false };
  },

  async updateDisplayName(displayName: string): Promise<{ displayName: string }> {
    if (!isLiveApiMode()) {
      DEMO_PROFILE.user.displayName = displayName;
      return { displayName };
    }
    const res = await apiRequest<{ user: { displayName: string } }>('/me', {
      method: 'PATCH',
      body: JSON.stringify({ displayName })
    });
    return { displayName: res.user.displayName };
  },

  async resendVerificationEmail(): Promise<void> {
    if (!isLiveApiMode()) {
      return;
    }
    await apiRequest('/account/resend-verification', {
      method: 'POST',
      body: JSON.stringify({})
    });
  },

  async listDevices(): Promise<SignedInDevice[]> {
    if (!isLiveApiMode()) {
      return structuredClone(DEMO_DEVICES);
    }
    const res = await apiRequest<{ devices: SignedInDevice[] }>('/devices');
    return res.devices;
  },

  async revokeDevice(deviceId: string): Promise<void> {
    if (!isLiveApiMode()) {
      const idx = DEMO_DEVICES.findIndex((d) => d.id === deviceId);
      if (idx >= 0) DEMO_DEVICES.splice(idx, 1);
      return;
    }
    await apiRequest(`/devices/${encodeURIComponent(deviceId)}`, { method: 'DELETE' });
  },

  async revokeAllOtherDevices(): Promise<number> {
    if (!isLiveApiMode()) {
      const count = DEMO_DEVICES.length;
      DEMO_DEVICES.splice(0, DEMO_DEVICES.length);
      return count;
    }
    const res = await apiRequest<{ revokedCount: number }>('/devices/revoke-others', {
      method: 'POST',
      body: JSON.stringify({})
    });
    return res.revokedCount;
  },

  async linkIdentity(params: {
    secondaryAccessToken?: string;
    provider?: string;
    providerSub?: string;
    email?: string | null;
  }): Promise<void> {
    if (!isLiveApiMode()) {
      const sub = params.providerSub ?? '';
      if (sub && !DEMO_PROFILE.identities.some((i) => i.providerSub === sub)) {
        DEMO_PROFILE.identities.push({
          id: `ID-${Date.now()}`,
          provider: params.provider ?? 'google-oauth2',
          providerSub: sub,
          email: params.email ?? null,
          createdAt: new Date().toISOString()
        });
      }
      return;
    }
    if (!params.secondaryAccessToken) {
      throw new Error('A verified secondary sign-in token is required to link this provider.');
    }
    await apiRequest('/account/link-identity', {
      method: 'POST',
      body: JSON.stringify({ secondaryAccessToken: params.secondaryAccessToken })
    });
  },

  async unlinkIdentity(provider: string, providerSub: string): Promise<void> {
    if (!isLiveApiMode()) {
      const idx = DEMO_PROFILE.identities.findIndex(
        (i) => i.provider === provider && i.providerSub === providerSub
      );
      if (idx >= 0) DEMO_PROFILE.identities.splice(idx, 1);
      return;
    }
    await apiRequest(
      `/account/identities/${encodeURIComponent(provider)}/${encodeURIComponent(providerSub)}`,
      { method: 'DELETE' }
    );
  },

  async createStripeCheckout(sku: BillingSku): Promise<{ url: string; sessionId?: string }> {
    if (!isLiveApiMode()) {
      throw new Error('Connect live API and Auth0 credentials to launch Stripe Checkout.');
    }
    return apiRequest<{ url: string; sessionId?: string }>('/billing/stripe/checkout', {
      method: 'POST',
      body: JSON.stringify({ sku })
    });
  },

  async createStripePortal(): Promise<{ url: string }> {
    if (!isLiveApiMode()) {
      throw new Error('Connect live API and Auth0 credentials to open Stripe Billing Portal.');
    }
    return apiRequest<{ url: string }>('/billing/stripe/portal', {
      method: 'POST',
      body: JSON.stringify({})
    });
  },

  async getProReceiptUrl(): Promise<{ receiptUrl: string }> {
    if (!isLiveApiMode()) {
      throw new Error('Connect live API and Auth0 credentials to view your Stripe receipt.');
    }
    return apiRequest<{ receiptUrl: string }>('/billing/stripe/pro-receipt');
  },

  async exportWorkspaceBackup(): Promise<Record<string, unknown>> {
    if (!isLiveApiMode()) {
      return {
        format: 'summon-export',
        exportVersion: 1,
        schemaVersion: 1,
        exportScope: 'workspace',
        exportedAt: new Date().toISOString().replace(/\.\d{3}Z$/, 'Z'),
        sourcePlatform: 'cloud',
        sanitized: false,
        profiles: [],
        zones: [],
        cards: [],
        appearance: {},
        customThemes: [],
        embeddedAssets: {}
      };
    }
    return apiRequest<Record<string, unknown>>('/account/export');
  },

  async deleteAccount(): Promise<void> {
    if (!isLiveApiMode()) {
      throw new Error('Account deletion requires a live authenticated session.');
    }
    await apiRequest('/account', {
      method: 'DELETE',
      body: JSON.stringify({ confirm: 'DELETE' })
    });
  }
};

export function formatBytes(bytes: number): string {
  if (bytes < 1024) return `${bytes} B`;
  if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(1)} KB`;
  if (bytes < 1024 * 1024 * 1024) return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
  return `${(bytes / (1024 * 1024 * 1024)).toFixed(2)} GB`;
}

export function triggerJsonDownload(payload: Record<string, unknown>): void {
  const datePart = new Date().toISOString().slice(0, 10);
  const fallbackName = `Summon-Workspace-${datePart}.summon.json`;

  // Large cloud backups (> 4 MB) spill to a short-lived presigned S3 URL to stay under Lambda's 6 MB cap.
  if (typeof payload.downloadUrl === 'string' && payload.downloadUrl.startsWith('https://')) {
    const anchor = document.createElement('a');
    anchor.href = payload.downloadUrl;
    anchor.download =
      typeof payload.fileName === 'string' && payload.fileName.trim()
        ? payload.fileName
        : fallbackName;
    anchor.rel = 'noopener noreferrer';
    document.body.appendChild(anchor);
    anchor.click();
    anchor.remove();
    return;
  }

  const blob = new Blob([JSON.stringify(payload, null, 2)], { type: 'application/json' });
  const url = URL.createObjectURL(blob);
  const anchor = document.createElement('a');
  anchor.href = url;
  anchor.download = fallbackName;
  document.body.appendChild(anchor);
  anchor.click();
  anchor.remove();
  URL.revokeObjectURL(url);
}
