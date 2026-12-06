import { describe, expect, it } from 'vitest';
import {
  areScratchpadActiveStatesEqual,
  buildScratchpadThemeVars,
  getScratchpadActiveState,
} from '../../src/shared/scratchpadExtensions';
import {
  looksLikeMarkdownPaste,
  markdownToTiptapDoc,
  sanitizeLinkHref,
  tiptapJsonToMarkdown,
} from '../../src/shared/scratchpadMarkdownCodec';

describe('Scratchpad bidirectional GFM Markdown <-> TipTap JSON codec', () => {
  it('round-trips headings, inline styles, underline, links, lists, tasks, quotes, code blocks, hr, and tables', () => {
    const md = [
      '# Daily Plan',
      '',
      'Ship **bold**, *italic*, ***both***, ~~old~~, <u>underlined</u>, `inline_code`, and [Summon](https://getsummon.app).',
      '',
      '- Bullet one',
      '  - Nested bullet',
      '',
      '1. First step',
      '2. Second step',
      '',
      '- [ ] Pending task',
      '- [x] Completed task',
      '',
      '> Keep it fast and local-first.',
      '',
      '```swift',
      'let x = 42',
      '```',
      '',
      '---',
      '',
      '| Key | Action |',
      '| --- | --- |',
      '| Cmd+K | Insert Link |',
    ].join('\n');

    const doc = markdownToTiptapDoc(md);
    expect(doc.type).toBe('doc');
    const types = (doc.content ?? []).map((n) => n.type);
    expect(types).toEqual([
      'heading',
      'paragraph',
      'bulletList',
      'orderedList',
      'taskList',
      'blockquote',
      'codeBlock',
      'horizontalRule',
      'table',
    ]);

    const serialized = tiptapJsonToMarkdown(doc);
    expect(serialized).toBe(md);
  });

  it('splits mixed bullet and task items cleanly into separate TipTap list nodes', () => {
    const md = ['- Regular bullet', '- [ ] Checkbox item', '- [x] Checked item'].join('\n');
    const doc = markdownToTiptapDoc(md);
    expect((doc.content ?? []).map((n) => n.type)).toEqual(['bulletList', 'taskList']);
    const roundTripped = tiptapJsonToMarkdown(doc);
    expect(roundTripped).toContain('- Regular bullet');
    expect(roundTripped).toContain('- [ ] Checkbox item');
    expect(roundTripped).toContain('- [x] Checked item');
  });

  it('sanitizes unsafe URL schemes and never injects raw HTML script tags', () => {
    expect(sanitizeLinkHref('javascript:alert(1)')).toBeNull();
    expect(sanitizeLinkHref('data:text/html,<h1>x</h1>')).toBeNull();
    expect(sanitizeLinkHref('vbscript:msgbox(1)')).toBeNull();
    expect(sanitizeLinkHref('https://example.com/docs')).toBe('https://example.com/docs');
    expect(sanitizeLinkHref('mailto:hello@example.com')).toBe('mailto:hello@example.com');
    expect(sanitizeLinkHref('example.com')).toBe('https://example.com');

    const unsafe = '[Click me](javascript:alert(1)) and <script>alert(1)</script>';
    const doc = markdownToTiptapDoc(unsafe);
    const jsonStr = JSON.stringify(doc);
    expect(jsonStr).not.toContain('javascript:');
    const serialized = tiptapJsonToMarkdown(doc);
    expect(serialized).toContain('Click me');
    expect(serialized).not.toContain('javascript:');
  });

  it('handles empty documents and embedded backticks in inline code cleanly', () => {
    expect(tiptapJsonToMarkdown(markdownToTiptapDoc(''))).toBe('');
    expect(tiptapJsonToMarkdown(markdownToTiptapDoc('   \n  '))).toBe('');

    const doc = {
      type: 'doc',
      content: [
        {
          type: 'paragraph',
          content: [{ type: 'text', text: 'a`b', marks: [{ type: 'code' }] }],
        },
      ],
    };
    expect(tiptapJsonToMarkdown(doc)).toBe('``a`b``');
  });

  it('detects structured Markdown on plain-text paste accurately', () => {
    expect(looksLikeMarkdownPaste('# Heading\n\n- item 1')).toBe(true);
    expect(looksLikeMarkdownPaste('Check **important** and [docs](https://example.com)')).toBe(true);
    expect(looksLikeMarkdownPaste('| A | B |\n| --- | --- |\n| 1 | 2 |')).toBe(true);
    expect(looksLikeMarkdownPaste('Just a normal plain sentence without formatting.')).toBe(false);
    expect(looksLikeMarkdownPaste('hi')).toBe(false);
  });

  it('unescapes HTML entities in a single pass so &amp;lt; never double-unescapes to <', () => {
    const doc = markdownToTiptapDoc('Keep `&amp;lt;tag&amp;gt;` and &amp;lt;literal&amp;gt; intact');
    const serialized = tiptapJsonToMarkdown(doc);
    expect(serialized).toContain('`&lt;tag&gt;`');
    expect(serialized).toContain('&lt;literal&gt;');
    expect(serialized).not.toContain('<literal>');
  });

  it('parses nested inline Markdown inside standalone <u>...</u> blocks', () => {
    const doc = markdownToTiptapDoc('<u>**bold** and *italic*</u>');
    const para = doc.content?.[0];
    expect(para?.type).toBe('paragraph');
    const boldUnderlined = (para?.content ?? []).find((n) => n.text === 'bold');
    const italicUnderlined = (para?.content ?? []).find((n) => n.text === 'italic');
    expect(boldUnderlined?.marks?.map((m) => m.type).sort()).toEqual(['bold', 'underline']);
    expect(italicUnderlined?.marks?.map((m) => m.type).sort()).toEqual(['italic', 'underline']);
  });

  it('percent-encodes parentheses in link URLs and escapes brackets in labels cleanly', () => {
    const urlWithParens = 'https://en.wikipedia.org/wiki/Swift_(programming_language)';
    const doc = {
      type: 'doc',
      content: [
        {
          type: 'paragraph',
          content: [
            {
              type: 'text',
              text: 'Swift [lang]',
              marks: [{ type: 'link', attrs: { href: urlWithParens } }],
            },
          ],
        },
      ],
    };
    const md = tiptapJsonToMarkdown(doc);
    expect(md).toBe('[Swift \\[lang\\]](https://en.wikipedia.org/wiki/Swift_%28programming_language%29)');

    const reparsed = markdownToTiptapDoc(md);
    const linkNode = reparsed.content?.[0]?.content?.[0];
    expect(linkNode?.marks?.[0]?.attrs?.href).toBe(
      'https://en.wikipedia.org/wiki/Swift_%28programming_language%29'
    );
  });

  it('preserves intentional consecutive blank lines inside fenced code blocks', () => {
    const md = ['```python', 'def a():', '    pass', '', '', 'def b():', '    pass', '```'].join('\n');
    const doc = markdownToTiptapDoc(md);
    expect(tiptapJsonToMarkdown(doc)).toBe(md);
  });

  it('builds shared WCAG Scratchpad CSS variables and compares active formatting states cleanly', () => {
    const vars = buildScratchpadThemeVars({
      bgHex: '#191724',
      fgHex: '#E0DEF4',
      accentHex: '#EBBCBA',
      accentTextHex: '#191724',
      isDark: true,
      fontSize: 14,
      padX: '4px',
      padY: '4px',
    });
    expect(vars['--sp-accent']).toBe('#EBBCBA');
    expect(vars['--sp-accent-text']).toBe('#191724');
    expect(vars['--sp-font-size']).toBe('14px');
    expect(vars['--sp-pad-x']).toBe('4px');

    const emptyA = getScratchpadActiveState(null);
    const emptyB = getScratchpadActiveState(null);
    expect(areScratchpadActiveStatesEqual(emptyA, emptyB)).toBe(true);
    expect(areScratchpadActiveStatesEqual(emptyA, { ...emptyB, bold: true })).toBe(false);
    expect(areScratchpadActiveStatesEqual(null, emptyB)).toBe(false);
  });
});
