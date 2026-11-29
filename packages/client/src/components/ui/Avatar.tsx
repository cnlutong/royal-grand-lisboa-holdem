import { getAvatar } from '../../utils/avatars.js';

interface AvatarProps {
  id: number;
  size: number;
  dim?: boolean;
  className?: string;
}

export function Avatar({ id, size, dim = false, className = '' }: AvatarProps) {
  const av = getAvatar(id);
  return (
    <div
      className={`relative shrink-0 overflow-hidden rounded-full ${className}`}
      style={{
        width: size,
        height: size,
        background: `radial-gradient(circle at 32% 26%, ${av.from} 0%, ${av.to} 78%)`,
        boxShadow: `inset 0 0 0 2px #000, inset 0 0 0 ${Math.max(3, size * 0.06)}px ${av.accent}55, inset 0 -${size * 0.12}px ${size * 0.2}px rgba(0,0,0,.45)`,
        filter: dim ? 'grayscale(1) brightness(.55)' : undefined,
      }}
    >
      <div
        className="halftone absolute inset-0 opacity-20"
        style={{ color: '#000', backgroundSize: `${Math.max(4, size / 9)}px ${Math.max(4, size / 9)}px` }}
      />
      <span
        className="manga-text-thin absolute inset-0 flex items-center justify-center text-white"
        style={{ fontFamily: 'var(--font-display)', fontSize: size * 0.5, lineHeight: 1 }}
      >
        {av.glyph}
      </span>
    </div>
  );
}
