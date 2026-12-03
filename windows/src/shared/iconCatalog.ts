// Exact 142 curated SymbolCatalog IDs (+ 3 card-type badge defaults) mapped 1:1 to verified lucide-react icons.
// Stores canonical SF Symbol IDs in JSON so macOS <-> Windows workspaces round-trip with zero migration.

import { foldForPrefilter } from './searchEngine';
import { CardType } from './types';

export type SymbolCategory =
  | 'All'
  | 'Writing'
  | 'Code'
  | 'Research'
  | 'Planning'
  | 'People'
  | 'Personal'
  | 'Communication'
  | 'Media'
  | 'Tools';

export const SYMBOL_CATEGORIES: readonly SymbolCategory[] = [
  'All',
  'Writing',
  'Code',
  'Research',
  'Planning',
  'People',
  'Personal',
  'Communication',
  'Media',
  'Tools',
];

export interface SymbolCatalogItem {
  /** Canonical cross-OS icon ID (matches macOS SymbolCatalog.swift verbatim). */
  name: string;
  label: string;
  category: Exclude<SymbolCategory, 'All'>;
  keywords: readonly string[];
  /** Verified export name in `lucide-react`. */
  lucideName: string;
}

export const DEFAULT_SYMBOL_NAME = 'doc.text';

export const CARD_TYPE_FALLBACK_LUCIDE: Record<CardType, string> = {
  snippet: 'Copy',
  terminal: 'Terminal',
  browser: 'Globe',
  checklist: 'ListChecks',
  scratchpad: 'FileText',
  file_board: 'Folder',
  launcher: 'ExternalLink',
  macro: 'Layers',
  ai_task: 'Sparkles',
  ai_chat: 'MessageSquare',
};

