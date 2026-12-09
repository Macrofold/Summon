// Interactive ConPTY Terminal manager (`node-pty`), dynamic Windows shell discovery (`wsl.exe -l -q`),
// always-cd idle-only runner, hybrid Win32 + EXP-W1-WSL-PROC OSC 633 process detection & process-tree teardown.

import { execFile, execFileSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { stripANSI } from '../shared/referenceResolver';
import {
  TerminalProcessStateEvent,
  TerminalRunRequest,
  TerminalStartConfig,
  TerminalStartResponse,
} from '../shared/ipcContract';
import {
  AvailableShellInfo,
  WindowsShellKind,
  buildRunCommand,
  classifyWindowsShellKind,
  parseWslListOutput,
} from '../shared/terminalPathNormalizer';
import {
  DescendantProcessInfo,
  WindowsNativeBridge,
  buildProcessChildrenIndex,
  collectDescendantsFromIndex,
} from './win32Native';

const MAX_REPLAY_BUFFER_CHARS = 128 * 1024; // 128 KB scrollback replay on card <-> editor handoff
const PROCESS_POLL_INTERVAL_MS = 400;
const SHELL_CACHE_TTL_MS = 30_000;
const DIR_EXISTS_CACHE_TTL_MS = 5_000;

export interface PtyDisposable {
  dispose(): void;
}

export interface PtyProcessLike {
  readonly pid: number;
  write(data: string): void;
  resize(cols: number, rows: number): void;
  kill(signal?: string): void;
  onData(listener: (data: string) => void): PtyDisposable;
  onExit(listener: (event: { exitCode: number; signal?: number }) => void): PtyDisposable;
}

export interface PtySpawnOptions {
  name?: string;
  cols: number;
  rows: number;
  cwd: string;
  env: Record<string, string>;
  useConpty?: boolean;
}

export type PtySpawner = (file: string, args: string[], options: PtySpawnOptions) => PtyProcessLike;

/**
 * Isolated experiment `EXP-W1-WSL-PROC`: streaming parser for VS Code / terminal-standard OSC 633
 * shell-integration markers emitted by WSL2 `preexec` (`\x1b]633;C;<cmd>\x07`) and `precmd` (`\x1b]633;D\x07`).
 * Strips control markers cleanly from the display stream so user prompts are never visually corrupted.
 */
export class Osc633ProcessParser {
  private running = false;
  private processName: string | null = null;
  private pendingTail = '';

  public getState(): { running: boolean; processName: string | null } {
    return { running: this.running, processName: this.processName };
  }

  public reset(): void {
    this.running = false;
    this.processName = null;
    this.pendingTail = '';
  }

  public feed(chunk: string): {
    cleanedChunk: string;
    changed: boolean;
    running: boolean;
    processName: string | null;
  } {
    const input = this.pendingTail + chunk;
    this.pendingTail = '';
    const prevRunning = this.running;
    const prevName = this.processName;

    let out = '';
    let cursor = 0;

    while (cursor < input.length) {
      const start = input.indexOf('\x1b]633;', cursor);
      if (start < 0) {
        // Hold back trailing partial ESC prefix (`\x1b`, `\x1b]`, `\x1b]633`) across chunk boundaries
        const escIdx = input.lastIndexOf('\x1b');
        if (escIdx >= cursor && input.length - escIdx < 8) {
          out += input.slice(cursor, escIdx);
          this.pendingTail = input.slice(escIdx);
        } else {
          out += input.slice(cursor);
        }
        break;
      }

      out += input.slice(cursor, start);
      const belIdx = input.indexOf('\x07', start + 6);
      const stIdx = input.indexOf('\x1b\\', start + 6);

      let endIdx = -1;
      let terminatorLen = 0;
      if (belIdx >= 0 && (stIdx < 0 || belIdx < stIdx)) {
        endIdx = belIdx;
        terminatorLen = 1;
      } else if (stIdx >= 0) {
        endIdx = stIdx;
        terminatorLen = 2;
      }

      if (endIdx < 0) {
        // Incomplete OSC sequence split across PTY chunks; buffer up to 512 chars safely
        if (input.length - start <= 512) {
          this.pendingTail = input.slice(start);
        } else {
          out += input.slice(start);
        }
        break;
      }

      const payload = input.slice(start + 6, endIdx);
      this.handleMarker(payload);
      cursor = endIdx + terminatorLen;
    }

    return {
      cleanedChunk: out,
      changed: prevRunning !== this.running || prevName !== this.processName,
      running: this.running,
      processName: this.processName,
    };
  }

  private handleMarker(payload: string): void {
    if (payload.startsWith('C')) {
      const cmdRaw = payload.length > 2 && payload[1] === ';' ? payload.slice(2).trim() : '';
      const token = extractCommandDisplayName(cmdRaw);
      this.running = true;
      this.processName = token || 'running';
    } else if (payload.startsWith('D') || payload.startsWith('A')) {
      this.running = false;
      this.processName = null;
    }
  }
}

function extractCommandDisplayName(rawCmd: string): string {
  const trimmed = rawCmd.trim();
  if (!trimmed) return '';
  // Skip leading env assignments (`FOO=bar npm run dev` -> `npm`)
  const parts = trimmed.split(/\s+/);
  for (const part of parts) {
    if (!part.includes('=') && part !== 'cd' && part !== '&&') {
      return path.basename(part).replace(/\.exe$/i, '');
    }
  }
  return path.basename(parts[0]).replace(/\.exe$/i, '');
}

/**
 * Lightweight, opt-in shell integration snippet injected once on WSL bash/zsh launch (`EXP-W1-WSL-PROC`).
 * Appends onto existing `PROMPT_COMMAND` / zsh hooks without clobbering Starship, Oh My Zsh, or Powerlevel10k.
 */
const WSL_OSC_633_INIT_SNIPPET =
  `if [ -n "$ZSH_VERSION" ]; then ` +
  `__summon_preexec(){ printf '\\033]633;C;%s\\007' "$1"; }; ` +
  `__summon_precmd(){ printf '\\033]633;D\\007'; }; ` +
  `autoload -Uz add-zsh-hook 2>/dev/null && add-zsh-hook preexec __summon_preexec && add-zsh-hook precmd __summon_precmd; ` +
  `elif [ -n "$BASH_VERSION" ]; then ` +
  `__summon_in_cmd=0; ` +
  `trap 'if [ "$__summon_in_cmd" = "0" ] && [ "$BASH_COMMAND" != "__summon_precmd" ]; then __summon_in_cmd=1; printf "\\033]633;C;%s\\007" "$BASH_COMMAND"; fi' DEBUG; ` +
  `__summon_precmd(){ __summon_in_cmd=0; printf '\\033]633;D\\007'; }; ` +
  `PROMPT_COMMAND="__summon_precmd\${PROMPT_COMMAND:+;\$PROMPT_COMMAND}"; ` +
  `fi; clear\r`;

export interface TerminalManagerCallbacks {
  onData: (cardId: string, chunk: string) => void;
  onProcessState: (event: TerminalProcessStateEvent) => void;
  onExited: (cardId: string) => void;
}

export interface TerminalManagerOptions {
  win32: WindowsNativeBridge;
  callbacks: TerminalManagerCallbacks;
  spawner?: PtySpawner | null;
  shellDiscovery?: () => AvailableShellInfo[];
  /** Feature toggle for isolated experiment `EXP-W1-WSL-PROC`. */
  enableWslOsc633Experiment?: boolean;
  killProcessTree?: (pid: number) => void;
}

interface ActiveTerminalSession {
  cardId: string;
  pty: PtyProcessLike;
  shellInfo: AvailableShellInfo;
  replayBuffer: string;
  running: boolean;
  processName: string | null;
  oscParser: Osc633ProcessParser;
  hasReceivedInput: boolean;
  wslInitTimer: ReturnType<typeof setTimeout> | null;
  dataSub: PtyDisposable;
  exitSub: PtyDisposable;
}

function loadDefaultNodePtySpawner(): PtySpawner | null {
  try {
    // eslint-disable-next-line @typescript-eslint/no-require-imports
    const pty = require('node-pty') as {
      spawn: (file: string, args: string[], opts: Record<string, unknown>) => PtyProcessLike;
    };
    return (file, args, options) => pty.spawn(file, args, options as unknown as Record<string, unknown>);
  } catch {
    return null;
  }
}

function defaultKillProcessTree(pid: number): void {
  if (pid <= 0) return;
  if (process.platform === 'win32') {
    execFile('taskkill.exe', ['/PID', String(pid), '/T', '/F'], { timeout: 2000 }, () => {
      // Best-effort process-tree termination
    });
  } else {
    try {
      process.kill(-pid, 'SIGKILL');
    } catch {
      try {
        process.kill(pid, 'SIGKILL');
      } catch {
        // Already exited
      }
    }
  }
}

function buildWindowsShellList(wslExe: string | null, wslDistros: readonly string[]): AvailableShellInfo[] {
  const shells: AvailableShellInfo[] = [];

  // 1. PowerShell 7 (`pwsh.exe`)
  const programFiles = process.env.ProgramFiles || 'C:\\Program Files';
  const pwshCandidates = [
    path.join(programFiles, 'PowerShell', '7', 'pwsh.exe'),
    path.join(programFiles, 'PowerShell', '7-preview', 'pwsh.exe'),
  ];
  const foundPwsh = pwshCandidates.find((p) => fs.existsSync(p)) ?? findOnPathWin32('pwsh.exe');
  const systemRoot = process.env.SystemRoot || 'C:\\Windows';
  const winPsExe = path.join(systemRoot, 'System32', 'WindowsPowerShell', 'v1.0', 'powershell.exe');

  if (foundPwsh) {
    shells.push({
      id: 'powershell',
      label: 'PowerShell 7',
      kind: 'powershell',
      executable: foundPwsh,
      args: ['-NoLogo'],
    });
  }

  // 2. Windows PowerShell 5.1 (avoid pushing duplicate entries when PowerShell 7 is absent)
  if (fs.existsSync(winPsExe)) {
    shells.push({
      id: foundPwsh ? 'windows-powershell' : 'powershell',
      label: foundPwsh ? 'Windows PowerShell 5.1' : 'Windows PowerShell',
      kind: 'windows-powershell',
      executable: winPsExe,
      args: ['-NoLogo'],
    });
  }

  // 3. WSL + Dynamic installed distros
  if (wslExe && wslDistros.length > 0) {
    shells.push({
      id: 'wsl',
      label: 'WSL (Default Distro)',
      kind: 'wsl',
      executable: wslExe,
      args: [],
    });
    for (const distro of wslDistros) {
      shells.push({
        id: `wsl:${distro}`,
        label: `WSL — ${distro}`,
        kind: 'wsl',
        executable: wslExe,
        args: ['-d', distro],
        distroName: distro,
      });
    }
  }

  // 4. Git Bash
  const localAppData = process.env.LOCALAPPDATA || '';
  const gitBashCandidates = [
    path.join(programFiles, 'Git', 'bin', 'bash.exe'),
    localAppData ? path.join(localAppData, 'Programs', 'Git', 'bin', 'bash.exe') : '',
  ].filter(Boolean);
  const foundGitBash = gitBashCandidates.find((p) => fs.existsSync(p));
  if (foundGitBash) {
    shells.push({
      id: 'git-bash',
      label: 'Git Bash',
      kind: 'git-bash',
      executable: foundGitBash,
      args: ['--login', '-i'],
    });
  }

  // 5. Command Prompt (CMD)
  const comSpec = process.env.ComSpec || path.join(systemRoot, 'System32', 'cmd.exe');
  if (fs.existsSync(comSpec)) {
    shells.push({
      id: 'cmd',
      label: 'Command Prompt (CMD)',
      kind: 'cmd',
      executable: comSpec,
      args: [],
    });
  }

  return shells;
}

function buildNonWindowsFallbackShells(): AvailableShellInfo[] {
  const posixShell = process.env.SHELL || '/bin/zsh';
  return [
    {
      id: 'powershell',
      label: `Host Shell (${path.basename(posixShell)})`,
      kind: 'powershell',
      executable: fs.existsSync(posixShell) ? posixShell : '/bin/sh',
      args: ['-l'],
    },
  ];
}

export function discoverAvailableShells(): AvailableShellInfo[] {
  if (process.platform !== 'win32') {
    return buildNonWindowsFallbackShells();
  }
  const systemRoot = process.env.SystemRoot || 'C:\\Windows';
  const wslExe = path.join(systemRoot, 'System32', 'wsl.exe');
  let distros: string[] = [];
  if (fs.existsSync(wslExe)) {
    try {
      const rawBuf = execFileSync(wslExe, ['-l', '-q'], { timeout: 1500, stdio: ['ignore', 'pipe', 'ignore'] });
      distros = parseWslListOutput(rawBuf);
    } catch {
      distros = [];
    }
  }
  return buildWindowsShellList(fs.existsSync(wslExe) ? wslExe : null, distros);
}

/**
 * Non-blocking shell discovery using async `execFile('wsl.exe', ['-l', '-q'])` with a 1500 ms timeout
 * so opening the Terminal Card Editor or Settings never freezes Electron's Main event loop.
 */
export async function discoverAvailableShellsAsync(): Promise<AvailableShellInfo[]> {
  if (process.platform !== 'win32') {
    return buildNonWindowsFallbackShells();
  }
  const systemRoot = process.env.SystemRoot || 'C:\\Windows';
  const wslExe = path.join(systemRoot, 'System32', 'wsl.exe');
  const hasWsl = fs.existsSync(wslExe);
  let distros: string[] = [];

  if (hasWsl) {
    distros = await new Promise<string[]>((resolve) => {
      execFile(
        wslExe,
        ['-l', '-q'],
        { timeout: 1500, encoding: 'buffer', maxBuffer: 256 * 1024 },
        (err, stdout) => {
          if (err || !stdout) {
            resolve([]);
            return;
          }
          resolve(parseWslListOutput(Buffer.isBuffer(stdout) ? stdout : Buffer.from(stdout)));
        }
      );
    });
  }

  return buildWindowsShellList(hasWsl ? wslExe : null, distros);
}

function findOnPathWin32(exeName: string): string | null {
  const pathEnv = process.env.PATH || '';
  for (const dir of pathEnv.split(';')) {
    if (!dir) continue;
    const candidate = path.join(dir.trim(), exeName);
    try {
      if (fs.existsSync(candidate)) return candidate;
    } catch {
      // Ignore unreadable path entries
    }
  }
  return null;
}

export class TerminalManager {
  private readonly win32: WindowsNativeBridge;
  private readonly callbacks: TerminalManagerCallbacks;
  private readonly spawner: PtySpawner | null;
  private readonly discoverShells: () => AvailableShellInfo[];
  private readonly enableWslOsc633: boolean;
  private readonly killProcessTree: (pid: number) => void;

  private readonly sessions = new Map<string, ActiveTerminalSession>();
  private cachedShells: AvailableShellInfo[] | null = null;
  private cachedShellsAt = 0;
  private inFlightShellDiscovery: Promise<AvailableShellInfo[]> | null = null;
  private readonly dirExistsCache = new Map<string, { exists: boolean; checkedAt: number }>();
  private readonly hasCustomShellDiscovery: boolean;
  private pollTimer: ReturnType<typeof setInterval> | null = null;

  constructor(options: TerminalManagerOptions) {
    this.win32 = options.win32;
    this.callbacks = options.callbacks;
    this.spawner = options.spawner === undefined ? loadDefaultNodePtySpawner() : options.spawner;
    this.hasCustomShellDiscovery = Boolean(options.shellDiscovery);
    this.discoverShells = options.shellDiscovery ?? discoverAvailableShells;
    this.enableWslOsc633 = options.enableWslOsc633Experiment ?? true;
    this.killProcessTree = options.killProcessTree ?? defaultKillProcessTree;
  }

  public listAvailableShells(forceRefresh = false): AvailableShellInfo[] {
    const now = Date.now();
    if (!this.cachedShells || forceRefresh || now - this.cachedShellsAt > SHELL_CACHE_TTL_MS) {
      this.cachedShells = this.discoverShells();
      this.cachedShellsAt = now;
    }
    return this.cachedShells;
  }

  /** Non-blocking shell discovery cached for 30 s so IPC callers never freeze the Main thread on `wsl.exe`. */
  public async listAvailableShellsAsync(forceRefresh = false): Promise<AvailableShellInfo[]> {
    const now = Date.now();
    if (this.cachedShells && !forceRefresh && now - this.cachedShellsAt <= SHELL_CACHE_TTL_MS) {
      return this.cachedShells;
    }
    if (this.hasCustomShellDiscovery) {
      return this.listAvailableShells(forceRefresh);
    }
    if (!this.inFlightShellDiscovery) {
      this.inFlightShellDiscovery = discoverAvailableShellsAsync()
        .then((shells) => {
          this.cachedShells = shells;
          this.cachedShellsAt = Date.now();
          return shells;
        })
        .finally(() => {
          this.inFlightShellDiscovery = null;
        });
    }
    return this.inFlightShellDiscovery;
  }

  public getAvailableShellIdSet(): Set<string> {
    return new Set(this.listAvailableShells().map((s) => s.id));
  }

  public async getAvailableShellIdSetAsync(): Promise<Set<string>> {
    const shells = await this.listAvailableShellsAsync(false);
    return new Set(shells.map((s) => s.id));
  }

  /** 5-second TTL stat cache mirroring macOS `CardEditorView` so typing paths never pounds the filesystem. */
  public directoryExistsCached(dirPath: string): boolean {
    const now = Date.now();
    const cached = this.dirExistsCache.get(dirPath);
    if (cached && now - cached.checkedAt <= DIR_EXISTS_CACHE_TTL_MS) {
      return cached.exists;
    }
    let exists = false;
    try {
      exists = fs.existsSync(dirPath) && fs.statSync(dirPath).isDirectory();
    } catch {
      exists = false;
    }
    if (this.dirExistsCache.size >= 128) {
      this.dirExistsCache.clear();
    }
    this.dirExistsCache.set(dirPath, { exists, checkedAt: now });
    return exists;
  }

  public resolveShellInfo(shellHint: string | null): AvailableShellInfo | null {
    const shells = this.listAvailableShells();
    if (shells.length === 0) return null;
    if (shellHint) {
      const exact = shells.find((s) => s.id.toLowerCase() === shellHint.trim().toLowerCase());
      if (exact) return exact;
    }
    return shells[0];
  }

  /** Returns current session state and replay scrollback without spawning a new PTY if stopped. */
  public getSessionState(cardId: string): {
    started: boolean;
    replayBuffer: string;
    state: TerminalProcessStateEvent | null;
  } {
    const existing = this.sessions.get(cardId);
    if (!existing) {
      return { started: false, replayBuffer: '', state: null };
    }
    return {
      started: true,
      replayBuffer: existing.replayBuffer,
      state: this.buildStateEvent(existing),
    };
  }

  public ensureStarted(cfg: TerminalStartConfig): TerminalStartResponse {
    const existing = this.sessions.get(cfg.cardId);
    if (existing) {
      const cols = Math.max(10, Math.round(cfg.cols));
      const rows = Math.max(3, Math.round(cfg.rows));
      try {
        existing.pty.resize(cols, rows);
      } catch {
        // Ignore resize error if process is exiting
      }
      return {
        ok: true,
        replayBuffer: existing.replayBuffer,
        state: this.buildStateEvent(existing),
      };
    }

    if (!this.spawner) {
      const unavailableState: TerminalProcessStateEvent = {
        cardId: cfg.cardId,
        started: false,
        running: false,
        processName: null,
        shellLabel: null,
        available: false,
        errorMessage: 'Interactive PTY engine (node-pty) is not available in this build environment.',
      };
      this.callbacks.onProcessState(unavailableState);
      return { ok: false, replayBuffer: '', state: unavailableState };
    }

    const shellInfo = this.resolveShellInfo(cfg.effectiveShell);
    if (!shellInfo) {
      const unavailableState: TerminalProcessStateEvent = {
        cardId: cfg.cardId,
        started: false,
        running: false,
        processName: null,
        shellLabel: null,
        available: false,
        errorMessage: 'No supported shell executable was found on this PC.',
      };
      this.callbacks.onProcessState(unavailableState);
      return { ok: false, replayBuffer: '', state: unavailableState };
    }

    const cols = Math.max(10, Math.round(cfg.cols || 80));
    const rows = Math.max(3, Math.round(cfg.rows || 24));
    const safeCwd =
      cfg.effectiveDirectory && this.directoryExistsCached(cfg.effectiveDirectory)
        ? cfg.effectiveDirectory
        : os.homedir();

    const env: Record<string, string> = {};
    for (const [k, v] of Object.entries(process.env)) {
      if (typeof v === 'string') env[k] = v;
    }
    env.TERM = 'xterm-256color';
    env.COLORTERM = 'truecolor';

    let ptyProc: PtyProcessLike;
    try {
      ptyProc = this.spawner(shellInfo.executable, [...shellInfo.args], {
        name: 'xterm-256color',
        cols,
        rows,
        cwd: safeCwd,
        env,
        useConpty: process.platform === 'win32',
      });
    } catch (err) {
      const errState: TerminalProcessStateEvent = {
        cardId: cfg.cardId,
        started: false,
        running: false,
        processName: null,
        shellLabel: shellInfo.label,
        available: false,
        errorMessage: err instanceof Error ? err.message : String(err),
      };
      this.callbacks.onProcessState(errState);
      return { ok: false, replayBuffer: '', state: errState };
    }

    const session: ActiveTerminalSession = {
      cardId: cfg.cardId,
      pty: ptyProc,
      shellInfo,
      replayBuffer: '',
      running: false,
      processName: null,
      oscParser: new Osc633ProcessParser(),
      hasReceivedInput: false,
      wslInitTimer: null,
      dataSub: { dispose: () => undefined },
      exitSub: { dispose: () => undefined },
    };

    session.dataSub = ptyProc.onData((rawChunk) => {
      let emitChunk = rawChunk;
      if (session.shellInfo.kind === 'wsl' && this.enableWslOsc633) {
        const parsed = session.oscParser.feed(rawChunk);
        emitChunk = parsed.cleanedChunk;
        if (parsed.changed) {
          session.running = parsed.running;
          session.processName = parsed.processName;
          this.callbacks.onProcessState(this.buildStateEvent(session));
        }
      }
      if (emitChunk.length > 0) {
        session.replayBuffer += emitChunk;
        if (session.replayBuffer.length > MAX_REPLAY_BUFFER_CHARS) {
          session.replayBuffer = session.replayBuffer.slice(-MAX_REPLAY_BUFFER_CHARS);
        }
        this.callbacks.onData(cfg.cardId, emitChunk);
      }
    });

    session.exitSub = ptyProc.onExit(() => {
      this.cleanupSessionRecord(cfg.cardId, false);
      this.callbacks.onExited(cfg.cardId);
      this.callbacks.onProcessState({
        cardId: cfg.cardId,
        started: false,
        running: false,
        processName: null,
        shellLabel: session.shellInfo.label,
        available: true,
      });
    });

    this.sessions.set(cfg.cardId, session);
    this.ensurePolling();

    // Isolated experiment `EXP-W1-WSL-PROC`: inject lightweight OSC 633 shell hook once on idle WSL launch.
    // Skip if user typing or `runIfIdle` already wrote into stdin so we never corrupt a running command.
    if (session.shellInfo.kind === 'wsl' && this.enableWslOsc633) {
      session.wslInitTimer = setTimeout(() => {
        session.wslInitTimer = null;
        if (this.sessions.get(cfg.cardId) === session && !session.hasReceivedInput) {
          try {
            session.pty.write(WSL_OSC_633_INIT_SNIPPET);
          } catch {
            // Ignore if exited immediately
          }
        }
      }, 250);
    }

    const state = this.buildStateEvent(session);
    this.callbacks.onProcessState(state);
    return { ok: true, replayBuffer: '', state };
  }

  /**
   * Always-`cd` + idle-only execution (`runIfIdle`):
   * Checks live process status synchronously first; if a foreground command is running, returns `{ ok: true, busy: true }` without injecting text.
   */
  public runIfIdle(req: TerminalRunRequest): { ok: boolean; busy?: boolean; error?: string } {
    let session = this.sessions.get(req.cardId);
    if (!session) {
      const started = this.ensureStarted({
        cardId: req.cardId,
        effectiveDirectory: req.effectiveDirectory,
        effectiveShell: req.effectiveShell,
        cols: req.cols ?? 80,
        rows: req.rows ?? 24,
      });
      if (!started.ok) {
        return { ok: false, error: started.state.errorMessage ?? 'Could not start terminal session.' };
      }
      session = this.sessions.get(req.cardId);
      if (!session) return { ok: false, error: 'Terminal session did not stay alive.' };
    }

    this.refreshSessionRunningState(session);
    if (session.running) {
      return { ok: true, busy: true };
    }

    const kind: WindowsShellKind =
      session.shellInfo.kind || classifyWindowsShellKind(req.effectiveShell);
    const line = buildRunCommand(kind, req.effectiveDirectory, req.command);
    if (!line) {
      return { ok: true, busy: false };
    }

    try {
      session.hasReceivedInput = true;
      if (session.wslInitTimer) {
        clearTimeout(session.wslInitTimer);
        session.wslInitTimer = null;
      }
      session.pty.write(line);
      return { ok: true, busy: false };
    } catch (err) {
      return { ok: false, error: err instanceof Error ? err.message : String(err) };
    }
  }

  public write(cardId: string, data: string): void {
    const session = this.sessions.get(cardId);
    if (!session) return;
    session.hasReceivedInput = true;
    if (session.wslInitTimer) {
      clearTimeout(session.wslInitTimer);
      session.wslInitTimer = null;
    }
    try {
      session.pty.write(data);
    } catch {
      // Ignore write to exiting PTY
    }
  }

  public resize(cardId: string, cols: number, rows: number): void {
    const session = this.sessions.get(cardId);
    if (!session) return;
    const safeCols = Math.max(10, Math.round(cols));
    const safeRows = Math.max(3, Math.round(rows));
    try {
      session.pty.resize(safeCols, safeRows);
    } catch {
      // Ignore resize on exiting PTY
    }
  }

  public interrupt(cardId: string): void {
    this.write(cardId, '\x03');
  }

  public clear(cardId: string): void {
    const session = this.sessions.get(cardId);
    if (!session) return;
    session.replayBuffer = '';
    // Never inject literal `cls\r` or `clear\r` into an active interactive program (vim, python, claude);
    // send ANSI viewport clear to renderer + Ctrl+L only when idle!
    this.callbacks.onData(cardId, '\x1b[3J\x1b[2J\x1b[H');
    if (!session.running) {
      this.write(cardId, '\x0c');
    }
  }

  public restart(cfg: TerminalStartConfig): TerminalStartResponse {
    this.terminate(cfg.cardId);
    return this.ensureStarted(cfg);
  }

  public terminate(cardId: string): void {
    this.cleanupSessionRecord(cardId, true);
  }

  public terminateAll(): void {
    for (const cardId of [...this.sessions.keys()]) {
      this.cleanupSessionRecord(cardId, true);
    }
    this.stopPollingIfIdle();
  }

  public getState(cardId: string): TerminalProcessStateEvent {
    const session = this.sessions.get(cardId);
    if (!session) {
      return {
        cardId,
        started: false,
        running: false,
        processName: null,
        shellLabel: null,
        available: this.spawner !== null,
      };
    }
    return this.buildStateEvent(session);
  }

  /** Extracts up to `maxLines` ANSI-stripped scrollback lines for `@Terminal` composition (`EXP09`, `OQ-COMP-04`). */
  public extractRecentCleanLines(cardId: string, maxLines = 500): string[] | null {
    const session = this.sessions.get(cardId);
    if (!session) return null;
    const clamped = Math.max(1, Math.min(500, maxLines));
    const cleaned = stripANSI(session.replayBuffer)
      .split('\n')
      .map((line) => line.replace(/[ \t]+$/, ''));
    while (cleaned.length > 0 && cleaned[cleaned.length - 1].trim().length === 0) {
      cleaned.pop();
    }
    return cleaned.slice(-clamped);
  }

  /** Captures clean scrollback lines for every live Terminal session so `@Terminal` resolution works deterministically. */
  public snapshotTerminalLines(maxLines = 500): Record<string, string[]> {
    const out: Record<string, string[]> = {};
    for (const cardId of this.sessions.keys()) {
      const lines = this.extractRecentCleanLines(cardId, maxLines);
      if (lines) out[cardId] = lines;
    }
    return out;
  }

  /** Exposed for unit tests to exercise native Win32 descendant polling deterministically. */
  public pollAllSessionsNow(): void {
    const nativeSessions: ActiveTerminalSession[] = [];
    for (const session of this.sessions.values()) {
      if (session.shellInfo.kind !== 'wsl') {
        nativeSessions.push(session);
      }
    }
    if (nativeSessions.length === 0) return;

    // Share one kernel process snapshot and parent->children index across all active native terminals per tick
    const sharedSnapshot = this.win32.snapshotAllProcesses ? this.win32.snapshotAllProcesses() : null;
    const sharedChildrenIndex = sharedSnapshot ? buildProcessChildrenIndex(sharedSnapshot) : null;
    for (const session of nativeSessions) {
      this.refreshSessionRunningState(session, sharedChildrenIndex);
    }
  }

  private refreshSessionRunningState(
    session: ActiveTerminalSession,
    sharedChildrenIndex?: ReadonlyMap<number, readonly DescendantProcessInfo[]> | null
  ): void {
    if (session.shellInfo.kind === 'wsl') {
      // WSL running state is updated reactively via OSC 633 markers in onData
      return;
    }
    const descendants = sharedChildrenIndex
      ? collectDescendantsFromIndex(session.pty.pid, sharedChildrenIndex)
      : this.win32.listDescendantProcesses(session.pty.pid);
    const nextRunning = descendants.length > 0;
    const nextName = nextRunning
      ? descendants[0].exeName.replace(/\.exe$/i, '')
      : null;

    if (nextRunning !== session.running || nextName !== session.processName) {
      session.running = nextRunning;
      session.processName = nextName;
      this.callbacks.onProcessState(this.buildStateEvent(session));
    }
  }

  private buildStateEvent(session: ActiveTerminalSession): TerminalProcessStateEvent {
    return {
      cardId: session.cardId,
      started: true,
      running: session.running,
      processName: session.processName,
      shellLabel: session.shellInfo.label,
      available: true,
    };
  }

  private cleanupSessionRecord(cardId: string, killTree: boolean): void {
    const session = this.sessions.get(cardId);
    if (!session) return;
    this.sessions.delete(cardId);
    if (session.wslInitTimer) {
      clearTimeout(session.wslInitTimer);
      session.wslInitTimer = null;
    }
    try {
      session.dataSub.dispose();
      session.exitSub.dispose();
    } catch {
      // Ignore
    }
    if (killTree) {
      const pid = session.pty.pid;
      this.killProcessTree(pid);
      try {
        session.pty.kill();
      } catch {
        // Ignore
      }
      this.callbacks.onProcessState({
        cardId,
        started: false,
        running: false,
        processName: null,
        shellLabel: session.shellInfo.label,
        available: true,
      });
    }
    this.stopPollingIfIdle();
  }

  private ensurePolling(): void {
    if (this.pollTimer || this.sessions.size === 0) return;
    this.pollTimer = setInterval(() => {
      this.pollAllSessionsNow();
    }, PROCESS_POLL_INTERVAL_MS);
  }

  private stopPollingIfIdle(): void {
    if (this.sessions.size === 0 && this.pollTimer) {
      clearInterval(this.pollTimer);
      this.pollTimer = null;
    }
  }
}
