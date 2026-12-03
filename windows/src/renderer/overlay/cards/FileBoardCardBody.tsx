// File Board Card Body (`EXP06`, `docs/features/cards/file-board-cards.md`, `EXP-W3-FILE-DRAG`):
// Grid/List staging shelf for Managed Vault files (<= 25 MB/file, <= 100 MB/board), Local Shortcuts, and URLs,
// with safe outward OS drag-and-drop (keeps overlay shown at opacity=0 until drop ends) and Drag All (N).

import React, { useState } from 'react';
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

  const payload: FileBoardPayload =
    card.typePayload && 'viewMode' in card.typePayload && 'defaultStorageMode' in card.typePayload
      ? (card.typePayload as FileBoardPayload)
      : { viewMode: 'list', defaultStorageMode: 'managed', items: [] };

  const savePayload = (next: FileBoardPayload) => {
    void mutate({ type: 'updateCard', cardId: card.id, patch: { typePayload: next } });
  };

  const totalVaultBytes = payload.items
    .filter((i) => i.mode === 'managed')
    .reduce((acc, i) => acc + (i.byteSize || 0), 0);

  const stagePaths = async (paths: string[], forceMode?: 'managed' | 'shortcut') => {
    const mode = forceMode ?? payload.defaultStorageMode;
    const added: FileBoardItem[] = [];
    let runningVault = totalVaultBytes;

    for (const filePath of paths) {
      const res = await window.summon.fileBoardStageFile({
        filePath,
        mode,
        remainingBoardVaultBytes: Math.max(0, MANAGED_VAULT_MAX_BOARD_BYTES - runningVault),
      });
      if (!res.ok || !res.item) {
        if (res.error) showToast(res.error, 'error');
        continue;
      }
      if (res.item.mode === 'managed') {
        runningVault += res.item.byteSize;
      }
      added.push(res.item);
    }

    if (added.length > 0) {
      savePayload({ ...payload, items: [...payload.items, ...added] });
      showToast(`Staged ${added.length} file${added.length === 1 ? '' : 's'}`, 'info');
    }
  };

  const handleAddFilesDialog = async () => {
    const picked = await window.summon.fileBoardPickFiles();
    if (picked.length > 0) {
      await stagePaths(picked);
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
      const p = (f as File & { path?: string }).path;
      if (p) localPaths.push(p);
    }
    if (localPaths.length > 0) {
      await stagePaths(localPaths);
      return;
    }

    const url = e.dataTransfer.getData('text/uri-list') || e.dataTransfer.getData('text/plain');
    if (url && /^https?:\/\//i.test(url.trim())) {
      const trimmed = url.trim();
      const item: FileBoardItem = {
        id: newUpperUUID(),
        name: trimmed.replace(/^https?:\/\//i, '').slice(0, 48),
        mode: 'url',
        fileExt: 'url',
        mimeType: 'text/uri-list',
        byteSize: 0,
        webUrl: trimmed,
        addedAtMs: Date.now(),
      };
      savePayload({ ...payload, items: [...payload.items, item] });
      showToast('Staged web link', 'info');
    }
  };

  const draggableItems = payload.items.filter((i) => i.mode !== 'url');

  return (
    <div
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

      {payload.items.length === 0 ? (
        <div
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
          }}
        >
          Drop files or links here to stage for drag-out
        </div>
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
          {payload.items.map((item) => (
            <div
              key={item.id}
              draggable={item.mode !== 'url'}
              onDragStart={(e) => {
                if (item.mode === 'url') return;
                e.preventDefault();
                handleDragOut([item]);
              }}
              onDoubleClick={() => {
                void window.summon.fileBoardOpenItem({
                  mode: item.mode,
                  assetSha256: item.assetSha256 ?? null,
                  fileExt: item.fileExt,
                  shortcutPath: item.shortcutPath ?? null,
                  webUrl: item.webUrl ?? null,
                });
              }}
              style={{
                display: 'flex',
                alignItems: 'center',
                gap: 5,
                padding: '4px 6px',
                borderRadius: 6,
                background: 'rgba(128,128,128,0.12)',
                fontSize: 11.5,
                cursor: item.mode === 'url' ? 'pointer' : 'grab',
              }}
              title={`${item.name} (${item.mode === 'managed' ? formatBytes(item.byteSize) : item.mode})`}
            >
              <IconGlyph
                lucideName={item.mode === 'url' ? 'Link' : item.mode === 'shortcut' ? 'ExternalLink' : 'File'}
                size={12}
                style={{ flexShrink: 0, opacity: 0.78 }}
              />
              <span style={{ flex: 1, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                {item.name}
              </span>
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
          ))}
        </div>
      )}
    </div>
  );
};
