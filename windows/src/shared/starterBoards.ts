// Curated Built-In Starter Boards metadata (`EXP10`, `docs/features/workspace/onboarding-and-starter-boards.md`).
// Mirrors Summon/Persistence/StarterBoardCatalog.swift 1:1.

export interface StarterBoardDescriptor {
  id: string;
  filename: string;
  title: string;
  audience: string;
  summary: string;
  iconName: string;
  accentHex: string;
  themeId: string;
}

export const STARTER_BOARDS: readonly StarterBoardDescriptor[] = [
  {
    id: 'builder-command-center',
    filename: 'builder-command-center.summon.json',
    title: 'Builder · Command Center',
    audience: 'Gridline Theme',
    summary:
      'Review a PR in a worktree, Ask the repo, @Conventions-backed Implement a feature prompt, Dev Server, Local preview, and Release checklist.',
    iconName: 'Code',
    accentHex: '#2D6CDF',
    themeId: 'gridline',
  },
  {
    id: 'life-game-plan',
    filename: 'life-game-plan.summon.json',
    title: 'Life · Game Plan',
    audience: 'Golden Hour Theme',
    summary:
      'Today calendar, To-do & Groceries checklists, Family details scratchpad, For forms snippet, Summer photos drop shelf, and Dinner ideas AI chat.',
    iconName: 'Sun',
    accentHex: '#C9410C',
    themeId: 'golden-hour',
  },
  {
    id: 'marketer-brand-voice',
    filename: 'marketer-brand-voice.summon.json',
    title: 'Marketer · Brand Voice',
    audience: 'Billboard Theme',
    summary:
      'Composable @Voice library (Everyday, Social, Incident), Rewrite in our voice & Subject Lines AI tasks, Campaign brief presets, Launch checklist & Logos.',
    iconName: 'Megaphone',
    accentHex: '#2747F5',
    themeId: 'billboard',
  },
  {
    id: 'designer-taste-studio',
    filename: 'designer-taste-studio.summon.json',
    title: 'Designer · Taste Studio',
    audience: 'Gallery Theme',
    summary:
      'Locked Brand palette & Type pairing tables, Logo files drop shelf, Critique this layout AI task, Name this colour chat, Print-ready checklist & Figma.',
    iconName: 'Palette',
    accentHex: '#A83B2A',
    themeId: 'gallery',
  },
  {
    id: 'seller-talk-tracks',
    filename: 'seller-talk-tracks.summon.json',
    title: 'Seller · Talk Tracks',
    audience: 'Daylight Theme',
    summary:
      'Pin-ready Talk track, Prep for call macro, Discovery checklist, My Zoom link, Research a company & Summarise notes AI tasks, Follow-up presets & Deck.',
    iconName: 'Phone',
    accentHex: '#187A56',
    themeId: 'daylight',
  },
  {
    id: 'writer-quiet-page',
    filename: 'writer-quiet-page.summon.json',
    title: 'Writer · Quiet Page',
    audience: 'Quiet Page Theme',
    summary:
      '@House voice-linked Polish paragraph, Find the word AI chat, Synonyms by tone, Outline & Lines I am saving scratchpads, locked Style sheet & Revisions.',
    iconName: 'PenLine',
    accentHex: '#6C4228',
    themeId: 'quiet-page',
  },
  {
    id: 'leader-next-decision',
    filename: 'leader-next-decision.summon.json',
    title: 'Leader · Next Decision',
    audience: 'Compass Theme',
    summary:
      'Today calendar, pin-ready Top 3 this week, Decision log, Summarise this thread & Argue the other side AI tasks, Before I decide, Weekly update & Board pack.',
    iconName: 'Compass',
    accentHex: '#B8860B',
    themeId: 'compass',
  },
  {
    id: 'gamer-quest-log',
    filename: 'gamer-quest-log.summon.json',
    title: 'Gamer · Quest Log',
    audience: 'Elemental Theme',
    summary:
      'Boss wiki & Crafting recipes browsers, What is a good build? AI chat, Boss weakness task, Run notes, Before the Spire checklist, Materials & LFG snippet.',
    iconName: 'Gamepad2',
    accentHex: '#2D938B',
    themeId: 'elemental',
  },
];
