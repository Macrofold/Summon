/** Official Summon Lumen foil-key mark (`⌃` caret over `␣` spacebar tray) matching macOS & Windows 1:1. */
export function SummonLogoMark() {
  return (
    <span className="brand-key" aria-hidden="true">
      <span className="brand-key-foil" />
      <span className="brand-key-face">
        <svg width="16" height="16" viewBox="0 0 24 24" fill="none">
          <path
            d="M7.5 10.5L12 6L16.5 10.5"
            stroke="currentColor"
            strokeWidth="2"
            strokeLinecap="round"
            strokeLinejoin="round"
          />
          <path
            d="M5 14V18H19V14"
            stroke="currentColor"
            strokeWidth="2"
            strokeLinecap="round"
            strokeLinejoin="round"
          />
        </svg>
      </span>
    </span>
  );
}
