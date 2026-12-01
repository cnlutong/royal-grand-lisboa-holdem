import * as THREE from 'three';
import { mergeGeometries } from 'three/examples/jsm/utils/BufferGeometryUtils.js';

/**
 * Draw-call batching for the rigid-part hero rigs.
 *
 * A hero is built from dozens of small meshes hanging off joints, and every
 * toon mesh carries an inverted-hull outline child, so one character used to
 * cost ~150–240 draw calls a frame. Here the rig becomes rigidly skinned:
 * every part sharing a material is merged into ONE SkinnedMesh whose vertices
 * are bound 100% to the part's parent object (used as the bone). All outlines
 * share one material, so they collapse into a single draw too. The joints
 * keep animating exactly as before — the skeleton just reads their matrices.
 *
 * Left alone: anything the animation code holds a reference to (`keep`),
 * meshes with children of their own (they are parents of other parts),
 * hidden / multi-material / custom-renderOrder meshes, and transparent
 * materials that need per-object sorting (additive, no-depth-write ones are
 * order-independent and do get merged).
 */
export function batchRig(root: THREE.Object3D, keep: Set<THREE.Object3D>): void {
  root.updateMatrixWorld(true);
  const rootInv = root.matrixWorld.clone().invert();

  interface Part {
    mesh: THREE.Mesh;
    outline: THREE.Mesh | null;
  }
  const groups = new Map<string, Part[]>();
  root.traverse((o) => {
    const mesh = o as THREE.Mesh;
    if (!mesh.isMesh || mesh === root) return;
    if ((mesh as THREE.InstancedMesh).isInstancedMesh || (mesh as THREE.SkinnedMesh).isSkinnedMesh) return;
    if (keep.has(mesh) || !visibleChain(mesh, root) || mesh.renderOrder !== 0) return;
    if (Array.isArray(mesh.material) || !orderFree(mesh.material)) return;
    if (Object.keys(mesh.geometry.morphAttributes).length) return;
    const outline = outlineOf(mesh);
    if (outline === false || (outline && keep.has(outline))) return;
    const key = `${mesh.material.uuid}|${signature(mesh.geometry)}`;
    let list = groups.get(key);
    if (!list) groups.set(key, (list = []));
    list.push({ mesh, outline });
  });

  const bones: THREE.Object3D[] = [];
  const boneIndex = new Map<THREE.Object3D, number>();
  const boneOf = (o: THREE.Object3D) => {
    let i = boneIndex.get(o);
    if (i === undefined) {
      i = bones.length;
      bones.push(o);
      boneIndex.set(o, i);
    }
    return i;
  };

  /** geometry of a part in root space, tagged with its bone */
  const bake = (mesh: THREE.Mesh): THREE.BufferGeometry => {
    const g = mesh.geometry.clone();
    g.clearGroups();
    g.applyMatrix4(new THREE.Matrix4().multiplyMatrices(rootInv, mesh.matrixWorld));
    const n = g.attributes.position.count;
    const bi = boneOf(mesh.parent!);
    const idx = new Uint16Array(n * 4);
    const w = new Float32Array(n * 4);
    for (let v = 0; v < n; v++) {
      idx[v * 4] = bi;
      w[v * 4] = 1;
    }
    g.setAttribute('skinIndex', new THREE.Uint16BufferAttribute(idx, 4));
    g.setAttribute('skinWeight', new THREE.Float32BufferAttribute(w, 4));
    return g;
  };

  const batches: Array<{ geo: THREE.BufferGeometry; material: THREE.Material; renderOrder: number }> = [];
  const outlineGeos = new Map<THREE.Material, THREE.BufferGeometry[]>();
  const removed: Part[] = [];
  for (const parts of groups.values()) {
    // a lone part gains nothing from its own draw call unless its outline can join the shared one
    if (parts.length < 2 && !parts[0].outline) continue;
    const geos = parts.map((p) => bake(p.mesh));
    for (const p of parts) {
      if (!p.outline) continue;
      const m = p.outline.material as THREE.Material;
      let list = outlineGeos.get(m);
      if (!list) outlineGeos.set(m, (list = []));
      list.push(stripForOutline(geos[parts.indexOf(p)]));
    }
    const merged = mergeGeometries(geos, false);
    for (const g of geos) g.dispose();
    if (!merged) continue;
    batches.push({ geo: merged, material: parts[0].mesh.material as THREE.Material, renderOrder: 0 });
    removed.push(...parts);
  }
  for (const [material, list] of outlineGeos) {
    const merged = mergeGeometries(list.map(withIndex), false);
    for (const g of list) g.dispose();
    if (merged) batches.push({ geo: merged, material, renderOrder: -1 });
  }
  if (!batches.length) return;

  const skeleton = new THREE.Skeleton(bones as THREE.Bone[]);
  for (const b of batches) {
    const sm = new THREE.SkinnedMesh(b.geo, b.material);
    sm.name = 'batch';
    sm.frustumCulled = false;
    sm.renderOrder = b.renderOrder;
    root.add(sm);
    sm.updateMatrixWorld(true);
    sm.bind(skeleton, sm.matrixWorld);
  }

  const old = new Set<THREE.BufferGeometry>();
  for (const { mesh } of removed) {
    mesh.parent?.remove(mesh);
    old.add(mesh.geometry);
  }
  const still = new Set<THREE.BufferGeometry>();
  root.traverse((o) => {
    const g = (o as THREE.Mesh).geometry;
    if (g) still.add(g);
  });
  for (const g of old) if (!still.has(g)) g.dispose();
}

