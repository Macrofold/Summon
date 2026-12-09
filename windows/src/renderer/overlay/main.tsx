import React, { useEffect, useMemo } from 'react';
import { createRoot } from 'react-dom/client';
import '../styles.css';
import { resolveProfileThemeSettings } from '../../shared/types';
import { useCanvasStore } from '../store/useCanvasStore';
import { ThemeProvider } from '../theme/ThemeProvider';
import { OverlayRoot } from './OverlayRoot';
import { PinnedCardWindow } from './PinnedCardWindow';

const pinnedCardId = new URLSearchParams(window.location.search).get('pinnedCardId');

const OverlayShell: React.FC = () => {
  const settings = useCanvasStore((s) => s.settings);
  const profiles = useCanvasStore((s) => s.profiles);
  const activeProfileId = useCanvasStore((s) => s.activeProfileId);
  const pinnedOwnerProfileId = useCanvasStore((s) =>
    pinnedCardId ? s.cardsById[pinnedCardId]?.profileId ?? null : null
  );
  const systemColorScheme = useCanvasStore((s) => s.systemColorScheme);
  const reduceTransparency = useCanvasStore((s) => s.reduceTransparency);
  const highContrast = useCanvasStore((s) => s.highContrast);
  const bootstrap = useCanvasStore((s) => s.bootstrap);

  useEffect(() => {
    void bootstrap();
  }, [bootstrap]);

  const targetProfileId = pinnedOwnerProfileId ?? activeProfileId;
  const themeSettings = useMemo(() => {
    const profile = profiles.find((p) => p.id === targetProfileId) ?? profiles[0];
    return resolveProfileThemeSettings(profile, settings);
  }, [profiles, targetProfileId, settings]);

  return (
    <ThemeProvider
      settings={settings}
      themeSettings={themeSettings}
      systemColorScheme={systemColorScheme}
      reduceTransparency={reduceTransparency}
      highContrast={highContrast}
    >
      {pinnedCardId ? <PinnedCardWindow cardId={pinnedCardId} /> : <OverlayRoot />}
    </ThemeProvider>
  );
};

createRoot(document.getElementById('root')!).render(
  <React.StrictMode>
    <OverlayShell />
  </React.StrictMode>
);
