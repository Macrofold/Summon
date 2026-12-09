// Lightweight, zero-dependency Rich Assistant Markdown renderer shared by `AITaskResultWindow`
// and `PinnedCardWindow` (headings, fenced code blocks with 1-click Copy, blockquotes, lists,
// inline formatting, clickable links, and file-path pills).

import React, { useMemo } from 'react';

const INLINE_MD_RE = /(\[([^\]]+)\]\((https?:\/\/[^\s)]+)\)|`([^`]+)`|\*\*([^*]+)\*\*|~~([^~]+)~~|\*([^*]+)\*)/g;

function renderInlineAssistantText(text: string, prefix: string): React.ReactNode[] {
  const nodes: React.ReactNode[] = [];
  INLINE_MD_RE.lastIndex = 0;
  let lastIdx = 0;
  let match: RegExpExecArray | null;
  let part = 0;
  while ((match = INLINE_MD_RE.exec(text)) !== null) {
    if (match.index > lastIdx) nodes.push(text.slice(lastIdx, match.index));
    const key = `${prefix}-${part++}`;
    if (match[2] && match[3]) {
      const href = match[3];
      nodes.push(
        <a
          key={key}
          href={href}
          onClick={(e) => {
            e.preventDefault();
            void window.summon.browserOpenExternal(href);
          }}
          style={{ color: 'var(--accent)', textDecoration: 'underline' }}
        >
          {match[2]}
        </a>
      );
    } else if (match[4] !== undefined) {
      nodes.push(
        <code
          key={key}
          style={{
            fontFamily: 'monospace',
            fontSize: '0.92em',
            padding: '0 4px',
            borderRadius: 4,
            background: 'rgba(128,128,128,0.18)',
          }}
        >
          {match[4]}
        </code>
      );
    } else if (match[5] !== undefined) {
      nodes.push(<strong key={key}>{match[5]}</strong>);
    } else if (match[6] !== undefined) {
      nodes.push(<del key={key}>{match[6]}</del>);
    } else if (match[7] !== undefined) {
      nodes.push(<em key={key}>{match[7]}</em>);
    }
    lastIdx = INLINE_MD_RE.lastIndex;
  }
  if (lastIdx < text.length) nodes.push(text.slice(lastIdx));
  return nodes;
}

type MarkdownBlock =
  | { kind: 'code'; language: string; code: string }
  | { kind: 'heading'; level: number; text: string }
  | { kind: 'quote'; text: string }
  | { kind: 'list'; items: string[] }
  | { kind: 'paragraph'; text: string };

function parseLightweightMarkdown(raw: string): MarkdownBlock[] {
  const lines = raw.replace(/\r\n/g, '\n').split('\n');
  const blocks: MarkdownBlock[] = [];
  let i = 0;
  let para: string[] = [];

  const flushPara = () => {
    const joined = para.join('\n').trim();
    if (joined) blocks.push({ kind: 'paragraph', text: joined });
    para = [];
  };

  while (i < lines.length) {
    const line = lines[i];
    const fence = line.match(/^```([\w.+-]*)\s*$/);
    if (fence) {
      flushPara();
      const lang = fence[1] || '';
      const codeLines: string[] = [];
      i++;
      while (i < lines.length && !/^```\s*$/.test(lines[i])) {
        codeLines.push(lines[i]);
        i++;
      }
      if (i < lines.length) i++;
      blocks.push({ kind: 'code', language: lang, code: codeLines.join('\n') });
      continue;
    }

    const heading = line.match(/^(#{1,4})\s+(.+)$/);
    if (heading) {
      flushPara();
      blocks.push({ kind: 'heading', level: heading[1].length, text: heading[2].trim() });
      i++;
      continue;
    }

    if (/^>\s?/.test(line)) {
      flushPara();
      const quoteLines: string[] = [];
      while (i < lines.length && /^>\s?/.test(lines[i])) {
        quoteLines.push(lines[i].replace(/^>\s?/, ''));
        i++;
      }
      blocks.push({ kind: 'quote', text: quoteLines.join('\n') });
      continue;
    }

    if (/^\s*[-*•]\s+/.test(line)) {
      flushPara();
      const items: string[] = [];
      while (i < lines.length && /^\s*[-*•]\s+/.test(lines[i])) {
        items.push(lines[i].replace(/^\s*[-*•]\s+/, ''));
        i++;
      }
      blocks.push({ kind: 'list', items });
      continue;
    }

    if (!line.trim()) {
      flushPara();
      i++;
      continue;
    }

    para.push(line);
    i++;
  }
  flushPara();
  return blocks;
}

function extractLinksAndFiles(markdown: string): { links: string[]; files: string[] } {
  const linkSet = new Set<string>();
  const fileSet = new Set<string>();
  const urlRe = /https?:\/\/[^\s<>()\]"']+/g;
  for (const m of markdown.matchAll(urlRe)) {
    linkSet.add(m[0].replace(/[.,;:!?]+$/, ''));
  }
  const fileRe = /(?:^|[\s(`"'])((?:[A-Za-z]:\\|\/|~\/|\.\.?\/)[\w./\\-]+\.[A-Za-z0-9]{1,10}(?::\d+)?)/g;
  for (const m of markdown.matchAll(fileRe)) {
    const candidate = m[1];
    if (!candidate.startsWith('//')) fileSet.add(candidate);
  }
  return { links: Array.from(linkSet).slice(0, 8), files: Array.from(fileSet).slice(0, 8) };
}

export interface RichAssistantMarkdownProps {
  markdown: string;
  compact?: boolean;
  onCopy: (text: string, toast: string) => void;
}

export const RichAssistantMarkdown: React.FC<RichAssistantMarkdownProps> = ({
  markdown,
  compact = false,
  onCopy,
}) => {
  const blocks = useMemo(() => parseLightweightMarkdown(markdown), [markdown]);
  const { links, files } = useMemo(() => extractLinksAndFiles(markdown), [markdown]);
  const baseFontSize = compact ? 12 : 13;

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: compact ? 6 : 8, fontSize: baseFontSize, lineHeight: 1.5, userSelect: 'text' }}>
      {blocks.map((block, idx) => {
        if (block.kind === 'code') {
          return (
            <div
              key={idx}
              style={{
                borderRadius: 8,
                border: '1px solid var(--border)',
                background: 'var(--bg-panel)',
                overflow: 'hidden',
              }}
            >
              <div
                style={{
                  display: 'flex',
                  justifyContent: 'space-between',
                  alignItems: 'center',
                  padding: compact ? '3px 8px' : '4px 10px',
                  borderBottom: '1px solid var(--border)',
                  background: 'var(--bg-header)',
                  fontSize: compact ? 10 : 11,
                  color: 'var(--text-secondary)',
                }}
              >
                <span style={{ fontFamily: 'monospace' }}>{block.language || 'code'}</span>
                <button
                  type="button"
                  className="summon-btn"
                  style={{ padding: '1px 7px', fontSize: 10 }}
                  onClick={() => onCopy(block.code, 'Copied code block')}
                >
                  Copy
                </button>
              </div>
              <pre
                style={{
                  margin: 0,
                  padding: compact ? '7px 9px' : '9px 11px',
                  overflowX: 'auto',
                  fontFamily: 'monospace',
                  fontSize: compact ? 11 : 12,
                  lineHeight: 1.45,
                }}
              >
                {block.code}
              </pre>
            </div>
          );
        }
        if (block.kind === 'heading') {
          const sizes = compact ? [14, 13, 12.5, 12] : [15.5, 14.5, 13.5, 13];
          return (
            <div key={idx} style={{ fontWeight: 700, fontSize: sizes[block.level - 1] ?? baseFontSize, marginTop: 2 }}>
              {renderInlineAssistantText(block.text, `h-${idx}`)}
            </div>
          );
        }
        if (block.kind === 'quote') {
          return (
            <div
              key={idx}
              style={{
                borderLeft: '2.5px solid var(--accent)',
                paddingLeft: 10,
                color: 'var(--text-secondary)',
                whiteSpace: 'pre-wrap',
              }}
            >
              {renderInlineAssistantText(block.text, `q-${idx}`)}
            </div>
          );
        }
        if (block.kind === 'list') {
          return (
            <ul key={idx} style={{ margin: 0, paddingLeft: 18, display: 'flex', flexDirection: 'column', gap: 3 }}>
              {block.items.map((item, j) => (
                <li key={j}>{renderInlineAssistantText(item, `li-${idx}-${j}`)}</li>
              ))}
            </ul>
          );
        }
        return (
          <div key={idx} style={{ whiteSpace: 'pre-wrap' }}>
            {renderInlineAssistantText(block.text, `p-${idx}`)}
          </div>
        );
      })}

      {!compact && (files.length > 0 || links.length > 0) && (
        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, marginTop: 2 }}>
          {files.map((filePath) => (
            <button
              key={`f:${filePath}`}
              type="button"
              className="summon-btn"
              title={`Click or right-click to copy path: ${filePath}`}
              style={{ padding: '2px 8px', fontSize: 11, fontFamily: 'monospace' }}
              onClick={() => onCopy(filePath, 'Copied file path')}
              onContextMenu={(e) => {
                e.preventDefault();
                onCopy(filePath, 'Copied file path');
              }}
            >
              📄 {filePath}
            </button>
          ))}
          {links.map((url) => (
            <button
              key={`u:${url}`}
              type="button"
              className="summon-btn"
              title={`Click to open · Right-click to copy: ${url}`}
              style={{ padding: '2px 8px', fontSize: 11, color: 'var(--accent)' }}
              onClick={() => void window.summon.browserOpenExternal(url)}
              onContextMenu={(e) => {
                e.preventDefault();
                onCopy(url, 'Copied link');
              }}
            >
              ↗ {url.replace(/^https?:\/\//, '').slice(0, 44)}
            </button>
          ))}
        </div>
      )}
    </div>
  );
};
