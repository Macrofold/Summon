// Renders any canonical Summon SymbolCatalog icon ID via tree-shaken named lucide-react imports,
// plus a searchable 9-category SymbolPicker for the Card Editor.

import React, { useMemo, useState } from 'react';
import {
  Activity, AlertTriangle, AlignLeft, Archive, Atom, AudioWaveform, BarChart3, Bell, Binoculars,
  Book, BookA, BookMarked, BookOpen, Bookmark, Box, Braces, Brain, Briefcase, Bug, BugPlay,
  Building2, Calendar, Camera, CheckCircle2, ChevronDown, ChevronLeft, ChevronRight, ChevronUp,
  CircleDollarSign, CircleUser, Clipboard, Clock, Code, Coffee, Cog, Columns3, Command, Compass,
  Contact, Copy, Cpu, Crosshair, Crown, Database, Dices, Drama, Eraser, ExternalLink, Eye, EyeOff, File,
  FileCode, FilePlus, FileText, FileType, Files, Film, Flag, Flame, FlaskConical, Folder,
  Footprints, Gamepad2, Gauge, Gift, GitBranch, GitPullRequest, Globe, GraduationCap, Hammer,
  Hand, HardDrive, Heart, HelpCircle, Highlighter, Home, Image, Inbox, Info, Key, Layers,
  LayoutGrid, LayoutPanelLeft, Leaf, Library, Lightbulb, Link, List, ListChecks, ListOrdered,
  Lock, LockOpen, Mail, Map, Megaphone, MemoryStick, MessageSquare, MessagesSquare, Minus, MoonStar,
  MoreHorizontal, MousePointerClick, Music, Network, Newspaper, Package, Paintbrush, Palette, Paperclip, PenLine,
  PenTool, Pencil, Phone, PieChart, Pin, PinOff, Plane, Play, Plus, Puzzle, Quote, RefreshCw, Rocket, RotateCcw, Ruler, Scissors,
  ScrollText, Search, SearchCode, Send, Server, Settings, Shield, ShieldCheck, ShoppingCart,
  Signature, Signpost, Sliders, SlidersHorizontal, Sparkles, SquareTerminal, Star, StickyNote,
  Sun, Table, Tag, Target, Terminal, ThumbsUp, Trash2, TrendingUp, Type, User, UserRound, Users,
  Utensils, Video, WandSparkles, Wrench, X, Zap,
} from 'lucide-react';
import {
  SYMBOL_CATEGORIES,
  SymbolCategory,
  resolveLucideNameForSymbol,
  searchSymbols,
} from '../../shared/iconCatalog';
import { CardType } from '../../shared/types';

type LucideComponent = React.ComponentType<{
  size?: number;
  strokeWidth?: number;
  className?: string;
  style?: React.CSSProperties;
}>;

export const ICON_REGISTRY: Record<string, LucideComponent> = {
  Activity, AlertTriangle, AlignLeft, Archive, Atom, AudioWaveform, BarChart3, Bell, Binoculars,
  Book, BookA, BookMarked, BookOpen, Bookmark, Box, Braces, Brain, Briefcase, Bug, BugPlay,
  Building2, Calendar, Camera, CheckCircle2, ChevronDown, ChevronLeft, ChevronRight, ChevronUp,
  CircleDollarSign, CircleUser, Clipboard, Clock, Code, Coffee, Cog, Columns3, Command, Compass,
  Contact, Copy, Cpu, Crosshair, Crown, Database, Dices, Drama, Eraser, ExternalLink, Eye, EyeOff, File,
  FileCode, FilePlus, FileText, FileType, Files, Film, Flag, Flame, FlaskConical, Folder,
  Footprints, Gamepad2, Gauge, Gift, GitBranch, GitPullRequest, Globe, GraduationCap, Hammer,
  Hand, HardDrive, Heart, HelpCircle, Highlighter, Home, Image, Inbox, Info, Key, Layers,
  LayoutGrid, LayoutPanelLeft, Leaf, Library, Lightbulb, Link, List, ListChecks, ListOrdered,
  Lock, LockOpen, Mail, Map, Megaphone, MemoryStick, MessageSquare, MessagesSquare, Minus, MoonStar,
  MoreHorizontal, MousePointerClick, Music, Network, Newspaper, Package, Paintbrush, Palette, Paperclip, PenLine,
  PenTool, Pencil, Phone, PieChart, Pin, PinOff, Plane, Play, Plus, Puzzle, Quote, RefreshCw, Rocket, RotateCcw, Ruler, Scissors,
  ScrollText, Search, SearchCode, Send, Server, Settings, Shield, ShieldCheck, ShoppingCart,
  Signature, Signpost, Sliders, SlidersHorizontal, Sparkles, SquareTerminal, Star, StickyNote,
  Sun, Table, Tag, Target, Terminal, ThumbsUp, Trash2, TrendingUp, Type, User, UserRound, Users,
  Utensils, Video, WandSparkles, Wrench, X, Zap,
};

