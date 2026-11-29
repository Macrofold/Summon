// 10-layer Floating Spatial HUD Overlay Root with isolated Shift-snap <canvas>, hover description popover,
// live Escape & Shift tracking, Expanded Browser chrome, modals, and deletion/clear-data confirmations.

import React, { useEffect, useMemo, useRef } from 'react';
import {
  GRID_SPACING,
  adaptedCardFrame,
  floatingDescriptionFrame,
} from '../../shared/geometryAdapter';
import { directParentsOf } from '../../shared/referenceGraph';
import { resolveBackdropScrimCss } from '../../shared/themes';
import { ExportModal, ImportPreviewModal } from '../components/ExchangeModals';
import { useCanvasStore } from '../store/useCanvasStore';
import { useResolvedTheme } from '../theme/ThemeProvider';
import { CardEditorModal } from './CardEditorModal';
import { CardTypePickerModal } from './CardTypePickerModal';
import { DedicatedCard } from './DedicatedCard';
import { ExpandedBrowserChrome } from './ExpandedBrowserChrome';
import { MasterListPanel } from './MasterListPanel';
import { ProfileModals } from './ProfileModals';

/** Isolated HTML5 <canvas> layer for 16-pt Shift grid dots & crosshair (zero React card re-renders!). */
const ShiftGridCanvasLayer: React.FC = () => {
  const shiftHeld = useCanvasStore((s) => s.shiftHeld);
  const activeSnapGuide = useCanvasStore((s) => s.activeSnapGuide);
  const usableSize = useCanvasStore((s) => s.usableSize);
  const resolved = useResolvedTheme();
  const canvasRef = useRef<HTMLCanvasElement | null>(null);

  const visible = shiftHeld || activeSnapGuide !== null;

  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas || !visible) return;
    const dpr = window.devicePixelRatio || 1;
    canvas.width = Math.max(1, Math.round(usableSize.width * dpr));
    canvas.height = Math.max(1, Math.round(usableSize.height * dpr));
    const ctx = canvas.getContext('2d');
    if (!ctx) return;

    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, usableSize.width, usableSize.height);

    // Subtle 16-pt grid dots
    ctx.fillStyle = resolved.palette.gridDotHex;
    ctx.globalAlpha = 0.28;
    for (let x = GRID_SPACING; x < usableSize.width; x += GRID_SPACING) {
      for (let y = GRID_SPACING; y < usableSize.height; y += GRID_SPACING) {
        ctx.fillRect(x - 0.75, y - 0.75, 1.5, 1.5);
      }
    }

    // Active crosshair on snapped edge/corner
    if (activeSnapGuide) {
      ctx.strokeStyle = resolved.palette.accentHex;
      ctx.globalAlpha = 0.65;
      ctx.lineWidth = 1;
      ctx.beginPath();
      ctx.moveTo(activeSnapGuide.x + 0.5, 0);
      ctx.lineTo(activeSnapGuide.x + 0.5, usableSize.height);
      ctx.moveTo(0, activeSnapGuide.y + 0.5);
      ctx.lineTo(usableSize.width, activeSnapGuide.y + 0.5);
      ctx.stroke();
    }
  }, [visible, activeSnapGuide, usableSize.width, usableSize.height, resolved.palette]);

  if (!visible) return null;
  return (
    <canvas
      ref={canvasRef}
      style={{
        position: 'fixed',
        inset: 0,
        width: '100%',
        height: '100%',
        pointerEvents: 'none',
        zIndex: 50,
      }}
    />
  );
};

