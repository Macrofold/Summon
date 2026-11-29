// Pure cross-OS Terminal path normalizer, shell classifier, WSL translator & run-command builder.
// Mirrors Summon/Engine/TerminalPathNormalizer.swift 1:1 plus Windows shell execution rules.

import { Card, CardLocalOverride } from './types';

export type WindowsShellKind = 'powershell' | 'windows-powershell' | 'wsl' | 'git-bash' | 'cmd';

export interface AvailableShellInfo {
  id: string; // e.g. 'powershell', 'windows-powershell', 'wsl', 'wsl:Ubuntu', 'git-bash', 'cmd'
  label: string;
  kind: WindowsShellKind;
  executable: string;
  args: string[];
  distroName?: string;
}

export interface EffectiveTerminalResolution {
  effectiveDirectory: string;
  configuredPath: string;
  isFallbackToHome: boolean;
  missingConfiguredPath: string | null;
  hasLocalDirectoryOverride: boolean;
  effectiveShell: string | null;
  isUnsupportedOnCurrentOS: boolean;
  shellFallbackNotice: string | null;
}

const WINDOWS_ONLY_SHELLS = new Set(['powershell', 'windows-powershell', 'wsl', 'git-bash', 'cmd']);
const MAC_ONLY_SHELLS = new Set(['zsh', 'bash', 'fish']);

export function looksLikeWindowsDrivePath(raw: string): boolean {
  if (raw.length < 2) return false;
  const ch = raw.charCodeAt(0);
  const isLetter = (ch >= 65 && ch <= 90) || (ch >= 97 && ch <= 122);
  if (!isLetter || raw[1] !== ':') return false;
  return raw.length === 2 || raw[2] === '\\' || raw[2] === '/';
}

function stripTrailingSlashes(pathStr: string, keepRoot: boolean): string {
  let result = pathStr;
  const minLen = keepRoot ? 1 : 0;
  while (result.length > minLen && (result.endsWith('/') || result.endsWith('\\'))) {
    // Preserve Windows drive root like "C:/" or "C:\"
    if (keepRoot && result.length === 3 && looksLikeWindowsDrivePath(result)) {
      break;
    }
    result = result.slice(0, -1);
  }
  return result;
}

/**
 * Normalizes a user-entered working directory for portable storage in `Card.terminalDirectory`.
 * Home-relative paths are stored with forward slashes (`~/...`); non-home paths stay verbatim.
 */
export function normalizeForStorage(
  rawPath: string,
  homeDirectory: string,
  caseInsensitiveHomeMatch?: boolean
): string {
  const trimmed = rawPath.trim();
  if (!trimmed) return '';

  if (trimmed === '~') return '~';
  if (trimmed.startsWith('~/') || trimmed.startsWith('~\\')) {
    const normalized = trimmed.replace(/\\/g, '/');
    return stripTrailingSlashes(normalized, false);
  }

  const trimmedHome = stripTrailingSlashes(homeDirectory.trim(), true);
  if (!trimmedHome) return trimmed;

  const isWindowsStyle =
    caseInsensitiveHomeMatch ??
    (looksLikeWindowsDrivePath(trimmed) || looksLikeWindowsDrivePath(trimmedHome));

  const unifiedPath = stripTrailingSlashes(trimmed.replace(/\\/g, '/'), true);
  const unifiedHome = stripTrailingSlashes(trimmedHome.replace(/\\/g, '/'), true);

  const matchesExact = isWindowsStyle
    ? unifiedPath.toLowerCase() === unifiedHome.toLowerCase()
    : unifiedPath === unifiedHome;
  const matchesPrefix = isWindowsStyle
    ? unifiedPath.toLowerCase().startsWith(unifiedHome.toLowerCase() + '/')
    : unifiedPath.startsWith(unifiedHome + '/');

  if (matchesExact) return '~';
  if (matchesPrefix) {
    const relative = unifiedPath.slice(unifiedHome.length + 1);
    return relative.length === 0 ? '~' : `~/${relative}`;
  }

  return trimmed;
}

/**
 * Expands leading `~` or `~/` (or `~\`) against `homeDirectory` using native OS separators.
 */
export function expandHome(
  rawPath: string,
  homeDirectory: string,
  targetPlatform: 'win32' | 'posix' = 'win32'
): string {
  const trimmed = rawPath.trim();
  if (!trimmed) return '';

  const sep = targetPlatform === 'win32' ? '\\' : '/';
  const cleanHome = stripTrailingSlashes(homeDirectory.trim(), true);
  if (trimmed === '~') return cleanHome;

  if (trimmed.startsWith('~/') || trimmed.startsWith('~\\')) {
    const suffix = trimmed.slice(2).replace(/[\\/]+/g, sep);
    return `${cleanHome}${sep}${suffix}`;
  }
  return trimmed;
}

