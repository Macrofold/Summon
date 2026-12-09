// 10-layer Floating Spatial HUD Overlay Root with isolated Shift-snap <canvas>, hover description popover,
// live Escape & Shift tracking, Expanded Browser chrome, modals, and deletion/clear-data confirmations.

import React, { useEffect, useMemo, useState } from 'react';
import {
  adaptedCardFrame,
  floatingDescriptionFrame,
} from '../../shared/geometryAdapter';
import {
  resolveBackdropBlurFilterSpec,
  resolveBackdropScrimCss,
} from '../../shared/themes';
import { ExportModal, ImportPreviewModal } from '../components/ExchangeModals';
import { IconGlyph } from '../components/IconGlyph';
import { WorkspaceTrashPanel } from '../components/SyncAndHistoryViews';
import { ThemeStudio, ThemeStudioRoute } from '../components/ThemeStudio';
import { getSortedBacklinksForCard, useCanvasStore } from '../store/useCanvasStore';
import { useResolvedTheme } from '../theme/ThemeProvider';
import { CardEditorModal } from './CardEditorModal';
import { CardTypePickerModal } from './CardTypePickerModal';
import { DedicatedCard } from './DedicatedCard';
import { ExpandedBrowserChrome } from './ExpandedBrowserChrome';
import { ExpandedTerminalWindow } from './ExpandedTerminalWindow';
import { InlineMergeTagFillerModal } from './InlineMergeTagFillerModal';
import { MasterListPanel } from './MasterListPanel';
import { ProfileModals } from './ProfileModals';
import { OnboardingModal } from './OnboardingModal';
import { QuickJumpModal } from './QuickJumpModal';
import { AITaskResultWindow } from './ai/AITaskResultWindow';
import { AIQuickChatWindow } from './ai/AIQuickChatWindow';
import { SpatialZonesLayer } from './cards/SpatialZonesLayer';

/** Isolated HUD Theme Studio popover whose dimensions expand per route (Overview -> Edit -> Browse). */
const ThemePopoverOverlay: React.FC<{ onClose: () => void }> = ({ onClose }) => {
  const [route, setRoute] = useState<ThemeStudioRoute>('overview');
  const width =
    route === 'browse'
      ? 'min(840px, 94vw)'
      : route === 'edit'
      ? 'min(640px, 92vw)'
      : 'min(520px, 92vw)';
  const maxHeight =
    route === 'browse'
      ? 'min(720px, 88vh)'
      : route === 'edit'
      ? 'min(680px, 86vh)'
      : 'min(640px, 86vh)';

  return (
    <div
      style={{
        position: 'fixed',
        inset: 0,
        zIndex: 840,
        display: 'flex',
        alignItems: 'flex-start',
        justifyContent: 'center',
        padding: '48px 24px 24px',
        background: 'rgba(0,0,0,0.22)',
      }}
      onMouseDown={(e) => {
        if (e.target === e.currentTarget) onClose();
      }}
    >
      <div
        className="summon-panel"
        style={{
          width,
          maxHeight,
          overflowY: 'auto',
          padding: 16,
        }}
        onPointerDown={(e) => e.stopPropagation()}
      >
        <ThemeStudio compact onClose={onClose} onRouteChange={setRoute} />
      </div>
    </div>
  );
};

/** GPU-tiled 16-pt Shift alignment grid & snap crosshair (zero canvas redraws or card re-renders!). */
const ShiftGridCanvasLayer: React.FC = () => {
  const shiftHeld = useCanvasStore((s) => s.shiftHeld);
  const activeSnapGuide = useCanvasStore((s) => s.activeSnapGuide);

  const visible = shiftHeld || activeSnapGuide !== null;
  if (!visible) return null;

  return (
    <div className="shift-grid-layer" aria-hidden="true">
      {activeSnapGuide && (
        <>
          <div
            style={{
              position: 'fixed',
              left: activeSnapGuide.x,
              top: 0,
              bottom: 0,
              width: 1,
              background: 'var(--accent)',
              opacity: 0.65,
            }}
          />
          <div
            style={{
              position: 'fixed',
              top: activeSnapGuide.y,
              left: 0,
              right: 0,
              height: 1,
              background: 'var(--accent)',
              opacity: 0.65,
            }}
          />
        </>
      )}
    </div>
  );
};

