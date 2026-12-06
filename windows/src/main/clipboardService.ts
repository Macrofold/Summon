// Process-private internal snippet clipboard verified via GetClipboardSequenceNumber() + SHA-256.
// Avoids Electron's Windows clipboard.writeText() + writeBuffer() overwrite quirk and prevents external forgery.

import crypto from 'node:crypto';
import { ReadPastePayloadResponse, WriteEditorSelectionRequest } from '../shared/ipcContract';
import { formatRejectionDetailed, validateSegments } from '../shared/referenceGraph';
import { Card, ContentSegment, newUpperUUID, normalizeSegments } from '../shared/types';
import { WindowsNativeBridge } from './win32Native';

export interface SystemClipboardAdapter {
  readText(): string;
  writeText(text: string): void;
}

interface InternalFragmentEntry {
  clipboardSeq: number;
  plainTextSha256: string;
  profileId: string;
  segments: ContentSegment[];
}

function sha256Hex(text: string): string {
  return crypto.createHash('sha256').update(text, 'utf8').digest('hex');
}

export function normalizeLineEndingsToLF(text: string): string {
  return text.replace(/\r\n/g, '\n').replace(/\r/g, '\n');
}

export class ClipboardService {
  private readonly systemClipboard: SystemClipboardAdapter;
  private readonly win32: WindowsNativeBridge;
  private internalFragment: InternalFragmentEntry | null = null;

  constructor(systemClipboard: SystemClipboardAdapter, win32: WindowsNativeBridge) {
    this.systemClipboard = systemClipboard;
    this.win32 = win32;
  }

  public writePlainText(text: string): void {
    const normalized = normalizeLineEndingsToLF(text);
    this.internalFragment = null;
    this.systemClipboard.writeText(normalized);
  }

  public readPlainText(): string {
    return this.systemClipboard.readText();
  }

  /**
   * Copies selected Snippet editor segments: writes resolved plain text to the OS clipboard and stores
   * the structured fragment purely in Main-process RAM indexed by `GetClipboardSequenceNumber()`.
   */
  public writeEditorSelection(req: WriteEditorSelectionRequest): void {
    const normalizedPlain = normalizeLineEndingsToLF(req.plainText);
    this.systemClipboard.writeText(normalizedPlain);
    const seq = this.win32.getClipboardSequenceNumber();
    this.internalFragment = {
      clipboardSeq: seq,
      plainTextSha256: sha256Hex(normalizedPlain),
      profileId: req.profileId,
      segments: normalizeSegments(req.segments),
    };
  }

  /**
   * Resolves paste payload for a Snippet editor: returns structured live reference segments ONLY if
   * the OS clipboard has not been modified externally, matches the exact SHA-256 plain text, belongs
   * to the same profile, and passes DAG cycle/existence validation. Otherwise degrades cleanly to plain text.
   */
  public readPastePayload(
    targetProfileId: string,
    sourceCardId: string,
    cardsById: Readonly<Record<string, Card>>
  ): ReadPastePayloadResponse {
    const currentPlain = this.systemClipboard.readText();
    const stored = this.internalFragment;

    if (stored) {
      const currentSeq = this.win32.getClipboardSequenceNumber();
      const seqMatches = currentSeq === stored.clipboardSeq;
      const hashMatches = sha256Hex(normalizeLineEndingsToLF(currentPlain)) === stored.plainTextSha256;

      if (seqMatches && hashMatches) {
        if (stored.profileId !== targetProfileId) {
          return {
            mode: 'plainText',
            plainText: currentPlain,
            rejectedReason: 'Cross-profile references cannot be pasted as live links; pasted as plain text.',
          };
        }

        const rejection = validateSegments(stored.segments, sourceCardId, targetProfileId, cardsById);
        if (rejection) {
          return {
            mode: 'plainText',
            plainText: currentPlain,
            rejectedReason: `${formatRejectionDetailed(rejection)} Pasted as plain text.`,
          };
        }

        // Mint fresh occurrenceIds while preserving any per-reference options
        const cloned: ContentSegment[] = stored.segments.map((seg) =>
          seg.type === 'reference'
            ? {
                type: 'reference',
                reference: {
                  occurrenceId: newUpperUUID(),
                  targetCardId: seg.reference.targetCardId,
                  ...(seg.reference.options ? { options: { ...seg.reference.options } } : {}),
                },
              }
            : { type: 'text', text: seg.text }
        );
        return { mode: 'segments', segments: cloned };
      }
    }

    if (!currentPlain) {
      return { mode: 'empty' };
    }
    return { mode: 'plainText', plainText: currentPlain };
  }
}
