import type { RoomSnapshot } from '@poker/shared';
import { AnimatePresence, motion } from 'motion/react';
import { A, anchorRef } from '../../utils/anchors.js';
import { fmtShort } from '../../utils/format.js';
import { ChipStack } from '../ui/ChipStack.js';
import type { TableGeo } from './layout.js';

interface TableChipsProps {
  snapshot: RoomSnapshot;
  geo: TableGeo;
  visualOf: (seat: number) => number;
}

/** Bet stacks in front of each seat + the dealer button. */
export function TableChips({ snapshot, geo, visualOf }: TableChipsProps) {
  const bb = snapshot.config.bigBlind;
  const chip = Math.max(14, geo.avatar * 0.34);
  const dealer = snapshot.dealerSeat;
  const dGeo = dealer !== null ? geo.seats[visualOf(dealer)] : null;

  return (
    <>
      {snapshot.seats.map((p, seat) => {
        const g = geo.seats[visualOf(seat)];
        if (!g) return null;
        const bet = p?.betThisStreet ?? 0;
        return (
          <div
            key={seat}
            ref={anchorRef(A.bet(seat))}
            className="pointer-events-none absolute"
            style={{ left: g.bx, top: g.by, width: 1, height: 1 }}
          >
            <AnimatePresence>
              {bet > 0 && (
                <motion.div
                  key="bet"
                  initial={{ scale: 0.2, opacity: 0 }}
                  animate={{ scale: 1, opacity: 1 }}
                  exit={{ scale: 0.4, opacity: 0, transition: { duration: 0.18 } }}
                  transition={{ type: 'spring', stiffness: 600, damping: 22 }}
                  className="absolute flex -translate-x-1/2 -translate-y-1/2 items-end gap-1"
                >
                  <ChipStack amount={bet} unit={bb} size={chip} />
                  <motion.span
                    key={bet}
                    initial={{ y: -6, opacity: 0 }}
                    animate={{ y: 0, opacity: 1 }}
                    className="num rounded-md border-2 border-ink bg-black/80 px-1.5 leading-[1.25] text-gold"
                    style={{ fontSize: Math.max(12, chip * 0.8), boxShadow: '0 2px 0 #000' }}
                  >
                    {fmtShort(bet)}
                  </motion.span>
                </motion.div>
              )}
            </AnimatePresence>
          </div>
        );
      })}

      {dGeo && (
        <motion.div
          className="pointer-events-none absolute z-10 flex items-center justify-center rounded-full border-2 border-ink"
          initial={false}
          animate={{
            left: dGeo.x + (dGeo.bx - dGeo.x) * 0.42 + (Math.cos(((dGeo.a + 90) * Math.PI) / 180) * geo.avatar) / 1.6,
            top: dGeo.y + (dGeo.by - dGeo.y) * 0.42 + (Math.sin(((dGeo.a + 90) * Math.PI) / 180) * geo.avatar) / 1.6,
          }}
          transition={{ type: 'spring', stiffness: 120, damping: 18 }}
          style={{
            width: chip * 1.35,
            height: chip * 1.35,
            translate: '-50% -50%',
            background: 'radial-gradient(circle at 35% 30%, #ffffff, #e6dfcf 60%, #b9ae96)',
            boxShadow: '0 3px 0 #000',
          }}
        >
          <span className="num text-ink" style={{ fontSize: chip * 0.8 }}>
            D
          </span>
        </motion.div>
      )}
    </>
  );
}