/**
 * Layer 3: Isolated CSS stacking context for Dedicated Cards.
 * Because `isolation: isolate` traps all child `zIndex: card.zIndex` values inside `zIndex: 100`,
 * bring-to-front ordering is unbounded (never hits a ceiling) and can never bleed above Layer 5 Master List (320).
 */
const DedicatedCardsLayer: React.FC = () => {
  const visibleCardIds = useCanvasStore((s) => s.visibleCardIds);
  return (
    <div
      style={{
        position: 'fixed',
        inset: 0,
        zIndex: 100,
        isolation: 'isolate',
        pointerEvents: 'none',
      }}
    >
      {visibleCardIds.map((cardId) => (
        <DedicatedCard key={cardId} cardId={cardId} />
      ))}
    </div>
  );
};

/** Layer 4: Isolated hover description popover so hovering cards never re-renders OverlayRoot. */
const HoverDescriptionLayer: React.FC = () => {
  const hoveredCardId = useCanvasStore((s) => s.hoveredCardId);
  const editingCardId = useCanvasStore((s) => s.editingCardId);
  const usableSize = useCanvasStore((s) => s.usableSize);
  const hoveredCard = useCanvasStore((s) => (s.hoveredCardId ? s.cardsById[s.hoveredCardId] : undefined));

  const hoverPopoverFrame = useMemo(() => {
    if (!hoveredCard || editingCardId || !hoveredCard.cardDescription.trim()) return null;
    const cardRect = adaptedCardFrame(hoveredCard.frame, usableSize);
    return floatingDescriptionFrame(cardRect, { width: Math.max(240, cardRect.width), height: 76 }, usableSize);
  }, [hoveredCard, editingCardId, usableSize]);

  if (!hoveredCardId || !hoverPopoverFrame || !hoveredCard) return null;
  return (
    <div
      style={{
        position: 'fixed',
        left: hoverPopoverFrame.x,
        top: hoverPopoverFrame.y,
        width: hoverPopoverFrame.width,
        padding: '8px 11px',
        zIndex: 310,
        pointerEvents: 'none',
        fontSize: 11.5,
        lineHeight: 1.42,
        borderRadius: 7,
        background: 'var(--tip-bg, #0E0F12)',
        color: '#FFFFFF',
        border: '1px solid var(--tip-border, rgba(255, 255, 255, 0.14))',
        boxShadow: '0 10px 28px rgba(14, 15, 18, 0.34)',
      }}
    >
      {hoveredCard.cardDescription}
    </div>
  );
};

/** Layer 6: Expanded Browser windows isolated from unrelated card mutations. */
const ExpandedBrowsersLayer: React.FC = () => {
  const activeProfileId = useCanvasStore((s) => s.activeProfileId);
  const cardsById = useCanvasStore((s) => s.cardsById);
  const browserStatesByCardId = useCanvasStore((s) => s.browserStatesByCardId);
  const browserSnapshotsByCardId = useCanvasStore((s) => s.browserSnapshotsByCardId);
  const isOccluded = useCanvasStore((s) =>
    Boolean(
      s.editingCardId ||
        s.activeFillerSession ||
        s.quickJumpOpen ||
        s.openAITaskCardId ||
        s.openAIChatCardId ||
        s.expandedTerminalCardIds.length > 0 ||
        s.cardTypePickerOpen ||
        s.profileModalOpen ||
        s.starterBoardsModalOpen ||
        (s.initialized && !s.onboardingDismissed && s.cardCount === 0) ||
        s.themePopoverOpen ||
        s.trashModalOpen ||
        s.exportModalScope ||
        s.importModalPayload ||
        s.deleteConfirmCardId ||
        s.pendingLauncherConfirmCardId ||
        s.activePlanLimitPrompt ||
        s.browserClearConfirmCardId
    )
  );

  const browserZOrder = useCanvasStore((s) => s.browserZOrder);

  const expandedBrowsers = useMemo(() => {
    return Object.values(browserStatesByCardId)
      .filter((b) => b.isExpanded && cardsById[b.cardId]?.profileId === activeProfileId)
      .sort((a, b) => {
        const ai = browserZOrder.indexOf(a.cardId);
        const bi = browserZOrder.indexOf(b.cardId);
        return ai - bi;
      });
  }, [browserStatesByCardId, cardsById, activeProfileId, browserZOrder]);

  if (expandedBrowsers.length === 0) return null;
  return (
    <>
      {expandedBrowsers.map((bs) => {
        const card = cardsById[bs.cardId];
        if (!card) return null;
        return (
          <ExpandedBrowserChrome
            key={bs.cardId}
            card={card}
            browserState={bs}
            occludedSnapshot={browserSnapshotsByCardId[bs.cardId]}
            isOccluded={isOccluded}
          />
        );
      })}
    </>
  );
};

