export interface CharacterDef {
  id: number;
  /** Single glyph emblem */
  glyph: string;
  name: string;
  title: string;
  gender: 'm' | 'f';
  /** Primary colour */
  color: string;
  /** Accent colour (glints, trims, ability glow) */
  accent: string;
  /** Deep shade for panels */
  dark: string;
  /** Tier 1..4 move names */
  moves: [string, string, string, string];
  /** Short battle cry shown on ALL IN */
  allinLine: string;
}

export const CHARACTERS: CharacterDef[] = [
  {
    id: 0,
    glyph: '龙',
    name: '龙哥',
    title: '濠江龙头',
    gender: 'm',
    color: '#ffcf3a',
    accent: '#c8102e',
    dark: '#2a0508',
    moves: ['龙威', '龙威·吞金', '金龙噬天', '终局·龙王赌命'],
    allinLine: '全部，押上！',
  },
  {
    id: 1,
    glyph: '刃',
    name: '刃',
    title: '修罗刺青',
    gender: 'm',
    color: '#2b3fa8',
    accent: '#e0162f',
    dark: '#070a1e',
    moves: ['一刀', '墨虎·斩', '刺青百鬼行', '终局·修罗断'],
    allinLine: '命，也一起赌',
  },
  {
    id: 2,
    glyph: '蝶',
    name: '蝶姐',
    title: '血蝶夫人',
    gender: 'f',
    color: '#d0102e',
    accent: '#ffcf3a',
    dark: '#1e0208',
    moves: ['蝶舞', '血蝶·乱', '千蝶葬花', '终局·彼岸花开'],
    allinLine: '这局，姐全要',
  },
  {
    id: 3,
    glyph: '玫',
    name: '红玫',
    title: '双枪赌后',
    gender: 'f',
    color: '#ff2a3c',
    accent: '#ffd34d',
    dark: '#2a0206',
    moves: ['双枪', '玫瑰·连射', '金弹暴雨', '终局·血色玫瑰'],
    allinLine: '梭哈，宝贝',
  },
  {
    id: 4,
    glyph: '荷',
    name: '莉莎',
    title: '千牌荷官',
    gender: 'f',
    color: '#e8243f',
    accent: '#ffd34d',
    dark: '#1a0208',
    moves: ['飞牌', '红心·连环飞', '千牌龙卷', '终局·皇家同花顺'],
    allinLine: '这一手，我来发',
  },
];

/** The house dealer role (id 99): same woman as playable fighter 4, on duty. */
export const DEALER: CharacterDef = {
  id: 99,
  glyph: '荷',
  name: '莉莎',
  title: '首席荷官',
  gender: 'f',
  color: '#c8102e',
  accent: '#ffd34d',
  dark: '#160206',
  moves: ['开牌', '开牌', '开牌', '开牌'],
  allinLine: 'ALL IN',
};

export function getCharacter(id: number): CharacterDef {
  if (id === 99) return DEALER;
  return CHARACTERS[id] ?? CHARACTERS[0];
}
