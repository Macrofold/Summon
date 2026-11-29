import React, { useEffect } from 'react';
import { createRoot } from 'react-dom/client';
import '../styles.css';
import { useCanvasStore } from '../store/useCanvasStore';
import { ThemeProvider } from '../theme/ThemeProvider';
import { OverlayRoot } from './OverlayRoot';

const OverlayShell: React.FC = () => {
  const settings = useCanvasStore((s) => s.settings);
  const systemColorScheme = useCanvasStore((s) => s.systemColorScheme);
  const bootstrap = useCanvasStore((s) => s.bootstrap);

  useEffect(() => {
    void bootstrap();
  }, [bootstrap]);

  return (
    <ThemeProvider settings={settings} systemColorScheme={systemColorScheme}>
      <OverlayRoot />
    </ThemeProvider>
  );
};

createRoot(document.getElementById('root')!).render(
  <React.StrictMode>
    <OverlayShell />
  </React.StrictMode>
);
