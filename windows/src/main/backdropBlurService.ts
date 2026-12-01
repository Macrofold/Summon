// Isolated Experiment `EXP-W2-BLUR`: Windows dynamic behind-overlay backdrop blur service.
// Supports two isolated A/B strategies without affecting core overlay behavior:
//   1. `dwm-acrylic` (default): Native Windows 11 DWM Acrylic (`win.setBackgroundMaterial('acrylic')`)
//      layered with CSS tint/saturation/etched-grain overlays.
//   2. `snapshot-filter`: One-shot summon-time monitor snapshot (`desktopCapturer`, bounded <= 40 ms,
//      zero continuous polling while open) blurred with hardware-accelerated CSS `filter: blur()/saturate()`.
// Respects OS Reduce Transparency automatically (`none` material + clean tinted scrim).

import { BrowserWindow, desktopCapturer } from 'electron';
import { BlurFilterCssSpec, resolveBackdropBlurFilterSpec } from '../shared/themes';
import { BackdropBlurStyle, StoredRect } from '../shared/types';

export { resolveBackdropBlurFilterSpec };
export type { BlurFilterCssSpec };

export type WindowsBlurExperimentStrategy = 'dwm-acrylic' | 'snapshot-filter';

export function resolveBlurExperimentStrategy(envStrategy = process.env.SUMMON_BLUR_STRATEGY): WindowsBlurExperimentStrategy {
  return envStrategy === 'snapshot-filter' ? 'snapshot-filter' : 'dwm-acrylic';
}

export class BackdropBlurService {
  public readonly strategy: WindowsBlurExperimentStrategy;
  private readonly appliedMaterialByWindow = new WeakMap<BrowserWindow, 'acrylic' | 'none'>();

  constructor(strategy: WindowsBlurExperimentStrategy = resolveBlurExperimentStrategy()) {
    this.strategy = strategy;
  }

  /** Applies native Windows 11 DWM Acrylic material only when changed; no-ops safely on unsupported OSes. */
  public applyNativeMaterial(
    win: BrowserWindow | null,
    style: BackdropBlurStyle,
    intensity: number,
    reduceTransparency: boolean
  ): void {
    if (!win || win.isDestroyed() || process.platform !== 'win32') return;
    if (typeof win.setBackgroundMaterial !== 'function') return;

    const desired: 'acrylic' | 'none' =
      this.strategy === 'dwm-acrylic' && !reduceTransparency && style !== 'none' && intensity > 0.01
        ? 'acrylic'
        : 'none';
    if (this.appliedMaterialByWindow.get(win) === desired) return;
    try {
      win.setBackgroundMaterial(desired);
      this.appliedMaterialByWindow.set(win, desired);
    } catch {
      // Windows 10 or older DWM builds fall back cleanly to renderer CSS scrim
    }
  }

  /**
   * Candidate B (`snapshot-filter`): captures a single monitor frame right at summon time
   * bounded to 40 ms so summon latency stays under the 150 ms budget with zero ongoing polling.
   */
  public async captureSummonSnapshotIfEnabled(
    displayId: number,
    workArea: StoredRect,
    style: BackdropBlurStyle,
    intensity: number,
    reduceTransparency: boolean
  ): Promise<string | null> {
    if (this.strategy !== 'snapshot-filter' || reduceTransparency || style === 'none' || intensity <= 0.01) {
      return null;
    }
    try {
      const thumbSize = {
        width: Math.max(320, Math.min(1280, Math.round(workArea.width / 2))),
        height: Math.max(180, Math.min(720, Math.round(workArea.height / 2))),
      };
      const sources = await Promise.race([
        desktopCapturer.getSources({ types: ['screen'], thumbnailSize: thumbSize }),
        new Promise<null>((resolve) => setTimeout(() => resolve(null), 40)),
      ]);
      if (!sources || sources.length === 0) return null;
      const matched = sources.find((s) => s.display_id === String(displayId)) ?? sources[0];
      if (!matched || matched.thumbnail.isEmpty()) return null;
      return `data:image/jpeg;base64,${matched.thumbnail.toJPEG(72).toString('base64')}`;
    } catch {
      return null;
    }
  }
}
