// Curated 25-app Cross-Platform Catalog (`EXP08a`) — 1:1 mirror of Summon/Engine/CrossPlatformAppCatalog.swift.

import { AppBindingRule, Profile } from './types';

export const CROSS_PLATFORM_APP_CATALOG: readonly AppBindingRule[] = [
  { canonicalAppId: 'cursor', macBundleIds: ['com.todesktop.230313mzl4w4u92'], windowsExeNames: ['cursor.exe'], displayName: 'Cursor' },
  { canonicalAppId: 'vscode', macBundleIds: ['com.microsoft.VSCode', 'com.microsoft.VSCodeInsiders'], windowsExeNames: ['code.exe', 'code - insiders.exe'], displayName: 'VS Code' },
  { canonicalAppId: 'xcode', macBundleIds: ['com.apple.dt.Xcode'], windowsExeNames: [], displayName: 'Xcode' },
  { canonicalAppId: 'figma', macBundleIds: ['com.figma.Desktop'], windowsExeNames: ['figma.exe'], displayName: 'Figma' },
  { canonicalAppId: 'chrome', macBundleIds: ['com.google.Chrome'], windowsExeNames: ['chrome.exe'], displayName: 'Google Chrome' },
  { canonicalAppId: 'safari', macBundleIds: ['com.apple.Safari'], windowsExeNames: [], displayName: 'Safari' },
  { canonicalAppId: 'arc', macBundleIds: ['company.thebrowser.Browser'], windowsExeNames: ['arc.exe'], displayName: 'Arc' },
  { canonicalAppId: 'firefox', macBundleIds: ['org.mozilla.firefox'], windowsExeNames: ['firefox.exe'], displayName: 'Firefox' },
  { canonicalAppId: 'slack', macBundleIds: ['com.tinyspeck.slackmacgap'], windowsExeNames: ['slack.exe'], displayName: 'Slack' },
  { canonicalAppId: 'discord', macBundleIds: ['com.hnc.Discord'], windowsExeNames: ['discord.exe'], displayName: 'Discord' },
  { canonicalAppId: 'zoom', macBundleIds: ['us.zoom.xos'], windowsExeNames: ['zoom.exe'], displayName: 'Zoom' },
  { canonicalAppId: 'teams', macBundleIds: ['com.microsoft.teams2', 'com.microsoft.teams'], windowsExeNames: ['ms-teams.exe', 'teams.exe'], displayName: 'Microsoft Teams' },
  { canonicalAppId: 'notion', macBundleIds: ['notion.id'], windowsExeNames: ['notion.exe'], displayName: 'Notion' },
  { canonicalAppId: 'linear', macBundleIds: ['com.linear'], windowsExeNames: ['linear.exe'], displayName: 'Linear' },
  { canonicalAppId: 'obsidian', macBundleIds: ['md.obsidian'], windowsExeNames: ['obsidian.exe'], displayName: 'Obsidian' },
  { canonicalAppId: 'terminal', macBundleIds: ['com.apple.Terminal'], windowsExeNames: ['windowsterminal.exe', 'wt.exe'], displayName: 'Terminal' },
  { canonicalAppId: 'iterm', macBundleIds: ['com.googlecode.iterm2'], windowsExeNames: ['windowsterminal.exe'], displayName: 'iTerm2' },
  { canonicalAppId: 'warp', macBundleIds: ['dev.warp.Warp-Stable'], windowsExeNames: ['warp.exe'], displayName: 'Warp' },
  { canonicalAppId: 'ghostty', macBundleIds: ['com.mitchellh.ghostty'], windowsExeNames: ['ghostty.exe'], displayName: 'Ghostty' },
  { canonicalAppId: 'postman', macBundleIds: ['com.postmanlabs.mac'], windowsExeNames: ['postman.exe'], displayName: 'Postman' },
  { canonicalAppId: 'docker', macBundleIds: ['com.docker.docker'], windowsExeNames: ['docker desktop.exe'], displayName: 'Docker Desktop' },
  { canonicalAppId: 'finder', macBundleIds: ['com.apple.finder'], windowsExeNames: ['explorer.exe'], displayName: 'Finder / Explorer' },
  { canonicalAppId: 'mail', macBundleIds: ['com.apple.mail'], windowsExeNames: ['olk.exe', 'outlook.exe'], displayName: 'Mail / Outlook' },
  { canonicalAppId: 'notes', macBundleIds: ['com.apple.Notes'], windowsExeNames: ['onenote.exe'], displayName: 'Notes' },
  { canonicalAppId: 'spotify', macBundleIds: ['com.spotify.client'], windowsExeNames: ['spotify.exe'], displayName: 'Spotify' },
];

export function buildWindowsExeProfileIndex(
  profiles: readonly Profile[]
): Map<string, { profileId: string; displayName: string }> {
  const map = new Map<string, { profileId: string; displayName: string }>();
  const sorted = [...profiles].sort((a, b) => a.creationOrder - b.creationOrder);
  for (const profile of sorted) {
    for (const rule of profile.appBindings ?? []) {
      for (const exe of rule.windowsExeNames ?? []) {
        const key = exe.trim().toLowerCase();
        if (key && !map.has(key)) {
          map.set(key, { profileId: profile.id, displayName: rule.displayName });
        }
      }
    }
  }
  return map;
}

/** Parses an Electron accelerator string (e.g. `Control+Space`) into Win32 VK modifier and key codes for `GetAsyncKeyState`. */
export function parseAcceleratorToWin32Vks(accelerator: string): { vkModifiers: number[]; vkKey: number } {
  const parts = accelerator
    .split('+')
    .map((p) => p.trim().toLowerCase())
    .filter(Boolean);
  const vkModifiers: number[] = [];
  let vkKey = 0x20; // VK_SPACE default

  for (const p of parts) {
    if (p === 'control' || p === 'ctrl' || p === 'commandorcontrol') {
      vkModifiers.push(0x11); // VK_CONTROL
    } else if (p === 'alt' || p === 'option') {
      vkModifiers.push(0x12); // VK_MENU
    } else if (p === 'shift') {
      vkModifiers.push(0x10); // VK_SHIFT
    } else if (p === 'super' || p === 'meta' || p === 'cmd' || p === 'command') {
      vkModifiers.push(0x5b); // VK_LWIN
    } else if (p === 'space') {
      vkKey = 0x20;
    } else if (p.length === 1) {
      const code = p.toUpperCase().charCodeAt(0);
      if ((code >= 0x41 && code <= 0x5a) || (code >= 0x30 && code <= 0x39)) {
        vkKey = code;
      }
    } else if (/^f([1-9]|1[0-2])$/.test(p)) {
      const n = Number.parseInt(p.slice(1), 10);
      vkKey = 0x6f + n; // VK_F1 = 0x70
    }
  }
  return { vkModifiers, vkKey };
}
