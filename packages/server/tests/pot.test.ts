import { describe, expect, it } from 'vitest';
import { calculatePots } from '../../shared/src/index.js';

describe('Side Pot Calculator', () => {
  it('splits multi-way all-ins into main pot and side pots accurately', () => {
    const pots = calculatePots([
      { playerId: 'p1', totalBet: 100, folded: false },
      { playerId: 'p2', totalBet: 300, folded: false },
      { playerId: 'p3', totalBet: 600, folded: false },
      { playerId: 'p4', totalBet: 600, folded: false },
      { playerId: 'p5', totalBet: 150, folded: true },
    ]);

    // Level 100: 100*5 = 500 (eligible: p1, p2, p3, p4)
    // Level 150 (folded p5): 50*4 = 200 (eligible: p2, p3, p4)
    // Level 300: 150*3 = 450 (eligible: p2, p3, p4) -> merges with 200 = 650!
    // Level 600: 300*2 = 600 (eligible: p3, p4)
    expect(pots).toHaveLength(3);
    expect(pots[0]).toEqual({
      label: '主池',
      amount: 500,
      eligiblePlayerIds: ['p1', 'p2', 'p3', 'p4'],
    });
    expect(pots[1]).toEqual({
      label: '边池 1',
      amount: 650,
      eligiblePlayerIds: ['p2', 'p3', 'p4'],
    });
    expect(pots[2]).toEqual({
      label: '边池 2',
      amount: 600,
      eligiblePlayerIds: ['p3', 'p4'],
    });
  });
});
