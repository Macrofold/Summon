// Central Windows AI Provider Registry (`EXP07`, `OQ-AI-01`):
// Discovers native Windows CLIs + WSL distro CLIs, encrypts BYOK keys via Electron `safeStorage` (DPAPI),
// probes localhost Ollama, and builds one unified grouped picker list.

import { execFile } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { promisify } from 'node:util';
import { safeStorage } from 'electron';
import { CardType, CustomCLIAgentProfile, canonicalizeAIProviderId } from '../../shared/types';
import { parseWslListOutput } from '../../shared/terminalPathNormalizer';
import { resolveNpmCmdShimToNode } from './agentHarnessAdapters';

const execFileAsync = promisify(execFile);

export type AIProviderCategory = 'cli_agent' | 'local' | 'byok';
export type CLIAgentAvailability = 'ready' | 'sign_in_needed' | 'not_installed';

export interface DetectedCLIAgent {
  id: string;
  name: string;
  executableName: string;
  resolvedExecutablePath: string | null;
  wslDistro: string | null;
  availability: CLIAgentAvailability;
  statusDetail: string;
  installCommand: string;
  loginCommand: string;
  modelAliases: string[];
  isCustom: boolean;
}

export interface AIProviderOption {
  id: string;
  providerId: string;
  modelId: string;
  displayName: string;
  category: AIProviderCategory;
  supportsTerminalChat: boolean;
  isReady: boolean;
  unavailableReason: string | null;
}

export interface AIAgentRegistrySnapshot {
  detectedCLIAgents: DetectedCLIAgent[];
  ollamaModels: string[];
  ollamaProbeStatus?: 'not_checked' | 'connected' | 'connected_no_models' | 'unreachable';
  ollamaStatusMessage?: string | null;
  ollamaBaseURL: string;
  customOpenAIBaseURL: string;
  configuredBYOKProviders: string[];
  groupedOptionsForTask: Array<{ category: AIProviderCategory; title: string; options: AIProviderOption[] }>;
  groupedOptionsForChat: Array<{ category: AIProviderCategory; title: string; options: AIProviderOption[] }>;
}

export const BYOK_PROVIDERS: ReadonlyArray<{
  id: string;
  displayName: string;
  defaultModels: string[];
}> = [
  { id: 'byok:anthropic', displayName: 'Anthropic (Claude)', defaultModels: ['claude-sonnet-4-5', 'claude-opus-4-1', 'claude-3-5-haiku-latest'] },
  { id: 'byok:openai', displayName: 'OpenAI', defaultModels: ['gpt-5', 'gpt-5-mini', 'o3'] },
  { id: 'byok:gemini', displayName: 'Google Gemini', defaultModels: ['gemini-2.5-pro', 'gemini-2.5-flash'] },
  { id: 'byok:grok', displayName: 'xAI Grok', defaultModels: ['grok-4', 'grok-3', 'grok-3-mini'] },
  { id: 'byok:openrouter', displayName: 'OpenRouter / OpenAI-Compatible', defaultModels: ['anthropic/claude-sonnet-4.5', 'openai/gpt-5'] },
];

export class WindowsAIAgentRegistry {
  private readonly secretsPath: string;
  private readonly endpointsPath: string;
  private detectedCLIAgents: DetectedCLIAgent[] = [];
  private ollamaModels: string[] = [];
  private ollamaProbeStatus: 'not_checked' | 'connected' | 'connected_no_models' | 'unreachable' = 'not_checked';
  private ollamaStatusMessage: string | null = null;
  private ollamaBaseURL = 'http://127.0.0.1:11434';
  private customOpenAIBaseURL = 'https://openrouter.ai/api/v1';
  private customCLIAgents: CustomCLIAgentProfile[] = [];
  private encryptedKeys: Record<string, string> = {};
  private refreshedOnce = false;
  private refreshInFlight: Promise<AIAgentRegistrySnapshot> | null = null;

  constructor(baseDirectory: string) {
    this.secretsPath = path.join(baseDirectory, 'ai-byok-keys.dpapi.json');
    this.endpointsPath = path.join(baseDirectory, 'ai-endpoints.json');
    this.loadEncryptedKeysFromDisk();
    this.loadEndpointsFromDisk();
  }

