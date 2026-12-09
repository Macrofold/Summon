// Off-UI Git Diff Review & Workspace Discovery Service for Windows Floating AI Composer
// Mirrors macOS `AIGitDiffReviewService.swift` & `AIWorkspaceCommandDiscovery.swift` with `windowsHide: true`,
// strict output caps, safe relative-path validation, and bounded directory walks.

import { execFile } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { promisify } from 'node:util';
import {
  BUILT_IN_AI_SLASH_COMMANDS,
  parseNumstat,
  parsePorcelainStatus,
  splitUnifiedDiffByFile,
} from '../../shared/aiHelpers';
import {
  AIGitChangedFile,
  AIGitDiffSnapshot,
  AIWorkspaceDiscoveryResult,
  AIWorkspaceSlashCommand,
} from '../../shared/ipcContract';

const execFileAsync = promisify(execFile);

const GIT_TIMEOUT_MS = 6_000;
const MAX_DIFF_BYTES = 250 * 1024;
const MAX_UNTRACKED_BYTES = 48 * 1024;
const MAX_UNTRACKED_LINES = 300;
const MAX_FILES = 200;
const MAX_WORKSPACE_INDEX_FILES = 3_000;

async function pathExistsAsync(target: string): Promise<boolean> {
  try {
    await fs.promises.access(target);
    return true;
  } catch {
    return false;
  }
}

async function runGitWithStatus(
  cwd: string,
  args: string[],
  maxBuffer = 1024 * 1024
): Promise<{ status: number; stdout: string } | null> {
  try {
    const { stdout } = await execFileAsync('git', args, {
      cwd,
      timeout: GIT_TIMEOUT_MS,
      maxBuffer,
      windowsHide: true,
    });
    return { status: 0, stdout };
  } catch (err) {
    const e = err as NodeJS.ErrnoException & { code?: number | string; killed?: boolean; stdout?: string };
    // Distinguish a clean git non-zero exit code from spawn failures, signals, or timeouts.
    if (!e.killed && typeof e.code === 'number') {
      return { status: e.code, stdout: typeof e.stdout === 'string' ? e.stdout : '' };
    }
    return null;
  }
}

async function runGit(cwd: string, args: string[], maxBuffer = 1024 * 1024): Promise<string | null> {
  const res = await runGitWithStatus(cwd, args, maxBuffer);
  return res && res.status === 0 ? res.stdout : null;
}

export function isSafeRelativeRepoPath(relativePath: string): boolean {
  if (!relativePath || relativePath.includes('\0')) return false;
  if (path.isAbsolute(relativePath) || /^[A-Za-z]:/.test(relativePath)) return false;
  const normalized = path.posix.normalize(relativePath.replace(/\\/g, '/'));
  return !normalized.startsWith('../') && normalized !== '..' && !normalized.startsWith('/');
}

