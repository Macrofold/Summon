export function SummonLogoMark() {
  return (
    <span className="brand-key" aria-hidden="true">
      <svg width="24" height="24" viewBox="0 0 24 24" fill="none" style={{ position: 'absolute', inset: 0 }}>
        <defs>
          <linearGradient id="web-summon-foil" x1="0" y1="0" x2="24" y2="24" gradientUnits="userSpaceOnUse">
            <stop offset="0%" stopColor="#94A8FF" />
            <stop offset="32%" stopColor="#C8A2FF" />
            <stop offset="65%" stopColor="#8EE3F5" />
            <stop offset="100%" stopColor="#FFC79A" />
          </linearGradient>
        </defs>
        <rect x="0.75" y="0.75" width="22.5" height="22.5" rx="6" stroke="url(#web-summon-foil)" strokeWidth="1.5" />
      </svg>
      <svg width="13" height="13" viewBox="0 0 16 16" fill="none" style={{ position: 'relative', zIndex: 1 }}>
        <path
          d="M11.6 4.7C11.6 3.55 10.1 2.75 8.1 2.75C6.1 2.75 4.75 3.6 4.75 4.85C4.75 6.05 5.85 6.65 8.05 7.15C10.35 7.65 11.75 8.35 11.75 10.05C11.75 11.75 10.25 12.85 8.0 12.85C5.75 12.85 4.35 11.95 4.25 10.55"
          stroke="currentColor"
          strokeWidth="1.85"
          strokeLinecap="round"
        />
      </svg>
    </span>
  );
}