export const OverlayRoot: React.FC = () => {
  const isOverlayVisible = useCanvasStore((s) => s.isOverlayVisible);
  const reducedMotion = useCanvasStore((s) => s.reducedMotion);
  const usableSize = useCanvasStore((s) => s.usableSize);
  const activeProfileId = useCanvasStore((s) => s.activeProfileId);
  const profiles = useCanvasStore((s) => s.profiles);
  const cardsById = useCanvasStore((s) => s.cardsById);
  const settings = useCanvasStore((s) => s.settings);
  const health = useCanvasStore((s) => s.health);
  const hoveredCardId = useCanvasStore((s) => s.hoveredCardId);
  const editingCardId = useCanvasStore((s) => s.editingCardId);
  const cardTypePickerOpen = useCanvasStore((s) => s.cardTypePickerOpen);
  const profileModalOpen = useCanvasStore((s) => s.profileModalOpen);
  const exportModalScope = useCanvasStore((s) => s.exportModalScope);
  const importModalPayload = useCanvasStore((s) => s.importModalPayload);
  const deleteConfirmCardId = useCanvasStore((s) => s.deleteConfirmCardId);
  const browserStatesByCardId = useCanvasStore((s) => s.browserStatesByCardId);
  const browserSnapshotsByCardId = useCanvasStore((s) => s.browserSnapshotsByCardId);
  const browserHistoryOpenByCardId = useCanvasStore((s) => s.browserHistoryOpenByCardId);
  const browserClearConfirmCardId = useCanvasStore((s) => s.browserClearConfirmCardId);
  const bannerToast = useCanvasStore((s) => s.bannerToast);

  const setShiftHeld = useCanvasStore((s) => s.setShiftHeld);
  const handleEscapeKey = useCanvasStore((s) => s.handleEscapeKey);
  const setExportModalScope = useCanvasStore((s) => s.setExportModalScope);
  const setImportModalPayload = useCanvasStore((s) => s.setImportModalPayload);
  const setDeleteConfirmCardId = useCanvasStore((s) => s.setDeleteConfirmCardId);
  const setBrowserClearConfirmCardId = useCanvasStore((s) => s.setBrowserClearConfirmCardId);
  const closeCardEditor = useCanvasStore((s) => s.closeCardEditor);
  const mutate = useCanvasStore((s) => s.mutate);
  const showToast = useCanvasStore((s) => s.showToast);

  const resolvedTheme = useResolvedTheme();

  // Global Shift & 11-tier Escape keyboard listeners
  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Shift') {
        setShiftHeld(true);
      } else if (e.key === 'Escape') {
        if (handleEscapeKey()) {
          e.preventDefault();
          e.stopPropagation();
        }
      }
    };
    const onKeyUp = (e: KeyboardEvent) => {
      if (e.key === 'Shift') {
        setShiftHeld(false);
      }
    };
    const onWindowBlur = () => {
      setShiftHeld(false);
    };
    window.addEventListener('keydown', onKeyDown, true);
    window.addEventListener('keyup', onKeyUp, true);
    window.addEventListener('blur', onWindowBlur);
    return () => {
      window.removeEventListener('keydown', onKeyDown, true);
      window.removeEventListener('keyup', onKeyUp, true);
      window.removeEventListener('blur', onWindowBlur);
    };
  }, [setShiftHeld, handleEscapeKey]);

  const visibleCardIds = useMemo(() => {
    return Object.values(cardsById)
      .filter((c) => c.profileId === activeProfileId && c.isDedicatedVisible)
      .map((c) => c.id);
  }, [cardsById, activeProfileId]);

  const expandedBrowsers = useMemo(() => {
    return Object.values(browserStatesByCardId).filter(
      (b) => b.isExpanded && cardsById[b.cardId]?.profileId === activeProfileId
    );
  }, [browserStatesByCardId, cardsById, activeProfileId]);

  const isAnyModalOccludingBrowsers = Boolean(
    editingCardId ||
      cardTypePickerOpen ||
      profileModalOpen ||
      exportModalScope ||
      importModalPayload ||
      deleteConfirmCardId ||
      browserClearConfirmCardId ||
      Object.values(browserHistoryOpenByCardId).some(Boolean)
  );

  const hoveredCard = hoveredCardId ? cardsById[hoveredCardId] : undefined;
  const hoverPopoverFrame = useMemo(() => {
    if (!hoveredCard || !hoveredCard.cardDescription.trim()) return null;
    const cardRect = adaptedCardFrame(hoveredCard.frame, usableSize);
    return floatingDescriptionFrame(cardRect, { width: Math.max(240, cardRect.width), height: 76 }, usableSize);
  }, [hoveredCard, usableSize]);

  const deleteConfirmCard = deleteConfirmCardId ? cardsById[deleteConfirmCardId] : undefined;
  const deleteBacklinks = useMemo(() => {
    if (!deleteConfirmCard) return [];
    return directParentsOf(deleteConfirmCard.id, deleteConfirmCard.profileId, Object.values(cardsById));
  }, [deleteConfirmCard, cardsById]);

  const activeProfileName = profiles.find((p) => p.id === activeProfileId)?.name ?? 'Profile';
  const scrimCss = resolveBackdropScrimCss(
    resolvedTheme,
    settings.backdropTintLight,
    settings.backdropTintDark
  );

  return (
    <div
      className={`overlay-root${isOverlayVisible ? ' is-visible' : ''}${reducedMotion ? ' reduced-motion' : ''}`}
    >
      {/* Layer 1: Backdrop Scrim (>= 1% alpha floor guarantees click-to-dismiss hit testing) */}
      <div
        style={{
          position: 'fixed',
          inset: 0,
          background: scrimCss,
          zIndex: 10,
        }}
        onPointerDown={() => {
          void window.summon.hideOverlay({ restoreFocus: true, fastFade: false });
        }}
      />

      {/* Layer 2: Isolated Shift-to-Grid Canvas */}
      <ShiftGridCanvasLayer />

      {/* Layer 3: Visible Dedicated Cards */}
      {visibleCardIds.map((cardId) => (
        <DedicatedCard key={cardId} cardId={cardId} />
      ))}

      {/* Layer 4: Hover Description Popover */}
      {hoverPopoverFrame && hoveredCard && !editingCardId && (
        <div
          className="summon-panel"
          style={{
            position: 'fixed',
            left: hoverPopoverFrame.x,
            top: hoverPopoverFrame.y,
            width: hoverPopoverFrame.width,
            padding: '8px 10px',
            zIndex: 310,
            pointerEvents: 'none',
            fontSize: 12,
            lineHeight: 1.4,
            color: 'var(--text-primary)',
          }}
        >
          {hoveredCard.cardDescription}
        </div>
      )}

      {/* Layer 5: Floating Master List Panel */}
      <MasterListPanel />

      {/* Layer 6: Expanded Browser Card Windows */}
      {expandedBrowsers.map((bs) => {
        const card = cardsById[bs.cardId];
        if (!card) return null;
        return (
          <ExpandedBrowserChrome
            key={bs.cardId}
            card={card}
            browserState={bs}
            occludedSnapshot={browserSnapshotsByCardId[bs.cardId]}
            isOccluded={isAnyModalOccludingBrowsers}
          />
        );
      })}

      {/* Layer 7: Shared Card Editor Modal */}
      {editingCardId && <CardEditorModal />}

      {/* Layer 8: Card Type Picker & Profile Modals */}
      {cardTypePickerOpen && <CardTypePickerModal />}
      {profileModalOpen && <ProfileModals />}

      {/* Layer 9: Exchange Modals & Destructive Confirmations */}
      {exportModalScope && (
        <ExportModal
          scope={exportModalScope}
          profileName={
            exportModalScope.kind === 'profile'
              ? profiles.find((p) => p.id === exportModalScope.profileId)?.name
              : undefined
          }
          onClose={() => setExportModalScope(null)}
          onExported={(fp) => showToast(`Exported to ${fp}`, 'info')}
        />
      )}

      {importModalPayload && (
        <ImportPreviewModal
          payload={importModalPayload}
          currentProfileCount={profiles.length}
          currentCardCount={Object.keys(cardsById).length}
          activeProfileName={activeProfileName}
          onClose={() => setImportModalPayload(null)}
          onCommitted={(res) =>
            showToast(
              `Imported ${res.importedCardCount} cards (${res.importedImageCount} images).`,
              'info'
            )
          }
        />
      )}

      {deleteConfirmCard && (
        <div
          style={{
            position: 'fixed',
            inset: 0,
            zIndex: 970,
            background: 'rgba(0,0,0,0.48)',
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
          }}
          onMouseDown={(e) => {
            if (e.target === e.currentTarget) setDeleteConfirmCardId(null);
          }}
        >
          <div className="summon-panel" style={{ width: 400, padding: 18, display: 'flex', flexDirection: 'column', gap: 12 }}>
            <div style={{ fontWeight: 700, fontSize: 14.5 }}>
              Delete “{deleteConfirmCard.title}”?
            </div>
            <div style={{ fontSize: 12.5, color: 'var(--text-secondary)' }}>
              This card is currently referenced via <code>@</code> inside {deleteBacklinks.length}{' '}
              {deleteBacklinks.length === 1 ? 'other card' : 'other cards'}:{' '}
              {deleteBacklinks.map((b) => `“${b.parentCard.title}”`).join(', ')}. Deleting it will remove those reference pills.
            </div>
            <div style={{ display: 'flex', justifyContent: 'flex-end', gap: 8 }}>
              <button type="button" className="summon-btn" onClick={() => setDeleteConfirmCardId(null)}>
                Cancel
              </button>
              <button
                type="button"
                className="summon-btn danger"
                onClick={async () => {
                  await mutate({
                    type: 'deleteCard',
                    cardId: deleteConfirmCard.id,
                    forceRemoveReferences: true,
                  });
                  setDeleteConfirmCardId(null);
                  closeCardEditor();
                }}
              >
                Delete &amp; Remove References
              </button>
            </div>
          </div>
        </div>
      )}

      {browserClearConfirmCardId && (
        <div
          style={{
            position: 'fixed',
            inset: 0,
            zIndex: 970,
            background: 'rgba(0,0,0,0.48)',
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
          }}
          onMouseDown={(e) => {
            if (e.target === e.currentTarget) setBrowserClearConfirmCardId(null);
          }}
        >
          <div className="summon-panel" style={{ width: 400, padding: 18, display: 'flex', flexDirection: 'column', gap: 12 }}>
            <div style={{ fontWeight: 700, fontSize: 14.5 }}>Clear Browser Cookies &amp; Storage?</div>
            <div style={{ fontSize: 12.5, color: 'var(--text-secondary)' }}>
              This signs you out of all websites opened inside Summon Browser cards and clears cached site data.
              Your cards, snippets, and saved Home URLs will not be affected.
            </div>
            <div style={{ display: 'flex', justifyContent: 'flex-end', gap: 8 }}>
              <button
                type="button"
                className="summon-btn"
                onClick={() => setBrowserClearConfirmCardId(null)}
              >
                Cancel
              </button>
              <button
                type="button"
                className="summon-btn danger"
                onClick={async () => {
                  setBrowserClearConfirmCardId(null);
                  await window.summon.browserClearData();
                }}
              >
                Clear Browsing Data
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Layer 10: Health Banner & Transient Toast */}
      {health.status !== 'healthy' && health.message && (
        <div
          className="summon-panel"
          style={{
            position: 'fixed',
            top: 12,
            left: '50%',
            transform: 'translateX(-50%)',
            padding: '7px 14px',
            zIndex: 980,
            borderColor: '#f59e0b',
            fontSize: 12,
          }}
        >
          {health.message}
        </div>
      )}

      {bannerToast && (
        <div
          className="summon-panel"
          style={{
            position: 'fixed',
            bottom: 24,
            left: '50%',
            transform: 'translateX(-50%)',
            padding: '8px 16px',
            zIndex: 990,
            borderColor: bannerToast.tone === 'error' ? '#ef4444' : 'var(--accent)',
            fontSize: 12.5,
            fontWeight: 500,
          }}
        >
          {bannerToast.message}
        </div>
      )}
    </div>
  );
};