/** Inspects a working directory's Git branch, porcelain status, numstat, and per-file unified diff off the UI thread. */
export async function inspectGitDiff(rawDirectory: string): Promise<AIGitDiffSnapshot | null> {
  const expanded = expandTildePath(rawDirectory);
  if (!expanded || !(await pathExistsAsync(expanded))) return null;

  const repoRootOut = await runGit(expanded, ['rev-parse', '--show-toplevel']);
  const repoRoot = repoRootOut?.trim();
  if (!repoRoot) return null;

  const [branchOut, porcelainOut, numstatHeadOut, diffHeadOut] = await Promise.all([
    runGit(repoRoot, ['rev-parse', '--abbrev-ref', 'HEAD']),
    runGit(repoRoot, ['status', '--porcelain=v1', '-uall']),
    runGit(repoRoot, ['diff', '--numstat', 'HEAD']),
    runGit(repoRoot, ['diff', 'HEAD'], MAX_DIFF_BYTES * 2),
  ]);

  const branchName = branchOut?.trim() || null;
  const statusEntries = parsePorcelainStatus(porcelainOut ?? '').slice(0, MAX_FILES);
  const numstatStr = numstatHeadOut ?? (await runGit(repoRoot, ['diff', '--numstat'])) ?? '';
  const statsByPath = parseNumstat(numstatStr);

  let rawDiff = diffHeadOut ?? (await runGit(repoRoot, ['diff'], MAX_DIFF_BYTES * 2)) ?? '';
  let isTruncated = false;
  if (Buffer.byteLength(rawDiff, 'utf8') > MAX_DIFF_BYTES) {
    rawDiff = rawDiff.slice(0, MAX_DIFF_BYTES);
    isTruncated = true;
  }
  const diffByPath = splitUnifiedDiffByFile(rawDiff);

  const files: AIGitChangedFile[] = [];
  for (const entry of statusEntries) {
    const stat = statsByPath[entry.path];
    let additions = stat?.additions ?? 0;
    const deletions = stat?.deletions ?? 0;

    if (entry.isUntracked && !diffByPath[entry.path]) {
      const fullPath = path.resolve(repoRoot, entry.path);
      if (fullPath.startsWith(path.resolve(repoRoot) + path.sep)) {
        try {
          const st = await fs.promises.stat(fullPath);
          if (st.isFile() && st.size <= MAX_UNTRACKED_BYTES) {
            const buf = await fs.promises.readFile(fullPath);
            if (!buf.includes(0)) {
              const textLines = buf.toString('utf8').replace(/\r\n/g, '\n').split('\n');
              const shown = textLines.slice(0, MAX_UNTRACKED_LINES);
              additions = textLines.length;
              diffByPath[entry.path] = [
                `diff --git a/${entry.path} b/${entry.path}`,
                '--- /dev/null',
                `+++ b/${entry.path}`,
                `@@ -0,0 +1,${shown.length} @@`,
                ...shown.map((l) => `+${l}`),
                ...(textLines.length > MAX_UNTRACKED_LINES ? ['... (truncated)'] : []),
              ].join('\n');
            }
          }
        } catch {
          // Ignore unreadable or missing untracked files
        }
      }
    }

    files.push({
      path: entry.path,
      statusCode: entry.statusCode,
      additions,
      deletions,
      isUntracked: entry.isUntracked,
    });
  }

  return {
    directory: repoRoot,
    branchName,
    files,
    diffByPath,
    rawDiff,
    isTruncated,
  };
}

/** Safely reverts a single modified tracked file or removes an untracked file inside a Git repository. */
export async function discardGitFileChanges(
  rawDirectory: string,
  relativePath: string,
  isUntracked: boolean
): Promise<{ ok: boolean; error?: string }> {
  if (!isSafeRelativeRepoPath(relativePath)) {
    return { ok: false, error: 'Invalid file path.' };
  }
  const expanded = expandTildePath(rawDirectory);
  if (!expanded || !(await pathExistsAsync(expanded))) {
    return { ok: false, error: 'Working directory does not exist.' };
  }
  const repoRootOut = await runGit(expanded, ['rev-parse', '--show-toplevel']);
  const repoRoot = repoRootOut?.trim();
  if (!repoRoot) {
    return { ok: false, error: 'Directory is not a Git repository.' };
  }

  const resolvedRoot = await fs.promises.realpath(repoRoot).catch(() => path.resolve(repoRoot));
  const resolvedTarget = path.resolve(resolvedRoot, relativePath);
  if (!resolvedTarget.startsWith(resolvedRoot + path.sep)) {
    return { ok: false, error: 'Target path escapes repository root.' };
  }
  // Verify the parent directory does not traverse outside the repo via symlink.
  const realParent = await fs.promises.realpath(path.dirname(resolvedTarget)).catch(() => null);
  if (realParent && realParent !== resolvedRoot && !realParent.startsWith(resolvedRoot + path.sep)) {
    return { ok: false, error: 'Target path escapes repository root via symlink.' };
  }

  try {
    if (isUntracked) {
      await fs.promises.rm(resolvedTarget, { force: true });
      return { ok: true };
    }
    const catResult = await runGitWithStatus(resolvedRoot, ['cat-file', '-e', `HEAD:${relativePath}`]);
    if (!catResult) {
      // Fail closed on git timeout / spawn failure — never unlink a potentially tracked file.
      return { ok: false, error: `Could not verify Git history for ${relativePath}.` };
    }
    if (catResult.status !== 0) {
      // Confirm HEAD exists (or unborn repo) and git explicitly reported missing object (exit 128) before unstaging + deleting.
      const headCheck = await runGitWithStatus(resolvedRoot, ['rev-parse', '--verify', 'HEAD']);
      if (!headCheck) {
        return { ok: false, error: `Could not verify Git HEAD for ${relativePath}.` };
      }
      if (catResult.status === 128) {
        await runGit(resolvedRoot, ['reset', 'HEAD', '--', relativePath]);
        await fs.promises.rm(resolvedTarget, { force: true });
        return { ok: true };
      }
      return { ok: false, error: `Could not revert ${relativePath} (git status ${catResult.status}).` };
    }
    const checkoutHead = await runGit(resolvedRoot, ['checkout', 'HEAD', '--', relativePath]);
    if (checkoutHead !== null) return { ok: true };
    const checkoutIdx = await runGit(resolvedRoot, ['checkout', '--', relativePath]);
    if (checkoutIdx !== null) return { ok: true };
    return { ok: false, error: `Could not revert ${relativePath}.` };
  } catch (err) {
    return { ok: false, error: err instanceof Error ? err.message : 'Failed to revert file.' };
  }
}

