// Isolated Git Worktree lifecycle manager (`EXP07`, `OQ-AI-04`):
// Creates per-task worktrees under `%LOCALAPPDATA%\Summon\worktrees\`, copies untracked `.env*` files
// with restricted permissions without staging in Git, and enforces dirty/unmerged Clean Up safety.

import { execFile } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { promisify } from 'node:util';

const execFileAsync = promisify(execFile);

export interface ManagedWorktreeInfo {
  repoRoot: string;
  worktreePath: string;
  branchName: string;
  baseBranch: string;
  baseCommitSHA?: string;
  copiedEnvFiles: string[];
  createdAtMs: number;
}

export interface WorktreeDirtyStatus {
  dirtyFiles: string[];
  unmergedCommits: string[];
  isClean: boolean;
}

export function slugifyWorktreeName(raw: string): string {
  const slug = raw
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 28);
  return slug || 'task';
}

export function matchesUntrackedEnvFilename(filename: string): boolean {
  return /^\.env(\.[A-Za-z0-9._-]+)?$/.test(filename);
}

export class WindowsGitWorktreeManager {
  public readonly worktreesRootDir: string;

  constructor(worktreesRootDir?: string) {
    if (worktreesRootDir) {
      this.worktreesRootDir = worktreesRootDir;
    } else {
      const localAppData = process.env.LOCALAPPDATA || path.join(os.homedir(), '.summon');
      this.worktreesRootDir = path.join(localAppData, 'Summon', 'worktrees');
    }
  }

  public async createWorktree(opts: {
    projectDirectory: string;
    cardId: string;
    cardTitle: string;
    baseBranch?: string;
    branchPattern?: string;
    copyUntrackedEnv?: boolean;
    setupCommand?: string;
  }): Promise<ManagedWorktreeInfo> {
    const expanded = opts.projectDirectory.startsWith('~')
      ? path.join(os.homedir(), opts.projectDirectory.slice(1))
      : opts.projectDirectory;

    const topLevel = (await this.runGit(expanded, ['rev-parse', '--show-toplevel'])).trim();
    if (!topLevel) {
      throw new Error(`“${expanded}” is not inside a Git repository.`);
    }

    let resolvedBase = (opts.baseBranch ?? 'main').trim();
    if (!resolvedBase || resolvedBase.toLowerCase() === 'current') {
      resolvedBase = (await this.runGit(topLevel, ['rev-parse', '--abbrev-ref', 'HEAD'])).trim() || 'HEAD';
    }
    if (resolvedBase.startsWith('-')) {
      throw new Error(`Invalid Git base branch name: “${resolvedBase}”.`);
    }
    const baseCommitSHA = (await this.runGit(topLevel, ['rev-parse', resolvedBase])).trim();

    const slug = slugifyWorktreeName(opts.cardTitle);
    const runShort = crypto.randomBytes(3).toString('hex');
    const ts = `${Math.floor(Date.now() / 1000) % 100_000}-${runShort.slice(0, 4)}`;
    const pattern = opts.branchPattern?.trim() || 'summon/{slug}-{ts}';
    const branchName = pattern.replace(/\{slug\}/g, slug).replace(/\{ts\}/g, ts);
    if (!branchName || branchName.startsWith('-')) {
      throw new Error(`Invalid Git worktree branch name: “${branchName}”.`);
    }
    try {
      await this.runGit(topLevel, ['check-ref-format', '--branch', branchName]);
    } catch {
      throw new Error(`Invalid Git branch pattern produced “${branchName}”.`);
    }

    const repoSlug = slugifyWorktreeName(path.basename(topLevel));
    const cardShort = opts.cardId.replace(/-/g, '').slice(0, 8).toLowerCase();
    const targetPath = path.join(this.worktreesRootDir, `${repoSlug}-${cardShort}-${runShort}`);

    await fs.promises.mkdir(this.worktreesRootDir, { recursive: true });
    await this.runGit(topLevel, ['worktree', 'add', '-b', branchName, targetPath, resolvedBase]);

    const copiedEnvFiles =
      opts.copyUntrackedEnv !== false ? await this.copyUntrackedEnvFiles(topLevel, targetPath) : [];

    const setup = opts.setupCommand?.trim();
    if (setup) {
      const shell = process.platform === 'win32' ? 'powershell.exe' : '/bin/sh';
      const args = process.platform === 'win32' ? ['-NoProfile', '-Command', setup] : ['-lc', setup];
      try {
        await execFileAsync(shell, args, {
          cwd: targetPath,
          timeout: 120_000,
          windowsHide: true,
          maxBuffer: 16 * 1024 * 1024,
        });
      } catch (err) {
        // Roll back newly created worktree and branch so failed setup never leaves an orphan on disk
        try {
          await this.runGit(topLevel, ['worktree', 'remove', '--force', targetPath]);
        } catch {
          // Best-effort
        }
        try {
          await this.runGit(topLevel, ['branch', '-D', branchName]);
        } catch {
          // Best-effort
        }
        throw err;
      }
    }

    return {
      repoRoot: topLevel,
      worktreePath: targetPath,
      branchName,
      baseBranch: resolvedBase,
      baseCommitSHA,
      copiedEnvFiles,
      createdAtMs: Date.now(),
    };
  }