/** Layer 6b: Floating Pop-Out Terminal Windows for non-mini Terminal cards. */
const ExpandedTerminalsLayer: React.FC = () => {
  const activeProfileId = useCanvasStore((s) => s.activeProfileId);
  const expandedTerminalCardIds = useCanvasStore((s) => s.expandedTerminalCardIds);
  const cardsById = useCanvasStore((s) => s.cardsById);
  const closeExpandedTerminal = useCanvasStore((s) => s.closeExpandedTerminal);

  const terminalCards = useMemo(
    () =>
      expandedTerminalCardIds
        .map((id) => cardsById[id])
        .filter((c): c is NonNullable<typeof c> => Boolean(c && c.cardType === 'terminal' && c.profileId === activeProfileId)),
    [expandedTerminalCardIds, cardsById, activeProfileId]
  );

  if (terminalCards.length === 0) return null;
  return (
    <>
      {terminalCards.map((card) => (
        <ExpandedTerminalWindow
          key={card.id}
          card={card}
          onMinimize={() => closeExpandedTerminal(card.id)}
          onCloseAndStop={() => {
            void window.summon.termTerminate(card.id);
            closeExpandedTerminal(card.id);
          }}
        />
      ))}
    </>
  );
};

/** Layer 8b: Floating AI Task Result & AI Quick Chat Windows (`EXP07`). */
const AIWindowsLayer: React.FC = () => {
  const openAITaskCardId = useCanvasStore((s) => s.openAITaskCardId);
  const openAIChatCardId = useCanvasStore((s) => s.openAIChatCardId);
  const cardsById = useCanvasStore((s) => s.cardsById);
  const setOpenAITaskCardId = useCanvasStore((s) => s.setOpenAITaskCardId);
  const setOpenAIChatCardId = useCanvasStore((s) => s.setOpenAIChatCardId);

  const aiTaskCard = openAITaskCardId ? cardsById[openAITaskCardId] : null;
  const aiChatCard = openAIChatCardId ? cardsById[openAIChatCardId] : null;

  return (
    <>
      {aiTaskCard && (
        <AITaskResultWindow key={aiTaskCard.id} card={aiTaskCard} onClose={() => setOpenAITaskCardId(null)} />
      )}
      {aiChatCard && (
        <AIQuickChatWindow
          key={aiChatCard.id}
          card={aiChatCard}
          onMinimize={() => setOpenAIChatCardId(null)}
          onEndAndCleanUp={() => setOpenAIChatCardId(null)}
        />
      )}
    </>
  );
};