export function parseMarkdownCommandFrontmatter(raw: string): { description: string; body: string } {
  const normalized = raw.replace(/\r\n/g, '\n');
  let description = '';
  let body = normalized;
  if (normalized.startsWith('---\n')) {
    const endIdx = normalized.indexOf('\n---\n', 4);
    if (endIdx > 0) {
      const fm = normalized.slice(4, endIdx);
      body = normalized.slice(endIdx + 5).trim();
      const descMatch = fm.match(/^description:\s*(.+)$/im);
      if (descMatch) {
        description = descMatch[1].trim().replace(/^["']|["']$/g, '');
      }
    }
  }
  if (!description) {
    const firstLine = body
      .split('\n')
      .map((l) => l.trim().replace(/^#+\s*/, ''))
      .find((l) => l.length > 0);
    description = (firstLine ?? 'Custom command').slice(0, 90);
  }
  return { description, body: body.slice(0, 12_000) };
}

async function scanCommandsDir(
  dir: string,
  source: 'project' | 'global',
  out: Map<string, AIWorkspaceSlashCommand>
): Promise<void> {
  if (!(await pathExistsAsync(dir))) return;
  try {
    const entries = await fs.promises.readdir(dir, { withFileTypes: true });
    for (const ent of entries) {
      if (!ent.isFile() || !ent.name.toLowerCase().endsWith('.md')) continue;
      const name = ent.name.slice(0, -3).trim();
      if (!name || out.has(name)) continue;
      const content = await fs.promises.readFile(path.join(dir, ent.name), 'utf8').catch(() => '');
      const parsed = parseMarkdownCommandFrontmatter(content);
      out.set(name, {
        name,
        description: parsed.description,
        source,
        promptBody: parsed.body,
      });
    }
  } catch {
    // Ignore unreadable command dirs
  }
}

async function scanSkillsDir(
  dir: string,
  source: 'project' | 'global',
  out: Map<string, AIWorkspaceSlashCommand>
): Promise<void> {
  if (!(await pathExistsAsync(dir))) return;
  try {
    const entries = await fs.promises.readdir(dir, { withFileTypes: true });
    for (const ent of entries) {
      if (!ent.isDirectory()) continue;
      const skillFile = path.join(dir, ent.name, 'SKILL.md');
      if (!(await pathExistsAsync(skillFile))) continue;
      const name = ent.name.trim();
      if (!name || out.has(name)) continue;
      const content = await fs.promises.readFile(skillFile, 'utf8').catch(() => '');
      const parsed = parseMarkdownCommandFrontmatter(content);
      out.set(name, {
        name,
        description: parsed.description,
        source,
        promptBody: parsed.body,
      });
    }
  } catch {
    // Ignore unreadable skill dirs
  }
}

function isUnsafeRecursiveRoot(dir: string, homeDir: string): boolean {
  const norm = path.resolve(dir).replace(/[\\/]+$/, '').toLowerCase();
  const normHome = path.resolve(homeDir).replace(/[\\/]+$/, '').toLowerCase();
  if (!norm || norm === normHome || norm === '/' || /^[a-z]:$/i.test(norm)) return true;
  return false;
}

const SKIP_DIRS = new Set(['node_modules', '.git', 'dist', 'build', '.next', 'target', 'DerivedData', '.venv']);

async function walkFilesBounded(rootDir: string, maxFiles: number): Promise<string[]> {
  const results: string[] = [];
  const queue: Array<{ abs: string; rel: string; depth: number }> = [{ abs: rootDir, rel: '', depth: 0 }];
  while (queue.length > 0 && results.length < maxFiles) {
    const cur = queue.shift()!;
    if (cur.depth > 5) continue;
    let entries: fs.Dirent[];
    try {
      entries = await fs.promises.readdir(cur.abs, { withFileTypes: true });
    } catch {
      continue;
    }
    for (const ent of entries) {
      if (results.length >= maxFiles) break;
      if (ent.name.startsWith('.') && ent.name !== '.env.example') continue;
      const rel = cur.rel ? `${cur.rel}/${ent.name}` : ent.name;
      if (ent.isDirectory()) {
        if (!SKIP_DIRS.has(ent.name)) {
          queue.push({ abs: path.join(cur.abs, ent.name), rel, depth: cur.depth + 1 });
        }
      } else if (ent.isFile()) {
        results.push(rel);
      }
    }
  }
  return results;
}

/** Single-round-trip discovery of slash commands, skills, git branch, and workspace file index. */
export async function discoverWorkspaceContext(
  rawWorkingDirectory: string,
  sessionCommands: string[] = [],
  homeDir = os.homedir()
): Promise<AIWorkspaceDiscoveryResult> {
  const expanded = expandTildePath(rawWorkingDirectory, homeDir);
  const exists = Boolean(expanded && (await pathExistsAsync(expanded)));
  const commandsMap = new Map<string, AIWorkspaceSlashCommand>();

  if (exists) {
    await Promise.all([
      scanCommandsDir(path.join(expanded, '.claude', 'commands'), 'project', commandsMap),
      scanCommandsDir(path.join(expanded, '.grok', 'commands'), 'project', commandsMap),
      scanSkillsDir(path.join(expanded, '.claude', 'skills'), 'project', commandsMap),
      scanSkillsDir(path.join(expanded, '.agents', 'skills'), 'project', commandsMap),
      scanSkillsDir(path.join(expanded, '.codex', 'skills'), 'project', commandsMap),
    ]);
  }
  await Promise.all([
    scanCommandsDir(path.join(homeDir, '.claude', 'commands'), 'global', commandsMap),
    scanCommandsDir(path.join(homeDir, '.grok', 'commands'), 'global', commandsMap),
    scanSkillsDir(path.join(homeDir, '.claude', 'skills'), 'global', commandsMap),
    scanSkillsDir(path.join(homeDir, '.agents', 'skills'), 'global', commandsMap),
    scanSkillsDir(path.join(homeDir, '.codex', 'skills'), 'global', commandsMap),
  ]);

  for (const name of sessionCommands) {
    const cleaned = name.replace(/^\//, '').trim();
    if (cleaned && !commandsMap.has(cleaned)) {
      commandsMap.set(cleaned, {
        name: cleaned,
        description: 'Agent session command',
        source: 'session',
      });
    }
  }
  for (const builtin of BUILT_IN_AI_SLASH_COMMANDS) {
    if (!commandsMap.has(builtin.name)) {
      commandsMap.set(builtin.name, {
        name: builtin.name,
        description: builtin.description,
        source: 'built_in',
        promptBody: builtin.promptBody ?? null,
      });
    }
  }

  let isGitRepo = false;
  let branchName: string | null = null;
  let files: string[] = [];

  if (exists) {
    const repoRoot = (await runGit(expanded, ['rev-parse', '--show-toplevel']))?.trim() ?? null;
    if (repoRoot) {
      isGitRepo = true;
      const [br, lsOut] = await Promise.all([
        runGit(repoRoot, ['rev-parse', '--abbrev-ref', 'HEAD']),
        runGit(repoRoot, ['ls-files', '--cached', '--others', '--exclude-standard'], 4 * 1024 * 1024),
      ]);
      branchName = br?.trim() || null;
      files = (lsOut ?? '')
        .replace(/\r\n/g, '\n')
        .split('\n')
        .map((l) => l.trim())
        .filter(Boolean)
        .slice(0, MAX_WORKSPACE_INDEX_FILES);
    } else if (!isUnsafeRecursiveRoot(expanded, homeDir)) {
      files = await walkFilesBounded(expanded, 1_000);
    }
  }

  return {
    isGitRepo,
    branchName,
    commands: [...commandsMap.values()],
    files,
  };
}

function expandTildePath(rawDir: string, homeDir = os.homedir()): string {
  const trimmed = rawDir.trim();
  if (!trimmed || trimmed === '~') return homeDir;
  if (trimmed.startsWith('~/') || trimmed.startsWith('~\\')) {
    return path.join(homeDir, trimmed.slice(2));
  }
  return trimmed;
}
