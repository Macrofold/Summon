import fs from 'node:fs';
import path from 'node:path';
import { performance } from 'node:perf_hooks';
import { describe, expect, it } from 'vitest';
import {
  MAX_INTERACTIVE_PLACEHOLDER_KEYS,
  computeInitialPlaceholderValues,
  containsShellControlCharacters,
  parsePlaceholders,
  renderPlaceholders,
  shellQuote,
} from '../../src/shared/placeholderEngine';

const VECTORS_PATH = path.resolve(__dirname, '../../../shared/test-fixtures/placeholder-vectors.json');

interface VectorFixture {
  version: number;
  fixedContext: { dateIso: string; clipboard: string; activeApp: string };
  vectors: Array<{
    id: string;
    template: string;
    values: Record<string, string>;
    expectedInteractiveKeys: string[];
    expectedControlKindByKey?: Record<string, string>;
    expectedRendered: string;
  }>;
}

describe('EXP01 PlaceholderEngine (Windows)', () => {
  it('passes 100% of shared/test-fixtures/placeholder-vectors.json', () => {
    const fixture = JSON.parse(fs.readFileSync(VECTORS_PATH, 'utf8')) as VectorFixture;
    // Construct local wall-clock date matching the fixed ISO components (2026-12-04 18:15:09)
    const [datePart, timePart] = fixture.fixedContext.dateIso.split('T');
    const [y, m, d] = datePart.split('-').map(Number);
    const [hh, mm, ss] = timePart.split(':').map(Number);
    const fixedDate = new Date(y, m - 1, d, hh, mm, ss);
    const ctx = {
      now: fixedDate,
      clipboardText: fixture.fixedContext.clipboard,
      activeAppName: fixture.fixedContext.activeApp,
      shellDialect: 'posix' as const,
    };

    for (const v of fixture.vectors) {
      const doc = parsePlaceholders(v.template);
      expect(
        doc.fields.map((f) => f.canonicalKey),
        `Vector ${v.id} interactive keys`
      ).toEqual(v.expectedInteractiveKeys);

      if (v.expectedControlKindByKey) {
        for (const [key, expectedKind] of Object.entries(v.expectedControlKindByKey)) {
          expect(doc.fieldsByKey[key]?.control.kind, `Vector ${v.id} control kind for ${key}`).toBe(expectedKind);
        }
      }

      const rendered = renderPlaceholders(doc, v.values, ctx);
      expect(rendered, `Vector ${v.id} rendered output`).toBe(v.expectedRendered);
    }
  });

  it('enforces 50-key cap, preset > lastUsed > inline default precedence, and shell safety helpers', () => {
    const template = Array.from({ length: 60 }, (_, idx) => `{{Key${idx + 1}=d${idx + 1}}}`).join(' ');
    const doc = parsePlaceholders(template);
    expect(doc.fields.length).toBe(MAX_INTERACTIVE_PLACEHOLDER_KEYS);
    expect(doc.fields[0].canonicalKey).toBe('key1');
    expect(doc.fields[49].canonicalKey).toBe('key50');

    const ctx = { now: new Date(2026, 11, 4, 18, 15, 0), clipboardText: 'CLIP', activeAppName: 'VS Code' };
    const vals = computeInitialPlaceholderValues(doc, ctx, {
      activePresetValues: { key1: 'from-preset' },
      lastUsedValues: { key1: 'from-last', key2: 'from-last' },
      useLastUsed: true,
    });
    expect(vals.key1).toBe('from-preset');
    expect(vals.key2).toBe('from-last');
    expect(vals.key3).toBe('d3');

    expect(containsShellControlCharacters('safe-arg_123')).toBe(false);
    expect(containsShellControlCharacters('foo; rm -rf /')).toBe(true);
    expect(shellQuote("it's", 'powershell')).toBe("'it''s'");
  });

  it('EXP-COMP-INLINE-PERF: renders 4 KB prompt with 25 inline tags under < 2 ms per keystroke', () => {
    const parts: string[] = [];
    for (let i = 1; i <= 20; i++) {
      parts.push(
        `Section ${i}: Please review {{Field${i}=value${i}}} for {{Client}} with careful detail. ${'Context text. '.repeat(10)}`
      );
    }
    parts.push('Summary for {{Client}}, {{Client}}, {{Client}}, {{Client}} and {{select: Tone | *Warm, Direct}}.');
    const template = parts.join('\n');
    expect(Buffer.byteLength(template, 'utf8')).toBeGreaterThan(3500);

    const doc = parsePlaceholders(template);
    expect(doc.fields.length).toBe(22);

    const ctx = { now: new Date(2026, 11, 4, 18, 15, 0), clipboardText: 'ENG-99', activeAppName: 'Cursor' };
    const values = computeInitialPlaceholderValues(doc, ctx);
    renderPlaceholders(doc, values, ctx); // warmup

    const iterations = 200;
    const t0 = performance.now();
    for (let step = 0; step < iterations; step++) {
      values.client = `Acme Corp ${step}`;
      const out = renderPlaceholders(doc, values, ctx);
      expect(out.includes(`Acme Corp ${step}`)).toBe(true);
    }
    const elapsedMs = performance.now() - t0;
    const avgMs = elapsedMs / iterations;
    console.log(`[EXP-COMP-INLINE-PERF Windows] avgKeystrokeRenderMs=${avgMs.toFixed(4)}ms total200=${elapsedMs.toFixed(2)}ms`);
    expect(avgMs).toBeLessThan(2.0);
  });
});
