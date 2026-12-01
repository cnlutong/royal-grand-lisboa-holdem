import * as THREE from 'three';

/* Procedural canvas textures (cached per page). */

const cache = new Map<string, THREE.CanvasTexture>();

function make(key: string, w: number, h: number, draw: (g: CanvasRenderingContext2D, w: number, h: number) => void): THREE.CanvasTexture {
  const hit = cache.get(key);
  if (hit) return hit;
  const c = document.createElement('canvas');
  c.width = w;
  c.height = h;
  draw(c.getContext('2d')!, w, h);
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  t.wrapS = THREE.RepeatWrapping;
  t.wrapT = THREE.ClampToEdgeWrapping;
  t.anisotropy = 4;
  cache.set(key, t);
  return t;
}

export function isSharedTexture(t: THREE.Texture): boolean {
  for (const v of cache.values()) if (v === t) return true;
  return false;
}

/** Full-body irezumi: indigo waves, red koi, black ink outlines over skin. */
export function tattooTexture(): THREE.CanvasTexture {
  return make('tattoo', 512, 512, (g, w, h) => {
    g.fillStyle = '#d8a988';
    g.fillRect(0, 0, w, h);
    // waves
    for (let row = 0; row < 9; row++) {
      const y = 40 + row * 56;
      for (let x = -40; x < w + 40; x += 64) {
        const ox = x + (row % 2) * 32;
        g.beginPath();
        g.arc(ox, y, 30, Math.PI, 0);
        g.fillStyle = row % 3 === 0 ? '#1d2f86' : '#27409e';
        g.fill();
        g.lineWidth = 5;
        g.strokeStyle = '#06081a';
        g.stroke();
        g.beginPath();
        g.arc(ox, y, 18, Math.PI, 0);
        g.lineWidth = 3;
        g.strokeStyle = '#e9eefc';
        g.stroke();
      }
    }
    // koi
    const koi = (x: number, y: number, s: number, rot: number, col: string) => {
      g.save();
      g.translate(x, y);
      g.rotate(rot);
      g.scale(s, s);
      g.beginPath();
      g.ellipse(0, 0, 70, 30, 0, 0, Math.PI * 2);
      g.fillStyle = col;
      g.fill();
      g.lineWidth = 6;
      g.strokeStyle = '#08060a';
      g.stroke();
      g.beginPath();
      g.moveTo(60, 0);
      g.quadraticCurveTo(120, -50, 130, -10);
      g.quadraticCurveTo(110, 0, 130, 14);
      g.quadraticCurveTo(120, 50, 60, 0);
      g.fill();
      g.stroke();
      for (let i = 0; i < 5; i++) {
        g.beginPath();
        g.arc(-30 + i * 18, -4 + (i % 2) * 8, 8, 0, Math.PI);
        g.lineWidth = 3;
        g.stroke();
      }
      g.beginPath();
      g.arc(-48, -8, 5, 0, Math.PI * 2);
      g.fillStyle = '#08060a';
      g.fill();
      g.restore();
    };
    koi(150, 170, 1.1, -0.5, '#e0362a');
    koi(380, 330, 0.95, 2.6, '#f2722a');
    koi(260, 440, 0.7, 0.3, '#e0362a');
    // cherry blossoms
    for (let i = 0; i < 14; i++) {
      const x = (i * 137) % w;
      const y = (i * 89) % h;
      for (let p = 0; p < 5; p++) {
        const a = (p / 5) * Math.PI * 2;
        g.beginPath();
        g.ellipse(x + Math.cos(a) * 9, y + Math.sin(a) * 9, 7, 5, a, 0, Math.PI * 2);
        g.fillStyle = '#f7c6d2';
        g.fill();
        g.lineWidth = 2;
        g.strokeStyle = '#08060a';
        g.stroke();
      }
    }
  });
}

/** Golden dragon scales. */
export function scaleTexture(): THREE.CanvasTexture {
  const t = make('scales', 256, 256, (g, w, h) => {
    g.fillStyle = '#ffcf3a';
    g.fillRect(0, 0, w, h);
    for (let row = 0; row < 12; row++) {
      for (let col = 0; col < 12; col++) {
        const x = col * 24 + (row % 2) * 12;
        const y = row * 22;
        g.beginPath();
        g.arc(x, y, 14, 0, Math.PI);
        g.fillStyle = row % 2 ? '#ffe680' : '#f0b21e';
        g.fill();
        g.lineWidth = 2.5;
        g.strokeStyle = '#7a4a05';
        g.stroke();
      }
    }
  });
  t.wrapT = THREE.RepeatWrapping;
  t.repeat.set(2, 2);
  return t;
}

