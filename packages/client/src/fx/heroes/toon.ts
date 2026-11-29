import * as THREE from 'three';
import { isSharedTexture } from './textures.js';

/**
 * Shared toon-shading primitives: 3-step gradient map, cel material factory,
 * screen-space inverted-hull outline and the additive "spirit" echo material.
 */

let gradient: THREE.DataTexture | null = null;

export function toonGradient(): THREE.DataTexture {
  if (!gradient) {
    const data = new Uint8Array([48, 48, 48, 255, 150, 150, 150, 255, 255, 255, 255, 255]);
    gradient = new THREE.DataTexture(data, 3, 1, THREE.RGBAFormat);
    gradient.minFilter = THREE.NearestFilter;
    gradient.magFilter = THREE.NearestFilter;
    gradient.generateMipmaps = false;
    gradient.needsUpdate = true;
  }
  return gradient;
}

const HATCH = /* glsl */ `
#include <opaque_fragment>
{
  // Gambling-manga screentone: cross-hatch the shadow bands in screen space
  vec3 litLight = reflectedLight.directDiffuse + reflectedLight.indirectDiffuse;
  float base = max(0.02, dot(diffuseColor.rgb, vec3(0.3333)));
  float shade = dot(litLight, vec3(0.3333)) / base;
  vec2 fc = gl_FragCoord.xy;
  float h1 = step(0.62, fract((fc.x + fc.y) / 5.0));
  float h2 = step(0.62, fract((fc.x - fc.y) / 5.0));
  float dots = step(0.55, length(fract(fc / 4.0) - 0.5) * 2.0);
  float k = 1.0;
  if (shade < 0.95) k *= mix(1.0, 0.62, h1);
  if (shade < 0.55) k *= mix(1.0, 0.55, h2);
  if (shade >= 0.95 && shade < 1.25) k *= mix(1.0, 0.9, 1.0 - dots);
  gl_FragColor.rgb *= k;
}
`;

export function toon(
  color: string | number,
  opts: { emissive?: string | number; side?: THREE.Side; map?: THREE.Texture; hatch?: boolean } = {},
): THREE.MeshToonMaterial {
  const m = new THREE.MeshToonMaterial({
    color: new THREE.Color(color),
    gradientMap: toonGradient(),
    map: opts.map ?? null,
    emissive: opts.emissive !== undefined ? new THREE.Color(opts.emissive) : new THREE.Color(0x000000),
    side: opts.side ?? THREE.FrontSide,
  });
  if (opts.hatch !== false) {
    m.onBeforeCompile = (shader) => {
      shader.fragmentShader = shader.fragmentShader.replace('#include <opaque_fragment>', HATCH);
    };
    m.customProgramCacheKey = () => 'toon-hatch';
  }
  return m;
}

const OUTLINE_VERT = /* glsl */ `
uniform float uThick;
void main() {
#ifdef USE_INSTANCING
  vec4 mv = modelViewMatrix * instanceMatrix * vec4(position, 1.0);
  vec3 n = normalize(normalMatrix * mat3(instanceMatrix) * normal);
#else
  vec4 mv = modelViewMatrix * vec4(position, 1.0);
  vec3 n = normalize(normalMatrix * normal);
#endif
  // thickness proportional to view depth => roughly constant on screen
  mv.xyz += n * uThick * max(0.5, -mv.z) * 0.0026;
  gl_Position = projectionMatrix * mv;
}
`;

const OUTLINE_FRAG = /* glsl */ `
uniform vec3 uColor;
uniform float uOpacity;
void main() {
  gl_FragColor = vec4(uColor, uOpacity);
}
`;

export function outlineMaterial(thick = 0.55, color = '#06030a'): THREE.ShaderMaterial {
  return new THREE.ShaderMaterial({
    vertexShader: OUTLINE_VERT,
    fragmentShader: OUTLINE_FRAG,
    uniforms: {
      uThick: { value: thick },
      uColor: { value: new THREE.Color(color) },
      uOpacity: { value: 1 },
    },
    side: THREE.BackSide,
  });
}

const SPIRIT_VERT = /* glsl */ `
varying vec3 vN;
varying vec3 vV;
void main() {
  vec4 mv = modelViewMatrix * vec4(position, 1.0);
  vN = normalize(normalMatrix * normal);
  vV = normalize(-mv.xyz);
  gl_Position = projectionMatrix * mv;
}
`;

const SPIRIT_FRAG = /* glsl */ `
uniform vec3 uColor;
uniform float uOpacity;
uniform float uTime;
varying vec3 vN;
varying vec3 vV;
void main() {
  float f = 1.0 - abs(dot(normalize(vN), normalize(vV)));
  float rim = pow(f, 1.6);
  float band = 0.5 + 0.5 * sin(gl_FragCoord.y * 0.09 + uTime * 9.0);
  vec3 c = uColor * (0.25 + rim * 1.6) + vec3(1.0) * pow(rim, 5.0) * 0.6;
  gl_FragColor = vec4(c * (0.75 + 0.25 * band), (0.08 + rim * 0.75) * uOpacity);
}
`;

export function spiritMaterial(color: string): THREE.ShaderMaterial {
  return new THREE.ShaderMaterial({
    vertexShader: SPIRIT_VERT,
    fragmentShader: SPIRIT_FRAG,
    uniforms: {
      uColor: { value: new THREE.Color(color) },
      uOpacity: { value: 0 },
      uTime: { value: 0 },
    },
    transparent: true,
    depthWrite: false,
    blending: THREE.AdditiveBlending,
    side: THREE.DoubleSide,
  });
}

/** Soft radial glow texture for eye flares / sparks. */
let glowTex: THREE.Texture | null = null;
export function glowTexture(): THREE.Texture {
  if (glowTex) return glowTex;
  const c = document.createElement('canvas');
  c.width = c.height = 128;
  const g = c.getContext('2d')!;
  const grd = g.createRadialGradient(64, 64, 0, 64, 64, 64);
  grd.addColorStop(0, 'rgba(255,255,255,1)');
  grd.addColorStop(0.18, 'rgba(255,255,255,0.85)');
  grd.addColorStop(0.45, 'rgba(255,255,255,0.25)');
  grd.addColorStop(1, 'rgba(255,255,255,0)');
  g.fillStyle = grd;
  g.fillRect(0, 0, 128, 128);
  glowTex = new THREE.CanvasTexture(c);
  glowTex.colorSpace = THREE.SRGBColorSpace;
  return glowTex;
}

export function glowSprite(color: string | number, size: number, opacity = 1): THREE.Sprite {
  const m = new THREE.SpriteMaterial({
    map: glowTexture(),
    color: new THREE.Color(color),
    blending: THREE.AdditiveBlending,
    depthWrite: false,
    depthTest: false,
    transparent: true,
    opacity,
  });
  const s = new THREE.Sprite(m);
  s.scale.setScalar(size);
  s.renderOrder = 20;
  return s;
}

/** Dispose every geometry / material / texture under a root (shared textures excluded). */
export function disposeTree(root: THREE.Object3D): void {
  const keep = new Set<THREE.Texture | null>([gradient, glowTex]);
  root.traverse((o) => {
    const mesh = o as THREE.Mesh;
    if (mesh.geometry) mesh.geometry.dispose();
    const mat = mesh.material as THREE.Material | THREE.Material[] | undefined;
    if (!mat) return;
    const list = Array.isArray(mat) ? mat : [mat];
    for (const m of list) {
      for (const v of Object.values(m)) {
        if (v instanceof THREE.Texture && !keep.has(v) && !isSharedTexture(v)) v.dispose();
      }
      m.dispose();
    }
  });
}
