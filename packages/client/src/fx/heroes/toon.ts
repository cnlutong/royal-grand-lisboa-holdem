import * as THREE from 'three';
import { isFaceTexture } from './face.js';
import { isSharedTexture } from './textures.js';

/**
 * Shared toon-shading primitives: 3-step gradient map, cel material factory,
 * screen-space inverted-hull outline and the additive "spirit" echo material.
 */

let gradient: THREE.DataTexture | null = null;

const softGrads = new Map<number, THREE.DataTexture>();

/** Smooth ramp for faces: gentle modelling instead of hard cel blocks. `floor` = shadow level. */
export function softGradient(floor = 0.7, a = 0.2, b = 0.6): THREE.DataTexture {
  const key = floor * 1e6 + a * 1e3 + b;
  let softGrad = softGrads.get(key);
  if (!softGrad) {
    const n = 32;
    const data = new Uint8Array(n * 4);
    for (let i = 0; i < n; i++) {
      const t = i / (n - 1);
      const k = Math.min(1, Math.max(0, (t - a) / (b - a)));
      const v = Math.round(255 * (floor + (1 - floor) * k * k * (3 - 2 * k)));
      data.set([v, v, v, 255], i * 4);
    }
    softGrad = new THREE.DataTexture(data, n, 1, THREE.RGBAFormat);
    softGrad.minFilter = THREE.LinearFilter;
    softGrad.magFilter = THREE.LinearFilter;
    softGrad.generateMipmaps = false;
    softGrad.needsUpdate = true;
    softGrads.set(key, softGrad);
  }
  return softGrad;
}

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
  if (uFlat > 0.5) {
    // anime cel: two fixed tones picked by the lights, independent of light intensity
    float dl = dot(reflectedLight.directDiffuse, vec3(0.3333)) / base;
    float lt = smoothstep(0.3, 0.55, dl);
    // dark fabrics get a lifted lit tone so blacks still read as cloth
    float mx = max(max(diffuseColor.r, diffuseColor.g), max(diffuseColor.b, 0.0005));
    vec3 hue = mix(vec3(1.0), diffuseColor.rgb / mx, 0.75);
    vec3 litCol = diffuseColor.rgb * 1.03 + hue * 0.08 * (1.0 - smoothstep(0.0, 0.25, base));
    vec3 col = mix(diffuseColor.rgb * uShadowTint, litCol, lt) + totalEmissiveRadiance;
    // manga screentone only inside the shadow tone (off for skin)
    float tone = (1.0 - lt) * (1.0 - uSoft);
    col *= mix(1.0, 0.8, h1 * tone);
    gl_FragColor.rgb = col;
  } else {
    float k = 1.0;
    if (shade < 0.95) k *= mix(1.0, mix(0.62, 1.0, uSoft), h1);
    if (shade < 0.55) k *= mix(1.0, mix(0.55, 1.0, uSoft), h2);
    if (shade >= 0.95 && shade < 1.25) k *= mix(1.0, 0.9, (1.0 - dots) * (1.0 - uSoft));
    gl_FragColor.rgb *= k;
  }
  vec3 Vd = normalize(vViewPosition);
  vec3 Nn = normalize(normal);
  // warm subsurface tint along the light/shadow terminator (skin)
  gl_FragColor.rgb += uSss * diffuseColor.rgb * vec3(0.55, 0.12, 0.06) * smoothstep(0.45, 0.75, shade) * (1.0 - smoothstep(0.75, 1.05, shade));
#if NUM_DIR_LIGHTS > 0
  if (uGloss > 0.0) {
    vec3 Hh = normalize(directionalLights[0].direction + Vd);
    float sp = pow(max(dot(Nn, Hh), 0.0), uShin);
    gl_FragColor.rgb += uSpec * smoothstep(0.42, 0.5, sp) * uGloss;
    gl_FragColor.rgb += uSpec * smoothstep(0.1, 0.5, sp) * uGloss * 0.18;
  }
