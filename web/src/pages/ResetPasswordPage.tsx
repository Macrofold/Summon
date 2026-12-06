import { useState, type FormEvent } from 'react';
import { SummonLogoMark } from '../components/SummonLogoMark';
import { AUTH0_CONFIG } from '../auth/auth0Client';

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
    <main className="centered-page">
      <section className="auth-card" aria-labelledby="reset-heading">
        <div className="brand-mark">
          <SummonLogoMark />
          <span>summon</span>
        </div>

        <div className="stack-sm">
          <h1 id="reset-heading" className="page-title">
            Reset your password
          </h1>
          <p className="muted">
            Enter your email address to receive a single-use password reset link (valid for 30
            minutes). Changing your password signs out all active devices while keeping local
            workspaces safe.
          </p>
        </div>

        {submitted ? (
          <div className="stack-sm" style={{ gap: 12 }}>
            <div className="banner" role="status">
              <span>
                If an account exists for that email, we&apos;ve sent password reset instructions.
              </span>
            </div>
            <button type="button" className="btn btn-primary" onClick={() => onNavigate('/')}>
              Return to Account Portal
            </button>
          </div>
        ) : (
          <form onSubmit={handleSubmit} className="stack-sm" style={{ gap: 14 }}>
            <div className="field">
              <label htmlFor="reset-email">Email address</label>
              <input
                id="reset-email"
                className="input"
                type="email"
                required
                autoComplete="email"
                placeholder="you@example.com"
                value={email}
                onChange={(e) => setEmail(e.target.value)}
              />
            </div>

            <button
              type="submit"
              className="btn btn-primary"
              disabled={submitting || !email.trim()}
            >
              {submitting ? 'Submitting…' : 'Send Reset Instructions'}
            </button>
            <button type="button" className="btn" onClick={() => onNavigate('/')}>
              Back to Overview
            </button>
          </form>
        )}
      </section>
    </main>
  );
}
