// File Board Card Body (`EXP06`, `docs/features/cards/file-board-cards.md`, `EXP-W3-FILE-DRAG`):
// Grid/List staging shelf for Managed Vault files (<= 25 MB/file, <= 100 MB/board), Local Shortcuts, and URLs,
// with safe outward OS drag-and-drop (keeps overlay shown at opacity=0 until drop ends) and Drag All (N).

import React, { useEffect, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import {
  MANAGED_VAULT_MAX_BOARD_BYTES,
  MANAGED_VAULT_MAX_FILE_BYTES,
} from '../../../shared/launcherAndMacro';
import { Card, FileBoardItem, FileBoardPayload, newUpperUUID } from '../../../shared/types';
import { IconGlyph } from '../../components/IconGlyph';
import { useCanvasStore } from '../../store/useCanvasStore';

interface FileBoardCardBodyProps {
  card: Card;
}

function formatBytes(bytes: number): string {
  if (bytes < 1024) return `${bytes} B`;
  if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(1)} KB`;
  return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
}

export const FileBoardCardBody: React.FC<FileBoardCardBodyProps> = ({ card }) => {
  const mutate = useCanvasStore((s) => s.mutate);
  const showToast = useCanvasStore((s) => s.showToast);
  const [isDropOver, setIsDropOver] = useState(false);
  const [oversizedPaths, setOversizedPaths] = useState<string[]>([]);
  const [selectedItemId, setSelectedItemId] = useState<string | null>(null);
  const [previewState, setPreviewState] = useState<{
    item: FileBoardItem;
    loading: boolean;
    kind?: 'image' | 'text' | 'pdf' | 'unsupported';
    dataUrl?: string;
    blobUrl?: string;
    text?: string;
    truncated?: boolean;
    error?: string;
  } | null>(null);
  const previewReqIdRef = useRef(0);
  const mountedRef = useRef(true);
  const activeBlobUrlRef = useRef<string | null>(null);

  const revokeActiveBlobUrl = () => {
    if (activeBlobUrlRef.current) {
      URL.revokeObjectURL(activeBlobUrlRef.current);
      activeBlobUrlRef.current = null;
    }
  };

  const closePreview = () => {
    previewReqIdRef.current += 1;
    revokeActiveBlobUrl();
    setPreviewState(null);
  };

  useEffect(() => {
    mountedRef.current = true;
    return () => {
      mountedRef.current = false;
      previewReqIdRef.current += 1;
      revokeActiveBlobUrl();
      useCanvasStore.getState().setFilePreviewModalOpen(false);
    };
  }, []);

  useEffect(() => {
    const isOpen = Boolean(previewState);
    useCanvasStore.getState().setFilePreviewModalOpen(isOpen);
    if (!isOpen) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        e.preventDefault();
        e.stopPropagation();
        closePreview();
      } else if (e.key === ' ') {
        const target = e.target as HTMLElement | null;
        if (target?.closest('button, a, input, textarea, pre, iframe')) return;
        e.preventDefault();
        e.stopPropagation();
        closePreview();
      }
    };
    window.addEventListener('keydown', onKey, true);
    return () => {
      window.removeEventListener('keydown', onKey, true);
    };
  }, [Boolean(previewState)]);

  const openInAppPreview = async (item: FileBoardItem) => {
    if (item.mode === 'url') {
      const res = await window.summon.fileBoardOpenItem({ cardId: card.id, itemId: item.id });
      if (res && !res.ok && res.error) showToast(res.error, 'error');
      return;
    }
    const reqId = ++previewReqIdRef.current;
    revokeActiveBlobUrl();
    setPreviewState({ item, loading: true });
    const res = await window.summon.fileBoardPreviewItem({ cardId: card.id, itemId: item.id });
    if (!mountedRef.current || previewReqIdRef.current !== reqId) return;
    if (!res.ok) {
      setPreviewState({ item, loading: false, error: res.error ?? 'Preview unavailable.' });
      return;
    }
    let blobUrl: string | undefined;
    if (res.kind === 'pdf' && res.pdfBase64) {
      try {
        const binary = window.atob(res.pdfBase64);
        const bytes = new Uint8Array(binary.length);
        for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
        blobUrl = URL.createObjectURL(new Blob([bytes], { type: 'application/pdf' }));
        activeBlobUrlRef.current = blobUrl;
      } catch {
        setPreviewState({ item, loading: false, error: 'Unable to decode PDF preview.' });
        return;
      }
    }
    setPreviewState({
      item,
      loading: false,
      kind: res.kind,
      dataUrl: res.dataUrl,
      blobUrl,
      text: res.text,
      truncated: res.truncated,
    });
  };

  const payload: FileBoardPayload =
    card.typePayload && 'viewMode' in card.typePayload && 'defaultStorageMode' in card.typePayload
      ? (card.typePayload as FileBoardPayload)
      : { viewMode: 'list', defaultStorageMode: 'managed', items: [] };

  const getLatestPayload = (): FileBoardPayload => {
    const freshCard = useCanvasStore.getState().cardsById[card.id];
    const tp = freshCard?.typePayload;
    if (tp && 'viewMode' in tp && 'defaultStorageMode' in tp) {
      return tp as FileBoardPayload;
    }
    return payload;
  };

  const savePayload = (next: FileBoardPayload) => {
    void mutate({ type: 'updateCard', cardId: card.id, patch: { typePayload: next } });
  };

  const totalVaultBytes = payload.items
    .filter((i) => i.mode === 'managed')
    .reduce((acc, i) => acc + (i.byteSize || 0), 0);

  const stagePaths = async (paths: string[], forceMode?: 'managed' | 'shortcut') => {
    const startPayload = getLatestPayload();
    const mode = forceMode ?? startPayload.defaultStorageMode;
    const added: FileBoardItem[] = [];
    const newlyOversized: string[] = [];
    let runningVault = startPayload.items
      .filter((i) => i.mode === 'managed')
      .reduce((acc, i) => acc + (i.byteSize || 0), 0);

    for (const filePath of paths) {
      const res = await window.summon.fileBoardStageFile({
        filePath,
        mode,
        remainingBoardVaultBytes: Math.max(0, MANAGED_VAULT_MAX_BOARD_BYTES - runningVault),
      });
      if (!res.ok || !res.item) {
        if (res.oversized && mode === 'managed') {
          newlyOversized.push(filePath);
        } else if (res.error) {
          showToast(res.error, 'error');
        }
        continue;
      }
      if (res.item.mode === 'managed') {
        runningVault += res.item.byteSize;
      }
      added.push(res.item);
    }

    if (newlyOversized.length > 0) {
      setOversizedPaths(newlyOversized);
    }

    if (added.length > 0) {
      const latest = getLatestPayload();
      savePayload({ ...latest, items: [...latest.items, ...added] });
      showToast(`Staged ${added.length} file${added.length === 1 ? '' : 's'}`, 'info');
    }
  };

  const handleAddFilesDialog = async () => {
    const picked = await window.summon.fileBoardPickFiles();
    if (picked.length > 0) {
      await stagePaths(picked);
    }
  };

  const handlePasteFromClipboard = async () => {
    const current = getLatestPayload();
    const currentVault = current.items
      .filter((i) => i.mode === 'managed')
      .reduce((acc, i) => acc + (i.byteSize || 0), 0);
    const res = await window.summon.fileBoardPasteClipboard({
      mode: current.defaultStorageMode,
      remainingBoardVaultBytes: Math.max(0, MANAGED_VAULT_MAX_BOARD_BYTES - currentVault),
    });
    if (!res.ok) {
      if (res.oversizedPath) {
        setOversizedPaths([res.oversizedPath]);
      } else if (res.error) {
        showToast(res.error, 'error');
      }
      return;
    }
    if (res.items && res.items.length > 0) {
      const latest = getLatestPayload();
      savePayload({ ...latest, items: [...latest.items, ...res.items] });
      showToast(`Pasted ${res.items.length} item${res.items.length === 1 ? '' : 's'}`, 'info');
    }
  };

  const handleDragOut = (items: FileBoardItem[]) => {
    const reqItems = items
      .filter((i): i is FileBoardItem & { mode: 'managed' | 'shortcut' } => i.mode !== 'url')
      .map((i) => ({
        mode: i.mode,
        assetSha256: i.assetSha256 ?? null,
        fileExt: i.fileExt,
        shortcutPath: i.shortcutPath ?? null,
        name: i.name,
      }));
    if (reqItems.length === 0) return;
    void window.summon.fileBoardStartOutwardDrag(reqItems);
  };

  const handleDrop = async (e: React.DragEvent<HTMLDivElement>) => {
    e.preventDefault();
    e.stopPropagation();
    setIsDropOver(false);

    const files = Array.from(e.dataTransfer.files);
    const localPaths: string[] = [];
    for (const f of files) {
      const p = window.summon.getPathForFile?.(f) || (f as File & { path?: string }).path;
      if (p) localPaths.push(p);
    }
    if (localPaths.length > 0) {
      await stagePaths(localPaths);
      return;
    }

    const rawUriList = e.dataTransfer.getData('text/uri-list') || e.dataTransfer.getData('text/plain');
    if (rawUriList) {
      const validUrls = rawUriList
        .replace(/\r\n/g, '\n')
        .split('\n')
        .map((line) => line.trim())
        .filter((line) => line.length > 0 && !line.startsWith('#'))
        .filter((line) => {
          try {
            const parsed = new URL(line);
            return parsed.protocol === 'http:' || parsed.protocol === 'https:';
          } catch {
            return false;
          }
        });
      if (validUrls.length > 0) {
        const items: FileBoardItem[] = validUrls.map((url) => ({
          id: newUpperUUID(),
          name: url.replace(/^https?:\/\//i, '').slice(0, 48),
          mode: 'url',
          fileExt: 'url',
          mimeType: 'text/uri-list',
          byteSize: 0,
          webUrl: url,
          addedAtMs: Date.now(),
        }));
        const latest = getLatestPayload();
        savePayload({ ...latest, items: [...latest.items, ...items] });
        showToast(items.length === 1 ? 'Staged web link' : `Staged ${items.length} web links`, 'info');
      }
    }
  };

  const draggableItems = payload.items.filter((i) => i.mode !== 'url');

  return (
    <div
      tabIndex={0}
      style={{
        flex: 1,
        minHeight: 0,
        display: 'flex',
        flexDirection: 'column',
        gap: 4,
        padding: '2px 8px 6px',
        outline: isDropOver ? '2px dashed var(--accent)' : 'none',
        outlineOffset: -3,
        borderRadius: 8,
      }}
      onPointerDown={(e) => e.stopPropagation()}
      onKeyDown={(e) => {
        if ((e.ctrlKey || e.metaKey) && !e.altKey && e.key.toLowerCase() === 'v') {
          e.preventDefault();
          e.stopPropagation();
          void handlePasteFromClipboard();
        } else if (e.key === ' ' && payload.items.length > 0) {
          const target = e.target as HTMLElement | null;
          if (target?.closest('button, a, input, textarea, select')) return;
          e.preventDefault();
          e.stopPropagation();
          const targetItem =
            payload.items.find((i) => i.id === selectedItemId) ?? payload.items[0];
          if (targetItem) void openInAppPreview(targetItem);
        }
      }}
      onDragOver={(e) => {
        e.preventDefault();
        setIsDropOver(true);
      }}
      onDragLeave={() => setIsDropOver(false)}
      onDrop={(e) => void handleDrop(e)}
    >
      <div style={{ display: 'flex', alignItems: 'center', gap: 4, fontSize: 10.5 }}>
        <button
          type="button"
          className="summon-btn"
          style={{ fontSize: 10.5, padding: '2px 6px' }}
          onClick={() => void handleAddFilesDialog()}
        >
          + Add
        </button>
        <button
          type="button"
          className="summon-btn"
          style={{ fontSize: 10.5, padding: '2px 6px' }}
          title="Paste clipboard image, file path, or URL"
          onClick={() => void handlePasteFromClipboard()}
        >
          Paste
        </button>
        {draggableItems.length > 1 && (
          <button
            type="button"
            className="summon-btn"
            style={{ fontSize: 10.5, padding: '2px 6px' }}
            draggable
            onDragStart={(e) => {
              e.preventDefault();
              handleDragOut(draggableItems);
            }}
            title="Drag all staged files directly into another app"
          >
            Drag All ({draggableItems.length})
          </button>
        )}
        <div style={{ flex: 1 }} />
        <span style={{ opacity: 0.65 }} title={`Vault limit: ${formatBytes(MANAGED_VAULT_MAX_FILE_BYTES)}/file, ${formatBytes(MANAGED_VAULT_MAX_BOARD_BYTES)}/board`}>
          {formatBytes(totalVaultBytes)}
        </span>
        <button
          type="button"
          className="summon-icon-btn"
          title="Toggle Grid / List view"
          onClick={() =>
            savePayload({ ...payload, viewMode: payload.viewMode === 'grid' ? 'list' : 'grid' })
          }
          style={{ padding: '1px 4px' }}
        >
          <IconGlyph lucideName={payload.viewMode === 'grid' ? 'List' : 'LayoutGrid'} size={12} />
        </button>
      </div>

      {oversizedPaths.length > 0 && (
        <div
          style={{
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'space-between',
            gap: 6,
            padding: '4px 7px',
            borderRadius: 6,
            fontSize: 10.5,
            background: 'rgba(245, 158, 11, 0.16)',
            border: '1px solid rgba(245, 158, 11, 0.45)',
          }}
        >
          <span style={{ flex: 1 }}>
            {oversizedPaths.length} file{oversizedPaths.length === 1 ? '' : 's'} over Managed Vault limit.
          </span>
          <button
            type="button"
            className="summon-btn primary"
            style={{ fontSize: 10, padding: '2px 6px' }}
            onClick={() => {
              const paths = oversizedPaths;
              setOversizedPaths([]);
              void stagePaths(paths, 'shortcut');
            }}
          >
            Add as Local Shortcut Instead
          </button>
          <button
            type="button"
            className="summon-icon-btn"
            style={{ width: 18, height: 18 }}
            onClick={() => setOversizedPaths([])}
          >
            ×
          </button>
        </div>
      )}

      {payload.items.length === 0 ? (
        <button
          type="button"
          onClick={() => void handleAddFilesDialog()}
          style={{
            flex: 1,
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
            textAlign: 'center',
            fontSize: 11.5,
            opacity: 0.65,
            border: '1px dashed rgba(128,128,128,0.35)',
            borderRadius: 8,
            padding: 8,
            background: 'transparent',
            color: 'inherit',
            cursor: 'pointer',
          }}
        >
          Drop or click to add files or links…
        </button>
      ) : (
        <div
          style={{
            flex: 1,
            minHeight: 0,
            overflowY: 'auto',
            display: payload.viewMode === 'grid' ? 'grid' : 'flex',
            gridTemplateColumns: payload.viewMode === 'grid' ? 'repeat(auto-fill, minmax(76px, 1fr))' : undefined,
            flexDirection: payload.viewMode === 'list' ? 'column' : undefined,
            gap: 4,
          }}
        >
          {payload.items.map((item) => {
            const isSelected = selectedItemId === item.id;
            return (
            <div
              key={item.id}
              draggable={item.mode !== 'url'}
              onClick={() => setSelectedItemId(item.id)}
              onDragStart={(e) => {
                if (item.mode === 'url') return;
                e.preventDefault();
                handleDragOut([item]);
              }}
              onDoubleClick={() => {
                void window.summon
                  .fileBoardOpenItem({ cardId: card.id, itemId: item.id })
                  .then((res) => {
                    if (res && !res.ok && res.error) showToast(res.error, 'error');
                  });
              }}
              style={{
                display: 'flex',
                alignItems: 'center',
                gap: 5,
                padding: '4px 6px',
                borderRadius: 6,
                background: isSelected ? 'var(--bg-subtle)' : 'rgba(128,128,128,0.12)',
                outline: isSelected ? '1px solid var(--accent)' : undefined,
                fontSize: 11.5,
                cursor: item.mode === 'url' ? 'pointer' : 'grab',
              }}
              title={`${item.name} (${item.mode === 'managed' ? formatBytes(item.byteSize) : item.mode}) · Space to preview`}
            >
              <IconGlyph
                lucideName={item.mode === 'url' ? 'Link' : item.mode === 'shortcut' ? 'ExternalLink' : 'File'}
                size={12}
                style={{ flexShrink: 0, opacity: 0.78 }}
              />
              <span style={{ flex: 1, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                {item.name}
              </span>
              {item.mode !== 'url' && (
                <button
                  type="button"
                  className="summon-icon-btn"
                  title="Quick Preview (Space)"
                  onClick={(e) => {
                    e.stopPropagation();
                    setSelectedItemId(item.id);
                    void openInAppPreview(item);
                  }}
                  style={{ padding: 1, opacity: 0.7 }}
                >
                  <IconGlyph lucideName="Eye" size={11} />
                </button>
              )}
              <button
                type="button"
                className="summon-icon-btn"
                title="Remove from File Board"
                onClick={(e) => {
                  e.stopPropagation();
                  savePayload({ ...payload, items: payload.items.filter((i) => i.id !== item.id) });
                }}
                style={{ padding: 1, opacity: 0.6 }}
              >
                <IconGlyph lucideName="X" size={10} />
              </button>
            </div>
            );
          })}
        </div>
      )}

      {previewState &&
        createPortal(
          <div
            style={{
              position: 'fixed',
              inset: 0,
              zIndex: 960,
              background: 'rgba(0,0,0,0.52)',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
              padding: 24,
            }}
            onPointerDown={(e) => {
              e.stopPropagation();
              if (e.target === e.currentTarget) closePreview();
            }}
          >
            <div
              className="summon-panel"
              style={{
                width: 'min(760px, 90vw)',
                maxHeight: '82vh',
                display: 'flex',
                flexDirection: 'column',
                overflow: 'hidden',
              }}
              onPointerDown={(e) => e.stopPropagation()}
            >
              <div
                style={{
                  display: 'flex',
                  alignItems: 'center',
                  gap: 8,
                  padding: '10px 14px',
                  borderBottom: '1px solid var(--border)',
                  background: 'var(--bg-header)',
                }}
              >
                <IconGlyph lucideName="File" size={14} />
                <strong style={{ flex: 1, fontSize: 13, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                  {previewState.item.name}
                </strong>
                <button
                  type="button"
                  className="summon-btn"
                  style={{ fontSize: 11.5, padding: '3px 9px' }}
                  onClick={() => {
                    void window.summon.fileBoardOpenItem({ cardId: card.id, itemId: previewState.item.id });
                  }}
                >
                  Open Externally
                </button>
                <button
                  type="button"
                  className="summon-icon-btn"
                  aria-label="Close preview"
                  onClick={closePreview}
                >
                  <IconGlyph lucideName="X" size={15} />
                </button>
              </div>
              <div
                style={{
                  flex: 1,
                  minHeight: 180,
                  overflow: 'auto',
                  padding: 14,
                  display: 'flex',
                  flexDirection: 'column',
                  alignItems: previewState.kind === 'text' ? 'stretch' : 'center',
                  justifyContent: previewState.kind === 'text' ? 'flex-start' : 'center',
                }}
              >
                {previewState.loading ? (
                  <div style={{ fontSize: 12.5, color: 'var(--text-secondary)' }}>Loading preview…</div>
                ) : previewState.error ? (
                  <div style={{ fontSize: 12.5, color: '#f87171' }}>{previewState.error}</div>
                ) : previewState.kind === 'image' && previewState.dataUrl ? (
                  <img
                    src={previewState.dataUrl}
                    alt={previewState.item.name}
                    style={{ maxWidth: '100%', maxHeight: '68vh', objectFit: 'contain', borderRadius: 6 }}
                  />
                ) : previewState.kind === 'pdf' && previewState.blobUrl ? (
                  <iframe
                    src={previewState.blobUrl}
                    title={previewState.item.name}
                    style={{ width: '100%', height: '68vh', border: 'none', borderRadius: 6 }}
                  />
                ) : previewState.kind === 'text' ? (
                  <div style={{ width: '100%' }}>
                    <pre
                      style={{
                        margin: 0,
                        whiteSpace: 'pre-wrap',
                        wordBreak: 'break-word',
                        fontFamily: 'var(--font-mono)',
                        fontSize: 12,
                        lineHeight: 1.5,
                      }}
                    >
                      {previewState.text}
                    </pre>
                    {previewState.truncated && (
                      <div style={{ marginTop: 8, fontSize: 11, color: 'var(--text-secondary)' }}>
                        Preview truncated at 256 KB. Click “Open Externally” to view the full file.
                      </div>
                    )}
                  </div>
                ) : (
                  <div style={{ textAlign: 'center', fontSize: 12.5, color: 'var(--text-secondary)', display: 'flex', flexDirection: 'column', gap: 10 }}>
                    <div>No inline preview for `.{previewState.item.fileExt || 'file'}` files.</div>
                    <button
                      type="button"
                      className="summon-btn primary"
                      onClick={() => {
                        void window.summon.fileBoardOpenItem({ cardId: card.id, itemId: previewState.item.id });
                      }}
                    >
                      Open in Default App
                    </button>
                  </div>
                )}
              </div>
            </div>
          </div>,
          document.body
        )}
    </div>
  );
};