export const ALL_CURATED_SYMBOLS: readonly SymbolCatalogItem[] = [
  // Writing (23)
  { name: 'doc.text', label: 'Document', category: 'Writing', keywords: ['snippet', 'text', 'note', 'prompt', 'page'], lucideName: 'FileText' },
  { name: 'doc.plaintext', label: 'Plain Text', category: 'Writing', keywords: ['markdown', 'draft', 'copy'], lucideName: 'File' },
  { name: 'doc.richtext', label: 'Rich Text', category: 'Writing', keywords: ['article', 'formatted', 'report'], lucideName: 'FileType' },
  { name: 'doc.append', label: 'Append Document', category: 'Writing', keywords: ['add', 'section', 'compose'], lucideName: 'FilePlus' },
  { name: 'doc.on.doc', label: 'Copy Pages', category: 'Writing', keywords: ['duplicate', 'template', 'snippet'], lucideName: 'Files' },
  { name: 'doc.on.clipboard', label: 'Clipboard', category: 'Writing', keywords: ['paste', 'copy', 'buffer'], lucideName: 'Clipboard' },
  { name: 'note.text', label: 'Note', category: 'Writing', keywords: ['memo', 'reminder', 'quick'], lucideName: 'StickyNote' },
  { name: 'pencil', label: 'Pencil', category: 'Writing', keywords: ['edit', 'write', 'draft', 'author'], lucideName: 'Pencil' },
  { name: 'pencil.line', label: 'Writing Line', category: 'Writing', keywords: ['compose', 'revise', 'copyedit'], lucideName: 'PenLine' },
  { name: 'pencil.and.outline', label: 'Outline', category: 'Writing', keywords: ['structure', 'plan', 'draft'], lucideName: 'PenTool' },
  { name: 'highlighter', label: 'Highlighter', category: 'Writing', keywords: ['emphasize', 'review', 'annotate'], lucideName: 'Highlighter' },
  { name: 'text.alignleft', label: 'Paragraph', category: 'Writing', keywords: ['prose', 'format', 'copy'], lucideName: 'AlignLeft' },
  { name: 'text.quote', label: 'Quote', category: 'Writing', keywords: ['citation', 'excerpt', 'callout'], lucideName: 'Quote' },
  { name: 'list.bullet', label: 'Bullet List', category: 'Writing', keywords: ['points', 'summary', 'items'], lucideName: 'List' },
  { name: 'list.number', label: 'Numbered List', category: 'Writing', keywords: ['steps', 'procedure', 'instructions'], lucideName: 'ListOrdered' },
  { name: 'text.book.closed', label: 'Handbook', category: 'Writing', keywords: ['guide', 'manual', 'reference', 'rules'], lucideName: 'BookMarked' },
  { name: 'book', label: 'Book', category: 'Writing', keywords: ['reading', 'story', 'lore', 'chapter'], lucideName: 'Book' },
  { name: 'book.pages', label: 'Pages', category: 'Writing', keywords: ['manuscript', 'chapters', 'notes'], lucideName: 'BookOpen' },
  { name: 'character.book.closed', label: 'Dictionary', category: 'Writing', keywords: ['glossary', 'terms', 'vocabulary'], lucideName: 'BookA' },
  { name: 'signature', label: 'Signature', category: 'Writing', keywords: ['signoff', 'closing', 'email'], lucideName: 'Signature' },
  { name: 'textformat', label: 'Typography', category: 'Writing', keywords: ['style', 'tone', 'voice'], lucideName: 'Type' },
  { name: 'newspaper', label: 'Newsletter', category: 'Writing', keywords: ['briefing', 'update', 'press'], lucideName: 'Newspaper' },
  { name: 'scroll', label: 'Scroll', category: 'Writing', keywords: ['lore', 'legend', 'script', 'rpg'], lucideName: 'ScrollText' },

  // Code (25)
  { name: 'chevron.left.forwardslash.chevron.right', label: 'Code', category: 'Code', keywords: ['programming', 'dev', 'source', 'script'], lucideName: 'Code' },
  { name: 'terminal', label: 'Terminal', category: 'Code', keywords: ['cli', 'shell', 'bash', 'zsh', 'command'], lucideName: 'Terminal' },
  { name: 'apple.terminal', label: 'Console', category: 'Code', keywords: ['command', 'prompt', 'shell'], lucideName: 'SquareTerminal' },
  { name: 'curlybraces', label: 'JSON / Braces', category: 'Code', keywords: ['schema', 'object', 'api', 'code'], lucideName: 'Braces' },
  { name: 'curlybraces.square', label: 'Block Code', category: 'Code', keywords: ['syntax', 'module', 'package'], lucideName: 'FileCode' },
  { name: 'cpu', label: 'CPU', category: 'Code', keywords: ['compute', 'performance', 'system', 'architecture'], lucideName: 'Cpu' },
  { name: 'memorychip', label: 'Memory', category: 'Code', keywords: ['ram', 'cache', 'hardware'], lucideName: 'MemoryStick' },
  { name: 'server.rack', label: 'Server', category: 'Code', keywords: ['backend', 'infra', 'cloud', 'deploy'], lucideName: 'Server' },
  { name: 'externaldrive', label: 'Database', category: 'Code', keywords: ['storage', 'disk', 'sql', 'persistence'], lucideName: 'HardDrive' },
  { name: 'cylinder.split.1x2', label: 'Data Store', category: 'Code', keywords: ['database', 'table', 'sql', 'schema'], lucideName: 'Database' },
  { name: 'ladybug', label: 'Bug', category: 'Code', keywords: ['debug', 'fix', 'issue', 'qa', 'error'], lucideName: 'Bug' },
  { name: 'ant', label: 'Inspect Bug', category: 'Code', keywords: ['triage', 'defect', 'trace'], lucideName: 'BugPlay' },
  { name: 'hammer', label: 'Build', category: 'Code', keywords: ['compile', 'tool', 'refactor'], lucideName: 'Hammer' },
  { name: 'wrench.and.screwdriver', label: 'Engineering', category: 'Code', keywords: ['fix', 'maintain', 'config', 'setup'], lucideName: 'Wrench' },
  { name: 'gearshape', label: 'Settings', category: 'Code', keywords: ['config', 'options', 'preferences'], lucideName: 'Settings' },
  { name: 'gearshape.2', label: 'Automation', category: 'Code', keywords: ['pipeline', 'workflow', 'ci', 'cd'], lucideName: 'Cog' },
  { name: 'arrow.triangle.branch', label: 'Git Branch', category: 'Code', keywords: ['git', 'pr', 'merge', 'version'], lucideName: 'GitBranch' },
  { name: 'arrow.triangle.pull', label: 'Pull Request', category: 'Code', keywords: ['review', 'git', 'diff', 'code review'], lucideName: 'GitPullRequest' },
  { name: 'shippingbox', label: 'Package', category: 'Code', keywords: ['release', 'bundle', 'dependency', 'ship'], lucideName: 'Package' },
  { name: 'lock.shield', label: 'Security', category: 'Code', keywords: ['auth', 'hardening', 'audit', 'privacy'], lucideName: 'Shield' },
  { name: 'checkmark.shield', label: 'Verified', category: 'Code', keywords: ['safe', 'compliance', 'test', 'pass'], lucideName: 'ShieldCheck' },
  { name: 'network', label: 'Network', category: 'Code', keywords: ['http', 'api', 'web', 'rest', 'graphql'], lucideName: 'Network' },
  { name: 'bolt', label: 'Performance', category: 'Code', keywords: ['fast', 'optimize', 'speed', 'latency'], lucideName: 'Zap' },
  { name: 'gauge.with.dots.needle.67percent', label: 'Benchmark', category: 'Code', keywords: ['metrics', 'speed', 'profiling'], lucideName: 'Gauge' },
  { name: 'testtube.2', label: 'Tests', category: 'Code', keywords: ['unit', 'spec', 'qa', 'experiment'], lucideName: 'FlaskConical' },

  // Research (18)
  { name: 'magnifyingglass', label: 'Search', category: 'Research', keywords: ['find', 'lookup', 'query', 'explore'], lucideName: 'Search' },
  { name: 'sparkle.magnifyingglass', label: 'Deep Research', category: 'Research', keywords: ['investigate', 'discover', 'analysis'], lucideName: 'SearchCode' },
  { name: 'binoculars', label: 'Explore', category: 'Research', keywords: ['scout', 'review', 'survey'], lucideName: 'Binoculars' },
  { name: 'scope', label: 'Focus', category: 'Research', keywords: ['target', 'precision', 'objective'], lucideName: 'Crosshair' },
  { name: 'lightbulb', label: 'Idea', category: 'Research', keywords: ['brainstorm', 'insight', 'concept', 'hypothesis'], lucideName: 'Lightbulb' },
  { name: 'brain', label: 'Thinking', category: 'Research', keywords: ['reasoning', 'strategy', 'mental model'], lucideName: 'Brain' },
  { name: 'atom', label: 'Science', category: 'Research', keywords: ['physics', 'lab', 'theory', 'model'], lucideName: 'Atom' },
  { name: 'flask', label: 'Experiment', category: 'Research', keywords: ['chemistry', 'test', 'prototype'], lucideName: 'FlaskConical' },
  { name: 'chart.bar', label: 'Bar Chart', category: 'Research', keywords: ['data', 'analytics', 'metrics', 'stats'], lucideName: 'BarChart3' },
  { name: 'chart.xyaxis.line', label: 'Trend', category: 'Research', keywords: ['growth', 'graph', 'report', 'forecast'], lucideName: 'TrendingUp' },
  { name: 'chart.pie', label: 'Breakdown', category: 'Research', keywords: ['distribution', 'share', 'ratio'], lucideName: 'PieChart' },
  { name: 'tablecells', label: 'Table', category: 'Research', keywords: ['matrix', 'spreadsheet', 'comparison'], lucideName: 'Table' },
  { name: 'globe', label: 'Web / Global', category: 'Research', keywords: ['world', 'sources', 'internet', 'market'], lucideName: 'Globe' },
  { name: 'graduationcap', label: 'Study', category: 'Research', keywords: ['learn', 'academic', 'paper', 'course'], lucideName: 'GraduationCap' },
  { name: 'books.vertical', label: 'Library', category: 'Research', keywords: ['archive', 'collection', 'knowledge'], lucideName: 'Library' },
  { name: 'bookmark', label: 'Bookmark', category: 'Research', keywords: ['save', 'reference', 'favorite'], lucideName: 'Bookmark' },
  { name: 'link', label: 'Link', category: 'Research', keywords: ['reference', 'url', 'citation', 'connect'], lucideName: 'Link' },
  { name: 'eye', label: 'Review', category: 'Research', keywords: ['inspect', 'observe', 'audit', 'check'], lucideName: 'Eye' },

  // Planning (18)
  { name: 'checklist', label: 'Checklist', category: 'Planning', keywords: ['tasks', 'todo', 'acceptance', 'criteria'], lucideName: 'ListChecks' },
  { name: 'checkmark.circle', label: 'Done', category: 'Planning', keywords: ['complete', 'approve', 'verified'], lucideName: 'CheckCircle2' },
  { name: 'calendar', label: 'Calendar', category: 'Planning', keywords: ['schedule', 'date', 'sprint', 'deadline'], lucideName: 'Calendar' },
  { name: 'clock', label: 'Clock', category: 'Planning', keywords: ['time', 'duration', 'estimate', 'timer'], lucideName: 'Clock' },
  { name: 'flag', label: 'Milestone', category: 'Planning', keywords: ['goal', 'priority', 'marker'], lucideName: 'Flag' },
  { name: 'target', label: 'Goal', category: 'Planning', keywords: ['okr', 'objective', 'kpi', 'aim'], lucideName: 'Target' },
  { name: 'map', label: 'Roadmap', category: 'Planning', keywords: ['journey', 'strategy', 'plan', 'direction'], lucideName: 'Map' },
  { name: 'signpost.right', label: 'Decision', category: 'Planning', keywords: ['direction', 'choice', 'tradeoff'], lucideName: 'Signpost' },
  { name: 'square.grid.2x2', label: 'Matrix', category: 'Planning', keywords: ['canvas', 'board', 'quadrant', 'layout'], lucideName: 'LayoutGrid' },
  { name: 'rectangle.3.group', label: 'Kanban', category: 'Planning', keywords: ['columns', 'board', 'workflow', 'project'], lucideName: 'Columns3' },
  { name: 'folder', label: 'Project', category: 'Planning', keywords: ['collection', 'workspace', 'files'], lucideName: 'Folder' },
  { name: 'tray.full', label: 'Backlog', category: 'Planning', keywords: ['inbox', 'queue', 'triage'], lucideName: 'Inbox' },
  { name: 'briefcase', label: 'Work', category: 'Planning', keywords: ['business', 'client', 'project', 'enterprise'], lucideName: 'Briefcase' },
  { name: 'building.2', label: 'Organization', category: 'Planning', keywords: ['company', 'team', 'office'], lucideName: 'Building2' },
  { name: 'dollarsign.circle', label: 'Budget', category: 'Planning', keywords: ['finance', 'pricing', 'cost', 'revenue'], lucideName: 'CircleDollarSign' },
  { name: 'exclamationmark.triangle', label: 'Risk', category: 'Planning', keywords: ['warning', 'blocker', 'caution'], lucideName: 'AlertTriangle' },
  { name: 'star', label: 'Priority', category: 'Planning', keywords: ['favorite', 'important', 'featured'], lucideName: 'Star' },
  { name: 'pin', label: 'Pinned', category: 'Planning', keywords: ['sticky', 'important', 'keep'], lucideName: 'Pin' },

  // People (11)
  { name: 'person', label: 'Person', category: 'People', keywords: ['user', 'persona', 'profile', 'author'], lucideName: 'User' },
  { name: 'person.2', label: 'Team', category: 'People', keywords: ['collaborate', 'group', 'meeting', 'pair'], lucideName: 'Users' },
  { name: 'person.3', label: 'Audience', category: 'People', keywords: ['community', 'customers', 'stakeholders'], lucideName: 'UserRound' },
  { name: 'person.crop.circle', label: 'Role', category: 'People', keywords: ['persona', 'system prompt', 'identity'], lucideName: 'CircleUser' },
  { name: 'person.text.rectangle', label: 'Bio / Card', category: 'People', keywords: ['contact', 'profile', 'character'], lucideName: 'Contact' },
  { name: 'figure.walk', label: 'User Flow', category: 'People', keywords: ['journey', 'walkthrough', 'onboarding'], lucideName: 'Footprints' },
  { name: 'hand.raised', label: 'Guardrail', category: 'People', keywords: ['stop', 'constraint', 'policy', 'rule'], lucideName: 'Hand' },
  { name: 'hand.thumbsup', label: 'Approval', category: 'People', keywords: ['good', 'positive', 'feedback'], lucideName: 'ThumbsUp' },
  { name: 'theatermasks', label: 'Persona', category: 'People', keywords: ['roleplay', 'voice', 'character', 'acting'], lucideName: 'Drama' },
  { name: 'crown', label: 'Leader', category: 'People', keywords: ['executive', 'vip', 'king', 'game master'], lucideName: 'Crown' },
  { name: 'shield', label: 'Defense', category: 'People', keywords: ['rpg', 'guard', 'protect', 'legend'], lucideName: 'Shield' },

  // Personal (17)
  { name: 'house', label: 'Home', category: 'Personal', keywords: ['personal', 'life', 'daily'], lucideName: 'Home' },
  { name: 'heart', label: 'Heart', category: 'Personal', keywords: ['love', 'favorite', 'health', 'care'], lucideName: 'Heart' },
  { name: 'sun.max', label: 'Morning', category: 'Personal', keywords: ['daily', 'bright', 'energy', 'day'], lucideName: 'Sun' },
  { name: 'moon.stars', label: 'Evening', category: 'Personal', keywords: ['night', 'journal', 'reflect', 'sleep'], lucideName: 'MoonStar' },
  { name: 'cup.and.saucer', label: 'Coffee', category: 'Personal', keywords: ['break', 'casual', 'chat', 'morning'], lucideName: 'Coffee' },
  { name: 'leaf', label: 'Calm', category: 'Personal', keywords: ['nature', 'growth', 'wellness', 'fresh'], lucideName: 'Leaf' },
  { name: 'flame', label: 'Focus / Streak', category: 'Personal', keywords: ['hot', 'urgent', 'passion', 'fire'], lucideName: 'Flame' },
  { name: 'sparkles', label: 'Polish', category: 'Personal', keywords: ['magic', 'enhance', 'refine', 'shine'], lucideName: 'Sparkles' },
  { name: 'wand.and.stars', label: 'Transform', category: 'Personal', keywords: ['magic', 'create', 'style', 'rpg'], lucideName: 'WandSparkles' },
  { name: 'dice', label: 'Dice / Game', category: 'Personal', keywords: ['rpg', 'open legend', 'tabletop', 'random'], lucideName: 'Dices' },
  { name: 'gamecontroller', label: 'Gaming', category: 'Personal', keywords: ['play', 'campaign', 'quest'], lucideName: 'Gamepad2' },
  { name: 'airplane', label: 'Travel', category: 'Personal', keywords: ['trip', 'flight', 'itinerary'], lucideName: 'Plane' },
  { name: 'cart', label: 'Shopping', category: 'Personal', keywords: ['buy', 'groceries', 'list'], lucideName: 'ShoppingCart' },
  { name: 'fork.knife', label: 'Food / Recipe', category: 'Personal', keywords: ['cooking', 'meal', 'dinner'], lucideName: 'Utensils' },
  { name: 'figure.run', label: 'Fitness', category: 'Personal', keywords: ['workout', 'health', 'exercise'], lucideName: 'Activity' },
  { name: 'gift', label: 'Gift', category: 'Personal', keywords: ['present', 'celebration', 'idea'], lucideName: 'Gift' },
  { name: 'music.note', label: 'Music', category: 'Personal', keywords: ['song', 'audio', 'playlist'], lucideName: 'Music' },

  // Communication (10)
  { name: 'bubble.left', label: 'Message', category: 'Communication', keywords: ['chat', 'reply', 'comment', 'prompt'], lucideName: 'MessageSquare' },
  { name: 'bubble.left.and.bubble.right', label: 'Conversation', category: 'Communication', keywords: ['dialogue', 'interview', 'discussion'], lucideName: 'MessagesSquare' },
  { name: 'envelope', label: 'Email', category: 'Communication', keywords: ['mail', 'outreach', 'letter', 'template'], lucideName: 'Mail' },
  { name: 'paperplane', label: 'Send', category: 'Communication', keywords: ['publish', 'deliver', 'share'], lucideName: 'Send' },
  { name: 'megaphone', label: 'Announcement', category: 'Communication', keywords: ['launch', 'marketing', 'broadcast'], lucideName: 'Megaphone' },
  { name: 'bell', label: 'Reminder', category: 'Communication', keywords: ['alert', 'notify', 'ping'], lucideName: 'Bell' },
  { name: 'phone', label: 'Call', category: 'Communication', keywords: ['meeting', 'voice', 'support'], lucideName: 'Phone' },
  { name: 'video', label: 'Video Call', category: 'Communication', keywords: ['demo', 'zoom', 'presentation'], lucideName: 'Video' },
  { name: 'questionmark.circle', label: 'Question', category: 'Communication', keywords: ['faq', 'help', 'ask', 'clarify'], lucideName: 'HelpCircle' },
  { name: 'info.circle', label: 'Info', category: 'Communication', keywords: ['context', 'details', 'about'], lucideName: 'Info' },

  // Media (10)
  { name: 'photo', label: 'Image', category: 'Media', keywords: ['picture', 'visual', 'design', 'asset'], lucideName: 'Image' },
  { name: 'paintbrush', label: 'Design', category: 'Media', keywords: ['ui', 'ux', 'art', 'style', 'theme'], lucideName: 'Paintbrush' },
  { name: 'paintpalette', label: 'Palette', category: 'Media', keywords: ['color', 'brand', 'visual'], lucideName: 'Palette' },
  { name: 'camera', label: 'Camera', category: 'Media', keywords: ['screenshot', 'photo', 'capture'], lucideName: 'Camera' },
  { name: 'film', label: 'Video', category: 'Media', keywords: ['movie', 'storyboard', 'script'], lucideName: 'Film' },
  { name: 'waveform', label: 'Audio', category: 'Media', keywords: ['podcast', 'voice', 'transcript'], lucideName: 'AudioWaveform' },
  { name: 'rectangle.on.rectangle', label: 'Layout', category: 'Media', keywords: ['window', 'cards', 'overlay', 'ui'], lucideName: 'LayoutPanelLeft' },
  { name: 'square.stack.3d.up', label: 'Layers', category: 'Media', keywords: ['architecture', 'stack', 'components'], lucideName: 'Layers' },
  { name: 'cube', label: 'Component', category: 'Media', keywords: ['3d', 'block', 'object', 'module'], lucideName: 'Box' },
  { name: 'puzzlepiece', label: 'Module', category: 'Media', keywords: ['plugin', 'extension', 'compose', 'part'], lucideName: 'Puzzle' },

  // Tools (10)
  { name: 'scissors', label: 'Trim / Cut', category: 'Tools', keywords: ['shorten', 'condense', 'edit'], lucideName: 'Scissors' },
  { name: 'slider.horizontal.3', label: 'Controls', category: 'Tools', keywords: ['tune', 'parameters', 'adjust'], lucideName: 'SlidersHorizontal' },
  { name: 'dial.medium', label: 'Tone / Level', category: 'Tools', keywords: ['temperature', 'intensity', 'balance'], lucideName: 'Sliders' },
  { name: 'key', label: 'Key', category: 'Tools', keywords: ['access', 'secret', 'important', 'unlock'], lucideName: 'Key' },
  { name: 'tag', label: 'Label', category: 'Tools', keywords: ['category', 'metadata', 'classify'], lucideName: 'Tag' },
  { name: 'paperclip', label: 'Attachment', category: 'Tools', keywords: ['file', 'embed', 'include'], lucideName: 'Paperclip' },
  { name: 'compass.drawing', label: 'Blueprint', category: 'Tools', keywords: ['spec', 'design', 'plan', 'draft'], lucideName: 'Compass' },
  { name: 'ruler', label: 'Measure', category: 'Tools', keywords: ['grid', 'align', 'sizing', 'spacing'], lucideName: 'Ruler' },
  { name: 'archivebox', label: 'Archive', category: 'Tools', keywords: ['store', 'backup', 'vault'], lucideName: 'Archive' },
  { name: 'arrow.2.squarepath', label: 'Iterate', category: 'Tools', keywords: ['loop', 'refine', 'cycle', 'repeat'], lucideName: 'RefreshCw' },
];

