// Bidirectional GitHub-Flavored Markdown <-> TipTap (ProseMirror) JSON codec shared by
// Summon macOS (offline WKWebView TipTap bundle) and Summon Windows (Electron React TipTap).
// Uses `marked.lexer` AST tokens directly (never injects untrusted raw HTML into DOM).

import type { JSONContent } from '@tiptap/core';
import { marked, type Token, type Tokens } from 'marked';

const SAFE_LINK_PROTOCOL = /^(https?:|mailto:)/i;

export function sanitizeLinkHref(rawHref: string | null | undefined): string | null {
  if (!rawHref) return null;
  const trimmed = rawHref.trim();
  if (!trimmed) return null;
  if (SAFE_LINK_PROTOCOL.test(trimmed)) return trimmed;
  // Auto-upgrade bare domains like `example.com` typed into link bar, never unsafe schemes
  if (!trimmed.includes(':') && !trimmed.includes(' ') && trimmed.includes('.')) {
    return `https://${trimmed}`;
  }
  return null;
}

type MarkEntry = { type: string; attrs?: Record<string, unknown> };

function pushTextNode(out: JSONContent[], text: string, marks: MarkEntry[]): void {
  if (!text) return;
  const node: JSONContent = { type: 'text', text };
  if (marks.length > 0) {
    node.marks = marks.map((m) => (m.attrs ? { type: m.type, attrs: { ...m.attrs } } : { type: m.type }));
  }
  out.push(node);
}

function appendMark(marks: MarkEntry[], next: MarkEntry): MarkEntry[] {
  if (marks.some((m) => m.type === next.type)) return marks;
  return [...marks, next];
}

const HTML_ENTITY_MAP: Record<string, string> = {
  '&amp;': '&',
  '&lt;': '<',
  '&gt;': '>',
  '&quot;': '"',
  '&#39;': "'",
  '&#x27;': "'",
};

