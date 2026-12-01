import { useEffect, useRef } from 'react';
import { ComicFigure, type PoseName, poseFor } from './figure.js';

/**
 * Dev-only inspection page (open `/#lab`): every character in a row, one row
 * per pose. Query: #lab?poses=idle,allin&ids=0,1
 */
export function ComicLab() {
  const hostRef = useRef<HTMLDivElement | null>(null);
  useEffect(() => {
    const host = hostRef.current!;
    const params = new URLSearchParams(location.hash.split('?')[1] ?? '');
    const poses = (params.get('poses') ?? 'idle,allin,win,win2').split(',') as PoseName[];
    const ids = (params.get('ids') ?? '0,1,2,3,4,99').split(',').map(Number);
    const figs: ComicFigure[] = [];
    for (const pose of poses) {
      const row = document.createElement('div');
      row.style.cssText = 'display:flex;gap:8px;margin-bottom:8px';
      for (const id of ids) {
        const cell = document.createElement('div');
        const cw = Number(params.get('w') ?? '200');
        cell.style.cssText = `width:${cw}px;height:${cw * 1.5}px;background:#ffe14d;border:4px solid #000;position:relative;overflow:hidden`;
        const f = new ComicFigure(id);
        f.el.style.cssText = 'position:absolute;inset:0;width:100%;height:100%;overflow:visible';
        f.setPose(poseFor(id, pose));
        // #lab?crop=head zooms on the face, crop=chest on head + torso
        const crop = params.get('crop');
        if (crop === 'head') f.el.setAttribute('viewBox', '130 40 140 210');
        if (crop === 'chest') f.el.setAttribute('viewBox', '60 30 280 420');
        cell.appendChild(f.el);
        const lab = document.createElement('div');
        lab.textContent = `${id} · ${pose}`;
        lab.style.cssText = 'position:absolute;left:4px;top:2px;font:bold 12px sans-serif;color:#000';
        cell.appendChild(lab);
        row.appendChild(cell);
        figs.push(f);
      }
      host.appendChild(row);
    }
    return () => {
      for (const f of figs) f.dispose();
      host.innerHTML = '';
    };
  }, []);
  return <div ref={hostRef} style={{ position: 'fixed', inset: 0, overflow: 'auto', background: '#222', padding: 8 }} />;
}
