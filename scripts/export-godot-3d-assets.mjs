#!/usr/bin/env node
/**
 * One-shot asset pipeline: launches a temporary Vite server + headless Chrome
 * to run the original Three.js procedural hero builders with real 2D Canvas textures
 * (faces, eyes, tattoos, dragon scales, outfits, props) and exports:
 *   - client-godot/assets/models/hero_{0,1,2,3,4,99}.glb (with named joints!)
 *   - client-godot/assets/models/hero_poses.json (all character & dealer poses!)
 *   - client-godot/assets/textures/{bill,wing,chip,card_back}.png
 */
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const rootDir = path.resolve(__dirname, '..');
const clientDir = path.join(rootDir, 'packages/client');
const modelsDir = path.join(rootDir, 'client-godot/assets/models');
const texDir = path.join(rootDir, 'client-godot/assets/textures');
fs.mkdirSync(modelsDir, { recursive: true });
fs.mkdirSync(texDir, { recursive: true });

const tempHtml = path.join(clientDir, '_export_godot_assets.html');
const tempTs = path.join(clientDir, 'src/_export_godot_assets.ts');

const UPLOAD_PORT = 43991;
const VITE_PORT = 43992;

let doneResolve;
const donePromise = new Promise((r) => (doneResolve = r));

// Receive binary uploads from headless Chrome
const uploadServer = http.createServer((req, res) => {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'POST, OPTIONS');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type');
  if (req.method === 'OPTIONS') {
    res.writeHead(204);
    res.end();
    return;
  }
  const url = new URL(req.url, `http://127.0.0.1:${UPLOAD_PORT}`);
  const chunks = [];
  req.on('data', (c) => chunks.push(c));
  req.on('end', () => {
    const body = Buffer.concat(chunks);
    if (url.pathname === '/upload') {
      const target = url.searchParams.get('target');
      const name = url.searchParams.get('name');
      const dir = target === 'tex' ? texDir : modelsDir;
      const outPath = path.join(dir, path.basename(name));
      fs.writeFileSync(outPath, body);
      console.log(`[EXPORT] Wrote ${path.relative(rootDir, outPath)} (${(body.length / 1024).toFixed(1)} KB)`);
      res.writeHead(200);
      res.end('ok');
    } else if (url.pathname === '/done') {
      console.log('[EXPORT] Finished:', body.toString('utf8'));
      res.writeHead(200);
      res.end('ok');
      doneResolve(true);
    } else if (url.pathname === '/error') {
      console.error('[EXPORT ERROR]', body.toString('utf8'));
      res.writeHead(200);
      res.end('ok');
      doneResolve(false);
    } else {
      res.writeHead(404);
      res.end();
    }
  });
});

await new Promise((r) => uploadServer.listen(UPLOAD_PORT, '127.0.0.1', r));

fs.writeFileSync(
  tempHtml,
  `<!doctype html><html><body><script type="module" src="/src/_export_godot_assets.ts"></script></body></html>`,
);

