import { useState, type FormEvent } from 'react';
import { Eye, EyeOff, ShieldCheck, ShieldPlus } from 'lucide-react';

interface AuthSignInCardProps {
  email: string;
  password: string;
  signingIn: boolean;
  error: string | null;
  onEmailChange: (value: string) => void;
  onPasswordChange: (value: string) => void;
  onSubmit: (e: FormEvent) => void;
}

export function AuthSignInCard({
  email,
  password,
  signingIn,
  error,
  onEmailChange,
  onPasswordChange,
  onSubmit,
}: AuthSignInCardProps) {
  const [showPassword, setShowPassword] = useState(false);

  return (
    <div className="card auth-card">
      <div className="auth-hero">
        <div className="auth-hero-icon">
          <ShieldPlus size={24} />
        </div>
        <div>
          <h2>Sign in to ResQ</h2>
          <p>Predict. Respond. Recover.</p>
        </div>
      </div>
      <p className="muted auth-note">
        Sign in with your verified authority account to manage emergency response.
      </p>
      {error && <div className="error-banner">{error}</div>}
      <form onSubmit={onSubmit}>
        <div className="field">
          <label htmlFor="auth-email">Email Address</label>
          <input
            id="auth-email"
            type="email"
            required
            value={email}
            onChange={(e) => onEmailChange(e.target.value)}
            placeholder="you@example.com"
          />
        </div>
        <div className="field">
          <label htmlFor="auth-password">Password</label>
          <div className="password-wrap">
            <input
              id="auth-password"
              type={showPassword ? 'text' : 'password'}
              required
              value={password}
              onChange={(e) => onPasswordChange(e.target.value)}
              placeholder="Enter your password"
            />
            <button
              type="button"
              className="password-toggle"
              onClick={() => setShowPassword((prev) => !prev)}
              aria-label={showPassword ? 'Hide password' : 'Show password'}
            >
              {showPassword ? <EyeOff size={16} /> : <Eye size={16} />}
            </button>
          </div>
        </div>
        <button className="btn-primary auth-submit" type="submit" disabled={signingIn}>
          <ShieldCheck size={16} />
          {signingIn ? 'Verifying...' : 'Sign In to Command Desk'}
        </button>
      </form>
    </div>
  );
}
