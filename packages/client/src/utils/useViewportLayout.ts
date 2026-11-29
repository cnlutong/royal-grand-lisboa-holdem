import { useEffect, useState } from 'react';

export interface ViewportLayout {
  isPortrait: boolean;
  isCompactHeight: boolean;
  width: number;
  height: number;
}

export function useViewportLayout(): ViewportLayout {
  const read = (): ViewportLayout => {
    if (typeof window === 'undefined') {
      return { isPortrait: false, isCompactHeight: false, width: 1280, height: 720 };
    }
    const w = window.innerWidth;
    const h = window.innerHeight;
    // Default layout is landscape; switch automatically to portrait when height > width * 0.96
    const isPortrait = h > w * 0.96;
    const isCompactHeight = !isPortrait && h < 480;
    return { isPortrait, isCompactHeight, width: w, height: h };
  };

  const [layout, setLayout] = useState<ViewportLayout>(read);

  useEffect(() => {
    const onResize = () => setLayout(read());
    window.addEventListener('resize', onResize);
    window.addEventListener('orientationchange', onResize);
    return () => {
      window.removeEventListener('resize', onResize);
      window.removeEventListener('orientationchange', onResize);
    };
  }, []);

  return layout;
}