function unescapeHtmlEntities(input: string): string {
  // Single-pass replacement avoids double-unescaping literal strings such as `&amp;lt;`.
  return input.replace(/&(amp|lt|gt|quot|#39|#x27);/g, (entity) => HTML_ENTITY_MAP[entity] ?? entity);
}

/**
 * Converts `marked` inline tokens into TipTap inline `JSONContent[]`, handling nested marks,
 * safe `<u>...</u>` underline pairs, `<br>` tags, and safe-scheme hyperlinks.
 */
function inlineTokensToTiptap(tokens: Token[] | undefined, inheritedMarks: MarkEntry[] = []): JSONContent[] {
  if (!tokens || tokens.length === 0) return [];
  const out: JSONContent[] = [];
  let activeMarks = inheritedMarks;

  for (const token of tokens) {
    switch (token.type) {
      case 'text': {
        const t = token as Tokens.Text;
        if (t.tokens && t.tokens.length > 0) {
          out.push(...inlineTokensToTiptap(t.tokens, activeMarks));
        } else {
          pushTextNode(out, unescapeHtmlEntities(t.text), activeMarks);
        }
        break;
      }
      case 'escape': {
        const t = token as Tokens.Escape;
        pushTextNode(out, unescapeHtmlEntities(t.text), activeMarks);
        break;
      }
      case 'strong': {
        const t = token as Tokens.Strong;
        out.push(...inlineTokensToTiptap(t.tokens, appendMark(activeMarks, { type: 'bold' })));
        break;
      }
      case 'em': {
        const t = token as Tokens.Em;
        out.push(...inlineTokensToTiptap(t.tokens, appendMark(activeMarks, { type: 'italic' })));
        break;
      }
      case 'del': {
        const t = token as Tokens.Del;
        out.push(...inlineTokensToTiptap(t.tokens, appendMark(activeMarks, { type: 'strike' })));
        break;
      }
      case 'codespan': {
        const t = token as Tokens.Codespan;
        pushTextNode(out, unescapeHtmlEntities(t.text), appendMark(activeMarks, { type: 'code' }));
        break;
      }
      case 'br': {
        out.push({ type: 'hardBreak' });
        break;
      }
      case 'link': {
        const t = token as Tokens.Link;
        const safeHref = sanitizeLinkHref(t.href);
        if (safeHref) {
          const linkMarks = appendMark(activeMarks, { type: 'link', attrs: { href: safeHref } });
          if (t.tokens && t.tokens.length > 0) {
            out.push(...inlineTokensToTiptap(t.tokens, linkMarks));
          } else {
            pushTextNode(out, unescapeHtmlEntities(t.text || safeHref), linkMarks);
          }
        } else if (t.tokens && t.tokens.length > 0) {
          out.push(...inlineTokensToTiptap(t.tokens, activeMarks));
        } else {
          pushTextNode(out, unescapeHtmlEntities(t.text), activeMarks);
        }
        break;
      }
      case 'image': {
        // Scratchpad cards do not fetch remote images (local-first privacy); render clean link or alt text
        const t = token as Tokens.Image;
        const label = t.text || t.title || t.href || 'image';
        const safeHref = sanitizeLinkHref(t.href);
        if (safeHref) {
          pushTextNode(out, label, appendMark(activeMarks, { type: 'link', attrs: { href: safeHref } }));
        } else {
          pushTextNode(out, label, activeMarks);
        }
        break;
      }
      case 'html': {
        const raw = (token as Tokens.HTML).raw.trim().toLowerCase();
        if (raw === '<u>') {
          activeMarks = appendMark(activeMarks, { type: 'underline' });
        } else if (raw === '</u>') {
          activeMarks = activeMarks.filter((m) => m.type !== 'underline');
        } else if (raw === '<br>' || raw === '<br/>' || raw === '<br />') {
          out.push({ type: 'hardBreak' });
        } else {
          // Preserve unknown inline HTML literally as plain text (zero DOM injection)
          pushTextNode(out, (token as Tokens.HTML).raw, activeMarks);
        }
        break;
      }
      default: {
        if ('raw' in token && typeof token.raw === 'string') {
          pushTextNode(out, unescapeHtmlEntities(token.raw), activeMarks);
        }
        break;
      }
    }
  }

  return out;
}

function makeParagraph(inlineContent: JSONContent[]): JSONContent {
  return inlineContent.length > 0 ? { type: 'paragraph', content: inlineContent } : { type: 'paragraph' };
}

function listItemTokensToBlocks(item: Tokens.ListItem): JSONContent[] {
  const blocks: JSONContent[] = [];
  const childTokens = item.tokens ?? [];

  for (const tok of childTokens) {
    if (tok.type === 'text') {
      const t = tok as Tokens.Text;
      const inlines = t.tokens ? inlineTokensToTiptap(t.tokens) : inlineTokensToTiptap([t]);
      blocks.push(makeParagraph(inlines));
    } else if (tok.type === 'paragraph') {
      blocks.push(makeParagraph(inlineTokensToTiptap((tok as Tokens.Paragraph).tokens)));
    } else if (tok.type === 'list') {
      blocks.push(...listTokenToTiptapBlocks(tok as Tokens.List));
    } else if (tok.type === 'space') {
      continue;
    } else {
      blocks.push(...blockTokensToTiptap([tok]));
    }
  }

  if (blocks.length === 0) {
    const fallback = item.text ? [{ type: 'text', text: item.text }] : [];
    blocks.push(makeParagraph(fallback));
  }
  return blocks;
}

function listTokenToTiptapBlocks(listToken: Tokens.List): JSONContent[] {
  // Split mixed task + regular items cleanly into contiguous TipTap list blocks
  const result: JSONContent[] = [];
  let currentKind: 'taskList' | 'orderedList' | 'bulletList' | null = null;
  let currentItems: JSONContent[] = [];
  let currentStart = typeof listToken.start === 'number' ? listToken.start : 1;

  const flush = () => {
    if (!currentKind || currentItems.length === 0) return;
    if (currentKind === 'orderedList') {
      result.push({ type: 'orderedList', attrs: { start: currentStart }, content: currentItems });
    } else {
      result.push({ type: currentKind, content: currentItems });
    }
    currentItems = [];
  };

  for (let i = 0; i < listToken.items.length; i++) {
    const item = listToken.items[i];
    const kind: 'taskList' | 'orderedList' | 'bulletList' = item.task
      ? 'taskList'
      : listToken.ordered
        ? 'orderedList'
        : 'bulletList';
    if (kind !== currentKind) {
      flush();
      currentKind = kind;
      if (kind === 'orderedList') {
        currentStart = (typeof listToken.start === 'number' ? listToken.start : 1) + i;
      }
    }
    const content = listItemTokensToBlocks(item);
    if (kind === 'taskList') {
      currentItems.push({
        type: 'taskItem',
        attrs: { checked: Boolean(item.checked) },
        content,
      });
    } else {
      currentItems.push({ type: 'listItem', content });
    }
  }
  flush();
  return result;
}

function tableTokenToTiptap(token: Tokens.Table): JSONContent {
  const rows: JSONContent[] = [];

  if (token.header && token.header.length > 0) {
    rows.push({
      type: 'tableRow',
      content: token.header.map((cell) => ({
        type: 'tableHeader',
        content: [makeParagraph(inlineTokensToTiptap(cell.tokens))],
      })),
    });
  }

  for (const row of token.rows ?? []) {
    rows.push({
      type: 'tableRow',
      content: row.map((cell) => ({
        type: 'tableCell',
        content: [makeParagraph(inlineTokensToTiptap(cell.tokens))],
      })),
    });
  }

  return { type: 'table', content: rows };
}

function blockTokensToTiptap(tokens: Token[]): JSONContent[] {
  const blocks: JSONContent[] = [];

  for (const token of tokens) {
    switch (token.type) {
      case 'space':
        break;
      case 'heading': {
        const t = token as Tokens.Heading;
        const level = Math.max(1, Math.min(4, t.depth));
        const inlines = inlineTokensToTiptap(t.tokens);
        blocks.push({
          type: 'heading',
          attrs: { level },
          ...(inlines.length > 0 ? { content: inlines } : {}),
        });
        break;
      }
      case 'paragraph': {
        const t = token as Tokens.Paragraph;
        blocks.push(makeParagraph(inlineTokensToTiptap(t.tokens)));
        break;
      }
      case 'text': {
        const t = token as Tokens.Text;
        const inlines = t.tokens ? inlineTokensToTiptap(t.tokens) : inlineTokensToTiptap([t]);
        blocks.push(makeParagraph(inlines));
        break;
      }
      case 'blockquote': {
        const t = token as Tokens.Blockquote;
        const inner = blockTokensToTiptap(t.tokens ?? []);
        blocks.push({
          type: 'blockquote',
          content: inner.length > 0 ? inner : [{ type: 'paragraph' }],
        });
        break;
      }
      case 'code': {
        const t = token as Tokens.Code;
        const language = (t.lang ?? '').trim() || null;
        blocks.push({
          type: 'codeBlock',
          attrs: { language },
          ...(t.text ? { content: [{ type: 'text', text: t.text }] } : {}),
        });
        break;
      }
      case 'hr': {
        blocks.push({ type: 'horizontalRule' });
        break;
      }
      case 'list': {
        blocks.push(...listTokenToTiptapBlocks(token as Tokens.List));
        break;
      }
      case 'table': {
        blocks.push(tableTokenToTiptap(token as Tokens.Table));
        break;
      }
      case 'html': {
        const raw = (token as Tokens.HTML).raw.trim();
        if (raw) {
          // Handle standalone `<u>...</u>` lines cleanly (preserving nested inline formatting);
          // preserve all other raw HTML literally as plain text (zero DOM injection).
          const uMatch = raw.match(/^<u>([\s\S]*)<\/u>$/i);
          if (uMatch) {
            const innerTokens = marked.Lexer.lexInline(uMatch[1], { gfm: true, breaks: false });
            blocks.push(makeParagraph(inlineTokensToTiptap(innerTokens, [{ type: 'underline' }])));
          } else {
            blocks.push(makeParagraph([{ type: 'text', text: raw }]));
          }
        }
        break;
      }
      default: {
        if ('raw' in token && typeof token.raw === 'string' && token.raw.trim()) {
          blocks.push(makeParagraph([{ type: 'text', text: token.raw.trim() }]));
        }
        break;
      }
    }
  }

  return blocks;
}

/**
 * Parses GitHub-Flavored Markdown into a clean, safe TipTap/ProseMirror `JSONContent` document.
 */
export function markdownToTiptapDoc(markdown: string): JSONContent {
  const normalized = markdown.replace(/\r\n/g, '\n').replace(/\r/g, '\n');
  if (!normalized.trim()) {
    return { type: 'doc', content: [{ type: 'paragraph' }] };
  }
  const tokens = marked.lexer(normalized, { gfm: true, breaks: false });
  const content = blockTokensToTiptap(tokens);
  return {
    type: 'doc',
    content: content.length > 0 ? content : [{ type: 'paragraph' }],
  };
}

// MARK: - TipTap JSON -> GitHub-Flavored Markdown Serializer

function wrapInlineCode(text: string): string {
  // Choose shortest backtick fence not appearing inside `text`
  let ticks = '`';
  while (text.includes(ticks)) ticks += '`';
  const pad = text.startsWith('`') || text.endsWith('`') ? ' ' : '';
  return `${ticks}${pad}${text}${pad}${ticks}`;
}

function serializeInlineNodes(nodes: JSONContent[] | undefined, inTableCell = false): string {
  if (!nodes || nodes.length === 0) return '';
  let out = '';

  for (const node of nodes) {
    if (node.type === 'hardBreak') {
      out += inTableCell ? '<br>' : '  \n';
      continue;
    }
    if (node.type !== 'text' || !node.text) continue;

    let chunk = node.text;
    if (inTableCell) {
      chunk = chunk.replace(/\|/g, '\\|');
    }

    const marks = node.marks ?? [];
    const hasCode = marks.some((m) => m.type === 'code');
    const hasBold = marks.some((m) => m.type === 'bold');
    const hasItalic = marks.some((m) => m.type === 'italic');
    const hasStrike = marks.some((m) => m.type === 'strike');
    const hasUnderline = marks.some((m) => m.type === 'underline');
    const linkMark = marks.find((m) => m.type === 'link');

    if (hasCode) {
      chunk = wrapInlineCode(chunk);
    } else {
      // Preserve leading/trailing whitespace outside emphasis delimiters so Markdown remains valid
      const leadingWs = chunk.match(/^\s*/)?.[0] ?? '';
      const trailingWs = chunk.match(/\s*$/)?.[0] ?? '';
      let core = chunk.slice(leadingWs.length, chunk.length - trailingWs.length);
      if (core) {
        if (hasBold && hasItalic) {
          core = `***${core}***`;
        } else if (hasBold) {
          core = `**${core}**`;
        } else if (hasItalic) {
          core = `*${core}*`;
        }
        if (hasStrike) {
          core = `~~${core}~~`;
        }
        if (hasUnderline) {
          core = `<u>${core}</u>`;
        }
        chunk = `${leadingWs}${core}${trailingWs}`;
      }
    }

    if (linkMark && typeof linkMark.attrs?.href === 'string' && linkMark.attrs.href.trim()) {
      const safeHref = linkMark.attrs.href.trim().replace(/\(/g, '%28').replace(/\)/g, '%29');
      const safeLabel = chunk.replace(/\[/g, '\\[').replace(/\]/g, '\\]');
      chunk = `[${safeLabel}](${safeHref})`;
    }

    out += chunk;
  }

  return out;
}

function serializeList(node: JSONContent, indentLevel: number): string {
  const items = node.content ?? [];
  const indent = '  '.repeat(indentLevel);
  const lines: string[] = [];
  const startNum = typeof node.attrs?.start === 'number' ? node.attrs.start : 1;

  for (let i = 0; i < items.length; i++) {
    const item = items[i];
    let marker: string;
    if (node.type === 'taskList') {
      marker = item.attrs?.checked ? '- [x] ' : '- [ ] ';
    } else if (node.type === 'orderedList') {
      marker = `${startNum + i}. `;
    } else {
      marker = '- ';
    }

    const childBlocks = item.content ?? [];
    if (childBlocks.length === 0) {
      lines.push(`${indent}${marker}`);
      continue;
    }

    const first = childBlocks[0];
    if (first.type === 'paragraph') {
      lines.push(`${indent}${marker}${serializeInlineNodes(first.content)}`);
    } else {
      const renderedFirst = serializeBlock(first, indentLevel + 1);
      lines.push(`${indent}${marker}${renderedFirst.trimStart()}`);
    }

    for (let c = 1; c < childBlocks.length; c++) {
      const child = childBlocks[c];
      if (child.type === 'bulletList' || child.type === 'orderedList' || child.type === 'taskList') {
        lines.push(serializeList(child, indentLevel + 1));
      } else {
        const subIndent = '  '.repeat(indentLevel + 1);
        const rendered = serializeBlock(child, indentLevel + 1);
        lines.push(
          rendered
            .split('\n')
            .map((l) => `${subIndent}${l}`)
            .join('\n')
        );
      }
    }
  }

  return lines.join('\n');
}

function serializeTable(node: JSONContent): string {
  const rows = node.content ?? [];
  if (rows.length === 0) return '';

  const cellGrid: string[][] = rows.map((row) =>
    (row.content ?? []).map((cell) => {
      const paragraphs = (cell.content ?? []).map((p) =>
        p.type === 'paragraph' ? serializeInlineNodes(p.content, true) : serializeBlock(p, 0)
      );
      return paragraphs.join('<br>').replace(/\n/g, '<br>').trim();
    })
  );

  const colCount = Math.max(1, ...cellGrid.map((r) => r.length));
  const padded = cellGrid.map((r) => {
    const copy = [...r];
    while (copy.length < colCount) copy.push('');
    return copy;
  });

  const formatRow = (cells: string[]) => `| ${cells.join(' | ')} |`;
  const header = formatRow(padded[0]);
  const separator = `| ${Array.from({ length: colCount }, () => '---').join(' | ')} |`;
  const body = padded.slice(1).map(formatRow);

  return [header, separator, ...body].join('\n');
}

function serializeBlock(node: JSONContent, indentLevel = 0): string {
  switch (node.type) {
    case 'heading': {
      const level = Math.max(1, Math.min(4, Number(node.attrs?.level ?? 1)));
      return `${'#'.repeat(level)} ${serializeInlineNodes(node.content)}`;
    }
    case 'paragraph': {
      return serializeInlineNodes(node.content);
    }
    case 'blockquote': {
      const inner = (node.content ?? []).map((child) => serializeBlock(child, indentLevel)).join('\n\n');
      return inner
        .split('\n')
        .map((line) => (line ? `> ${line}` : '>'))
        .join('\n');
    }
    case 'codeBlock': {
      const lang = typeof node.attrs?.language === 'string' ? node.attrs.language.trim() : '';
      const code = (node.content ?? []).map((c) => c.text ?? '').join('');
      const fence = code.includes('```') ? '~~~~' : '```';
      return `${fence}${lang}\n${code}\n${fence}`;
    }
    case 'horizontalRule': {
      return '---';
    }
    case 'bulletList':
    case 'orderedList':
    case 'taskList': {
      return serializeList(node, indentLevel);
    }
    case 'table': {
      return serializeTable(node);
    }
    default: {
      if (node.content) {
        return node.content.map((c) => serializeBlock(c, indentLevel)).join('\n\n');
      }
      return node.text ?? '';
    }
  }
}

/**
 * Serializes a TipTap/ProseMirror `JSONContent` document back into clean GitHub-Flavored Markdown.
 */
export function tiptapJsonToMarkdown(doc: JSONContent): string {
  const blocks = doc.content ?? [];
  if (
    blocks.length === 0 ||
    (blocks.length === 1 &&
      blocks[0].type === 'paragraph' &&
      (!blocks[0].content || blocks[0].content.length === 0))
  ) {
    return '';
  }

  const out: string[] = [];
  for (const block of blocks) {
    out.push(serializeBlock(block, 0));
  }
  // Drop trailing blank paragraphs without collapsing intentional blank lines inside fenced code blocks.
  while (out.length > 0 && out[out.length - 1] === '') {
    out.pop();
  }
  return out.join('\n\n');
}

/**
 * Heuristic used by smart paste when clipboard contains plain text (without HTML):
 * returns `true` when the text looks like structured Markdown so pasting from AI chats,
 * GitHub, or docs auto-converts straight into Notion-style rich blocks.
 */
export function looksLikeMarkdownPaste(text: string): boolean {
  if (!text || text.length < 3 || text.length > 100_000) return false;
  return (
    /^#{1,4}\s+\S/m.test(text) ||
    /^\s*[-*+]\s+\S/m.test(text) ||
    /^\s*\d+\.\s+\S/m.test(text) ||
    /^\s*-\s+\[[ xX]\]\s/m.test(text) ||
    /^```/m.test(text) ||
    /^>\s+\S/m.test(text) ||
    /^\s*\|.+\|\s*\n\s*\|[\s:|-]+\|/m.test(text) ||
    /\*\*[^\s*][^*]*?\*\*/.test(text) ||
    /~~[^\s~][^~]*?~~/.test(text) ||
    /\[[^\]]+\]\(https?:\/\/[^\s)]+\)/.test(text) ||
    /`[^`\n]+`/.test(text)
  );
}