/** Sumi-e tiger stripes: black ink body with white brush highlights. */
export function inkTigerTexture(): THREE.CanvasTexture {
  const t = make('inktiger', 512, 256, (g, w, h) => {
    // sumi ink body: near-black indigo wash with pale dry-brush strokes and a crimson accent
    const grd = g.createLinearGradient(0, 0, 0, h);
    grd.addColorStop(0, '#1b2140');
    grd.addColorStop(1, '#05060c');
    g.fillStyle = grd;
    g.fillRect(0, 0, w, h);
    for (let i = 0; i < 22; i++) {
      const x = (i / 22) * w + Math.random() * 12;
      g.beginPath();
      g.moveTo(x, h * 0.05);
      g.bezierCurveTo(x + 26, h * 0.25, x - 20, h * 0.45, x + 12, h * 0.7);
      g.lineTo(x + 16, h * 0.7);
      g.bezierCurveTo(x - 6, h * 0.45, x + 34, h * 0.25, x + 9, h * 0.05);
      g.closePath();
      g.fillStyle = i % 5 === 0 ? 'rgba(224,22,47,.75)' : 'rgba(232,226,210,.78)';
      g.fill();
    }
    for (let i = 0; i < 400; i++) {
      g.fillStyle = `rgba(232,226,210,${Math.random() * 0.25})`;
      g.fillRect(Math.random() * w, Math.random() * h, 2, 6);
    }
  });
  t.wrapS = THREE.RepeatWrapping;
  return t;
}

/** Generic casino banknote. */
export function billTexture(): THREE.CanvasTexture {
  return make('bill', 256, 128, (g, w, h) => {
    const grd = g.createLinearGradient(0, 0, w, h);
    grd.addColorStop(0, '#f5d27a');
    grd.addColorStop(1, '#c98c2a');
    g.fillStyle = grd;
    g.fillRect(0, 0, w, h);
    g.strokeStyle = '#6b3a05';
    g.lineWidth = 6;
    g.strokeRect(6, 6, w - 12, h - 12);
    g.lineWidth = 2;
    g.strokeRect(16, 16, w - 32, h - 32);
    g.fillStyle = '#7a1010';
    g.font = 'bold 54px Georgia, serif';
    g.textAlign = 'center';
    g.textBaseline = 'middle';
    g.fillText('1000', w / 2, h / 2 + 2);
    g.beginPath();
    g.arc(44, h / 2, 22, 0, Math.PI * 2);
    g.fillStyle = 'rgba(122,16,16,.35)';
    g.fill();
    g.beginPath();
    g.arc(w - 44, h / 2, 22, 0, Math.PI * 2);
    g.fill();
  });
}

/** Poker chip face (edge stripes + inlay). */
export function chipTexture(): THREE.CanvasTexture {
  return make('chip', 128, 128, (g, w, h) => {
    g.fillStyle = '#ffffff';
    g.fillRect(0, 0, w, h);
    g.beginPath();
    g.arc(w / 2, h / 2, 62, 0, Math.PI * 2);
    g.fillStyle = '#ffffff';
    g.fill();
    for (let i = 0; i < 8; i++) {
      g.beginPath();
      g.moveTo(w / 2, h / 2);
      g.arc(w / 2, h / 2, 62, (i / 8) * Math.PI * 2, (i / 8) * Math.PI * 2 + 0.28);
      g.fillStyle = '#1a1a1a';
      g.fill();
    }
    g.beginPath();
    g.arc(w / 2, h / 2, 40, 0, Math.PI * 2);
    g.fillStyle = '#f3efe4';
    g.fill();
    g.lineWidth = 3;
    g.strokeStyle = '#1a1a1a';
    g.stroke();
  });
}

