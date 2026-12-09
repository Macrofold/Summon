// Centralized File Board vault staging and OS clipboard file-path extraction.
// Consolidates Managed Vault size validation, hashing, and shortcut item creation
// previously duplicated across FILE_BOARD_STAGE_FILE and FILE_BOARD_PASTE_CLIPBOARD.

import { clipboard } from 'electron';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  FileBoardItem,
  newUpperUUID,
} from '../../shared/types';
import {
  MANAGED_VAULT_MAX_BOARD_BYTES,
  MANAGED_VAULT_MAX_FILE_BYTES,
  validateLauncherUrlTarget,
} from '../../shared/launcherAndMacro';
import type { ImageAssetStore } from './imageAssetStore';

export type FileBoardStageResult = {
  ok: boolean;
  item?: FileBoardItem;
  oversized?: boolean;
  error?: string;
};

export type FileBoardPasteResult = {
  ok: boolean;
  items?: FileBoardItem[];
  oversizedPath?: string;
  error?: string;
};

export function clampRemainingBoardVaultBytes(remaining: number): number {
  return Math.max(
    0,
    Math.min(
      MANAGED_VAULT_MAX_BOARD_BYTES,
      typeof remaining === 'number' && Number.isFinite(remaining) ? remaining : 0
    )
  );
}

/**
 * Stages a single local file onto a File Board in either `shortcut` (link-only) or `managed`
 * (hashed into Summon's local vault with 25 MB/file and 100 MB/board guards) mode.
 */
export async function stageLocalFileToBoard(
  imageStore: ImageAssetStore,
  filePath: string,
  mode: 'managed' | 'shortcut',
  remainingBoardVaultBytes: number
): Promise<FileBoardStageResult> {
  try {
    const stat = await fs.promises.stat(filePath);
    if (!stat.isFile()) {
      return { ok: false, error: 'Only regular files can be staged onto a File Board.' };
    }
    const name = path.basename(filePath);
    const ext = path.extname(name).replace(/^\./, '').toLowerCase() || 'bin';
    if (mode === 'shortcut') {
      return {
        ok: true,
        item: {
          id: newUpperUUID(),
          name,
          mode: 'shortcut',
          fileExt: ext,
          mimeType: 'application/octet-stream',
          byteSize: stat.size,
          shortcutPath: filePath,
          addedAtMs: Date.now(),
        },
      };
    }

    const safeRemaining = clampRemainingBoardVaultBytes(remainingBoardVaultBytes);
    if (stat.size > MANAGED_VAULT_MAX_FILE_BYTES) {
      return {
        ok: false,
        oversized: true,
        error: `“${name}” exceeds the 25 MB Managed Vault limit.`,
      };
    }
    if (stat.size > safeRemaining) {
      return {
        ok: false,
        oversized: true,
        error: `“${name}” would exceed the 100 MB Managed Vault budget for this File Board.`,
      };
    }

    const bytes = await fs.promises.readFile(filePath);
    if (bytes.byteLength > MANAGED_VAULT_MAX_FILE_BYTES || bytes.byteLength > safeRemaining) {
      return {
        ok: false,
        oversized: true,
        error: `“${name}” exceeds the Managed Vault size limit.`,
      };
    }

    const sha = imageStore.importVaultBuffer(bytes, ext);
    return {
      ok: true,
      item: {
        id: newUpperUUID(),
        name,
        mode: 'managed',
        assetSha256: sha,
        fileExt: ext,
        mimeType: 'application/octet-stream',
        byteSize: bytes.byteLength,
        addedAtMs: Date.now(),
      },
    };
  } catch (err) {
    return { ok: false, error: err instanceof Error ? err.message : 'Failed to stage file.' };
  }
}

/**
 * Extracts local file paths copied in Windows Explorer (`CF_HDROP` / `FileNameW`) or POSIX file managers
 * (`text/uri-list`) so Ctrl+V onto a File Board stages copied files natively.
 */
export function readClipboardFilePaths(): string[] {
  const results: string[] = [];
  const seen = new Set<string>();
  const add = (p: string) => {
    const trimmed = p.trim();
    if (trimmed && !seen.has(trimmed)) {
      seen.add(trimmed);
      results.push(trimmed);
    }
  };

  try {
    const hdrop = clipboard.readBuffer('CF_HDROP');
    if (hdrop && hdrop.byteLength > 20) {
      const offset = hdrop.readUInt32LE(0);
      const isWide = hdrop.readUInt32LE(16) !== 0;
      if (offset >= 20 && offset < hdrop.byteLength) {
        const body = hdrop.subarray(offset);
        const decoded = isWide ? body.toString('utf16le') : body.toString('latin1');
        for (const segment of decoded.split('\0')) {
          if (!segment) break;
          add(segment);
        }
      }
    }
  } catch {
    // Ignore unsupported clipboard format
  }

  if (results.length === 0) {
    try {
      const fileNameW = clipboard.readBuffer('FileNameW');
      if (fileNameW && fileNameW.byteLength >= 2) {
        const decoded = fileNameW.toString('utf16le').replace(/\0+$/, '');
        if (decoded) add(decoded);
      }
    } catch {
      // Ignore unsupported clipboard format
    }
  }

  if (results.length === 0) {
    try {
      const uriBuf = clipboard.readBuffer('text/uri-list');
      if (uriBuf && uriBuf.byteLength > 0) {
        for (const line of uriBuf.toString('utf8').split(/\r?\n/)) {
          const trimmed = line.trim();
          if (!trimmed || trimmed.startsWith('#') || !trimmed.toLowerCase().startsWith('file://')) continue;
          try {
            add(fileURLToPath(trimmed));
          } catch {
            // Skip invalid file URI
          }
        }
      }
    } catch {
      // Ignore unsupported clipboard format
    }
  }

  return results;
}