export interface IconGlyphProps {
  symbolName?: string | null;
  lucideName?: string;
  fallbackCardType?: CardType;
  size?: number;
  strokeWidth?: number;
  className?: string;
  style?: React.CSSProperties;
}

export const IconGlyph: React.FC<IconGlyphProps> = ({
  symbolName,
  lucideName,
  fallbackCardType = 'snippet',
  size = 16,
  strokeWidth = 1.85,
  className,
  style,
}) => {
  const resolvedName = lucideName ?? resolveLucideNameForSymbol(symbolName, fallbackCardType);
  const Comp = ICON_REGISTRY[resolvedName] ?? FileText;
  return <Comp size={size} strokeWidth={strokeWidth} className={className} style={style} />;
};

export interface SymbolPickerProps {
  selectedSymbol: string | null;
  onSelect: (symbolName: string) => void;
  onClose?: () => void;
}

export const SymbolPicker: React.FC<SymbolPickerProps> = ({
  selectedSymbol,
  onSelect,
  onClose,
}) => {
  const [category, setCategory] = useState<SymbolCategory>('All');
  const [query, setQuery] = useState('');

  const items = useMemo(() => searchSymbols(category, query), [category, query]);

  return (
    <div
      className="summon-panel"
      style={{
        padding: 10,
        display: 'flex',
        flexDirection: 'column',
        gap: 8,
        maxHeight: 280,
      }}
    >
      <div style={{ display: 'flex', gap: 6, alignItems: 'center' }}>
        <input
          className="summon-input"
          placeholder="Search 142 icons…"
          value={query}
          onChange={(e) => setQuery(e.target.value)}
          style={{ padding: '5px 8px', fontSize: 12 }}
        />
        {onClose && (
          <button type="button" className="summon-btn" onClick={onClose} style={{ padding: '4px 8px' }}>
            Done
          </button>
        )}
      </div>

      <div style={{ display: 'flex', gap: 4, flexWrap: 'wrap' }}>
        {SYMBOL_CATEGORIES.map((cat) => (
          <button
            key={cat}
            type="button"
            onClick={() => setCategory(cat)}
            style={{
              padding: '2px 7px',
              fontSize: 11,
              borderRadius: 6,
              border: '1px solid var(--border)',
              background: category === cat ? 'var(--accent)' : 'var(--bg-subtle)',
              color: category === cat ? 'var(--accent-text)' : 'var(--text-secondary)',
            }}
          >
            {cat}
          </button>
        ))}
      </div>

      <div
        style={{
          display: 'grid',
          gridTemplateColumns: 'repeat(auto-fill, minmax(36px, 1fr))',
          gap: 4,
          overflowY: 'auto',
          paddingRight: 2,
        }}
      >
        {items.map((item) => {
          const isSelected = selectedSymbol === item.name;
          return (
            <button
              key={item.name}
              type="button"
              title={`${item.label} (${item.category})`}
              onClick={() => onSelect(item.name)}
              style={{
                height: 34,
                borderRadius: 7,
                border: isSelected ? '1.5px solid var(--accent)' : '1px solid transparent',
                background: isSelected ? 'var(--bg-subtle)' : 'transparent',
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'center',
                color: isSelected ? 'var(--accent)' : 'var(--text-primary)',
              }}
            >
              <IconGlyph lucideName={item.lucideName} size={17} />
            </button>
          );
        })}
      </div>
    </div>
  );
};