/**
 * Translates a Windows drive path (`C:\Users\alex\repo`) to WSL mount syntax (`/mnt/c/Users/alex/repo`).
 * Leaves POSIX (`/home/...`) and tilde (`~/...`) paths untouched.
 */
export function translateToWSLPath(rawPath: string): string {
  const trimmed = rawPath.trim();
  if (!looksLikeWindowsDrivePath(trimmed)) return trimmed;
  const driveLower = trimmed[0].toLowerCase();
  if (trimmed.length === 2) return `/mnt/${driveLower}`;
  const rest = trimmed.slice(3).replace(/\\/g, '/');
  const cleaned = stripTrailingSlashes(rest, false);
  return cleaned.length === 0 ? `/mnt/${driveLower}` : `/mnt/${driveLower}/${cleaned}`;
}

export function isWindowsOnlyShell(shellHint: string | null | undefined): boolean {
  const raw = shellHint?.trim().toLowerCase() ?? '';
  if (!raw || raw === 'default') return false;
  if (raw.startsWith('wsl:')) return true;
  return WINDOWS_ONLY_SHELLS.has(raw);
}

export function isMacOnlyShell(shellHint: string | null | undefined): boolean {
  const raw = shellHint?.trim().toLowerCase() ?? '';
  if (!raw || raw === 'default') return false;
  return MAC_ONLY_SHELLS.has(raw);
}

export function classifyWindowsShellKind(shellHint: string | null | undefined): WindowsShellKind {
  const raw = shellHint?.trim().toLowerCase() ?? '';
  if (raw === 'wsl' || raw.startsWith('wsl:')) return 'wsl';
  if (raw === 'git-bash') return 'git-bash';
  if (raw === 'cmd') return 'cmd';
  if (raw === 'windows-powershell') return 'windows-powershell';
  return 'powershell';
}