/**
 * Pastes a clipboard bitmap screenshot, Explorer-copied file(s), web URL, or local file path text
 * onto a File Board using the shared `stageLocalFileToBoard` validator.
 */
export async function pasteClipboardToFileBoard(
  imageStore: ImageAssetStore,
  mode: 'managed' | 'shortcut',
  remainingBoardVaultBytes: number
): Promise<FileBoardPasteResult> {
  try {
    const safeRemainingBoardBytes = clampRemainingBoardVaultBytes(remainingBoardVaultBytes);

    // 1. Clipboard bitmap image (e.g. Snipping Tool screenshot)
    const img = clipboard.readImage();
    if (!img.isEmpty()) {
      const png = img.toPNG();
      if (
        png.byteLength > 0 &&
        png.byteLength <= MANAGED_VAULT_MAX_FILE_BYTES &&
        png.byteLength <= safeRemainingBoardBytes
      ) {
        const sha = imageStore.importVaultBuffer(png, 'png');
        const stamp = new Date().toISOString().replace(/[:.]/g, '-').slice(0, 19);
        return {
          ok: true,
          items: [
            {
              id: newUpperUUID(),
              name: `Clipboard-${stamp}.png`,
              mode: 'managed',
              assetSha256: sha,
              fileExt: 'png',
              mimeType: 'image/png',
              byteSize: png.byteLength,
              addedAtMs: Date.now(),
            },
          ],
        };
      }
      if (png.byteLength > MANAGED_VAULT_MAX_FILE_BYTES || png.byteLength > safeRemainingBoardBytes) {
        return { ok: false, error: 'Clipboard image exceeds this File Board vault limit.' };
      }
    }

    // 2. OS Explorer / file manager copied files (`CF_HDROP`, `FileNameW`, `text/uri-list`)
    const copiedPaths = readClipboardFilePaths();
    if (copiedPaths.length > 0) {
      const stagedItems: FileBoardItem[] = [];
      let remaining = safeRemainingBoardBytes;
      for (const candidatePath of copiedPaths) {
        if (!fs.existsSync(candidatePath)) continue;
        const res = await stageLocalFileToBoard(imageStore, candidatePath, mode, remaining);
        if (!res.ok) {
          if (res.oversized) {
            if (stagedItems.length > 0) {
              return { ok: true, items: stagedItems };
            }
            return { ok: false, oversizedPath: candidatePath, error: res.error };
          }
          continue;
        }
        if (res.item) {
          if (res.item.mode === 'managed') {
            remaining = Math.max(0, remaining - res.item.byteSize);
          }
          stagedItems.push(res.item);
        }
      }
      if (stagedItems.length > 0) {
        return { ok: true, items: stagedItems };
      }
    }

    // 3. Clipboard text: web URL or quoted/unquoted local file path
    const text = clipboard.readText().trim();
    if (!text) {
      return { ok: false, error: 'Clipboard does not contain an image, file path, or web URL.' };
    }
    if (/^https?:\/\//i.test(text)) {
      const v = validateLauncherUrlTarget(text);
      if (!v.ok) return { ok: false, error: v.error };
      return {
        ok: true,
        items: [
          {
            id: newUpperUUID(),
            name: v.url.replace(/^https?:\/\//i, '').slice(0, 48),
            mode: 'url',
            fileExt: 'url',
            mimeType: 'text/uri-list',
            byteSize: 0,
            webUrl: v.url,
            addedAtMs: Date.now(),
          },
        ],
      };
    }

    const unquoted = text.replace(/^["']|["']$/g, '');
    if (fs.existsSync(unquoted)) {
      const res = await stageLocalFileToBoard(imageStore, unquoted, mode, safeRemainingBoardBytes);
      if (res.ok && res.item) {
        return { ok: true, items: [res.item] };
      }
      if (res.oversized) {
        return { ok: false, oversizedPath: unquoted, error: res.error };
      }
    }

    return { ok: false, error: 'Clipboard text is neither a web URL nor an existing file path.' };
  } catch (err) {
    return { ok: false, error: err instanceof Error ? err.message : 'Failed to paste into File Board.' };
  }
}
