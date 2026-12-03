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
}

export const STARTER_BOARDS: readonly StarterBoardDescriptor[] = [
  {
    id: 'ai-coding-cockpit',
    filename: 'ai-coding-cockpit.summon.json',
    title: 'AI Coding Cockpit',
    audience: 'AI Developers & Builders',
    summary:
      'Composable @Persona + @CodingRules prompts, Review Focus checklist, AI Worktree Task, Quick Repo Chat, Dev Server terminal & localhost preview.',
    iconName: 'Cpu',
    accentHex: '#3B82F6',
  },
  {
    id: 'visual-focus-daily-desk',
    filename: 'visual-focus-daily-desk.summon.json',
    title: 'Visual Focus & Daily Desk',
    audience: 'Visual Thinkers & Knowledge Workers',
    summary:
      "Pin-ready Today's Top 3 checklist, Quick Brain Dump scratchpad, composable End-of-Day Summary, smart date follow-ups & keyboard cheat sheet.",
    iconName: 'Sun',
    accentHex: '#F59E0B',
  },
  {
    id: 'designer-creator-brand-kit',
    filename: 'designer-creator-brand-kit.summon.json',
    title: 'Designer & Creator Brand Kit',
    audience: 'Designers, Creators & Agencies',
    summary:
      'Locked Brand Color Tokens table, 1-click hex cards, Brand Assets File Board, tone-selectable client replies & Start Design Review macro.',
    iconName: 'Palette',
    accentHex: '#EC4899',
  },
  {
    id: 'indie-builder-founder-desk',
    filename: 'indie-builder-founder-desk.summon.json',
    title: 'Indie Builder & Founder Desk',
    audience: 'Founders, PMs & Solopreneurs',
    summary:
      'Resettable Launch Checklist, composable Support Replies, clipboard GitHub Issue opener, Weekly Wins scratchpad & AI Polish Paragraph.',
    iconName: 'Rocket',
    accentHex: '#14B8A6',
  },
  {
    id: 'tabletop-gm-screen',
    filename: 'tabletop-gm-screen.summon.json',
    title: 'Tabletop GM Screen',
    audience: 'Game Masters & Worldbuilders',
    summary:
      'Locked Rules Quick-Ref table, live Session Notes scratchpad, NPC Generator with presets, Session Prep checklist & World Map drop shelf.',
    iconName: 'Dices',
    accentHex: '#8B5CF6',
  },
];