  public syncCustomCLIAgents(profiles: readonly CustomCLIAgentProfile[]): void {
    this.customCLIAgents = [...profiles];
  }

  public saveApiKey(providerId: string, plainKey: string): boolean {
    const trimmed = plainKey.trim();
    if (!trimmed) {
      delete this.encryptedKeys[providerId];
      this.persistEncryptedKeys();
      return true;
    }
    try {
      if (safeStorage?.isEncryptionAvailable?.()) {
        this.encryptedKeys[providerId] = `dpapi:${safeStorage.encryptString(trimmed).toString('base64')}`;
      } else {
        this.encryptedKeys[providerId] = `b64:${Buffer.from(trimmed, 'utf8').toString('base64')}`;
      }
      this.persistEncryptedKeys();
      return true;
    } catch {
      return false;
    }
  }

  public removeApiKey(providerId: string): void {
    delete this.encryptedKeys[providerId];
    this.persistEncryptedKeys();
  }

  public readApiKey(providerId: string): string | null {
    const raw = this.encryptedKeys[providerId];
    if (!raw) return null;
    try {
      if (raw.startsWith('dpapi:') && safeStorage?.isEncryptionAvailable?.()) {
        return safeStorage.decryptString(Buffer.from(raw.slice(6), 'base64'));
      }
      if (raw.startsWith('b64:')) {
        return Buffer.from(raw.slice(4), 'base64').toString('utf8');
      }
      return null;
    } catch {
      return null;
    }
  }