/** Layer 9: Exchange modals & destructive confirmations. */
const ExchangeAndConfirmModalsLayer: React.FC = () => {
  const profiles = useCanvasStore((s) => s.profiles);
  const activeProfileId = useCanvasStore((s) => s.activeProfileId);
  const exportModalScope = useCanvasStore((s) => s.exportModalScope);
  const importModalPayload = useCanvasStore((s) => s.importModalPayload);
  const deleteConfirmCardId = useCanvasStore((s) => s.deleteConfirmCardId);
  const pendingLauncherConfirmCardId = useCanvasStore((s) => s.pendingLauncherConfirmCardId);
  const activePlanLimitPrompt = useCanvasStore((s) => s.activePlanLimitPrompt);
  const browserClearConfirmCardId = useCanvasStore((s) => s.browserClearConfirmCardId);
  const cardsById = useCanvasStore((s) => s.cardsById);
  const backlinksByTarget = useCanvasStore((s) => s.backlinksByTarget);

  const setExportModalScope = useCanvasStore((s) => s.setExportModalScope);
  const setImportModalPayload = useCanvasStore((s) => s.setImportModalPayload);
  const setDeleteConfirmCardId = useCanvasStore((s) => s.setDeleteConfirmCardId);
  const setPendingLauncherConfirmCardId = useCanvasStore((s) => s.setPendingLauncherConfirmCardId);
  const executeLauncherCard = useCanvasStore((s) => s.executeLauncherCard);
  const setActivePlanLimitPrompt = useCanvasStore((s) => s.setActivePlanLimitPrompt);
  const setBrowserClearConfirmCardId = useCanvasStore((s) => s.setBrowserClearConfirmCardId);
  const closeCardEditor = useCanvasStore((s) => s.closeCardEditor);
  const mutate = useCanvasStore((s) => s.mutate);
  const showToast = useCanvasStore((s) => s.showToast);

  const deleteConfirmCard = deleteConfirmCardId ? cardsById[deleteConfirmCardId] : undefined;
  const deleteBacklinks = useMemo(() => {
    if (!deleteConfirmCard) return [];
    return getSortedBacklinksForCard(deleteConfirmCard.id, backlinksByTarget, cardsById);
  }, [deleteConfirmCard, backlinksByTarget, cardsById]);

  const activeProfileName = profiles.find((p) => p.id === activeProfileId)?.name ?? 'Profile';

  return (
    <>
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
            background: 'rgba(0,0,0,0.60)',
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
          }}
          onMouseDown={(e) => {
            if (e.target === e.currentTarget) setDeleteConfirmCardId(null);
          }}
        >
          <div
            className="summon-panel"
            style={{
              width: 400,
              padding: 18,
              display: 'flex',
              flexDirection: 'column',
              gap: 12,
              boxShadow: '0 22px 54px rgba(0, 0, 0, 0.56), 0 4px 14px rgba(0, 0, 0, 0.32)',
            }}
          >
            <div style={{ fontWeight: 700, fontSize: 14.5 }}>
              {deleteConfirmCard.title.trim() ? `Delete “${deleteConfirmCard.title}”?` : 'Delete this card?'}
            </div>
            <div style={{ fontSize: 12.5, color: 'var(--text-secondary)' }}>
              {deleteBacklinks.length > 0 ? (
                <>
                  This card is currently referenced via <code>@</code> inside {deleteBacklinks.length}{' '}
                  {deleteBacklinks.length === 1 ? 'other card' : 'other cards'}:{' '}
                  {deleteBacklinks.map((b) => `“${b.parentCard.title}”`).join(', ')}. Deleting it will remove those reference pills.
                </>
              ) : (
                'This removes the card and its canvas layout from this profile. You can restore it from History & Trash.'
              )}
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
                    forceRemoveReferences: deleteBacklinks.length > 0,
                  });
                  setDeleteConfirmCardId(null);
                  closeCardEditor();
                }}
              >
                {deleteBacklinks.length > 0 ? 'Delete & Remove References' : 'Delete Card'}
              </button>
            </div>
          </div>
        </div>
      )}

      {pendingLauncherConfirmCardId && cardsById[pendingLauncherConfirmCardId] && (
        <div
          style={{
            position: 'fixed',
            inset: 0,
            zIndex: 972,
            background: 'rgba(0,0,0,0.48)',
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
          }}
          onMouseDown={(e) => {
            if (e.target === e.currentTarget) setPendingLauncherConfirmCardId(null);
          }}
        >
          <div className="summon-panel" style={{ width: 380, padding: 18, display: 'flex', flexDirection: 'column', gap: 12 }}>
            <div style={{ fontWeight: 700, fontSize: 14.5 }}>
              Launch “{cardsById[pendingLauncherConfirmCardId].title}”?
            </div>
            <div style={{ fontSize: 12.5, color: 'var(--text-secondary)', wordBreak: 'break-all' }}>
              {(cardsById[pendingLauncherConfirmCardId].typePayload as { target?: string } | null)?.target ?? ''}
            </div>
            <div style={{ display: 'flex', justifyContent: 'flex-end', gap: 8 }}>
              <button type="button" className="summon-btn" onClick={() => setPendingLauncherConfirmCardId(null)}>
                Cancel
              </button>
              <button
                type="button"
                className="summon-btn primary"
                onClick={() => {
                  const cid = pendingLauncherConfirmCardId;
                  setPendingLauncherConfirmCardId(null);
                  void executeLauncherCard(cid);
                }}
              >
                Launch
              </button>
            </div>
          </div>
        </div>
      )}

      {activePlanLimitPrompt && (
        <div
          style={{
            position: 'fixed',
            inset: 0,
            zIndex: 975,
            background: 'rgba(0,0,0,0.48)',
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
          }}
          onMouseDown={(e) => {
            if (e.target === e.currentTarget) setActivePlanLimitPrompt(null);
          }}
        >
          <div className="summon-panel" style={{ width: 420, padding: 18, display: 'flex', flexDirection: 'column', gap: 12 }}>
            <div style={{ fontWeight: 700, fontSize: 14.5 }}>
              {activePlanLimitPrompt === 'workspaces'
                ? "You've reached the Summon Free limit (1 workspace)"
                : "You've reached the Summon Free limit (15 cards)"}
            </div>
            <div style={{ fontSize: 12.5, color: 'var(--text-secondary)', lineHeight: 1.45 }}>
              All your existing workspaces and cards stay fully usable and exportable. Unlock Summon
              Pro ($29 one-time) for unlimited local workspaces and cards forever, or add Personal
              Cloud Sync ($3.99/mo · $36/yr).
            </div>
            <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
              <button
                type="button"
                className="summon-btn"
                onClick={() => setActivePlanLimitPrompt(null)}
              >
                Not Now
              </button>
              <div style={{ flex: 1 }} />
              <button
                type="button"
                className="summon-btn"
                onClick={() => {
                  setActivePlanLimitPrompt(null);
                  void window.summon.openSettings('account');
                }}
              >
                Account &amp; Plans
              </button>
              <button
                type="button"
                className="summon-btn primary"
                onClick={() => {
                  setActivePlanLimitPrompt(null);
                  void window.summon.browserOpenExternal(
                    'https://account.getsummon.app/billing?checkout=pro_lifetime&source=desktop'
                  );
                }}
              >
                Unlock Pro — $29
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
    </>
  );
};