const ZERO = new THREE.Vector3();
const ONE = new THREE.Vector3(1, 1, 1);
const IDENT = new THREE.Quaternion();

/** The mesh's outline child, null if none, false if it has other children. */
function outlineOf(mesh: THREE.Mesh): THREE.Mesh | null | false {
  if (mesh.children.length === 0) return null;
  if (mesh.children.length > 1) return false;
  const o = mesh.children[0] as THREE.Mesh;
  if (!o.isMesh || o.geometry !== mesh.geometry || o.children.length || o.renderOrder !== -1 || !o.visible) return false;
  if (!o.position.equals(ZERO) || !o.quaternion.equals(IDENT) || !o.scale.equals(ONE)) return false;
  return o;
}

function visibleChain(o: THREE.Object3D, root: THREE.Object3D): boolean {
  for (let p: THREE.Object3D | null = o; p && p !== root; p = p.parent) if (!p.visible) return false;
  return true;
}

/** Opaque, or additive without depth writes: draw order inside the batch doesn't matter. */
function orderFree(m: THREE.Material): boolean {
  return !m.transparent || (m.blending === THREE.AdditiveBlending && !m.depthWrite);
}

function signature(g: THREE.BufferGeometry): string {
  return (
    Object.keys(g.attributes)
      .sort()
      .map((k) => `${k}:${g.attributes[k].itemSize}`)
      .join(',') + (g.index ? '|i' : '|n')
  );
}

/** Outlines only need position, normal and skinning, so every part can share one buffer. */
function stripForOutline(g: THREE.BufferGeometry): THREE.BufferGeometry {
  const o = new THREE.BufferGeometry();
  for (const k of ['position', 'normal', 'skinIndex', 'skinWeight']) o.setAttribute(k, g.attributes[k]);
  if (g.index) o.setIndex(g.index);
  return o;
}

function withIndex(g: THREE.BufferGeometry): THREE.BufferGeometry {
  if (g.index) return g;
  const n = g.attributes.position.count;
  const idx = new (n > 65535 ? Uint32Array : Uint16Array)(n);
  for (let i = 0; i < n; i++) idx[i] = i;
  g.setIndex(new THREE.BufferAttribute(idx, 1));
  return g;
}
