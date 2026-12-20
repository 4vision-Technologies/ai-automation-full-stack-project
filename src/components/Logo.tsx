import { Link } from 'react-router-dom';

export function LogoMark({ size = 34 }: { size?: number }) {
  return (
    <svg width={size} height={size} viewBox="0 0 40 40" aria-hidden="true" className="logo-mark">
      <rect width="40" height="40" rx="12" fill="var(--lime)" />
      <path d="M14.5 11.2 L28.5 20 L14.5 28.8 Z" fill="#0A0B0D" />
    </svg>
  );
}

export function Logo({ compact = false }: { compact?: boolean }) {
  return (
    <Link to="/" className={`brand ${compact ? 'brand-compact' : ''}`} aria-label="4Vision Technologies home">
      <LogoMark size={compact ? 30 : 36} />
      {!compact && (
        <span className="brand-text">
          <span className="brand-name">4Vision</span>
          <span className="brand-tag">TECHNOLOGIES</span>
        </span>
      )}
    </Link>
  );
}
