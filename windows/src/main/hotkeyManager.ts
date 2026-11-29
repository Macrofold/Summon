// Global shortcut manager for Windows (default Control+Space) with conflict detection and 1-click alternates.

import { globalShortcut } from 'electron';
import { HotkeyRegistrationStatus } from '../shared/ipcContract';
import { DEFAULT_WINDOWS_ACCELERATOR } from '../shared/types';

export const SUGGESTED_HOTKEY_ALTERNATES: readonly string[] = [
  'Alt+Space',
  'Control+Shift+Space',
  'Control+Alt+S',
  'Control+Space',
];

export class HotkeyManager {
  private currentAccelerator: string = DEFAULT_WINDOWS_ACCELERATOR;
  private isRegistered = false;
  private conflictMessage: string | null = null;
  private readonly onTrigger: () => void;

  constructor(onTrigger: () => void) {
    this.onTrigger = onTrigger;
  }

  public getStatus(): HotkeyRegistrationStatus {
    return {
      accelerator: this.currentAccelerator,
      registered: this.isRegistered,
      conflictMessage: this.conflictMessage,
      suggestedAlternates: SUGGESTED_HOTKEY_ALTERNATES.filter((a) => a !== this.currentAccelerator),
    };
  }

  public register(accelerator: string): HotkeyRegistrationStatus {
    const cleaned = accelerator.trim() || DEFAULT_WINDOWS_ACCELERATOR;
    const prevAccel = this.currentAccelerator;
    const prevRegistered = this.isRegistered;

    if (prevRegistered && prevAccel === cleaned && globalShortcut.isRegistered(cleaned)) {
      this.conflictMessage = null;
      return this.getStatus();
    }

    if (prevRegistered && prevAccel) {
      try {
        globalShortcut.unregister(prevAccel);
      } catch {
        // Ignore
      }
    }

    try {
      const ok = globalShortcut.register(cleaned, this.onTrigger);
      if (ok) {
        this.currentAccelerator = cleaned;
        this.isRegistered = true;
        this.conflictMessage = null;
        return this.getStatus();
      }
    } catch {
      // Fall through to conflict handling
    }

    // Registration failed (likely claimed by PowerToys, IME, or another launcher); restore previous if different
    this.isRegistered = false;
    this.conflictMessage = `“${cleaned}” is already in use by another app or Windows shortcut. Pick an alternate below or click the tray icon.`;
    if (prevRegistered && prevAccel && prevAccel !== cleaned) {
      try {
        if (globalShortcut.register(prevAccel, this.onTrigger)) {
          this.currentAccelerator = prevAccel;
          this.isRegistered = true;
        }
      } catch {
        // Leave unregistered with conflict message
      }
    } else {
      this.currentAccelerator = cleaned;
    }

    return this.getStatus();
  }

  public unregisterAll(): void {
    try {
      globalShortcut.unregisterAll();
    } catch {
      // Ignore during shutdown
    }
    this.isRegistered = false;
  }
}
