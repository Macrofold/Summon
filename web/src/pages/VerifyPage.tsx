import { SummonLogoMark } from '../components/SummonLogoMark';

interface VerifyPageProps {
  onNavigate: (path: string) => void;
}

export function VerifyPage({ onNavigate }: VerifyPageProps) {
  return (
    <main className="centered-page">
      <section className="auth-card" aria-labelledby="verify-heading">
        <div className="brand-mark">
          <SummonLogoMark />
          <span>summon</span>
        </div>

        <div className="stack-sm">
          <span className="pill pill-success" style={{ alignSelf: 'flex-start' }}>
            Email Verified
          </span>
          <h1 id="verify-heading" className="page-title">
            Email verified — you can return to Summon now
          </h1>
          <p className="muted">
            Your email address is confirmed. Personal Cloud Sync and your 14-day Pro free trial are
            ready across macOS and Windows.
          </p>
        </div>

        <div className="stack-sm" style={{ gap: 10 }}>
          <a href="summon://auth/verified" className="btn btn-primary" style={{ width: '100%' }}>
            Return to Summon
          </a>
          <button
            type="button"
            className="btn"
            style={{ width: '100%' }}
            onClick={() => onNavigate('/')}
          >
            Open Account Dashboard
          </button>
        </div>
      </section>
    </main>
  );
}
