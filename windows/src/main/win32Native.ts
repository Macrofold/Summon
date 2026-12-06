// Injectable Win32 native bridge powered by koffi on Windows with safe no-op stub on non-Windows/tests.
// Covers HWND foreground capture/restore, UIPI elevation detection, SendInput Ctrl+V,
// GetClipboardSequenceNumber, and CreateToolhelp32Snapshot descendant process lookup.

export interface DescendantProcessInfo {
  pid: number;
  parentPid: number;
  exeName: string;
}

export interface CursorAndAltState {
  x: number;
  y: number;
  altDown: boolean;
}

export interface WindowsNativeBridge {
  readonly isNativeWindows: boolean;
  getForegroundWindow(): bigint;
  isWindow(hwnd: bigint): boolean;
  isWindowElevated(hwnd: bigint): boolean;
  restoreForegroundWindow(hwnd: bigint, ownHwnds?: ReadonlySet<bigint>): boolean;
  sendCtrlV(): boolean;
  getClipboardSequenceNumber(): number;
  listDescendantProcesses(rootPid: number): DescendantProcessInfo[];
  /** Optional single-shot process table snapshot used by TerminalManager to share one kernel query across all terminals. */
  snapshotAllProcesses?(): DescendantProcessInfo[];
  /** `EXP08a`: Non-blocking `GetAsyncKeyState` poll for `550 ms` Hold-to-Peek without keyboard hooks. */
  isAcceleratorPhysicallyDown?(vkModifiers: readonly number[], vkKey: number): boolean;
  /** `EXP08a`: Resolves lowercase exe basename (`code.exe`, `cursor.exe`) for pre-paint App Auto-Profile Switching. */
  getForegroundProcessExeName?(hwnd: bigint): string | null;
  /** `EXP08a`: Toggles Win32 `WS_EX_TRANSPARENT | WS_EX_LAYERED` for UIPI-immune Tear-Off Pin Click-Through. */
  setWindowClickThrough?(hwnd: bigint, enabled: boolean): boolean;
  /** `EXP08a`: Returns physical cursor point and `Alt` (`VK_MENU`) physical down state for Click-Through hover unlock. */
  getCursorAndAltState?(): CursorAndAltState;
}

const CONPTY_PLUMBING_EXES = new Set(['conhost.exe', 'openconsole.exe']);

export function createStubWin32Bridge(): WindowsNativeBridge {
  let seq = 1;
  return {
    isNativeWindows: false,
    getForegroundWindow: () => 0n,
    isWindow: () => false,
    isWindowElevated: () => false,
    restoreForegroundWindow: () => false,
    sendCtrlV: () => false,
    getClipboardSequenceNumber: () => seq,
    listDescendantProcesses: () => [],
    isAcceleratorPhysicallyDown: () => false,
    getForegroundProcessExeName: () => null,
    setWindowClickThrough: () => true,
    getCursorAndAltState: () => ({ x: 0, y: 0, altDown: false }),
  };
}

/**
 * Loads `user32.dll`, `kernel32.dll`, and `advapi32.dll` via koffi when running on Windows.
 * Falls back cleanly to a non-crashing stub on macOS/Linux or if koffi fails to load.
 */