  public setOllamaBaseURL(raw: string): { ok: boolean; error?: string } {
    const trimmed = raw.trim().replace(/\/+$/, '');
    if (!trimmed) return { ok: false, error: 'Enter an Ollama server URL (e.g. http://127.0.0.1:11434).' };
    try {
      const parsed = new URL(trimmed);
      if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') {
        return { ok: false, error: 'Ollama URL must start with http:// or https://.' };
      }
    } catch {
      return { ok: false, error: 'Invalid Ollama URL.' };
    }
    this.ollamaBaseURL = trimmed;
    this.persistEndpoints();
    return { ok: true };
  }

  public setCustomOpenAIBaseURL(raw: string): { ok: boolean; error?: string } {
    const trimmed = raw.trim().replace(/\/+$/, '');
    if (!trimmed) return { ok: false, error: 'Enter a base URL (e.g. https://openrouter.ai/api/v1).' };
    try {
      const parsed = new URL(trimmed);
      const host = parsed.hostname.toLowerCase();
      const isLoopback = host === 'localhost' || host === '127.0.0.1' || host === '::1' || host === '[::1]';
      if (parsed.protocol !== 'https:' && !(parsed.protocol === 'http:' && isLoopback)) {
        return { ok: false, error: 'Remote OpenAI-compatible endpoints must use https://.' };
      }
    } catch {
      return { ok: false, error: 'Invalid OpenRouter / Custom Base URL.' };
    }
    this.customOpenAIBaseURL = trimmed;
    this.persistEndpoints();
    return { ok: true };
  }

  /** Lightweight read-only connection verification against the provider's `/models` endpoint (zero token spend). */
  public async testBYOKConnection(providerId: string): Promise<{ ok: boolean; message: string }> {
    const canonical = canonicalizeAIProviderId(providerId);
    const provMeta = BYOK_PROVIDERS.find((p) => p.id === canonical);
    const label = provMeta?.displayName ?? canonical;
    const apiKey = this.readApiKey(canonical);
    if (!apiKey) {
      return { ok: false, message: `Save an API key for ${label} first.` };
    }

    let url: string;
    const headers: Record<string, string> = {};
    if (canonical === 'byok:anthropic') {
      url = 'https://api.anthropic.com/v1/models?limit=1';
      headers['x-api-key'] = apiKey;
      headers['anthropic-version'] = '2023-06-01';
    } else if (canonical === 'byok:openai') {
      url = 'https://api.openai.com/v1/models';
      headers.Authorization = `Bearer ${apiKey}`;
    } else if (canonical === 'byok:gemini') {
      url = 'https://generativelanguage.googleapis.com/v1beta/models?pageSize=1';
      headers['x-goog-api-key'] = apiKey;
    } else if (canonical === 'byok:grok') {
      url = 'https://api.x.ai/v1/models';
      headers.Authorization = `Bearer ${apiKey}`;
    } else if (canonical === 'byok:openrouter') {
      url = `${this.customOpenAIBaseURL.replace(/\/+$/, '')}/models`;
      headers.Authorization = `Bearer ${apiKey}`;
    } else {
      return { ok: false, message: `Unsupported BYOK provider: ${canonical}` };
    }

    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 6_000);
    timer.unref?.();
    try {
      const res = await fetch(url, { method: 'GET', headers, signal: controller.signal });
      if (res.ok) {
        return { ok: true, message: `${label} key verified (HTTP ${res.status}).` };
      }
      if (res.status === 401 || res.status === 403) {
        return { ok: false, message: `${label} rejected the API key (HTTP ${res.status}). Double-check your key.` };
      }
      const snippet = (await res.text().catch(() => '')).trim().slice(0, 140);
      return {
        ok: false,
        message: snippet ? `${label} returned HTTP ${res.status}: ${snippet}` : `${label} returned HTTP ${res.status}.`,
      };
    } catch (err) {
      return { ok: false, message: err instanceof Error ? err.message : `Could not reach ${label}.` };
    } finally {
      clearTimeout(timer);
    }
  }

  public getOllamaBaseURL(): string {
    return this.ollamaBaseURL;
  }

  public getCustomOpenAIBaseURL(): string {
    return this.customOpenAIBaseURL;
  }

  public findDetectedAgent(providerId: string): DetectedCLIAgent | null {
    const canonical = canonicalizeAIProviderId(providerId);
    return this.detectedCLIAgents.find((a) => a.id === canonical) ?? null;
  }

  public findCustomProfile(providerId: string): CustomCLIAgentProfile | null {
    if (!providerId.startsWith('agent:custom:')) return null;
    const id = providerId.slice('agent:custom:'.length);
    return this.customCLIAgents.find((c) => c.id === id) ?? null;
  }

  public hasRefreshedOnce(): boolean {
    return this.refreshedOnce;
  }

  public async refreshAll(customProfiles?: readonly CustomCLIAgentProfile[]): Promise<AIAgentRegistrySnapshot> {
    if (customProfiles) this.customCLIAgents = [...customProfiles];
    if (this.refreshInFlight) return this.refreshInFlight;
    const run = (async () => {
      const [cliAgents, ollamaResult] = await Promise.all([
        this.discoverCLIAgents(),
        this.probeOllamaModels(),
      ]);
      this.detectedCLIAgents = cliAgents;
      this.ollamaModels = ollamaResult.models;
      this.ollamaProbeStatus = ollamaResult.status;
      this.ollamaStatusMessage = ollamaResult.message;
      this.refreshedOnce = true;
      return this.getSnapshot();
    })();
    this.refreshInFlight = run;
    try {
      return await run;
    } finally {
      if (this.refreshInFlight === run) {
        this.refreshInFlight = null;
      }
    }
  }

  public getSnapshot(): AIAgentRegistrySnapshot {
    const configured = Object.keys(this.encryptedKeys);
    return {
      detectedCLIAgents: [...this.detectedCLIAgents],
      ollamaModels: [...this.ollamaModels],
      ollamaProbeStatus: this.ollamaProbeStatus,
      ollamaStatusMessage: this.ollamaStatusMessage,
      ollamaBaseURL: this.ollamaBaseURL,
      customOpenAIBaseURL: this.customOpenAIBaseURL,
      configuredBYOKProviders: configured,
      groupedOptionsForTask: this.buildGroupedOptions('ai_task'),
      groupedOptionsForChat: this.buildGroupedOptions('ai_chat'),
    };
  }

  private buildGroupedOptions(
    _cardType: CardType,
  ): Array<{ category: AIProviderCategory; title: string; options: AIProviderOption[] }> {
    const groups: Array<{ category: AIProviderCategory; title: string; options: AIProviderOption[] }> = [];

    const cliOpts: AIProviderOption[] = [];
    for (const agent of this.detectedCLIAgents) {
      const ready = agent.availability === 'ready';
      const reason =
        agent.availability === 'ready'
          ? null
          : agent.availability === 'sign_in_needed'
            ? 'Sign in needed in Settings → AI & Agents'
            : `Not installed (${agent.executableName})`;
      for (const alias of agent.modelAliases) {
        cliOpts.push({
          id: `${agent.id}|${alias}`,
          providerId: agent.id,
          modelId: alias,
          displayName: alias === 'default' ? `${agent.name} (Default)` : `${agent.name} · ${alias}`,
          category: 'cli_agent',
          supportsTerminalChat: true,
          isReady: ready,
          unavailableReason: reason,
        });
      }
    }
    if (cliOpts.length > 0) {
      groups.push({ category: 'cli_agent', title: 'Coding & Desktop Agents (Subscriptions)', options: cliOpts });
    }
    // Unified AI Quick Chat & AI Task picker (Gap #1 closure): expose Ollama + BYOK alongside CLI Agents!

    if (this.ollamaModels.length > 0) {
      groups.push({
        category: 'local',
        title: 'Local Models (Ollama)',
        options: this.ollamaModels.map((model) => ({
          id: `ollama:local|${model}`,
          providerId: 'ollama:local',
          modelId: model,
          displayName: `Ollama · ${model}`,
          category: 'local',
          supportsTerminalChat: false,
          isReady: true,
          unavailableReason: null,
        })),
      });
    }

    const byokOpts: AIProviderOption[] = [];
    for (const prov of BYOK_PROVIDERS) {
      const hasKey = Boolean(this.encryptedKeys[prov.id]);
      for (const model of prov.defaultModels) {
        byokOpts.push({
          id: `${prov.id}|${model}`,
          providerId: prov.id,
          modelId: model,
          displayName: `${model} (${prov.displayName})`,
          category: 'byok',
          supportsTerminalChat: false,
          isReady: hasKey,
          unavailableReason: hasKey ? null : `Add ${prov.displayName} API key in Settings → AI & Agents`,
        });
      }
    }
    groups.push({ category: 'byok', title: 'API Key Models (BYOK)', options: byokOpts });
    return groups;
  }

  private async probeOllamaModels(): Promise<{
    models: string[];
    status: 'connected' | 'connected_no_models' | 'unreachable';
    message: string | null;
  }> {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 1500);
    timer.unref?.();
    try {
      const res = await fetch(`${this.ollamaBaseURL}/api/tags`, { signal: controller.signal });
      if (!res.ok) {
        return { models: [], status: 'unreachable', message: `Ollama server returned HTTP ${res.status}.` };
      }
      const body = (await res.json()) as { models?: Array<{ name?: string }> };
      const models = (body.models ?? [])
        .map((m) => m.name)
        .filter((n): n is string => typeof n === 'string' && n.length > 0)
        .sort();
      if (models.length === 0) {
        return {
          models: [],
          status: 'connected_no_models',
          message: `Ollama is running at ${this.ollamaBaseURL}, but no models are pulled yet (run \`ollama pull llama3.2\`).`,
        };
      }
      return { models, status: 'connected', message: null };
    } catch {
      return { models: [], status: 'unreachable', message: `Ollama is not running at ${this.ollamaBaseURL}.` };
    } finally {
      clearTimeout(timer);
    }
  }

  private async discoverCLIAgents(): Promise<DetectedCLIAgent[]> {
    const builtIns = [
      {
        id: 'agent:claude-code',
        name: 'Claude Code',
        exe: 'claude',
        install: 'npm install -g @anthropic-ai/claude-code',
        login: 'claude login',
        aliases: ['default', 'sonnet', 'opus', 'haiku'],
      },
      {
        id: 'agent:codex',
        name: 'OpenAI Codex',
        exe: 'codex',
        install: 'npm install -g @openai/codex',
        login: 'codex login',
        aliases: ['default', 'gpt-5-codex', 'o3'],
      },
      {
        id: 'agent:gemini',
        name: 'Gemini CLI',
        exe: 'gemini',
        install: 'npm install -g @google/gemini-cli',
        login: 'gemini',
        aliases: ['default', 'gemini-2.5-pro', 'gemini-2.5-flash'],
      },
      {
        id: 'agent:grok',
        name: 'Grok CLI',
        exe: 'grok',
        install: 'npm install -g @vibe-kit/grok-cli',
        login: 'grok',
        aliases: ['default', 'grok-4', 'grok-3', 'grok-3-mini'],
      },
    ];

    const out: DetectedCLIAgent[] = [];
    const wslDistros = process.platform === 'win32' ? await this.listWslDistros() : [];

    for (const spec of builtIns) {
      const nativePath = await this.findExecutableOnHost(spec.exe);
      if (nativePath) {
        const authCheck = await this.probeCLIAuthStatus(spec.id, nativePath, null);
        out.push({
          id: spec.id,
          name: spec.name,
          executableName: spec.exe,
          resolvedExecutablePath: nativePath,
          wslDistro: null,
          availability: authCheck.availability,
          statusDetail:
            authCheck.availability === 'sign_in_needed'
              ? `Sign in needed — run: ${spec.login}`
              : `Ready (${nativePath})`,
          installCommand: spec.install,
          loginCommand: spec.login,
          modelAliases: spec.aliases,
          isCustom: false,
        });
        continue;
      }

      // Check installed WSL distros on Windows
      let foundDistro: string | null = null;
      let wslPath: string | null = null;
      for (const distro of wslDistros) {
        const probed = await this.findExecutableInWsl(distro, spec.exe);
        if (probed) {
          foundDistro = distro;
          wslPath = probed;
          break;
        }
      }
      if (foundDistro && wslPath) {
        const authCheck = await this.probeCLIAuthStatus(spec.id, wslPath, foundDistro);
        out.push({
          id: spec.id,
          name: `${spec.name} (WSL: ${foundDistro})`,
          executableName: spec.exe,
          resolvedExecutablePath: wslPath,
          wslDistro: foundDistro,
          availability: authCheck.availability,
          statusDetail:
            authCheck.availability === 'sign_in_needed'
              ? `Sign in needed in WSL ${foundDistro} — run: ${spec.login}`
              : `Ready in WSL ${foundDistro} (${wslPath})`,
          installCommand: spec.install,
          loginCommand: spec.login,
          modelAliases: spec.aliases,
          isCustom: false,
        });
      } else {
        out.push({
          id: spec.id,
          name: spec.name,
          executableName: spec.exe,
          resolvedExecutablePath: null,
          wslDistro: null,
          availability: 'not_installed',
          statusDetail: `Install with: ${spec.install}`,
          installCommand: spec.install,
          loginCommand: spec.login,
          modelAliases: spec.aliases,
          isCustom: false,
        });
      }
    }

    for (const custom of this.customCLIAgents) {
      const found = await this.findExecutableOnHost(custom.executable);
      out.push({
        id: `agent:custom:${custom.id}`,
        name: custom.name,
        executableName: custom.executable,
        resolvedExecutablePath: found,
        wslDistro: null,
        availability: found ? 'ready' : 'not_installed',
        statusDetail: found ?? `Executable not found: ${custom.executable}`,
        installCommand: custom.executable,
        loginCommand: custom.executable,
        modelAliases: ['default'],
        isCustom: true,
      });
    }

    return out;
  }

  private async probeCLIAuthStatus(
    agentId: string,
    executablePath: string,
    wslDistro: string | null
  ): Promise<{ availability: 'ready' | 'sign_in_needed' }> {
    const runProbe = async (args: string[]): Promise<{ exitCode: number; output: string } | null> => {
      try {
        let execCmd = wslDistro ? 'wsl.exe' : executablePath;
        let execArgs = wslDistro ? ['-d', wslDistro, '--', executablePath, ...args] : args;
        let useShell = false;
        if (!wslDistro && process.platform === 'win32' && /\.(cmd|bat)$/i.test(executablePath)) {
          const directNode = resolveNpmCmdShimToNode(executablePath);
          if (directNode) {
            execCmd = directNode.executable;
            execArgs = [...directNode.prefixArgs, ...args];
          } else {
            // Node >= 20 rejects direct spawn of .cmd/.bat without shell; args here are fixed built-in literals.
            useShell = true;
          }
        }
        const { stdout, stderr } = await execFileAsync(execCmd, execArgs, {
          timeout: 2500,
          windowsHide: true,
          shell: useShell,
        });
        return { exitCode: 0, output: `${stdout ?? ''}\n${stderr ?? ''}` };
      } catch (err: unknown) {
        const e = err as { code?: string | number; killed?: boolean; stdout?: string; stderr?: string };
        // Fail open on timeout / missing probe command / Node spawn error so a working CLI is never blocked
        if (e?.killed || e?.code === 'ETIMEDOUT' || e?.code === 'ENOENT' || e?.code === 'EINVAL') {
          return null;
        }
        const exitCode = typeof e?.code === 'number' ? e.code : 1;
        return { exitCode, output: `${e?.stdout ?? ''}\n${e?.stderr ?? ''}` };
      }
    };

    if (agentId === 'agent:claude-code') {
      if (process.env.ANTHROPIC_API_KEY?.trim()) return { availability: 'ready' };
      const res = await runProbe(['auth', 'status']);
      if (!res) return { availability: 'ready' };
      return { availability: parseCLIAuthStatusOutput(agentId, res.exitCode, res.output) };
    }

    if (agentId === 'agent:codex') {
      if (process.env.OPENAI_API_KEY?.trim()) return { availability: 'ready' };
      const res = await runProbe(['login', 'status']);
      if (!res) return { availability: 'ready' };
      return { availability: parseCLIAuthStatusOutput(agentId, res.exitCode, res.output) };
    }

    if (agentId === 'agent:gemini') {
      if (wslDistro) return { availability: 'ready' };
      if (process.env.GEMINI_API_KEY?.trim() || process.env.GOOGLE_API_KEY?.trim()) {
        return { availability: 'ready' };
      }
      const home = os.homedir();
      const hasCreds =
        fs.existsSync(path.join(home, '.gemini', 'oauth_creds.json')) ||
        fs.existsSync(path.join(home, '.gemini', 'google_accounts.json'));
      return { availability: hasCreds ? 'ready' : 'sign_in_needed' };
    }

    if (agentId === 'agent:grok') {
      if (wslDistro) return { availability: 'ready' };
      if (process.env.XAI_API_KEY?.trim()) return { availability: 'ready' };
      const grokCfg = path.join(os.homedir(), '.grok', 'user-settings.json');
      try {
        if (fs.existsSync(grokCfg)) {
          const parsed = JSON.parse(fs.readFileSync(grokCfg, 'utf8')) as Record<string, unknown>;
          if (typeof parsed.apiKey === 'string' && parsed.apiKey.trim().length > 0) {
            return { availability: 'ready' };
          }
        }
      } catch {
        // Fall through
      }
      return { availability: 'sign_in_needed' };
    }

    return { availability: 'ready' };
  }

  private async findExecutableOnHost(exe: string): Promise<string | null> {
    try {
      const cmd = process.platform === 'win32' ? 'where.exe' : 'which';
      const { stdout } = await execFileAsync(cmd, [exe], { timeout: 1500 });
      const lines = stdout
        .split(/\r?\n/)
        .map((s) => s.trim())
        .filter((s) => s.length > 0);
      if (lines.length === 0) return null;
      if (process.platform === 'win32') {
        // Prefer real Win32 binaries/batch wrappers over extensionless npm POSIX shims returned first by `where.exe`.
        const exeMatch = lines.find((l) => /\.exe$/i.test(l));
        if (exeMatch) return exeMatch;
        const cmdMatch = lines.find((l) => /\.(cmd|bat)$/i.test(l));
        if (cmdMatch) return cmdMatch;
      }
      return lines[0];
    } catch {
      return null;
    }
  }

  private async listWslDistros(): Promise<string[]> {
    try {
      const { stdout } = await execFileAsync('wsl.exe', ['-l', '-q'], { encoding: 'buffer', timeout: 4500 });
      return parseWslListOutput(stdout);
    } catch {
      return [];
    }
  }

  private async findExecutableInWsl(distro: string, exe: string): Promise<string | null> {
    try {
      const { stdout } = await execFileAsync(
        'wsl.exe',
        ['-d', distro, '--', 'bash', '-lc', 'command -v -- "$1"', '_', exe],
        { timeout: 4500 },
      );
      const first = stdout.trim();
      return first || null;
    } catch {
      return null;
    }
  }

  private loadEncryptedKeysFromDisk(): void {
    try {
      if (!fs.existsSync(this.secretsPath)) return;
      const raw = JSON.parse(fs.readFileSync(this.secretsPath, 'utf8')) as unknown;
      if (raw && typeof raw === 'object' && !Array.isArray(raw)) {
        this.encryptedKeys = { ...(raw as Record<string, string>) };
      }
    } catch {
      this.encryptedKeys = {};
    }
  }

  private loadEndpointsFromDisk(): void {
    try {
      if (!fs.existsSync(this.endpointsPath)) return;
      const raw = JSON.parse(fs.readFileSync(this.endpointsPath, 'utf8')) as Record<string, unknown>;
      if (typeof raw.ollamaBaseURL === 'string' && raw.ollamaBaseURL.trim()) {
        this.ollamaBaseURL = raw.ollamaBaseURL.trim().replace(/\/+$/, '');
      }
      if (typeof raw.customOpenAIBaseURL === 'string' && raw.customOpenAIBaseURL.trim()) {
        this.customOpenAIBaseURL = raw.customOpenAIBaseURL.trim().replace(/\/+$/, '');
      }
    } catch {
      // Keep default endpoints
    }
  }

  private persistEndpoints(): void {
    try {
      fs.mkdirSync(path.dirname(this.endpointsPath), { recursive: true, mode: 0o700 });
      fs.writeFileSync(
        this.endpointsPath,
        JSON.stringify(
          {
            ollamaBaseURL: this.ollamaBaseURL,
            customOpenAIBaseURL: this.customOpenAIBaseURL,
          },
          null,
          2
        ),
        { encoding: 'utf8', mode: 0o600 }
      );
    } catch {
      // Non-fatal
    }
  }

  private persistEncryptedKeys(): void {
    try {
      fs.mkdirSync(path.dirname(this.secretsPath), { recursive: true });
      fs.writeFileSync(this.secretsPath, JSON.stringify(this.encryptedKeys, null, 2), { mode: 0o600 });
    } catch {
      // Best-effort
    }
  }
}