function escapePosixSingleQuotes(value: string): string {
  return value.replace(/'/g, "'\\''");
}

function escapePowerShellSingleQuotes(value: string): string {
  return value.replace(/'/g, "''");
}

/**
 * Builds the exact shell-safe always-`cd` + command line sent into a live ConPTY terminal on click.
 * Guarantees we ALWAYS `cd` into `effectiveDirectory` (when non-empty) before executing `command`.
 */
export function buildRunCommand(
  shellKind: WindowsShellKind,
  effectiveDirectory: string,
  command: string
): string {
  const dir = effectiveDirectory.trim();
  const cmd = command.trim();

  if (shellKind === 'powershell' || shellKind === 'windows-powershell') {
    if (dir && cmd) {
      return `Set-Location -LiteralPath '${escapePowerShellSingleQuotes(dir)}'; if ($?) { ${cmd} }\r`;
    }
    if (dir) {
      return `Set-Location -LiteralPath '${escapePowerShellSingleQuotes(dir)}'\r`;
    }
    return cmd ? `${cmd}\r` : '';
  }

  if (shellKind === 'wsl') {
    const wslDir = dir ? translateToWSLPath(dir) : '';
    if (wslDir && cmd) {
      return `cd '${escapePosixSingleQuotes(wslDir)}' && ${cmd}\r`;
    }
    if (wslDir) {
      return `cd '${escapePosixSingleQuotes(wslDir)}'\r`;
    }
    return cmd ? `${cmd}\r` : '';
  }

  if (shellKind === 'git-bash') {
    const posixDir = dir ? dir.replace(/\\/g, '/') : '';
    if (posixDir && cmd) {
      return `cd '${escapePosixSingleQuotes(posixDir)}' && ${cmd}\r`;
    }
    if (posixDir) {
      return `cd '${escapePosixSingleQuotes(posixDir)}'\r`;
    }
    return cmd ? `${cmd}\r` : '';
  }

  // CMD (`cd /d` handles cross-drive switches like C:\ -> D:\)
  const safeCmdDir = dir.replace(/"/g, '""');
  if (safeCmdDir && cmd) {
    return `cd /d "${safeCmdDir}" && ${cmd}\r`;
  }
  if (safeCmdDir) {
    return `cd /d "${safeCmdDir}"\r`;
  }
  return cmd ? `${cmd}\r` : '';
}

/**
 * Resolves a Terminal card's effective directory and shell on Windows without mutating the card.
 */
export function resolveEffectiveTerminalConfig(
  card: Pick<Card, 'terminalDirectory' | 'terminalShell'>,
  localOverride: CardLocalOverride | undefined,
  options: {
    homeDirectory: string;
    defaultTerminalShell?: string | null;
    directoryExists: (path: string) => boolean;
    availableShellIds?: ReadonlySet<string>;
    targetPlatform?: 'win32' | 'posix';
  }
): EffectiveTerminalResolution {
  const targetPlatform = options.targetPlatform ?? 'win32';
  const trimmedOverride = localOverride?.terminalDirectoryOverride?.trim() ?? '';
  const hasLocalDir = trimmedOverride.length > 0;
  const rawCandidate = hasLocalDir ? trimmedOverride : card.terminalDirectory.trim();

  const overrideShell = localOverride?.terminalShellOverride?.trim() ?? '';
  const portableShell = card.terminalShell?.trim() ?? '';
  const globalDefaultShell = options.defaultTerminalShell?.trim() ?? '';

  let effectiveShell: string | null = null;
  if (overrideShell.length > 0 && overrideShell.toLowerCase() !== 'default') {
    effectiveShell = overrideShell;
  } else if (portableShell.length > 0 && portableShell.toLowerCase() !== 'default') {
    effectiveShell = portableShell;
  } else if (globalDefaultShell.length > 0 && globalDefaultShell.toLowerCase() !== 'default') {
    effectiveShell = globalDefaultShell;
  }

  let isUnsupported = false;
  let shellFallbackNotice: string | null = null;
  if (effectiveShell) {
    if (targetPlatform === 'win32' && isMacOnlyShell(effectiveShell)) {
      isUnsupported = true;
      shellFallbackNotice = `“${effectiveShell}” is a macOS/Unix shell — using Windows default shell while preserving this setting.`;
    } else if (
      options.availableShellIds &&
      !options.availableShellIds.has(effectiveShell)
    ) {
      isUnsupported = true;
      shellFallbackNotice = `“${effectiveShell}” is not installed on this PC — using Windows default shell.`;
    }
  }

  // WSL cards targeting POSIX paths inside the WSL filesystem (e.g. `/home/alex/app`) cannot be stat'd via Win32 fs.existsSync
  const effectiveKind = classifyWindowsShellKind(effectiveShell);
  if (rawCandidate.length === 0) {
    return {
      effectiveDirectory: options.homeDirectory,
      configuredPath: '',
      isFallbackToHome: false,
      missingConfiguredPath: null,
      hasLocalDirectoryOverride: hasLocalDir,
      effectiveShell,
      isUnsupportedOnCurrentOS: isUnsupported,
      shellFallbackNotice,
    };
  }

  if (effectiveKind === 'wsl' && rawCandidate.startsWith('/') && !rawCandidate.startsWith('//')) {
    return {
      effectiveDirectory: rawCandidate,
      configuredPath: rawCandidate,
      isFallbackToHome: false,
      missingConfiguredPath: null,
      hasLocalDirectoryOverride: hasLocalDir,
      effectiveShell,
      isUnsupportedOnCurrentOS: isUnsupported,
      shellFallbackNotice,
    };
  }

  const expanded = expandHome(rawCandidate, options.homeDirectory, targetPlatform);
  const looksIncompatiblePosixOnWin =
    targetPlatform === 'win32' &&
    rawCandidate.startsWith('/') &&
    !rawCandidate.startsWith('//') &&
    effectiveKind !== 'wsl';

  if (!looksIncompatiblePosixOnWin && options.directoryExists(expanded)) {
    return {
      effectiveDirectory: expanded,
      configuredPath: rawCandidate,
      isFallbackToHome: false,
      missingConfiguredPath: null,
      hasLocalDirectoryOverride: hasLocalDir,
      effectiveShell,
      isUnsupportedOnCurrentOS: isUnsupported,
      shellFallbackNotice,
    };
  }

  return {
    effectiveDirectory: options.homeDirectory,
    configuredPath: rawCandidate,
    isFallbackToHome: true,
    missingConfiguredPath: rawCandidate,
    hasLocalDirectoryOverride: hasLocalDir,
    effectiveShell,
    isUnsupportedOnCurrentOS: isUnsupported,
    shellFallbackNotice,
  };
}

/**
 * Parses `wsl.exe -l -q` raw stdout buffer (Windows emits UTF-16LE with NUL bytes & optional BOM).
 */
export function parseWslListOutput(rawBuffer: Uint8Array): string[] {
  if (rawBuffer.length === 0) return [];
  // Heuristic: UTF-16LE contains NUL bytes at odd indices for ASCII distro names or UTF-16LE BOM 0xFF 0xFE
  const hasBom = rawBuffer.length >= 2 && rawBuffer[0] === 0xff && rawBuffer[1] === 0xfe;
  let nulCount = 0;
  const sampleLen = Math.min(rawBuffer.length, 64);
  for (let i = 0; i < sampleLen; i++) {
    if (rawBuffer[i] === 0) nulCount += 1;
  }
  const isUtf16Le = hasBom || nulCount >= Math.max(2, Math.floor(sampleLen / 4));

  const decoded = new TextDecoder(isUtf16Le ? 'utf-16le' : 'utf-8').decode(rawBuffer);
  const distros: string[] = [];
  const seen = new Set<string>();
  for (const rawLine of decoded.split(/\r?\n/)) {
    const cleaned = rawLine.replace(/^\uFEFF/, '').replace(/\0/g, '').trim();
    if (!cleaned || seen.has(cleaned)) continue;
    seen.add(cleaned);
    distros.push(cleaned);
  }
  return distros;
}