export function createWin32NativeBridge(): WindowsNativeBridge {
  if (process.platform !== 'win32') {
    return createStubWin32Bridge();
  }

  try {
    // eslint-disable-next-line @typescript-eslint/no-require-imports
    const koffi = require('koffi') as typeof import('koffi');

    const user32 = koffi.load('user32.dll');
    const kernel32 = koffi.load('kernel32.dll');
    const advapi32 = koffi.load('advapi32.dll');

    // Struct definitions for SendInput on 64-bit Windows (`sizeof(INPUT) === 40` bytes).
    // Win32 `INPUT` contains a union of MOUSEINPUT (32 bytes), KEYBDINPUT (24 bytes), and HARDWAREINPUT (8 bytes).
    // `_pad0: 'uint64'` pads KEYBDINPUT from 24 bytes to 32 bytes so `INPUT_KBD` matches exact C `sizeof(INPUT) = 40`.
    const KEYBDINPUT = koffi.struct('KEYBDINPUT', {
      wVk: 'uint16',
      wScan: 'uint16',
      dwFlags: 'uint32',
      time: 'uint32',
      dwExtraInfo: 'uintptr_t',
      _pad0: 'uint64',
    });

    const INPUT_KBD = koffi.struct('INPUT_KBD', {
      type: 'uint32',
      _align: 'uint32',
      ki: KEYBDINPUT,
    });

    const PROCESSENTRY32W = koffi.struct('PROCESSENTRY32W', {
      dwSize: 'uint32',
      cntUsage: 'uint32',
      th32ProcessID: 'uint32',
      th32DefaultHeapID: 'uintptr_t',
      th32ModuleID: 'uint32',
      cntThreads: 'uint32',
      th32ParentProcessID: 'uint32',
      pcPriClassBase: 'int32',
      dwFlags: 'uint32',
      szExeFile: koffi.array('uint16', 260),
    });

    const GetForegroundWindow = user32.func('uintptr_t __stdcall GetForegroundWindow()');
    const IsWindow = user32.func('int __stdcall IsWindow(uintptr_t hWnd)');
    const SetForegroundWindow = user32.func('int __stdcall SetForegroundWindow(uintptr_t hWnd)');
    const GetWindowThreadProcessId = user32.func(
      'uint32 __stdcall GetWindowThreadProcessId(uintptr_t hWnd, _Out_ uint32 *lpdwProcessId)'
    );
    const GetClipboardSequenceNumber = user32.func('uint32 __stdcall GetClipboardSequenceNumber()');
    const SendInput = user32.func('uint32 __stdcall SendInput(uint32 cInputs, INPUT_KBD *pInputs, int cbSize)');
    const GetAsyncKeyState = user32.func('int16 __stdcall GetAsyncKeyState(int vKey)');
    koffi.struct('POINT', { x: 'int32', y: 'int32' });
    const GetCursorPos = user32.func('int __stdcall GetCursorPos(_Out_ POINT *lpPoint)');
    const GetWindowLongPtrW = user32.func('intptr_t __stdcall GetWindowLongPtrW(uintptr_t hWnd, int nIndex)');
    const SetWindowLongPtrW = user32.func('intptr_t __stdcall SetWindowLongPtrW(uintptr_t hWnd, int nIndex, intptr_t dwNewLong)');

    const OpenProcess = kernel32.func(
      'uintptr_t __stdcall OpenProcess(uint32 dwDesiredAccess, int bInheritHandle, uint32 dwProcessId)'
    );
    const QueryFullProcessImageNameW = kernel32.func(
      'int __stdcall QueryFullProcessImageNameW(uintptr_t hProcess, uint32 dwFlags, _Out_ uint16 *lpExeName, _Inout_ uint32 *lpdwSize)'
    );
    const CloseHandle = kernel32.func('int __stdcall CloseHandle(uintptr_t hObject)');
    const GetLastError = kernel32.func('uint32 __stdcall GetLastError()');
    const CreateToolhelp32Snapshot = kernel32.func(
      'uintptr_t __stdcall CreateToolhelp32Snapshot(uint32 dwFlags, uint32 th32ProcessID)'
    );
    const Process32FirstW = kernel32.func(
      'int __stdcall Process32FirstW(uintptr_t hSnapshot, _Inout_ PROCESSENTRY32W *lppe)'
    );
    const Process32NextW = kernel32.func(
      'int __stdcall Process32NextW(uintptr_t hSnapshot, _Inout_ PROCESSENTRY32W *lppe)'
    );

    const OpenProcessToken = advapi32.func(
      'int __stdcall OpenProcessToken(uintptr_t ProcessHandle, uint32 DesiredAccess, _Out_ uintptr_t *TokenHandle)'
    );
    const GetTokenInformation = advapi32.func(
      'int __stdcall GetTokenInformation(uintptr_t TokenHandle, int TokenInformationClass, _Out_ uint32 *TokenInformation, uint32 TokenInformationLength, _Out_ uint32 *ReturnLength)'
    );

    const PROCESS_QUERY_LIMITED_INFORMATION = 0x1000;
    const TOKEN_QUERY = 0x0008;
    const TOKEN_ELEVATION_CLASS = 20;
    const ERROR_ACCESS_DENIED = 5;
    const INPUT_KEYBOARD = 1;
    const KEYEVENTF_KEYUP = 0x0002;
    const VK_CONTROL = 0x11;
    const VK_V = 0x56;
    const TH32CS_SNAPPROCESS = 0x00000002;
    const INVALID_HANDLE_VALUE = BigInt(process.arch === 'ia32' ? 0xffffffff : '0xffffffffffffffff');
    const inputSize = koffi.sizeof(INPUT_KBD);
    const procEntrySize = koffi.sizeof(PROCESSENTRY32W);

    const decodeWideZ = (chars: number[]): string => {
      let end = chars.indexOf(0);
      if (end < 0) end = chars.length;
      let out = '';
      for (let i = 0; i < end; i++) out += String.fromCharCode(chars[i]);
      return out;
    };

    return {
      isNativeWindows: true,

      getForegroundWindow(): bigint {
        try {
          return BigInt(GetForegroundWindow() as number | bigint);
        } catch {
          return 0n;
        }
      },

      isWindow(hwnd: bigint): boolean {
        if (hwnd === 0n) return false;
        try {
          return Boolean(IsWindow(hwnd));
        } catch {
          return false;
        }
      },

      isWindowElevated(hwnd: bigint): boolean {
        if (hwnd === 0n) return false;
        const pidOut = [0];
        try {
          GetWindowThreadProcessId(hwnd, pidOut);
          const pid = pidOut[0];
          if (!pid) return false;

          const hProc = BigInt(OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, 0, pid) as number | bigint);
          if (hProc === 0n) {
            // ERROR_ACCESS_DENIED (5) indicates UIPI / higher integrity process -> safer to treat as elevated
            return Number(GetLastError()) === ERROR_ACCESS_DENIED;
          }

          let hToken = 0n;
          try {
            const tokenOut: Array<number | bigint> = [0n];
            const okToken = OpenProcessToken(hProc, TOKEN_QUERY, tokenOut);
            if (!okToken) {
              return Number(GetLastError()) === ERROR_ACCESS_DENIED;
            }
            hToken = BigInt(tokenOut[0]);
            const elevatedOut = [0];
            const lenOut = [0];
            const okInfo = GetTokenInformation(hToken, TOKEN_ELEVATION_CLASS, elevatedOut, 4, lenOut);
            return Boolean(okInfo && elevatedOut[0] !== 0);
          } finally {
            if (hToken !== 0n) CloseHandle(hToken);
            CloseHandle(hProc);
          }
        } catch {
          return false;
        }
      },

      restoreForegroundWindow(hwnd: bigint, ownHwnds?: ReadonlySet<bigint>): boolean {
        if (hwnd === 0n) return false;
        if (ownHwnds?.has(hwnd)) return false;
        try {
          if (!IsWindow(hwnd)) return false;
          return Boolean(SetForegroundWindow(hwnd));
        } catch {
          return false;
        }
      },

      sendCtrlV(): boolean {
        try {
          const events = [
            { type: INPUT_KEYBOARD, _align: 0, ki: { wVk: VK_CONTROL, wScan: 0, dwFlags: 0, time: 0, dwExtraInfo: 0, _pad0: 0 } },
            { type: INPUT_KEYBOARD, _align: 0, ki: { wVk: VK_V, wScan: 0, dwFlags: 0, time: 0, dwExtraInfo: 0, _pad0: 0 } },
            { type: INPUT_KEYBOARD, _align: 0, ki: { wVk: VK_V, wScan: 0, dwFlags: KEYEVENTF_KEYUP, time: 0, dwExtraInfo: 0, _pad0: 0 } },
            { type: INPUT_KEYBOARD, _align: 0, ki: { wVk: VK_CONTROL, wScan: 0, dwFlags: KEYEVENTF_KEYUP, time: 0, dwExtraInfo: 0, _pad0: 0 } },
          ];
          const sent = Number(SendInput(events.length, events, inputSize));
          return sent === events.length;
        } catch {
          return false;
        }
      },

      getClipboardSequenceNumber(): number {
        try {
          return Number(GetClipboardSequenceNumber());
        } catch {
          return 0;
        }
      },

      snapshotAllProcesses(): DescendantProcessInfo[] {
        const hSnap = BigInt(CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0) as number | bigint);
        if (hSnap === 0n || hSnap === INVALID_HANDLE_VALUE) return [];

        const all: DescendantProcessInfo[] = [];
        try {
          const entry = {
            dwSize: procEntrySize,
            cntUsage: 0,
            th32ProcessID: 0,
            th32DefaultHeapID: 0,
            th32ModuleID: 0,
            cntThreads: 0,
            th32ParentProcessID: 0,
            pcPriClassBase: 0,
            dwFlags: 0,
            szExeFile: new Array<number>(260).fill(0),
          };
          let ok = Boolean(Process32FirstW(hSnap, entry));
          while (ok) {
            all.push({
              pid: entry.th32ProcessID,
              parentPid: entry.th32ParentProcessID,
              exeName: decodeWideZ(entry.szExeFile),
            });
            ok = Boolean(Process32NextW(hSnap, entry));
          }
        } catch {
          return [];
        } finally {
          CloseHandle(hSnap);
        }
        return all;
      },

      listDescendantProcesses(rootPid: number): DescendantProcessInfo[] {
        if (rootPid <= 0) return [];
        const all = this.snapshotAllProcesses!();
        return collectDescendants(rootPid, all);
      },

      isAcceleratorPhysicallyDown(vkModifiers: readonly number[], vkKey: number): boolean {
        try {
          if ((GetAsyncKeyState(vkKey) & 0x8000) !== 0) return true;
          if (vkModifiers.length === 0) return false;
          return vkModifiers.every((vk) => (GetAsyncKeyState(vk) & 0x8000) !== 0);
        } catch {
          return false;
        }
      },

      getForegroundProcessExeName(hwnd: bigint): string | null {
        if (hwnd === 0n) return null;
        try {
          const pidOut = [0];
          GetWindowThreadProcessId(hwnd, pidOut);
          const pid = pidOut[0];
          if (!pid) return null;
          const hProc = BigInt(OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, 0, pid) as number | bigint);
          if (hProc === 0n) return null;
          try {
            const buf = new Array<number>(520).fill(0);
            const lenOut = [520];
            if (!QueryFullProcessImageNameW(hProc, 0, buf, lenOut)) return null;
            const fullPath = decodeWideZ(buf.slice(0, lenOut[0]));
            const base = fullPath.split(/[\\/]/).pop()?.trim().toLowerCase() ?? '';
            return base || null;
          } finally {
            CloseHandle(hProc);
          }
        } catch {
          return null;
        }
      },

      setWindowClickThrough(hwnd: bigint, enabled: boolean): boolean {
        if (hwnd === 0n) return false;
        try {
          const GWL_EXSTYLE = -20;
          const WS_EX_TRANSPARENT = 0x00000020n;
          const WS_EX_LAYERED = 0x00080000n;
          const current = BigInt(GetWindowLongPtrW(hwnd, GWL_EXSTYLE) as number | bigint);
          const next = enabled
            ? current | WS_EX_TRANSPARENT | WS_EX_LAYERED
            : current & ~WS_EX_TRANSPARENT;
          SetWindowLongPtrW(hwnd, GWL_EXSTYLE, next);
          return true;
        } catch {
          return false;
        }
      },

      getCursorAndAltState(): CursorAndAltState {
        try {
          const pt = { x: 0, y: 0 };
          GetCursorPos(pt);
          const altDown = (GetAsyncKeyState(0x12) & 0x8000) !== 0; // VK_MENU
          return { x: pt.x, y: pt.y, altDown };
        } catch {
          return { x: 0, y: 0, altDown: false };
        }
      },
    };
  } catch {
    return createStubWin32Bridge();
  }
}