/**
 * Pure parser classifying CLI `auth status` / `login status` stdout+stderr into `'ready'` vs `'sign_in_needed'`.
 * Fails open (`'ready'`) when an unrecognized CLI version prints an unknown flag error so working agents aren't blocked.
 */
export function parseCLIAuthStatusOutput(
  agentId: string,
  exitCode: number,
  combinedOutput: string
): 'ready' | 'sign_in_needed' {
  const lower = combinedOutput.toLowerCase();
  if (
    lower.includes('unknown command') ||
    lower.includes('unknown subcommand') ||
    lower.includes('unrecognized subcommand') ||
    lower.includes('unknown option') ||
    lower.includes('unrecognized option')
  ) {
    return 'ready';
  }
  if (agentId === 'agent:claude-code') {
    if (/"loggedin"\s*:\s*false/.test(lower)) return 'sign_in_needed';
    if (/"loggedin"\s*:\s*true/.test(lower)) return 'ready';
    if (
      lower.includes('not logged in') ||
      lower.includes('not authenticated') ||
      lower.includes('login required') ||
      lower.includes('please log in') ||
      lower.includes('session expired')
    ) {
      return 'sign_in_needed';
    }
    return exitCode === 0 ? 'ready' : 'sign_in_needed';
  }
  if (agentId === 'agent:codex') {
    if (
      lower.includes('not logged in') ||
      lower.includes('not authenticated') ||
      lower.includes('unauthenticated') ||
      lower.includes('login required')
    ) {
      return 'sign_in_needed';
    }
    if (lower.includes('logged in') || lower.includes('authenticated')) {
      return 'ready';
    }
    return exitCode === 0 ? 'ready' : 'sign_in_needed';
  }
  return 'ready';
}
