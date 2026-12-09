// Unified Layer 7 Canvas Element Inspector dispatcher (Cards, Spatial Zones, and future elements).

import React from 'react';
import { useCanvasStore } from '../../store/useCanvasStore';
import { CardEditorModal } from '../CardEditorModal';
import { ZoneInspectorContent } from './ZoneInspectorContent';

export const CanvasInspectorModal: React.FC = () => {
  const editingTarget = useCanvasStore((s) => s.editingTarget);
  if (!editingTarget) return null;

  if (editingTarget.kind === 'zone') {
    return <ZoneInspectorContent zoneId={editingTarget.zoneId} />;
  }
  return <CardEditorModal />;
};
