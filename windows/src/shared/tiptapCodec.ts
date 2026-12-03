// Pure lossless serializer between Summon ContentSegment[] and TipTap/ProseMirror JSON documents.

import { CardReference, CardReferenceOptions, ContentSegment, newUpperUUID, normalizeSegments } from './types';

export interface TiptapJsonNode {
  type?: string;
  text?: string;
  attrs?: Record<string, unknown>;
  content?: TiptapJsonNode[];
}

export function segmentsToTiptapInlineNodes(segments: readonly ContentSegment[]): TiptapJsonNode[] {
  const nodes: TiptapJsonNode[] = [];
  for (const seg of normalizeSegments(segments)) {
    if (seg.type === 'text') {
      const parts = seg.text.split('\n');
      for (let i = 0; i < parts.length; i++) {
        if (i > 0) nodes.push({ type: 'hardBreak' });
        if (parts[i].length > 0) {
          nodes.push({ type: 'text', text: parts[i] });
        }
      }
    } else {
      nodes.push({
        type: 'cardReference',
        attrs: {
          occurrenceId: seg.reference.occurrenceId,
          targetCardId: seg.reference.targetCardId,
          options: seg.reference.options ?? null,
        },
      });
    }
  }
  return nodes;
}

export function segmentsToTiptapDoc(segments: readonly ContentSegment[]): TiptapJsonNode {
  const paragraphs: TiptapJsonNode[][] = [[]];

  for (const seg of normalizeSegments(segments)) {
    if (seg.type === 'text') {
      const lines = seg.text.split('\n');
      for (let i = 0; i < lines.length; i++) {
        if (i > 0) paragraphs.push([]);
        if (lines[i].length > 0) {
          paragraphs[paragraphs.length - 1].push({ type: 'text', text: lines[i] });
        }
      }
    } else {
      paragraphs[paragraphs.length - 1].push({
        type: 'cardReference',
        attrs: {
          occurrenceId: seg.reference.occurrenceId,
          targetCardId: seg.reference.targetCardId,
          options: seg.reference.options ?? null,
        },
      });
    }
  }

  return {
    type: 'doc',
    content: paragraphs.map((nodes) =>
      nodes.length > 0 ? { type: 'paragraph', content: nodes } : { type: 'paragraph' }
    ),
  };
}

export function tiptapDocToSegments(doc: TiptapJsonNode): ContentSegment[] {
  const out: ContentSegment[] = [];
  const blocks = doc.content ?? [];

  for (let i = 0; i < blocks.length; i++) {
    if (i > 0) {
      out.push({ type: 'text', text: '\n' });
    }
    const block = blocks[i];
    if (!block.content) continue;
    for (const child of block.content) {
      if (child.type === 'text' && typeof child.text === 'string') {
        out.push({ type: 'text', text: child.text });
      } else if (child.type === 'hardBreak') {
        out.push({ type: 'text', text: '\n' });
      } else if (child.type === 'cardReference' && child.attrs) {
        const targetCardId = String(child.attrs.targetCardId ?? '');
        if (targetCardId) {
          const ref: CardReference = {
            occurrenceId: String(child.attrs.occurrenceId ?? newUpperUUID()),
            targetCardId,
          };
          const rawOpts = child.attrs.options;
          if (rawOpts && typeof rawOpts === 'object' && !Array.isArray(rawOpts)) {
            ref.options = rawOpts as CardReferenceOptions;
          }
          out.push({
            type: 'reference',
            reference: ref,
          });
        }
      }
    }
  }

  return normalizeSegments(out);
}