  public async inspectStatus(info: ManagedWorktreeInfo): Promise<WorktreeDirtyStatus> {
    if (!(await pathExistsAsync(info.worktreePath))) {
      return { dirtyFiles: [], unmergedCommits: [], isClean: true };
    }
    let dirtyFiles: string[] = [];
    let unmergedCommits: string[] = [];
    try {
      const porcelain = await this.runGit(info.worktreePath, ['status', '--porcelain']);
      dirtyFiles = porcelain
        .split(/\r?\n/)
        .map((l) => l.trim())
        .filter(Boolean);
    } catch {
      dirtyFiles = [];
    }
    try {
      const diffBase = info.baseBranch === 'HEAD' && info.baseCommitSHA ? info.baseCommitSHA : info.baseBranch;
      const log = await this.runGit(info.worktreePath, ['log', `${diffBase}..HEAD`, '--oneline']);
      unmergedCommits = log
        .split(/\r?\n/)
        .map((l) => l.trim())
        .filter(Boolean);
    } catch {
      unmergedCommits = [];
    }
    return {
      dirtyFiles,
      unmergedCommits,
      isClean: dirtyFiles.length === 0 && unmergedCommits.length === 0,
    };
  }

  public async removeWorktree(
    info: ManagedWorktreeInfo,
    opts: { force?: boolean; keepBranch?: boolean } = {},
  ): Promise<void> {
    const args = ['worktree', 'remove'];
    if (opts.force) args.push('--force');
    args.push(info.worktreePath);
    await this.runGit(info.repoRoot, args);

    if (!opts.keepBranch) {
      try {
        await this.runGit(info.repoRoot, ['branch', opts.force ? '-D' : '-d', info.branchName]);
      } catch {
        // Ignore if branch already merged/removed
      }
    }
  }

  public listManagedWorktreeDirs(): string[] {
    if (!fs.existsSync(this.worktreesRootDir)) return [];
    return fs
      .readdirSync(this.worktreesRootDir, { withFileTypes: true })
      .filter((d) => d.isDirectory())
      .map((d) => path.join(this.worktreesRootDir, d.name));
  }

  /**
   * Safely removes a single managed worktree directory directly under `worktreesRootDir`
   * (used by Settings -> AI & Agents orphan cleanup). Detaches it from its parent Git repo if discoverable,
   * then deletes any leftover directory cleanly.
   */
  public async removeManagedWorktreeDirectory(dirPath: string): Promise<{ ok: boolean; error?: string }> {
    const resolvedRoot = path.resolve(this.worktreesRootDir);
    const resolvedTarget = path.resolve(dirPath);
    const relative = path.relative(resolvedRoot, resolvedTarget);
    if (!relative || relative.startsWith('..') || path.isAbsolute(relative) || relative.includes(path.sep)) {
      return { ok: false, error: 'Refused to remove a path outside Summon managed worktrees.' };
    }
    if (!(await pathExistsAsync(resolvedTarget))) {
      return { ok: true };
    }
    // Best-effort git worktree prune via the worktree's `.git` gitdir pointer
    try {
      const gitFile = path.join(resolvedTarget, '.git');
      const st = await fs.promises.stat(gitFile).catch(() => null);
      if (st?.isFile()) {
        const content = await fs.promises.readFile(gitFile, 'utf8');
        const match = /^gitdir:\s*(.+)$/im.exec(content);
        if (match) {
          const gitDir = path.resolve(resolvedTarget, match[1].trim());
          // Worktree gitdir lives at `<repo>/.git/worktrees/<name>`
          const repoGitDir = path.resolve(gitDir, '..', '..');
          const repoRoot = path.dirname(repoGitDir);
          if (await pathExistsAsync(repoRoot)) {
            await this.runGit(repoRoot, ['worktree', 'remove', '--force', resolvedTarget]).catch(() => undefined);
          }
        }
      }
    } catch {
      // Fall through to filesystem cleanup
    }
    try {
      await fs.promises.rm(resolvedTarget, { recursive: true, force: true });
      return { ok: true };
    } catch (err) {
      return { ok: false, error: err instanceof Error ? err.message : String(err) };
    }
  }

  private async copyUntrackedEnvFiles(repoRoot: string, dstPath: string): Promise<string[]> {
    const copied: string[] = [];
    let entries: fs.Dirent[] = [];
    try {
      entries = await fs.promises.readdir(repoRoot, { withFileTypes: true });
    } catch {
      return [];
    }
    for (const ent of entries) {
      if (!ent.isFile() || !matchesUntrackedEnvFilename(ent.name)) continue;
      // Confirm NOT tracked by git
      let isTracked = false;
      try {
        await this.runGit(repoRoot, ['ls-files', '--error-unmatch', ent.name]);
        isTracked = true;
      } catch {
        isTracked = false;
      }
      if (isTracked) continue;
      const src = path.join(repoRoot, ent.name);
      const dst = path.join(dstPath, ent.name);
      try {
        // Refuse symlinks so a crafted `.env` symlink cannot exfiltrate files outside the repository.
        const lst = await fs.promises.lstat(src);
        if (lst.isSymbolicLink() || !lst.isFile()) continue;
        await fs.promises.copyFile(src, dst);
        try {
          await fs.promises.chmod(dst, 0o600);
        } catch {
          // Windows NTFS ACLs ignore POSIX chmod
        }
        copied.push(ent.name);
      } catch {
        continue;
      }
    }
    return copied.sort();
  }

  private async runGit(cwd: string, args: string[]): Promise<string> {
    const { stdout } = await execFileAsync('git', ['-C', cwd, ...args], {
      timeout: 30_000,
      windowsHide: true,
      maxBuffer: 16 * 1024 * 1024,
    });
    return stdout;
  }
}

async function pathExistsAsync(target: string): Promise<boolean> {
  try {
    await fs.promises.access(target);
    return true;
  } catch {
    return false;
  }
}
