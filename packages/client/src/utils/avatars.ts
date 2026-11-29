export interface AvatarPreset {
  id: number;
  glyph: string;
  /** Two-stop crest gradient */
  from: string;
  to: string;
  /** Accent used for rings and glows */
  accent: string;
}

export const AVATARS: AvatarPreset[] = [
  { id: 0, glyph: '王', from: '#ffe58f', to: '#b06a0c', accent: '#f6c544' },
  { id: 1, glyph: '龍', from: '#4ff0c3', to: '#05584a', accent: '#19c39a' },
  { id: 2, glyph: '炎', from: '#ff8a7a', to: '#8e0f22', accent: '#ff3b4e' },
  { id: 3, glyph: '雷', from: '#7fe9ff', to: '#0a3f8c', accent: '#29e6ff' },
  { id: 4, glyph: '華', from: '#ff9be8', to: '#8a0b6e', accent: '#ff2fd0' },
  { id: 5, glyph: '影', from: '#c49bff', to: '#3a0f8a', accent: '#8a3cff' },
  { id: 6, glyph: '虎', from: '#ffc36b', to: '#7a3304', accent: '#ff9d2e' },
  { id: 7, glyph: '月', from: '#e6e9ff', to: '#3b3f6b', accent: '#c6cbff' },
  { id: 8, glyph: '狼', from: '#c9d3df', to: '#2a3340', accent: '#a5b4c8' },
  { id: 9, glyph: '鳳', from: '#fff08a', to: '#b3122a', accent: '#ffb02e' },
  { id: 10, glyph: '剣', from: '#a8fff1', to: '#0b4f5c', accent: '#3df5d8' },
  { id: 11, glyph: '星', from: '#fafafa', to: '#5a5566', accent: '#e4e4e7' },
];

export function getAvatar(id: number): AvatarPreset {
  return AVATARS[id] ?? AVATARS[0];
}
