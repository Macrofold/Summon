import React, { useEffect } from 'react';
import { createRoot } from 'react-dom/client';
import '../styles.css';
import { useCanvasStore } from '../store/useCanvasStore';
import { ThemeProvider } from '../theme/ThemeProvider';
import { OverlayRoot } from './OverlayRoot';
import { PinnedCardWindow } from './PinnedCardWindow';

const pinnedCardId = new URLSearchParams(window.location.search).get('pinnedCardId');

const OverlayShell: React.FC = () => {
  const settings = useCanvasStore((s) => s.settings);
  const systemColorScheme = useCanvasStore((s) => s.systemColorScheme);
  const reduceTransparency = useCanvasStore((s) => s.reduceTransparency);
  const highContrast = useCanvasStore((s) => s.highContrast);
  const bootstrap = useCanvasStore((s) => s.bootstrap);

  useEffect(() => {
    void bootstrap();
  }, [bootstrap]);

  return (
    <ThemeProvider
      settings={settings}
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
