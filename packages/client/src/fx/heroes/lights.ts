import * as THREE from 'three';

/** Dramatic three-point toon lighting: warm key, coloured rim, low ambient. */
export function addHeroLights(scene: THREE.Scene, rimColor: string): { key: THREE.DirectionalLight; rim: THREE.DirectionalLight; fill: THREE.HemisphereLight } {
  const fill = new THREE.HemisphereLight(0xc8c0ff, 0x1a0b20, 1.1);
  scene.add(fill);
  const key = new THREE.DirectionalLight(0xfff2e0, 2.6);
  key.position.set(3.2, 2.8, 2.2);
  scene.add(key);
  const rim = new THREE.DirectionalLight(new THREE.Color(rimColor), 3.2);
  rim.position.set(-2.5, 1.5, -2.5);
  scene.add(rim);
  const rim2 = new THREE.DirectionalLight(new THREE.Color(rimColor), 1.6);
  rim2.position.set(2.8, 0.5, -2);
  scene.add(rim2);
  return { key, rim, fill };
}
