import { AuthShell, Badge, Button } from '../design/primitives';

interface VerifyPageProps {
  onNavigate: (path: string) => void;
}

export function VerifyPage({ onNavigate }: VerifyPageProps) {
  return (
    <AuthShell>
      <div className="lumen-stack-sm">
        <div style={{ alignSelf: 'flex-start' }}>
          <Badge tone="success">Email Verified ✓</Badge>
        </div>
        <h1 className="lumen-page-title">
          You&apos;re verified — return to Summon
        </h1>
        <p className="lumen-muted">
          Your email address is confirmed. Your Summon account is ready for Personal Cloud Sync
          across macOS and Windows.
        </p>
      </div>

      <div className="lumen-stack" style={{ gap: 10 }}>
        <a href="summon://auth/verified" className="lumen-btn lumen-btn--primary lumen-btn--full">
          Return to Summon
        </a>
        <Button fullWidth onClick={() => onNavigate('/')}>
          Open Account Dashboard
        </Button>
      </div>
    </AuthShell>
  );
}
