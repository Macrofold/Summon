import React, { useEffect, useMemo } from 'react';
import { createRoot } from 'react-dom/client';
import '../styles.css';
import { resolveProfileThemeSettings } from '../../shared/types';
import { useCanvasStore } from '../store/useCanvasStore';
import { ThemeProvider } from '../theme/ThemeProvider';
import { SettingsApp } from './SettingsApp';

const SettingsShell: React.FC = () => {
  const settings = useCanvasStore((s) => s.settings);
  const profiles = useCanvasStore((s) => s.profiles);
  const activeProfileId = useCanvasStore((s) => s.activeProfileId);
  const systemColorScheme = useCanvasStore((s) => s.systemColorScheme);
  const reduceTransparency = useCanvasStore((s) => s.reduceTransparency);
  const highContrast = useCanvasStore((s) => s.highContrast);
  const bootstrap = useCanvasStore((s) => s.bootstrap);

  useEffect(() => {
    void bootstrap();
  }, [bootstrap]);

  const themeSettings = useMemo(() => {
    const profile = profiles.find((p) => p.id === activeProfileId) ?? profiles[0];
    return resolveProfileThemeSettings(profile, settings);
  }, [profiles, activeProfileId, settings]);

  return (
    <ThemeProvider
      settings={settings}
      themeSettings={themeSettings}
      systemColorScheme={systemColorScheme}
      reduceTransparency={reduceTransparency}
      highContrast={highContrast}
    >
      <SettingsApp />
    </ThemeProvider>
  );
};

createRoot(document.getElementById('root')!).render(
  <React.StrictMode>
    <SettingsShell />
  </React.StrictMode>
);