/** Butterfly wing: crimson with black veins & gold eye-spots. */
export function wingTexture(): THREE.CanvasTexture {
  return make('wing', 128, 128, (g, w, h) => {
    g.fillStyle = '#c8102e';
    g.fillRect(0, 0, w, h);
    const grd = g.createRadialGradient(0, h / 2, 10, 0, h / 2, w);
    grd.addColorStop(0, 'rgba(255,90,90,.9)');
    grd.addColorStop(1, 'rgba(60,0,10,.9)');
    g.fillStyle = grd;
    g.fillRect(0, 0, w, h);
    g.strokeStyle = '#120206';
    g.lineWidth = 4;
    for (let i = 0; i < 6; i++) {
      g.beginPath();
      g.moveTo(0, h / 2);
      g.quadraticCurveTo(w * 0.5, h * (i / 5), w, h * (i / 5));
      g.stroke();
    }
    g.lineWidth = 10;
    g.strokeRect(0, 0, w, h);
    g.beginPath();
    g.arc(w * 0.72, h * 0.3, 10, 0, Math.PI * 2);
    g.fillStyle = '#ffcf3a';
    g.fill();
    g.lineWidth = 3;
    g.stroke();
  });
}

/** Playing-card face, e.g. ('A', '♥'). Court cards get a big gold letter in a frame. */
export function cardFaceTexture(rank: string, suit: '♥' | '♦' | '♠' | '♣'): THREE.CanvasTexture {
  const t = make(`card|${rank}|${suit}`, 128, 180, (g, w, h) => {
    const red = suit === '♥' || suit === '♦';
    const ink = red ? '#c8102e' : '#141018';
    g.fillStyle = '#fbf6ea';
    g.fillRect(0, 0, w, h);
    g.strokeStyle = '#c9a24a';
    g.lineWidth = 6;
    g.strokeRect(5, 5, w - 10, h - 10);
    g.fillStyle = ink;
    g.textAlign = 'center';
    g.textBaseline = 'middle';
    const corner = () => {
      g.font = `bold ${rank.length > 1 ? 24 : 30}px Georgia, serif`;
      g.fillText(rank, 22, 26);
      g.font = '22px Georgia, serif';
      g.fillText(suit, 22, 52);
    };
    corner();
    g.save();
    g.translate(w, h);
    g.rotate(Math.PI);
    corner();
    g.restore();
    if (rank === 'J' || rank === 'Q' || rank === 'K') {
      g.strokeStyle = '#c9a24a';
      g.lineWidth = 3;
      g.strokeRect(36, 34, w - 72, h - 68);
      g.fillStyle = red ? 'rgba(200,16,46,.12)' : 'rgba(20,16,24,.1)';
      g.fillRect(38, 36, w - 76, h - 72);
      g.fillStyle = '#c9a24a';
      g.font = 'bold 58px Georgia, serif';
      g.fillText(rank, w / 2, h / 2 - 6);
      g.fillStyle = ink;
      g.font = '26px Georgia, serif';
      g.fillText(suit, w / 2, h / 2 + 38);
    } else {
      g.font = '78px Georgia, serif';
      g.fillText(suit, w / 2, h / 2 + 4);
    }
  });
  t.wrapS = THREE.ClampToEdgeWrapping;
  return t;
}

/** Casino card back: crimson lattice with a gold diamond medallion. */
export function cardBackTexture(): THREE.CanvasTexture {
  const t = make('card|back', 128, 180, (g, w, h) => {
    g.fillStyle = '#a50e24';
    g.fillRect(0, 0, w, h);
    g.strokeStyle = '#ffcf3a';
    g.lineWidth = 5;
    g.strokeRect(8, 8, w - 16, h - 16);
    g.lineWidth = 1.5;
    g.strokeStyle = 'rgba(255,207,58,.7)';
    for (let i = -h; i < w + h; i += 14) {
      g.beginPath();
      g.moveTo(i, 14);
      g.lineTo(i + h, h - 14);
      g.moveTo(i + h, 14);
      g.lineTo(i, h - 14);
      g.stroke();
    }
    g.beginPath();
    g.arc(w / 2, h / 2, 26, 0, Math.PI * 2);
    g.fillStyle = '#ffcf3a';
    g.fill();
    g.fillStyle = '#a50e24';
    g.font = 'bold 30px Georgia, serif';
    g.textAlign = 'center';
    g.textBaseline = 'middle';
    g.fillText('♦', w / 2, h / 2 + 2);
  });
  t.wrapS = THREE.ClampToEdgeWrapping;
  return t;
}