const SYMBOL_BY_NAME = new Map<string, SymbolCatalogItem>(
  ALL_CURATED_SYMBOLS.map((item) => [item.name, item])
);

export function getSymbolItem(symbolName: string | null | undefined): SymbolCatalogItem | undefined {
  if (!symbolName) return undefined;
  return SYMBOL_BY_NAME.get(symbolName);
}

/**
 * Resolves a stored macOS SF Symbol ID to its verified Lucide icon export name.
 * Unknown/future macOS-only SF Symbol strings fall back cleanly to the card type's default icon
 * without mutating `card.symbolName` in storage.
 */
export function resolveLucideNameForSymbol(
  symbolName: string | null | undefined,
  fallbackCardType: CardType = 'snippet'
): string {
  if (symbolName) {
    const known = SYMBOL_BY_NAME.get(symbolName);
    if (known) return known.lucideName;
  }
  return CARD_TYPE_FALLBACK_LUCIDE[fallbackCardType];
}

export function searchSymbols(category: SymbolCategory, rawQuery = ''): readonly SymbolCatalogItem[] {
  const base =
    category === 'All'
      ? ALL_CURATED_SYMBOLS
      : ALL_CURATED_SYMBOLS.filter((item) => item.category === category);
  const foldedQuery = foldForPrefilter(rawQuery.trim());
  if (!foldedQuery) return base;

  return base.filter((item) => {
    if (foldForPrefilter(item.label).includes(foldedQuery)) return true;
    if (foldForPrefilter(item.name).includes(foldedQuery)) return true;
    if (foldForPrefilter(item.category).includes(foldedQuery)) return true;
    return item.keywords.some((kw) => foldForPrefilter(kw).includes(foldedQuery));
  });
}