/** Reads an Electron `BrowserWindow`'s native HWND cleanly across 64-bit & 32-bit platforms. */
export function readNativeWindowHandle(
  win: { isDestroyed(): boolean; getNativeWindowHandle(): Buffer } | null | undefined
): bigint {
  if (!win || win.isDestroyed()) return 0n;
  try {
    const buf = win.getNativeWindowHandle();
    if (buf.byteLength >= 8) return buf.readBigUInt64LE(0);
    if (buf.byteLength >= 4) return BigInt(buf.readUInt32LE(0));
  } catch {
    // Ignore on unsupported platforms
  }
  return 0n;
}

/** Builds a parentPid -> children map once per kernel snapshot so multi-terminal polls stay O(P). */
export function buildProcessChildrenIndex(
  allProcesses: readonly DescendantProcessInfo[]
): Map<number, DescendantProcessInfo[]> {
  const childrenByParent = new Map<number, DescendantProcessInfo[]>();
  for (const proc of allProcesses) {
    let list = childrenByParent.get(proc.parentPid);
    if (!list) {
      list = [];
      childrenByParent.set(proc.parentPid, list);
    }
    list.push(proc);
  }
  return childrenByParent;
}

export function collectDescendantsFromIndex(
  rootPid: number,
  childrenByParent: ReadonlyMap<number, readonly DescendantProcessInfo[]>
): DescendantProcessInfo[] {
  const descendants: DescendantProcessInfo[] = [];
  const visited = new Set<number>([rootPid]);
  const queue: number[] = [rootPid];
  let head = 0;

  while (head < queue.length) {
    const parent = queue[head++];
    const children = childrenByParent.get(parent);
    if (!children) continue;
    for (const child of children) {
      if (visited.has(child.pid)) continue;
      visited.add(child.pid);
      queue.push(child.pid);
      if (!CONPTY_PLUMBING_EXES.has(child.exeName.toLowerCase())) {
        descendants.push(child);
      }
    }
  }
  return descendants;
}

/**
 * Pure helper walking a process snapshot for descendants of `rootPid`, excluding ConPTY plumbing.
 * Exported so unit tests can verify descendant filtering on macOS/Linux/Windows alike.
 */
export function collectDescendants(
  rootPid: number,
  allProcesses: readonly DescendantProcessInfo[]
): DescendantProcessInfo[] {
  return collectDescendantsFromIndex(rootPid, buildProcessChildrenIndex(allProcesses));
}
