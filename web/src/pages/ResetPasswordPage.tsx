import { useState, type FormEvent } from 'react';
import { AUTH0_CONFIG } from '../auth/auth0Client';
import { AlertBanner, AuthShell, Button } from '../design/primitives';

interface ResetPasswordPageProps {
  onNavigate: (path: string) => void;
}

export function ResetPasswordPage({ onNavigate }: ResetPasswordPageProps) {
  const [email, setEmail] = useState('');
  const [submitted, setSubmitted] = useState(false);
  const [submitting, setSubmitting] = useState(false);

  async function handleSubmit(e: FormEvent) {
    e.preventDefault();
    setSubmitting(true);
    try {
      if (email.trim()) {
        // Anti-enumeration: always display identical neutral confirmation message.
        await fetch(`https://${AUTH0_CONFIG.domain}/dbconnections/change_password`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            client_id: AUTH0_CONFIG.clientId || undefined,
            email: email.trim(),
            connection: 'Username-Password-Authentication'
          })
        }).catch(() => undefined);
      }
      setSubmitted(true);
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <AuthShell>
      <div className="lumen-stack-sm">
        <span className="lumen-eyebrow">Password Recovery</span>
        <h1 className="lumen-page-title">Reset your password</h1>
        <p className="lumen-muted">
          Enter your email address to receive a single-use password reset link (valid for 30
          minutes). Changing your password signs out all active devices while keeping local
          workspaces safe.
        </p>
      </div>

      {submitted ? (
        <div className="lumen-stack">
          <AlertBanner tone="success">
            If an account exists for that email, we&apos;ve sent password reset instructions.
          </AlertBanner>
          <Button variant="primary" fullWidth onClick={() => onNavigate('/')}>
            Return to Account Portal
          </Button>
        </div>
      ) : (
        <form onSubmit={handleSubmit} className="lumen-stack">
          <div className="lumen-field">
            <label htmlFor="reset-email">Email address</label>
            <input
              id="reset-email"
              className="lumen-input"
              type="email"
              required
              autoComplete="email"
              placeholder="you@example.com"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
            />
          </div>

          <Button type="submit" variant="primary" fullWidth disabled={submitting || !email.trim()}>
            {submitting ? 'Submitting…' : 'Send Reset Instructions'}
          </Button>
          <Button fullWidth onClick={() => onNavigate('/')}>
            Back to Overview
          </Button>
        </form>
      )}
    </AuthShell>
  );
}