#endif
  // crisp anime rim light
  float fr = 1.0 - max(dot(Nn, Vd), 0.0);
  gl_FragColor.rgb += uRimColor * smoothstep(0.66, 0.74, fr) * uRim;
}
`;

export interface ToonOpts {
  emissive?: string | number;
  side?: THREE.Side;
  map?: THREE.Texture;
  hatch?: boolean;
  /** specular highlight strength (0 = matte) */
  gloss?: number;
  /** Blinn exponent (higher = tighter highlight) */
  shin?: number;
  spec?: string;
  /** rim light strength */
  rim?: number;
  rimColor?: string;
  /** soften the screentone (faces) */
  soft?: number;
  /** subsurface warmth at the terminator (skin) */
  sss?: number;
  /** custom ramp [shadow level, start, end] instead of the 3-band cel map */
  ramp?: [number, number, number];
  /** fixed two-tone anime colouring (skin) */
  flat?: boolean;
  shadowTint?: string;
}

export function toon(color: string | number, opts: ToonOpts = {}): THREE.MeshToonMaterial {
  const m = new THREE.MeshToonMaterial({
    color: new THREE.Color(color),
    gradientMap: opts.ramp ? softGradient(...opts.ramp) : opts.flat ? softGradient(0.04, 0.4, 0.46) : toonGradient(),
    map: opts.map ?? null,
    emissive: opts.emissive !== undefined ? new THREE.Color(opts.emissive) : new THREE.Color(0x000000),
    side: opts.side ?? THREE.FrontSide,
  });
  if (opts.hatch !== false) {
    const uniforms = {
      uGloss: { value: opts.gloss ?? 0 },
      uShin: { value: opts.shin ?? 60 },
      uSpec: { value: new THREE.Color(opts.spec ?? '#ffffff') },
      uRim: { value: opts.rim ?? 0.35 },
      uRimColor: { value: new THREE.Color(opts.rimColor ?? '#fff1dc') },
      uSoft: { value: opts.soft ?? 0 },
      uSss: { value: opts.sss ?? 0 },
      uFlat: { value: opts.flat ? 1 : 0 },
      uShadowTint: { value: new THREE.Color(opts.shadowTint ?? '#d8a8a8') },
    };
    m.userData.toonUniforms = uniforms;
    m.onBeforeCompile = (shader) => {
      Object.assign(shader.uniforms, uniforms);
      shader.fragmentShader =
        'uniform float uFlat;\nuniform vec3 uShadowTint;\nuniform float uGloss;\nuniform float uShin;\nuniform vec3 uSpec;\nuniform float uRim;\nuniform vec3 uRimColor;\nuniform float uSoft;\nuniform float uSss;\n' +
        shader.fragmentShader.replace('#include <opaque_fragment>', HATCH);
    };
    m.customProgramCacheKey = () => 'toon-hatch-v2';
  }
  return m;
}

// skinning chunks: heroes are rigidly skinned after batching (see batch.ts)
const OUTLINE_VERT = /* glsl */ `
#include <common>
#include <skinning_pars_vertex>
uniform float uThick;
void main() {
  #include <beginnormal_vertex>
  #include <skinbase_vertex>
  #include <skinnormal_vertex>
  #include <begin_vertex>
  #include <skinning_vertex>
#ifdef USE_INSTANCING
  vec4 mv = modelViewMatrix * instanceMatrix * vec4(transformed, 1.0);
  vec3 n = normalize(normalMatrix * mat3(instanceMatrix) * objectNormal);
#else
  vec4 mv = modelViewMatrix * vec4(transformed, 1.0);
  vec3 n = normalize(normalMatrix * objectNormal);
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
#include <common>
#include <skinning_pars_vertex>
varying vec3 vN;
varying vec3 vV;
void main() {
  #include <beginnormal_vertex>
  #include <skinbase_vertex>
  #include <skinnormal_vertex>
  #include <begin_vertex>
  #include <skinning_vertex>
  vec4 mv = modelViewMatrix * vec4(transformed, 1.0);
  vN = normalize(normalMatrix * objectNormal);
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
  const keep = new Set<THREE.Texture | null>([gradient, glowTex, ...softGrads.values()]);
  root.traverse((o) => {
    const mesh = o as THREE.Mesh;
    if (mesh.geometry) mesh.geometry.dispose();
    (o as THREE.SkinnedMesh).skeleton?.dispose();
    const mat = mesh.material as THREE.Material | THREE.Material[] | undefined;
    if (!mat) return;
    const list = Array.isArray(mat) ? mat : [mat];
    for (const m of list) {
      for (const v of Object.values(m)) {
        if (v instanceof THREE.Texture && !keep.has(v) && !isSharedTexture(v) && !isFaceTexture(v)) v.dispose();
      }
      m.dispose();
    }
  });
}
