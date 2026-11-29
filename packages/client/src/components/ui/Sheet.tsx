import { X } from 'lucide-react';
import { AnimatePresence, motion } from 'motion/react';
import type { ReactNode } from 'react';

interface SheetProps {
  open: boolean;
  onClose: () => void;
  title?: ReactNode;
  children: ReactNode;
  /** side: slides from right on wide screens, bottom sheet otherwise */
  variant?: 'center' | 'side';
  wide?: boolean;
}

export function Sheet({ open, onClose, title, children, variant = 'center', wide = false }: SheetProps) {
  const isSide = variant === 'side';
  return (
    <AnimatePresence>
      {open && (
        <motion.div
          key="sheet"
          className={`fixed inset-0 z-[60] flex ${isSide ? 'items-end justify-end sm:items-stretch' : 'items-end justify-center sm:items-center'}`}
          initial={{ opacity: 0 }}
          animate={{ opacity: 1 }}
          exit={{ opacity: 0 }}
          transition={{ duration: 0.18 }}
        >
          <div className="absolute inset-0 bg-[#05030a]/75" onClick={onClose} />
          <motion.div
            role="dialog"
            aria-modal="true"
            className={`panel relative flex max-h-[92dvh] w-full flex-col overflow-hidden ${
              isSide
                ? 'rounded-t-3xl sm:h-full sm:max-h-none sm:w-[380px] sm:rounded-none sm:rounded-l-3xl'
                : `rounded-t-3xl sm:rounded-3xl ${wide ? 'sm:max-w-2xl' : 'sm:max-w-md'}`
            }`}
            style={{ paddingBottom: 'var(--safe-bottom)' }}
            initial={isSide ? { x: 40, y: 0, opacity: 0 } : { y: 60, opacity: 0, scale: 0.98 }}
            animate={{ x: 0, y: 0, opacity: 1, scale: 1 }}
            exit={isSide ? { x: 40, opacity: 0 } : { y: 60, opacity: 0 }}
            transition={{ type: 'spring', stiffness: 420, damping: 36 }}
          >
            <div className="flex shrink-0 items-center justify-between px-5 pt-4 pb-2">
              <div className="font-cn text-xl text-gold">{title}</div>
              <button type="button" aria-label="关闭" onClick={onClose} className="btn btn-ghost btn-icon">
                <X className="h-5 w-5" />
              </button>
            </div>
            <div className="no-scrollbar min-h-0 flex-1 overflow-y-auto px-5 pb-5">{children}</div>
          </motion.div>
        </motion.div>
      )}
    </AnimatePresence>
  );
}
