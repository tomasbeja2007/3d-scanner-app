// 360° sphere. Panoramas are equirectangular in world orientation (COORDINATES.md):
// λ = atan2(d.x, −d.z), φ = asin(d.y), u = λ/2π + 0.5, v = 0.5 − φ/π (v from the top row).
// The shader samples by direction, so the sphere's own UVs and orientation never matter.
import * as THREE from 'three';

const vertex = /* glsl */ `
varying vec3 vDir;
void main() {
  vDir = position;
  gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
}`;
const fragment = /* glsl */ `
uniform sampler2D texA;
uniform sampler2D texB;
uniform float mixAB;
uniform float opacity;
varying vec3 vDir;
const float PI = 3.141592653589793;
vec2 equirect(vec3 d) {
  float lambda = atan(d.x, -d.z);
  float phi = asin(clamp(d.y, -1.0, 1.0));
  // Textures are uploaded with flipY, so the image's top row is uv.y = 1.
  return vec2(lambda / (2.0 * PI) + 0.5, 0.5 + phi / PI);
}
void main() {
  vec2 uv = equirect(normalize(vDir));
  vec4 a = texture2D(texA, uv);
  vec4 b = texture2D(texB, uv);
  gl_FragColor = vec4(mix(a.rgb, b.rgb, mixAB), opacity);
}`;

export class PanoSphere {
  readonly mesh: THREE.Mesh;
  readonly material: THREE.ShaderMaterial;
  private cache = new Map<string, Promise<THREE.Texture>>();
  private blank: THREE.Texture;

  constructor() {
    const data = new Uint8Array([10, 12, 15, 255]);
    this.blank = new THREE.DataTexture(data, 1, 1);
    this.blank.needsUpdate = true;
    this.material = new THREE.ShaderMaterial({
      uniforms: { texA: { value: this.blank }, texB: { value: this.blank }, mixAB: { value: 0 }, opacity: { value: 0 } },
      vertexShader: vertex, fragmentShader: fragment,
      side: THREE.BackSide, transparent: true, depthTest: false, depthWrite: false,
    });
    this.mesh = new THREE.Mesh(new THREE.SphereGeometry(40, 96, 48), this.material);
    this.mesh.name = 'pano';
    this.mesh.renderOrder = 10;
    this.mesh.frustumCulled = false;
    this.mesh.visible = false;
  }

  load(url: string): Promise<THREE.Texture> {
    let p = this.cache.get(url);
    if (!p) {
      p = new Promise((resolve, reject) => {
        new THREE.TextureLoader().load(url, (tex) => {
          // Raw sRGB bytes in, raw bytes out: the panorama keeps its exact colours.
          tex.colorSpace = THREE.NoColorSpace;
          tex.generateMipmaps = false;
          tex.minFilter = THREE.LinearFilter;
          tex.magFilter = THREE.LinearFilter;
          tex.wrapS = THREE.RepeatWrapping;
          resolve(tex);
        }, undefined, () => reject(new Error(`Could not load panorama ${url.slice(0, 64)}`)));
      });
      this.cache.set(url, p);
    }
    return p;
  }

  setTextures(a: THREE.Texture, b: THREE.Texture | null, mix: number) {
    this.material.uniforms.texA!.value = a;
    this.material.uniforms.texB!.value = b ?? a;
    this.material.uniforms.mixAB!.value = mix;
  }
  get opacity() { return this.material.uniforms.opacity!.value as number; }
  set opacity(v: number) {
    this.material.uniforms.opacity!.value = v;
    this.mesh.visible = v > 0.001;
  }
  get mix() { return this.material.uniforms.mixAB!.value as number; }
  set mix(v: number) { this.material.uniforms.mixAB!.value = v; }
}

/** View direction for yaw (0 = looking along −Z, positive turns toward +X) and pitch (up positive). */
export function directionFromYawPitch(yaw: number, pitch: number, out = new THREE.Vector3()) {
  return out.set(Math.sin(yaw) * Math.cos(pitch), Math.sin(pitch), -Math.cos(yaw) * Math.cos(pitch));
}
export function yawPitchFromDirection(d: THREE.Vector3): [number, number] {
  const n = d.clone().normalize();
  return [Math.atan2(n.x, -n.z), Math.asin(THREE.MathUtils.clamp(n.y, -1, 1))];
}