/** Layer 10: Isolated health banner & transient toast so toasts never re-render OverlayRoot. */
const StatusAndToastLayer: React.FC = () => {
  const health = useCanvasStore((s) => s.health);
  const bannerToast = useCanvasStore((s) => s.bannerToast);

  return (
    <>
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
    </>
  );
};

export const OverlayRoot: React.FC = () => {
  const isOverlayVisible = useCanvasStore((s) => s.isOverlayVisible);
  const reducedMotion = useCanvasStore((s) => s.reducedMotion);
  const reduceTransparency = useCanvasStore((s) => s.reduceTransparency);
  const backdropSnapshotDataUrl = useCanvasStore((s) => s.backdropSnapshotDataUrl);
  const activeProfileId = useCanvasStore((s) => s.activeProfileId);
  const activeProfileTheme = useCanvasStore((s) => {
    const active = s.profiles.find((p) => p.id === s.activeProfileId) ?? s.profiles[0];
    return active?.themeSettings ?? s.settings;
  });
  const backdropBlurStyle = activeProfileTheme.backdropBlurStyle;
  const backdropBlurIntensity = activeProfileTheme.backdropBlurIntensity;
  const backdropTintLight = activeProfileTheme.backdropTintLight;
  const backdropTintDark = activeProfileTheme.backdropTintDark;
  const editingCardId = useCanvasStore((s) => s.editingCardId);
  const cardTypePickerOpen = useCanvasStore((s) => s.cardTypePickerOpen);
  const profileModalOpen = useCanvasStore((s) => s.profileModalOpen);
  const starterBoardsModalOpen = useCanvasStore((s) => s.starterBoardsModalOpen);
  const onboardingDismissed = useCanvasStore((s) => s.onboardingDismissed);
  const initialized = useCanvasStore((s) => s.initialized);
  const hasAnyCards = useCanvasStore((s) => s.cardCount > 0);
  const quickJumpOpen = useCanvasStore((s) => s.quickJumpOpen);
  const hasActiveFillerSession = useCanvasStore((s) => s.activeFillerSession !== null);
  const setStarterBoardsModalOpen = useCanvasStore((s) => s.setStarterBoardsModalOpen);
  const themePopoverOpen = useCanvasStore((s) => s.themePopoverOpen);
  const trashModalOpen = useCanvasStore((s) => s.trashModalOpen);

  const isPeekingOverlay = useCanvasStore((s) => s.isPeekingOverlay);
  const autoSwitchedAppName = useCanvasStore((s) => s.autoSwitchedAppName);
  const isProfileLocked = useCanvasStore((s) => s.isProfileLocked);
  const setProfileLocked = useCanvasStore((s) => s.setProfileLocked);
  const setQuickJumpOpen = useCanvasStore((s) => s.setQuickJumpOpen);
  const setShiftHeld = useCanvasStore((s) => s.setShiftHeld);
  const setThemePopoverOpen = useCanvasStore((s) => s.setThemePopoverOpen);
  const setTrashModalOpen = useCanvasStore((s) => s.setTrashModalOpen);
  const showToast = useCanvasStore((s) => s.showToast);
  const handleEscapeKey = useCanvasStore((s) => s.handleEscapeKey);

  const resolvedTheme = useResolvedTheme();

  // Global Shift, innermost-first Escape, Ctrl+K Quick-Jump, and Ctrl+1..9 / Ctrl+[ / Ctrl+] Profile Hotkeys (`EXP08a`)
  useEffect(() => {
    const isInputFocused = (): boolean => {
      const el = document.activeElement;
      if (!(el instanceof HTMLElement)) return false;
      const tag = el.tagName.toLowerCase();
      if (tag === 'input' || tag === 'textarea' || tag === 'select' || el.isContentEditable) return true;
      return Boolean(el.closest('.xterm, .ProseMirror'));
    };

    const onKeyDown = (e: KeyboardEvent) => {
      if (useCanvasStore.getState().isPeekingOverlay && e.key !== 'Shift' && e.key !== 'Control' && e.key !== 'Alt' && e.key !== 'Meta') {
        void window.summon.promotePeek?.();
      }
      if (e.key === 'Shift') {
        if (!isInputFocused()) {
          setShiftHeld(true);
        }
        return;
      }
      if (e.key === 'Escape' && !e.defaultPrevented) {
        if (handleEscapeKey()) {
          e.preventDefault();
          e.stopPropagation();
        }
        return;
      }
      if (e.ctrlKey && !e.altKey && !e.metaKey && !e.shiftKey && e.key.toLowerCase() === 'w') {
        const el = document.activeElement;
        const inDedicatedTerminal =
          el instanceof HTMLElement &&
          Boolean(el.closest('.xterm')) &&
          useCanvasStore.getState().focusedSurface.kind === 'card';
        if (!inDedicatedTerminal) {
          e.preventDefault();
          useCanvasStore.getState().closeFocusedWindow();
          return;
        }
      }
      if ((e.key === 'Delete' || e.key === 'Backspace') && !e.ctrlKey && !e.altKey && !e.metaKey && !isInputFocused()) {
        const st = useCanvasStore.getState();
        const hasOpenModal = Boolean(
          st.deleteConfirmCardId ||
            st.editingCardId ||
            st.quickJumpOpen ||
            st.cardTypePickerOpen ||
            st.profileModalOpen ||
            st.starterBoardsModalOpen ||
            st.themePopoverOpen ||
            st.trashModalOpen ||
            st.exportModalScope ||
            st.importModalPayload ||
            st.activeFillerSession ||
            st.pendingLauncherConfirmCardId ||
            st.activePlanLimitPrompt ||
            st.browserClearConfirmCardId ||
            st.openAITaskCardId ||
            st.openAIChatCardId ||
            st.expandedTerminalCardIds.length > 0
        );
        if (!hasOpenModal && st.focusedSurface.kind === 'card') {
          e.preventDefault();
          st.setDeleteConfirmCardId(st.focusedSurface.cardId);
          return;
        }
        if (!hasOpenModal && st.focusedSurface.kind === 'zone') {
          e.preventDefault();
          const zoneId = st.focusedSurface.zoneId;
          st.focusSurface({ kind: 'none' });
          void st.mutate({ type: 'deleteZone', zoneId, deleteContainedCards: false });
          return;
        }
      }
      if (e.ctrlKey && !e.altKey && !e.metaKey && !e.shiftKey && !isInputFocused()) {
        const lower = e.key.toLowerCase();
        if (lower === 'k') {
          e.preventDefault();
          setQuickJumpOpen(!useCanvasStore.getState().quickJumpOpen);
          return;
        }
        const st = useCanvasStore.getState();
        if (e.key === '[' || e.key === ']') {
          if (st.profiles.length > 1) {
            e.preventDefault();
            const idx = st.profiles.findIndex((p) => p.id === st.activeProfileId);
            const next = (idx + (e.key === ']' ? 1 : -1) + st.profiles.length) % st.profiles.length;
            void st.mutate({ type: 'switchProfile', profileId: st.profiles[next].id });
          }
          return;
        }
        if (/^[1-9]$/.test(e.key)) {
          const target = st.profiles[Number(e.key) - 1];
          if (target) {
            e.preventDefault();
            void st.mutate({ type: 'switchProfile', profileId: target.id });
          }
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
    window.addEventListener('keydown', onKeyDown, false);
    window.addEventListener('keyup', onKeyUp, false);
    window.addEventListener('blur', onWindowBlur);
    return () => {
      window.removeEventListener('keydown', onKeyDown, false);
      window.removeEventListener('keyup', onKeyUp, false);
      window.removeEventListener('blur', onWindowBlur);
    };
  }, [setShiftHeld, handleEscapeKey]);

  const scrimCss = resolveBackdropScrimCss(resolvedTheme, backdropTintLight, backdropTintDark);
  const blurSpec = resolveBackdropBlurFilterSpec(
    backdropBlurStyle,
    backdropBlurIntensity,
    reduceTransparency,
    resolvedTheme.isDark
  );
  const cssFilterStr =
    blurSpec.blurPx > 0 ? `blur(${blurSpec.blurPx}px) saturate(${blurSpec.saturate})` : undefined;

  return (
    <div
      className={`overlay-root${isOverlayVisible ? ' is-visible' : ''}${reducedMotion ? ' reduced-motion' : ''}`}
      data-has-backdrop-blur={blurSpec.blurPx > 0 ? 'true' : 'false'}
      onPointerDownCapture={() => {
        if (useCanvasStore.getState().isPeekingOverlay) {
          void window.summon.promotePeek?.();
        }
      }}
    >
      {/* Layer 1A: Optional EXP-W2-BLUR summon-time desktop snapshot (only when snapshot-filter strategy is active) */}
      {backdropSnapshotDataUrl && cssFilterStr && (
        <img
          src={backdropSnapshotDataUrl}
          alt=""
          aria-hidden="true"
          style={{
            position: 'fixed',
            inset: 0,
            width: '100%',
            height: '100%',
            objectFit: 'cover',
            transform: 'scale(1.04)',
            filter: cssFilterStr,
            pointerEvents: 'none',
            zIndex: 8,
          }}
        />
      )}

      {/* Layer 1B: Backdrop Blur, Distinct Optical Finishing Layers & Scrim */}
      <div
        style={{
          position: 'fixed',
          inset: 0,
          background: scrimCss,
          backdropFilter: !backdropSnapshotDataUrl ? cssFilterStr : undefined,
          WebkitBackdropFilter: !backdropSnapshotDataUrl ? cssFilterStr : undefined,
          zIndex: 10,
        }}
        onPointerDown={() => {
          void window.summon.hideOverlay({ restoreFocus: true, fastFade: false });
        }}
      >
        {blurSpec.mistHazeOpacity > 0 && (
          <div
            style={{
              position: 'absolute',
              inset: 0,
              pointerEvents: 'none',
              background: resolvedTheme.isDark
                ? `rgba(199, 204, 214, ${blurSpec.mistHazeOpacity})`
                : `rgba(255, 255, 255, ${blurSpec.mistHazeOpacity})`,
            }}
          />
        )}
        {blurSpec.vibrancySheenOpacity > 0 && (
          <div
            style={{
              position: 'absolute',
              inset: 0,
              pointerEvents: 'none',
              mixBlendMode: 'screen',
              background: `linear-gradient(135deg, rgba(255,255,255,${blurSpec.vibrancySheenOpacity}), transparent 55%, ${
                resolvedTheme.isDark ? 'rgba(56,189,248,' : 'rgba(99,102,241,'
              }${blurSpec.vibrancySheenOpacity * 0.55}))`,
            }}
          />
        )}
        {blurSpec.etchedMatteLiftOpacity > 0 && (
          <div
            style={{
              position: 'absolute',
              inset: 0,
              pointerEvents: 'none',
              background: resolvedTheme.isDark
                ? `rgba(217, 220, 226, ${blurSpec.etchedMatteLiftOpacity})`
                : `rgba(255, 255, 255, ${blurSpec.etchedMatteLiftOpacity})`,
            }}
          />
        )}
        {blurSpec.hasEtchedGrain && <div className="etched-glass-grain" />}
        {blurSpec.cinemaVignetteOpacity > 0 && (
          <div
            style={{
              position: 'absolute',
              inset: 0,
              pointerEvents: 'none',
              background: `radial-gradient(circle at center, transparent 35%, rgba(0,0,0,${
                blurSpec.cinemaVignetteOpacity * 0.45
              }) 72%, rgba(0,0,0,${blurSpec.cinemaVignetteOpacity}) 100%)`,
            }}
          />
        )}
      </div>

      {/* Layer 2: Isolated Shift-to-Grid Canvas */}
      <ShiftGridCanvasLayer />

      {/* Layer 2.5: Dual-Shape Minimizable Spatial Zones (pass-through interior!) */}
      <SpatialZonesLayer />

      {/* Layer 3: Visible Dedicated Cards (isolated stacking context, unbounded card zIndex) */}
      <DedicatedCardsLayer />

      {/* Layer 4: Isolated Hover Description Popover */}
      <HoverDescriptionLayer />

      {/* Layer 5: Floating Master List Panel */}
      <MasterListPanel />

      {/* Layer 6: Expanded Browser & Pop-Out Terminal Card Windows */}
      <ExpandedBrowsersLayer />
      <ExpandedTerminalsLayer />

      {/* Layer 7: Shared Card Editor Modal */}
      {editingCardId && <CardEditorModal />}

      {/* Layer 8: Quick-Jump, Inline Merge-Tag Filler, Card Type Picker, Profile Modals, Floating Theme Studio & 30-Day Trash */}
      {(isPeekingOverlay || autoSwitchedAppName || isProfileLocked) && (
        <div
          style={{
            position: 'fixed',
            top: 14,
            left: '50%',
            transform: 'translateX(-50%)',
            zIndex: 780,
            display: 'flex',
            gap: 8,
            pointerEvents: 'auto',
          }}
        >
          {isPeekingOverlay && (
            <div
              className="summon-panel"
              style={{ padding: '6px 14px', borderRadius: 999, fontSize: 12.5, fontWeight: 600 }}
            >
              Peeking · release to hide
            </div>
          )}
          {(autoSwitchedAppName || isProfileLocked) && (
            <div
              className="summon-panel"
              style={{
                padding: '5px 12px',
                borderRadius: 999,
                fontSize: 11.5,
                display: 'flex',
                alignItems: 'center',
                gap: 8,
              }}
            >
              <span>{autoSwitchedAppName ? `Auto · ${autoSwitchedAppName}` : 'Profile Locked'}</span>
              <button
                type="button"
                className="summon-btn"
                style={{ fontSize: 11, padding: '2px 7px' }}
                onClick={() => setProfileLocked(!isProfileLocked)}
              >
                {isProfileLocked ? 'Unlock' : 'Lock Profile'}
              </button>
            </div>
          )}
        </div>
      )}
      {quickJumpOpen && <QuickJumpModal />}
      {hasActiveFillerSession && <InlineMergeTagFillerModal />}
      <AIWindowsLayer />
      {cardTypePickerOpen && <CardTypePickerModal />}
      {profileModalOpen && <ProfileModals />}
      {(starterBoardsModalOpen || (initialized && !onboardingDismissed && !hasAnyCards && !editingCardId)) && (
        <OnboardingModal
          isFirstRun={!starterBoardsModalOpen}
          onDismiss={() => setStarterBoardsModalOpen(false)}
        />
      )}

      {themePopoverOpen && (
        <ThemePopoverOverlay onClose={() => setThemePopoverOpen(false)} />
      )}

      {trashModalOpen && (
        <div
          style={{
            position: 'fixed',
            inset: 0,
            zIndex: 850,
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
            background: 'rgba(0,0,0,0.42)',
          }}
          onMouseDown={(e) => {
            if (e.target === e.currentTarget) setTrashModalOpen(false);
          }}
        >
          <div
            className="summon-panel"
            style={{
              width: 520,
              maxWidth: '92vw',
              maxHeight: '80vh',
              overflowY: 'auto',
              padding: 16,
              display: 'flex',
              flexDirection: 'column',
              gap: 12,
            }}
            onPointerDown={(e) => e.stopPropagation()}
          >
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
              <strong style={{ fontSize: 14.5, fontFamily: 'var(--font-title)' }}>
                Workspace History &amp; 30-Day Trash
              </strong>
              <button
                type="button"
                className="summon-icon-btn"
                title="Close (Esc)"
                onClick={() => setTrashModalOpen(false)}
              >
                <IconGlyph lucideName="X" size={16} />
              </button>
            </div>
            <WorkspaceTrashPanel
              profileId={activeProfileId}
              onStatusToast={(msg, tone) => showToast(msg, tone)}
            />
          </div>
        </div>
      )}

      {/* Layer 9: Exchange Modals & Destructive Confirmations */}
      <ExchangeAndConfirmModalsLayer />

      {/* Layer 10: Health Banner & Transient Toast */}
      <StatusAndToastLayer />
    </div>
  );
};