fs.writeFileSync(
  tempTs,
  `import * as THREE from 'three';
import { GLTFExporter } from 'three/examples/jsm/exporters/GLTFExporter.js';
import { buildHero } from './fx/heroes/models.js';
import { JOINTS, applyPose } from './fx/heroes/rig.js';
import { billTexture, wingTexture, chipTexture, cardBackTexture } from './fx/heroes/textures.js';

const UPLOAD = 'http://127.0.0.1:${UPLOAD_PORT}';

async function post(path: string, data: BodyInit) {
  await fetch(UPLOAD + path, { method: 'POST', body: data });
}

function canvasToPngBlob(tex: THREE.CanvasTexture): Promise<Blob> {
  const canvas = tex.image as HTMLCanvasElement;
  return new Promise((resolve, reject) => {
    canvas.toBlob((b) => (b ? resolve(b) : reject(new Error('toBlob failed'))), 'image/png');
  });
}

function convertOneMat(mat: any): THREE.Material | null {
  if (!mat) return null;
  // Drop inverted-hull BackSide outline shells (ShaderMaterial / MeshBasicMaterial)
  if (mat.side === THREE.BackSide) {
    return null;
  }
  if (mat.isMeshToonMaterial || mat.isMeshBasicMaterial || mat.isShaderMaterial) {
    const col = mat.color
      ? mat.color.clone()
      : mat.uniforms?.uColor?.value
        ? new THREE.Color(mat.uniforms.uColor.value)
        : new THREE.Color(0xffffff);
    const std = new THREE.MeshStandardMaterial({
      color: col,
      map: mat.map ?? null,
      emissive: mat.emissive ? mat.emissive.clone() : new THREE.Color(0x000000),
      emissiveIntensity: mat.emissiveIntensity ?? 0.0,
      roughness: mat.shininess ? Math.max(0.18, 1 - mat.shininess / 120) : 0.52,
      metalness: mat.shininess && mat.shininess > 50 ? 0.32 : 0.06,
      transparent: Boolean(mat.transparent),
      opacity: mat.opacity ?? 1.0,
      side: mat.side ?? THREE.FrontSide,
    });
    return std;
  }
  return mat;
}

function convertMaterialsForGltf(root: THREE.Object3D) {
  const toRemove: THREE.Object3D[] = [];
  root.traverse((obj) => {
    if ((obj as THREE.Sprite).isSprite) {
      toRemove.push(obj);
      return;
    }
    const mesh = obj as THREE.Mesh;
    if (!mesh.isMesh) return;
    const rawMat = mesh.material as any;
    if (!rawMat) return;
    if (Array.isArray(rawMat)) {
      const converted = rawMat.map((m) => convertOneMat(m));
      if (converted.every((m) => m === null)) {
        toRemove.push(obj);
        return;
      }
      mesh.material = converted.map(
        (m) => m ?? new THREE.MeshStandardMaterial({ transparent: true, opacity: 0 }),
      );
    } else {
      const converted = convertOneMat(rawMat);
      if (!converted) {
        toRemove.push(obj);
        return;
      }
      mesh.material = converted;
    }
  });
  for (const r of toRemove) {
    r.parent?.remove(r);
  }
}

async function run() {
  try {
    // 1. Export high-res procedural 2D textures
    const texMap: Record<string, THREE.CanvasTexture> = {
      'bill.png': billTexture(),
      'wing.png': wingTexture(),
      'chip.png': chipTexture(),
      'card_back.png': cardBackTexture(),
    };
    for (const [name, tex] of Object.entries(texMap)) {
      const blob = await canvasToPngBlob(tex);
      await post('/upload?target=tex&name=' + encodeURIComponent(name), blob);
    }

    // 2. Export all 6 3D heroes with named joints + poses json
    const exporter = new GLTFExporter();
    const allPoses: Record<string, any> = {};
    const ids = [0, 1, 2, 3, 4, 99];

    for (const id of ids) {
      const model = buildHero(id, 'toon');
      // Name every joint node so Godot can animate them directly!
      for (const j of JOINTS) {
        if (model.joints[j]) {
          model.joints[j].name = 'joint_' + j;
        }
      }
      // Put in idle pose as default rest pose, normalize height to 2.0m
      const idle = model.poses.idle ?? {};
      applyPose(model.joints, idle, idle, 0);
      model.root.scale.setScalar(2.0 / model.height);
      model.root.updateMatrixWorld(true);

      convertMaterialsForGltf(model.root);
      allPoses[String(id)] = { height: model.height, poses: model.poses };

      const glb: ArrayBuffer = await new Promise((resolve, reject) => {
        exporter.parse(
          model.root,
          (res) => resolve(res as ArrayBuffer),
          (err) => reject(err),
          { binary: true },
        );
      });
      await post('/upload?target=model&name=hero_' + id + '.glb', new Uint8Array(glb));
    }

    await post('/upload?target=model&name=hero_poses.json', JSON.stringify(allPoses, null, 2));
    await post('/done', 'exported 6 heroes + 4 textures');
  } catch (e: any) {
    await post('/error', String(e?.stack ?? e));
  }
}

run();
`,
);

const vite = spawn('npx', ['vite', '--port', String(VITE_PORT), '--strictPort'], {
  cwd: clientDir,
  stdio: 'pipe',
});

// Wait for Vite to be ready
await new Promise((resolve, reject) => {
  const timer = setTimeout(() => reject(new Error('Vite startup timeout')), 15000);
  const poll = async () => {
    try {
      const r = await fetch(`http://127.0.0.1:${VITE_PORT}/_export_godot_assets.html`);
      if (r.ok) {
        clearTimeout(timer);
        resolve();
        return;
      }
    } catch {}
    setTimeout(poll, 250);
  };
  poll();
});

const chrome = spawn(
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
  [
    '--headless=new',
    '--disable-gpu',
    '--no-sandbox',
    '--autoplay-policy=no-user-gesture-required',
    `http://127.0.0.1:${VITE_PORT}/_export_godot_assets.html`,
  ],
  { stdio: 'pipe' },
);

const ok = await Promise.race([
  donePromise,
  new Promise((r) => setTimeout(() => r(false), 60000)),
]);

chrome.kill('SIGKILL');
vite.kill('SIGKILL');
uploadServer.close();
fs.rmSync(tempHtml, { force: true });
fs.rmSync(tempTs, { force: true });

if (!ok) {
  console.error('Export failed or timed out');
  process.exit(1);
}
console.log('All 3D hero GLBs and textures exported cleanly!');
process.exit(0);
