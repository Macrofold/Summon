// Snippet copy, overlay dismissal, previous-HWND focus restore, UIPI elevation check & SendInput Ctrl+V.

import { CopySnippetAndDismissRequest, CopySnippetAndDismissResponse } from '../shared/ipcContract';
import { resolveCard } from '../shared/referenceResolver';
import { Card } from '../shared/types';
import { ClipboardService } from './clipboardService';
import { WindowsNativeBridge } from './win32Native';

export interface AutoPasteDependencies {
  clipboard: ClipboardService;
  win32: WindowsNativeBridge;
  getCardsSnapshot: () => Readonly<Record<string, Card>>;
  isAutoPasteEnabled: () => boolean;
  isReducedMotion: () => boolean;
  getPreviousHwnd: () => bigint;
  getOwnHwnds: () => ReadonlySet<bigint>;
  getInvocationToken: () => number;
  hideOverlay: (opts: { restoreFocus: boolean; fastFade: boolean }) => Promise<void>;
  showElevatedToast: () => void;
  delay?: (ms: number) => Promise<void>;
}

const defaultDelay = (ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms));

export class AutoPasteService {
  private readonly deps: AutoPasteDependencies;
  private readonly delay: (ms: number) => Promise<void>;

  constructor(deps: AutoPasteDependencies) {
    this.deps = deps;
    this.delay = deps.delay ?? defaultDelay;
  }

  public async copySnippetAndDismiss(
    req: CopySnippetAndDismissRequest
  ): Promise<CopySnippetAndDismissResponse> {
    let textToCopy: string;
    if (req.overridePlainText !== undefined) {
      textToCopy = req.overridePlainText;
    } else {
      const snapshot = this.deps.getCardsSnapshot();
      const resolved = resolveCard(req.cardId, req.profileId, snapshot);
      if (!resolved.ok) {
        return {
          ok: false,
          errorMessage: resolved.message,
          didAutoPaste: false,
          elevatedTargetFallback: false,
        };
      }
      textToCopy = resolved.text;
    }

    // Always write resolved plain text cleanly to OS clipboard first
    this.deps.clipboard.writePlainText(textToCopy);

    const shouldAutoPaste = !req.skipAutoPaste && this.deps.isAutoPasteEnabled();
    if (!shouldAutoPaste) {
      await this.deps.hideOverlay({ restoreFocus: true, fastFade: false });
      return {
        ok: true,
        didAutoPaste: false,
        elevatedTargetFallback: false,
      };
    }

    const tokenBeforeHide = this.deps.getInvocationToken();
    const targetHwnd = this.deps.getPreviousHwnd();

    // Brisk fade-out and hide before restoring focus to previous app
    await this.deps.hideOverlay({ restoreFocus: false, fastFade: true });

    const fadeWait = this.deps.isReducedMotion() ? 0 : 75;
    if (fadeWait > 0) {
      await this.delay(fadeWait);
    }

    // Race guard: if user re-summoned Summon during fade-out, abort Auto-Paste cleanly
    if (this.deps.getInvocationToken() !== tokenBeforeHide) {
      return {
        ok: true,
        didAutoPaste: false,
        elevatedTargetFallback: false,
      };
    }

    const ownHwnds = this.deps.getOwnHwnds();
    if (targetHwnd !== 0n && !ownHwnds.has(targetHwnd)) {
      this.deps.win32.restoreForegroundWindow(targetHwnd, ownHwnds);

      // UIPI check: never silently drop Ctrl+V into an Administrator target window
      if (this.deps.win32.isWindowElevated(targetHwnd)) {
        this.deps.showElevatedToast();
        return {
          ok: true,
          didAutoPaste: false,
          elevatedTargetFallback: true,
        };
      }

      await this.delay(45);
      if (this.deps.getInvocationToken() !== tokenBeforeHide) {
        return {
          ok: true,
          didAutoPaste: false,
          elevatedTargetFallback: false,
        };
      }

      const sent = this.deps.win32.sendCtrlV();
      return {
        ok: true,
        didAutoPaste: sent,
        elevatedTargetFallback: false,
      };
    }

    return {
      ok: true,
      didAutoPaste: false,
      elevatedTargetFallback: false,
    };
  }
}
