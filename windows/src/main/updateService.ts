// Privacy-preserving on-demand update checker for Windows Direct (`WIN03`).
// Makes ZERO background network calls unless an explicit HTTPS release feed URL (`SUMMON_UPDATE_FEED_URL`) is configured.
// When an update is detected, exposes a validated HTTPS download URL so the user can open the installer on their schedule.

export interface WindowsUpdateStatus {
  enabled: boolean;
  state: 'disabled' | 'idle' | 'checking' | 'upToDate' | 'updateAvailable' | 'error';
  currentVersion: string;
  availableVersion: string | null;
  releaseUrl: string | null;
  message: string | null;
  deferredInstallArmed: boolean;
}

export function compareSemver(a: string, b: string): number {
  const pa = a.replace(/^v/i, '').split('.').map((n) => Number.parseInt(n, 10) || 0);
  const pb = b.replace(/^v/i, '').split('.').map((n) => Number.parseInt(n, 10) || 0);
  const len = Math.max(pa.length, pb.length, 3);
  for (let i = 0; i < len; i++) {
    const diff = (pa[i] ?? 0) - (pb[i] ?? 0);
    if (diff !== 0) return diff;
  }
  return 0;
}

export class WindowsUpdateService {
  private readonly feedUrl: string | null;
  private readonly currentVersion: string;
  private readonly fetchImpl: typeof fetch;
  private status: WindowsUpdateStatus;

  constructor(opts?: {
    feedUrl?: string | null;
    currentVersion?: string;
    fetchImpl?: typeof fetch;
  }) {
    const configured = opts?.feedUrl !== undefined ? opts.feedUrl : process.env.SUMMON_UPDATE_FEED_URL ?? null;
    this.feedUrl = configured && /^https:\/\//i.test(configured.trim()) ? configured.trim() : null;
    this.currentVersion = opts?.currentVersion ?? '1.5.0';
    this.fetchImpl = opts?.fetchImpl ?? fetch;
    this.status = {
      enabled: Boolean(this.feedUrl),
      state: this.feedUrl ? 'idle' : 'disabled',
      currentVersion: this.currentVersion,
      availableVersion: null,
      releaseUrl: null,
      message: this.feedUrl
        ? 'Check for signed Windows releases on demand without interrupting open terminals or browsers.'
        : 'Local-first build: update checks are off unless an HTTPS release feed is configured.',
      deferredInstallArmed: false,
    };
  }

  public getStatus(): WindowsUpdateStatus {
    return { ...this.status };
  }

  /** User-initiated or opted-in check against a signed HTTPS release JSON manifest (`{ version, downloadUrl }`). */
  public async checkForUpdates(): Promise<WindowsUpdateStatus> {
    if (!this.feedUrl) {
      return this.getStatus();
    }
    this.status.state = 'checking';
    this.status.message = 'Checking for updates…';
    try {
      const res = await this.fetchImpl(this.feedUrl, {
        method: 'GET',
        headers: { Accept: 'application/json' },
      });
      if (!res.ok) {
        throw new Error(`Update server responded with HTTP ${res.status}`);
      }
      const data = (await res.json()) as { version?: string; downloadUrl?: string; notes?: string };
      const remoteVersion = typeof data.version === 'string' ? data.version.trim() : '';
      if (!remoteVersion) {
        throw new Error('Update manifest is missing version metadata.');
      }
      if (compareSemver(remoteVersion, this.currentVersion) > 0) {
        const rawUrl = typeof data.downloadUrl === 'string' ? data.downloadUrl.trim() : '';
        const safeReleaseUrl = /^https:\/\//i.test(rawUrl) ? rawUrl : null;
        this.status = {
          ...this.status,
          state: 'updateAvailable',
          availableVersion: remoteVersion,
          releaseUrl: safeReleaseUrl,
          message: `Summon ${remoteVersion} is available.`,
          deferredInstallArmed: false,
        };
      } else {
        this.status = {
          ...this.status,
          state: 'upToDate',
          availableVersion: null,
          releaseUrl: null,
          message: `You are up to date (v${this.currentVersion}).`,
          deferredInstallArmed: false,
        };
      }
      return this.getStatus();
    } catch (err) {
      this.status = {
        ...this.status,
        state: 'error',
        message: err instanceof Error ? err.message : String(err),
      };
      return this.getStatus();
    }
  }
}
