/**
 * Celestial Proof Orrery — Three.js (r170) interactive 3D MARS 1.0 assurance graph.
 *
 * Exports:
 *   isWebGLAvailable(): boolean
 *   createOrrery({ canvas, host, theme, reducedMotion }): Orrery | null
 *
 * Visual language:
 *   Level 0 (hub):  Trust & constants bearings around the polar axis.
 *   Level 1 (r=6.0): Bounded search, simulation & mutant matrix (evidence only).
 *   Level 2 (r=4.0): Quint IR + Veil/Lean 4 inductive model proofs.
 *   Level 3 (r=2.2): Implementation refinement & typed OWED obligations.
 *   Source halo (r=8.2): Requirement sources; uncovered sources at 30 % opacity.
 */

import * as THREE from '../vendor/three.module.min.js';

const DEG = Math.PI / 180;
const TAU = Math.PI * 2;

const PALETTES = {
  midnight: {
    clearHex: 0x070b16,
    backdropInner: 0x0d1528,
    backdropOuter: 0x070b16,
    silver: 0xdce7f5,
    silverDim: 0x8ea4c4,
    amber: 0xfbbf24,
    silverfire: 0x38bdf8,
    amethyst: 0xa78bfa,
    moonglow: 0x38e8c6,
    umbra: 0xf43f5e,
    hubColor: 0xcbd9ec,
    ambientColor: 0x8fa8cc,
    ambientIntensity: 0.72,
    hemiSky: 0xdce7f5,
    hemiGround: 0x0b1222,
    hemiIntensity: 0.65,
    keyColor: 0xeaf2ff,
    keyIntensity: 2.0,
    rimColor: 0x38bdf8,
    rimIntensity: 1.05,
    warmColor: 0xfbbf24,
    warmIntensity: 0.55,
    metalness: 0.72,
    hubMetalness: 0.78,
    bodyMetalness: 0.36,
    recordedMetalness: 0.78,
    roughness: 0.28,
    hubRoughness: 0.22,
    hubEmissiveIntensity: 0.08,
    tickEmissiveL1: 0.55,
    tickEmissiveOther: 0.22,
    ringOpacity: 0.92,
    haloRingOpacity: 0.34,
    glowScale: 1.0,
    glowOpacity: 0.72,
    glowAdditive: true,
    emissiveScale: 1.0,
    backdropRadial: true,
  },
  vellum: {
    clearHex: 0xf6f8fc,
    backdropInner: 0xf6f8fc,
    backdropOuter: 0xf6f8fc,
    silver: 0x475569,
    silverDim: 0x64748b,
    amber: 0xb45309,
    silverfire: 0x0369a1,
    amethyst: 0x6d28d9,
    moonglow: 0x0f766e,
    umbra: 0xbe123c,
    hubColor: 0x475569,
    ambientColor: 0xffffff,
    ambientIntensity: 1.05,
    hemiSky: 0xffffff,
    hemiGround: 0xdbe4f0,
    hemiIntensity: 0.55,
    keyColor: 0xffffff,
    keyIntensity: 1.15,
    rimColor: 0x94a3b8,
    rimIntensity: 0.32,
    warmColor: 0xd97706,
    warmIntensity: 0.14,
    metalness: 0.22,
    hubMetalness: 0.24,
    bodyMetalness: 0.16,
    recordedMetalness: 0.24,
    roughness: 0.48,
    hubRoughness: 0.42,
    hubEmissiveIntensity: 0.22,
    tickEmissiveL1: 0.2,
    tickEmissiveOther: 0.12,
    ringOpacity: 0.94,
    haloRingOpacity: 0.38,
    glowScale: 0.82,
    glowOpacity: 0.24,
    glowAdditive: false,
    emissiveScale: 0.36,
    backdropRadial: false,
  },
};

const RING_SPECS = {
  1: {
    radius: 6.0,
    tube: 0.056,
    innerRadius: 5.83,
    tiltX: 18 * DEG,
    tiltZ: 0,
    startAngle: 2.75,
    ticks: 72,
  },
  2: {
    radius: 4.0,
    tube: 0.05,
    innerRadius: 3.86,
    tiltX: 12 * DEG,
    tiltZ: 8 * DEG,
    startAngle: -2.20,
    ticks: 48,
  },
  3: {
    radius: 2.2,
    tube: 0.044,
    innerRadius: 2.08,
    tiltX: 6 * DEG,
    tiltZ: 0,
    startAngle: 0.35,
    ticks: 24,
  },
};

const VALID_VIEWS = new Set(['hero', 'level1', 'level2', 'level3', 'top', 'stale']);

const SOURCE_HALO_RADIUS = 8.2;
const SOURCE_START_ANGLE = -0.95;
const TRUST_BEARING_RADIUS = 0.96;

const CAMERA_PRESETS = {
  hero: { pos: [1.1, 10.9, 13.8], target: [0, 0, 0.7], fov: 38 },
  level1: { pos: [7.2, 4.2, 9.6], target: [2.0, 0, 0], fov: 38 },
  level2: { pos: [0, 6.8, 9.0], target: [0, 0, 0], fov: 36 },
  level3: { pos: [0, 2.4, 6.2], target: [0, 0, 0], fov: 34 },
  top: { pos: [0, 16.5, 0.01], target: [0, 0, 0], fov: 40 },
};

const CAMERA_TRANSITION_MS = 900;
const DATASET_CROSSFADE_MS = 600;
const BREATHE_PERIOD_S = 2.4;
const FILAMENT_SEGMENTS = 22;
const PULSES_PER_STALE_EDGE = 3;

const EDGE_BASE_OPACITY = {
  covers: 0.5,
  models: 0.56,
  proof: 0.56,
  trust: 0.35,
  row: 0.68,
  uses: 0.68,
};

/**
 * Exponential ease-out normalized to hit 1.0 cleanly at t = 1.
 */
function easeOutExpo(t) {
  if (t <= 0) return 0;
  if (t >= 1) return 1;
  return (1 - Math.pow(2, -10 * t)) / (1 - Math.pow(2, -10));
}

function clamp01(v) {
  if (!Number.isFinite(v)) return 0;
  return Math.max(0, Math.min(1, v));
}

/**
 * Probe whether WebGL2 or WebGL1 can be instantiated in this browser.
 */
export function isWebGLAvailable() {
  if (typeof document === 'undefined' || typeof window === 'undefined') {
    return false;
  }
  try {
    const probe = document.createElement('canvas');
    const gl =
      probe.getContext('webgl2', { failIfMajorPerformanceCaveat: false }) ||
      probe.getContext('webgl', { failIfMajorPerformanceCaveat: false }) ||
      probe.getContext('experimental-webgl');
    if (!gl) return false;
    const ext = gl.getExtension('WEBGL_lose_context');
    if (ext) ext.loseContext();
    return true;
  } catch {
    return false;
  }
}

/**
 * Create a single shared procedural radial glow texture (no external image).
 */
function createGlowTexture() {
  const size = 128;
  const c = document.createElement('canvas');
  c.width = size;
  c.height = size;
  const ctx = c.getContext('2d');
  if (ctx) {
    const half = size / 2;
    const grad = ctx.createRadialGradient(half, half, 0, half, half, half);
    grad.addColorStop(0.0, 'rgba(255, 255, 255, 0.96)');
    grad.addColorStop(0.18, 'rgba(255, 255, 255, 0.62)');
    grad.addColorStop(0.45, 'rgba(255, 255, 255, 0.20)');
    grad.addColorStop(0.75, 'rgba(255, 255, 255, 0.04)');
    grad.addColorStop(1.0, 'rgba(255, 255, 255, 0.0)');
    ctx.fillStyle = grad;
    ctx.fillRect(0, 0, size, size);
  }
  const tex = new THREE.CanvasTexture(c);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.needsUpdate = true;
  return tex;
}

/**
 * Create a full-screen background quad providing the Midnight radial falloff
 * (#0D1528 -> #070B16) and clean Vellum (#F6F8FC) backdrop without post-processing.
 */
function createBackdropMesh(palette) {
  const geom = new THREE.PlaneGeometry(2, 2);
  const mat = new THREE.ShaderMaterial({
    depthTest: false,
    depthWrite: false,
    uniforms: {
      uInner: { value: new THREE.Color(palette.backdropInner) },
      uOuter: { value: new THREE.Color(palette.backdropOuter) },
      uRadial: { value: palette.backdropRadial ? 1.0 : 0.0 },
    },
    vertexShader: `
      varying vec2 vUv;
      void main() {
        vUv = uv;
        gl_Position = vec4(position.xy, 0.9999, 1.0);
      }
    `,
    fragmentShader: `
      uniform vec3 uInner;
      uniform vec3 uOuter;
      uniform float uRadial;
      varying vec2 vUv;
      void main() {
        vec2 d = (vUv - vec2(0.5)) * 1.48;
        float t = smoothstep(0.0, 1.0, length(d));
        vec3 col = mix(uInner, uOuter, t * uRadial);
        gl_FragColor = vec4(col, 1.0);
        #include <colorspace_fragment>
      }
    `,
  });
  const mesh = new THREE.Mesh(geom, mat);
  mesh.frustumCulled = false;
  mesh.renderOrder = -1000;
  mesh.raycast = () => {};
  return mesh;
}

/**
 * Recursively dispose geometries and materials inside an Object3D subtree,
 * skipping explicitly shared textures/geometries.
 */
function disposeSubtree(root, sharedSet) {
  if (!root) return;
  root.traverse((obj) => {
    if (obj.geometry && !obj.isSprite && !sharedSet.has(obj.geometry)) {
      obj.geometry.dispose();
    }
    if (obj.material) {
      const mats = Array.isArray(obj.material) ? obj.material : [obj.material];
      for (const m of mats) {
        if (!m || sharedSet.has(m)) continue;
        if (m.map && !sharedSet.has(m.map)) {
          m.map.dispose();
        }
        m.dispose();
      }
    }
  });
}

function getBodyColorHex(state, palette, isStale) {
  if (isStale) return palette.umbra;
  switch (state) {
    case 'discharged':
      return palette.moonglow;
    case 'owed':
    case 'open':
      return palette.amber;
    case 'evidence':
      return palette.silverfire;
    case 'recorded':
      return palette.silver;
    default:
      return palette.silverDim;
  }
}

function getEdgeColorHex(kind, palette, isStale) {
  if (isStale) return palette.umbra;
  switch (kind) {
    case 'covers':
      return palette.amethyst;
    case 'models':
    case 'proof':
      return palette.silverfire;
    case 'row':
    case 'uses':
      return palette.moonglow;
    case 'trust':
    default:
      return palette.silver;
  }
}

/**
 * Create precision engraved tick marks around a ring in a single InstancedMesh draw call.
 */
function createTickMarks(
  radius,
  count,
  length,
  thickness,
  colorHex,
  majorEvery,
  majorColorHex,
  emissiveIntensity,
  metalness,
  roughness,
) {
  const geom = new THREE.BoxGeometry(length, thickness, thickness);
  const mat = new THREE.MeshStandardMaterial({
    color: 0xffffff,
    emissive: colorHex,
    emissiveIntensity,
    roughness,
    metalness,
    transparent: true,
    opacity: 0.94,
  });
  const inst = new THREE.InstancedMesh(geom, mat, count);
  inst.raycast = () => {};
  const dummy = new THREE.Object3D();
  const cMinor = new THREE.Color(colorHex);
  const cMajor = new THREE.Color(majorColorHex);
  for (let i = 0; i < count; i += 1) {
    const angle = (i / count) * TAU;
    const isMajor = majorEvery > 0 && i % majorEvery === 0;
    const r = radius + (isMajor ? 0.09 : 0.068);
    dummy.position.set(Math.cos(angle) * r, 0, Math.sin(angle) * r);
    dummy.rotation.set(0, -angle, 0);
    dummy.scale.set(isMajor ? 1.8 : 1.0, isMajor ? 1.35 : 1.0, isMajor ? 1.35 : 1.0);
    dummy.updateMatrix();
    inst.setMatrixAt(i, dummy.matrix);
    inst.setColorAt(i, isMajor ? cMajor : cMinor);
  }
  inst.instanceMatrix.needsUpdate = true;
  if (inst.instanceColor) inst.instanceColor.needsUpdate = true;
  inst.userData.tickMeta = { count, majorEvery };
  return inst;
}

function updateTickColors(inst, minorHex, majorHex, emissiveIntensity, metalness, roughness) {
  const { count, majorEvery } = inst.userData.tickMeta;
  const cMinor = new THREE.Color(minorHex);
  const cMajor = new THREE.Color(majorHex);
  inst.material.emissive.setHex(minorHex);
  inst.material.emissiveIntensity = emissiveIntensity;
  inst.material.metalness = metalness;
  inst.material.roughness = roughness;
  for (let i = 0; i < count; i += 1) {
    const isMajor = majorEvery > 0 && i % majorEvery === 0;
    inst.setColorAt(i, isMajor ? cMajor : cMinor);
  }
  if (inst.instanceColor) inst.instanceColor.needsUpdate = true;
}

/**
 * Instantiate the Celestial Proof Orrery inside `host` using `canvas`.
 * Returns null if WebGL is unavailable or fails to initialize.
 */
export function createOrrery({
  canvas,
  host,
  theme = 'midnight',
  reducedMotion = false,
} = {}) {
  if (!canvas || !host || !isWebGLAvailable()) {
    return null;
  }

  let renderer;
  let rendererLabel = 'WebGL';
  try {
    renderer = new THREE.WebGLRenderer({
      canvas,
      antialias: true,
      alpha: false,
      powerPreference: 'high-performance',
      preserveDrawingBuffer: false,
    });
    const gl = renderer.getContext();
    if (!gl) {
      renderer.dispose();
      return null;
    }
    try {
      const dbg = gl.getExtension('WEBGL_debug_renderer_info');
      rendererLabel = dbg
        ? String(gl.getParameter(dbg.UNMASKED_RENDERER_WEBGL) || gl.getParameter(gl.RENDERER) || 'WebGL')
        : String(gl.getParameter(gl.RENDERER) || 'WebGL');
    } catch {
      rendererLabel = 'WebGL';
    }
  } catch {
    return null;
  }

  let currentTheme = theme === 'vellum' ? 'vellum' : 'midnight';
  let palette = PALETTES[currentTheme];

  const mql =
    typeof window !== 'undefined' && typeof window.matchMedia === 'function'
      ? window.matchMedia('(prefers-reduced-motion: reduce)')
      : null;
  let isReducedMotion = Boolean(reducedMotion || (mql && mql.matches));

  renderer.outputColorSpace = THREE.SRGBColorSpace;
  renderer.toneMapping = THREE.NoToneMapping;
  renderer.setClearColor(palette.clearHex, 1);

  const scene = new THREE.Scene();

  // Backdrop quad (Midnight radial falloff / clean Vellum clear)
  const backdrop = createBackdropMesh(palette);
  scene.add(backdrop);

  // Camera
  const initWidth = Math.max(host.clientWidth || canvas.clientWidth || 640, 1);
  const initHeight = Math.max(host.clientHeight || canvas.clientHeight || 480, 1);
  const camera = new THREE.PerspectiveCamera(
    CAMERA_PRESETS.hero.fov,
    initWidth / initHeight,
    0.1,
    120,
  );
  camera.position.set(...CAMERA_PRESETS.hero.pos);
  camera.lookAt(0, 0, 0);

  // Lighting rig
  const ambientLight = new THREE.AmbientLight(palette.ambientColor, palette.ambientIntensity);
  const hemiLight = new THREE.HemisphereLight(
    palette.hemiSky,
    palette.hemiGround,
    palette.hemiIntensity,
  );
  const keyLight = new THREE.DirectionalLight(palette.keyColor, palette.keyIntensity);
  keyLight.position.set(10, 14, 12);
  const rimLight = new THREE.DirectionalLight(palette.rimColor, palette.rimIntensity);
  rimLight.position.set(-11, -5, -9);
  const warmLight = new THREE.PointLight(palette.warmColor, palette.warmIntensity, 36, 1.5);
  warmLight.position.set(5, 4, 8);
  scene.add(ambientLight, hemiLight, keyLight, rimLight, warmLight);

  // Shared procedural resources
  const sharedResources = new Set();
  const glowTexture = createGlowTexture();
  sharedResources.add(glowTexture);

  const storyMarkGeom = new THREE.RingGeometry(0.80, 1, 40);
  sharedResources.add(storyMarkGeom);

  // Root container for the entire instrument
  const orreryRoot = new THREE.Group();
  scene.add(orreryRoot);

  // --- Static architectural structure: Polar axis + Trust hub + 3 tilted rings + Source bezel ---
  const hubGroup = new THREE.Group();
  orreryRoot.add(hubGroup);

  const spindleMat = new THREE.MeshStandardMaterial({
    color: palette.silverDim,
    metalness: palette.metalness,
    roughness: 0.3,
    transparent: true,
    opacity: 0.65,
  });
  const spindleMesh = new THREE.Mesh(
    new THREE.CylinderGeometry(0.02, 0.02, 4.8, 12),
    spindleMat,
  );
  spindleMesh.raycast = () => {};
  hubGroup.add(spindleMesh);

  // End finials on the polar spindle
  const finialGeom = new THREE.ConeGeometry(0.06, 0.22, 12);
  const topFinial = new THREE.Mesh(finialGeom, spindleMat);
  topFinial.position.y = 2.51;
  topFinial.raycast = () => {};
  const botFinial = new THREE.Mesh(finialGeom, spindleMat);
  botFinial.position.y = -2.51;
  botFinial.rotation.z = Math.PI;
  botFinial.raycast = () => {};
  hubGroup.add(topFinial, botFinial);

  // Central trust hub sphere + equatorial bearing track
  const hubMat = new THREE.MeshStandardMaterial({
    color: palette.hubColor,
    emissive: palette.hubColor,
    emissiveIntensity: palette.hubEmissiveIntensity,
    metalness: palette.hubMetalness,
    roughness: palette.hubRoughness,
    transparent: true,
    opacity: 1.0,
  });
  const hubSphere = new THREE.Mesh(new THREE.SphereGeometry(0.44, 36, 36), hubMat);
  hubSphere.raycast = () => {};
  hubGroup.add(hubSphere);

  const hubTrackMat = new THREE.MeshStandardMaterial({
    color: palette.silver,
    metalness: palette.metalness,
    roughness: palette.roughness,
    transparent: true,
    opacity: 0.78,
  });
  const hubTrack = new THREE.Mesh(
    new THREE.TorusGeometry(TRUST_BEARING_RADIUS, 0.018, 12, 72),
    hubTrackMat,
  );
  hubTrack.rotation.x = Math.PI / 2;
  hubTrack.raycast = () => {};
  hubGroup.add(hubTrack);

  // Level 1, 2, 3 ring tilt pivots + rotating ring carriers
  const ringRig = {};
  for (const level of [1, 2, 3]) {
    const spec = RING_SPECS[level];
    const tiltPivot = new THREE.Group();
    tiltPivot.rotation.x = spec.tiltX;
    tiltPivot.rotation.z = spec.tiltZ;
    orreryRoot.add(tiltPivot);

    const spinGroup = new THREE.Group();
    tiltPivot.add(spinGroup);

    const mainColor =
      level === 1 ? palette.silver : level === 2 ? palette.silverfire : palette.amethyst;
    const innerColor =
      level === 1 ? palette.amber : level === 2 ? palette.silver : palette.silver;

    const mainMat = new THREE.MeshStandardMaterial({
      color: mainColor,
      emissive: mainColor,
      emissiveIntensity: level === 1 ? 0.06 : 0.14,
      metalness: palette.metalness,
      roughness: palette.roughness,
      transparent: true,
      opacity: palette.ringOpacity,
    });
    const mainTorus = new THREE.Mesh(
      new THREE.TorusGeometry(spec.radius, spec.tube, 20, 160),
      mainMat,
    );
    mainTorus.rotation.x = Math.PI / 2;
    mainTorus.raycast = () => {};
    spinGroup.add(mainTorus);

    const innerMat = new THREE.MeshStandardMaterial({
      color: innerColor,
      emissive: innerColor,
      emissiveIntensity: 0.08,
      metalness: palette.metalness,
      roughness: 0.34,
      transparent: true,
      opacity: 0.55,
    });
    const innerTorus = new THREE.Mesh(
      new THREE.TorusGeometry(spec.innerRadius, 0.014, 12, 144),
      innerMat,
    );
    innerTorus.rotation.x = Math.PI / 2;
    innerTorus.raycast = () => {};
    spinGroup.add(innerTorus);

    const tickMinor =
      level === 1 ? palette.amber : level === 2 ? palette.silverfire : palette.silver;
    const tickMajor =
      level === 1 ? palette.amber : level === 2 ? palette.silver : palette.amethyst;
    const ticks = createTickMarks(
      spec.radius,
      spec.ticks,
      level === 1 ? 0.16 : 0.11,
      level === 1 ? 0.028 : 0.022,
      tickMinor,
      6,
      tickMajor,
      level === 1 ? palette.tickEmissiveL1 : palette.tickEmissiveOther,
      palette.metalness,
      palette.roughness,
    );
    spinGroup.add(ticks);

    ringRig[level] = {
      spec,
      tiltPivot,
      spinGroup,
      mainMat,
      innerMat,
      ticks,
      levelOpacity: 1.0,
    };
  }

  // Source Halo bezel (radius 8.2, flat in XZ)
  const sourceHaloGroup = new THREE.Group();
  orreryRoot.add(sourceHaloGroup);

  const haloBezelMat = new THREE.MeshBasicMaterial({
    color: palette.amethyst,
    transparent: true,
    opacity: palette.haloRingOpacity,
  });
  const haloBezel = new THREE.Mesh(
    new THREE.TorusGeometry(SOURCE_HALO_RADIUS, 0.013, 8, 180),
    haloBezelMat,
  );
  haloBezel.rotation.x = Math.PI / 2;
  haloBezel.raycast = () => {};
  sourceHaloGroup.add(haloBezel);

  // Subtle selection and hover reticles (billboarded to camera)
  const selectReticleMat = new THREE.MeshBasicMaterial({
    color: palette.silver,
    transparent: true,
    opacity: 0.92,
    side: THREE.DoubleSide,
    depthTest: false,
  });
  const selectReticle = new THREE.Mesh(
    new THREE.RingGeometry(0.42, 0.47, 48),
    selectReticleMat,
  );
  selectReticle.visible = false;
  selectReticle.renderOrder = 50;
  selectReticle.raycast = () => {};
  scene.add(selectReticle);

  const hoverReticleMat = new THREE.MeshBasicMaterial({
    color: palette.silverfire,
    transparent: true,
    opacity: 0.65,
    side: THREE.DoubleSide,
    depthTest: false,
  });
  const hoverReticle = new THREE.Mesh(
    new THREE.RingGeometry(0.38, 0.415, 40),
    hoverReticleMat,
  );
  hoverReticle.visible = false;
  hoverReticle.renderOrder = 49;
  hoverReticle.raycast = () => {};
  scene.add(hoverReticle);

  // --- Dynamic dataset layers (support smooth 600ms cross-fade) ---
  let activeLayer = null;
  let fadingOutLayers = [];

  // --- Interactive state ---
  let currentDataset = null;
  let activeScope = 'all';
  let selectedId = null;
  let hoveredId = null;
  let staleRowIds = new Set();
  let staleRowList = [];
  let staleSourceLabel = null;
  let activeView = 'hero';
  let evidenceFocus = null;
  let orbitYaw = 0;
  let orbitPitch = 0;
  let magnification = 1;
  let annotationsDirty = true;
  const annotations = document.createElement('canvas');
  annotations.setAttribute('aria-hidden', 'true');
  annotations.className = 'orrery-annotations';
  annotations.style.cssText = 'position:absolute;inset:0;width:100%;height:100%;pointer-events:none';
  canvas.after(annotations);
  const ink = annotations.getContext('2d');
  const labelHits = [];
  const textWidths = new Map();
  const screenPoint = new THREE.Vector3();
  const previousProjection = new THREE.Matrix4();
  const viewProjection = new THREE.Matrix4();

  // Camera transition state
  const camStartPos = new THREE.Vector3(...CAMERA_PRESETS.hero.pos);
  const camEndPos = new THREE.Vector3(...CAMERA_PRESETS.hero.pos);
  const camStartTarget = new THREE.Vector3(...CAMERA_PRESETS.hero.target);
  const camEndTarget = new THREE.Vector3(...CAMERA_PRESETS.hero.target);
  const camCurrentTarget = new THREE.Vector3(...CAMERA_PRESETS.hero.target);
  const camBasePos = new THREE.Vector3(...CAMERA_PRESETS.hero.pos);
  let camStartFov = CAMERA_PRESETS.hero.fov;
  let camEndFov = CAMERA_PRESETS.hero.fov;
  let camAnimStart = 0;
  let camAnimating = false;

  let hostWidth = initWidth;
  let hostHeight = initHeight;

  // Event listeners registry
  const listeners = {
    hover: new Set(),
    select: new Set(),
    ready: new Set(),
  };

  function emit(event, detail) {
    const set = listeners[event];
    if (!set) return;
    for (const cb of set) {
      try {
        cb(detail);
      } catch {
        // Isolate subscriber errors so the render loop stays alive.
      }
    }
  }

  // Reusable scratch vectors (zero per-frame allocations)
  const tmpV1 = new THREE.Vector3();
  const tmpV2 = new THREE.Vector3();
  const tmpV3 = new THREE.Vector3();
  const tmpMid = new THREE.Vector3();
  const tmpTan = new THREE.Vector3();
  const tmpUp = new THREE.Vector3(0, 1, 0);
  const tmpCamPos = new THREE.Vector3();

  function getStaleOwningLevel() {
    if (!activeLayer || staleRowList.length === 0) return null;
    const rec = activeLayer.nodeById.get(staleRowList[0]);
    return rec ? rec.level : null;
  }

  // Ruling R-2: scale `hero` / `top` distance so the 8.2-radius source halo fits inside
  // the stage aspect with an 8 % margin (no artificial cap).
  function resolveBasePreset(viewName) {
    const preset = CAMERA_PRESETS[viewName] || CAMERA_PRESETS.hero;
    const target = new THREE.Vector3(...preset.target);
    const pos = new THREE.Vector3(...preset.pos);
    if (viewName === 'hero' || viewName === 'top') {
      const tanHalfV = Math.tan((preset.fov * DEG) / 2);
      const aspect = hostWidth / Math.max(hostHeight, 1);
      // Fit the outer source orbit against all four screen edges at its real inclination.
      const back = pos.clone().sub(target).normalize();
      const right = new THREE.Vector3().crossVectors(tmpUp, back).normalize();
      const up = new THREE.Vector3().crossVectors(back, right);
      const margin = hostWidth < 460 ? 1.07 : 1.12;
      const fitAxis = (axis, tangent) => Math.max(...[-1, 1].map(sign => {
        const plane = back.clone().addScaledVector(axis, sign * margin / tangent);
        return SOURCE_HALO_RADIUS * Math.hypot(plane.x, plane.z) - target.dot(plane);
      }));
      const dFitH = fitAxis(right, tanHalfV * aspect);
      const dFitV = fitAxis(up, tanHalfV);
      const presetDistance = pos.distanceTo(target);
      const scale = Math.max(1.0, Math.max(dFitH, dFitV) / Math.max(presetDistance, 1e-4));
      if (scale > 1.0) {
        pos.sub(target).multiplyScalar(scale).add(target);
      }
    }
    return { pos, target, fov: preset.fov };
  }

  function fitStoryMarks(goal, viewName) {
    const marks = activeLayer?.storyMarks;
    if (!marks?.size || viewName === 'hero' || viewName === 'top') return goal;

    const back = goal.pos.clone().sub(goal.target).normalize();
    const right = new THREE.Vector3().crossVectors(tmpUp, back).normalize();
    const up = new THREE.Vector3().crossVectors(back, right);
    const vertical = Math.tan((goal.fov * DEG) / 2) * 0.88;
    const horizontal = vertical * hostWidth / hostHeight;
    const frustumPlanes = [
      back.clone().addScaledVector(right, 1 / horizontal),
      back.clone().addScaledVector(right, -1 / horizontal),
      back.clone().addScaledVector(up, 1 / vertical),
      back.clone().addScaledVector(up, -1 / vertical),
    ];
    let distance = goal.pos.distanceTo(goal.target);
    for (const { record } of marks.values()) {
      const point = record.group.getWorldPosition(new THREE.Vector3()).sub(goal.target);
      for (const plane of frustumPlanes) {
        distance = Math.max(distance, point.dot(plane) + 0.6 * plane.length());
      }
    }
    goal.pos.copy(goal.target).addScaledVector(back, distance);
    return goal;
  }

  function resolveCameraPreset(viewName) {
    const safeView = VALID_VIEWS.has(viewName) ? viewName : 'hero';
    if (safeView === 'stale' && activeLayer && staleRowList.length > 0) {
      const firstId = staleRowList[0];
      const rec = activeLayer.nodeById.get(firstId);
      if (rec) {
        orreryRoot.updateMatrixWorld(true);
        const rowPos = rec.group.getWorldPosition(new THREE.Vector3());
        let srcPos = null;
        if (staleSourceLabel) {
          const sRec = activeLayer.sourceByKey.get(staleSourceLabel);
          if (sRec) {
            srcPos = sRec.group.getWorldPosition(new THREE.Vector3());
          }
        }
        if (!srcPos) {
          srcPos = rowPos.clone().normalize().multiplyScalar(SOURCE_HALO_RADIUS);
        }
        // Ruling R-2: fit the owning ring's bounding sphere with a 15 % margin and raised elevation,
        // keeping the stale row in front and the source halo filament clearly behind it.
        const owningRadius =
          (RING_SPECS[rec.level] ? RING_SPECS[rec.level].radius : TRUST_BEARING_RADIUS) + 0.45;
        const fov = 34;
        const tanHalfV = Math.tan((fov * DEG) / 2);
        const aspect = hostWidth / Math.max(hostHeight, 1);
        const tMin = Math.min(tanHalfV, tanHalfV * aspect) / 1.15;
        const dFit = owningRadius * Math.sqrt(1 + 1 / (tMin * tMin));

        const target = rowPos.clone().multiplyScalar(0.28);
        const awayFromSource = rowPos.clone().sub(srcPos);
        awayFromSource.y = 0;
        if (awayFromSource.lengthSq() < 0.001) {
          awayFromSource.set(0, 0, 1);
        } else {
          awayFromSource.normalize();
        }
        const side = new THREE.Vector3().crossVectors(tmpUp, awayFromSource);
        if (side.lengthSq() < 0.001) {
          side.set(1, 0, 0);
        } else {
          side.normalize();
        }
        const elevAngle = 34 * DEG;
        const horizDir = awayFromSource
          .multiplyScalar(0.86)
          .addScaledVector(side, 0.28)
          .normalize();
        const dir = horizDir
          .multiplyScalar(Math.cos(elevAngle))
          .add(new THREE.Vector3(0, Math.sin(elevAngle), 0))
          .normalize();
        return fitStoryMarks({
          pos: target.clone().addScaledVector(dir, dFit),
          target,
          fov,
        }, safeView);
      }
    }
    return fitStoryMarks(resolveBasePreset(safeView), safeView);
  }

  function applyCameraNow(pos, target, fov) {
    camBasePos.copy(pos);
    camCurrentTarget.copy(target);
    camera.fov = fov;
    camera.updateProjectionMatrix();
    updateCameraPose();
  }

  function updateCameraPose() {
    tmpCamPos.subVectors(camBasePos, camCurrentTarget);
    const distance = tmpCamPos.length() / magnification;
    const azimuth = Math.atan2(tmpCamPos.x, tmpCamPos.z) + orbitYaw;
    const latitude = THREE.MathUtils.clamp(
      Math.atan2(tmpCamPos.y, Math.hypot(tmpCamPos.x, tmpCamPos.z)) + orbitPitch,
      -1.47, 1.55,
    );
    const horizontal = distance * Math.cos(latitude);
    camera.position.set(horizontal * Math.sin(azimuth), distance * Math.sin(latitude), horizontal * Math.cos(azimuth)).add(camCurrentTarget);
    camera.lookAt(camCurrentTarget);
    camera.updateMatrixWorld();
  }

  function resetOrbit() {
    orbitYaw = 0;
    orbitPitch = 0;
    magnification = 1;
  }

  function transitionCameraTo(viewName, instant = false) {
    const safeView = VALID_VIEWS.has(viewName) ? viewName : 'hero';
    activeView = safeView;
    resetOrbit();
    const goal = resolveCameraPreset(safeView);
    if (instant || isReducedMotion) {
      camAnimating = false;
      camEndPos.copy(goal.pos);
      camEndTarget.copy(goal.target);
      camEndFov = goal.fov;
      applyCameraNow(goal.pos, goal.target, goal.fov);
      requestRender();
      return;
    }
    camStartPos.copy(camBasePos);
    camStartTarget.copy(camCurrentTarget);
    camStartFov = camera.fov;
    camEndPos.copy(goal.pos);
    camEndTarget.copy(goal.target);
    camEndFov = goal.fov;
    camAnimStart = performance.now();
    camAnimating = true;
    requestRender();
  }

  function getLevelVisibility(level) {
    if (activeView === 'stale') {
      const owning = getStaleOwningLevel();
      if (owning !== null) {
        return level === owning ? 1.0 : 0.35;
      }
    }
    if (activeScope === 'all') return 1.0;
    return level === activeScope ? 1.0 : 0.15;
  }

  /**
   * Build all Three.js objects for a single Dataset (nodes, sources, mutants, filaments).
   */
  function buildDatasetLayer(dataset, startOpacity) {
    const layer = {
      dataset,
      opacity: startOpacity,
      fadeStart: performance.now(),
      fadeFrom: startOpacity,
      fadeTo: 1.0,
      fading: startOpacity < 1.0,
      // Parented sub-containers placed inside their respective rotating carriers
      mounts: {
        0: new THREE.Group(),
        1: new THREE.Group(),
        2: new THREE.Group(),
        3: new THREE.Group(),
        source: new THREE.Group(),
        edges: new THREE.Group(),
        pulses: new THREE.Group(),
        storyMarks: new THREE.Group(),
      },
      nodes: [],
      nodeById: new Map(),
      sources: [],
      sourceByKey: new Map(),
      mutants: [],
      edges: [],
      staleExtraEdges: [],
      pulseSprites: [],
      storyMarks: new Map(),
    };

    hubGroup.add(layer.mounts[0]);
    ringRig[1].spinGroup.add(layer.mounts[1]);
    ringRig[2].spinGroup.add(layer.mounts[2]);
    ringRig[3].spinGroup.add(layer.mounts[3]);
    sourceHaloGroup.add(layer.mounts.source);
    orreryRoot.add(layer.mounts.edges);
    orreryRoot.add(layer.mounts.pulses);
    scene.add(layer.mounts.storyMarks);

    // 1. Group nodes by level (preserving exact dataset order)
    const nodesByLevel = { 0: [], 1: [], 2: [], 3: [] };
    const rawNodes = Array.isArray(dataset?.nodes) ? dataset.nodes : [];
    for (const node of rawNodes) {
      const lvl = node.level === 0 || node.level === 1 || node.level === 2 || node.level === 3
        ? node.level
        : 3;
      nodesByLevel[lvl].push(node);
    }

    for (const lvl of [0, 1, 2, 3]) {
      const list = nodesByLevel[lvl];
      const count = list.length;
      if (count === 0) continue;

      for (let i = 0; i < count; i += 1) {
        const node = list[i];
        const radius = lvl === 0 ? TRUST_BEARING_RADIUS : RING_SPECS[lvl].radius;
        const startAngle = lvl === 0 ? 0.35 : RING_SPECS[lvl].startAngle;
        const angle = startAngle + (i / count) * TAU;

        const group = new THREE.Group();
        const yOff = lvl === 0 ? (i % 2 === 0 ? 0.05 : -0.05) : 0;
        group.position.set(Math.cos(angle) * radius, yOff, Math.sin(angle) * radius);
        layer.mounts[lvl].add(group);

        const bodyColorHex = getBodyColorHex(node.state, palette, false);
        const isOpen = node.state === 'open';
        const isOwed = node.state === 'owed';
        const isEvidence = node.state === 'evidence';
        const isRecorded = node.state === 'recorded';

        let primaryMesh;
        let primaryMat;
        let innerCoreMat = null;
        let collarMat = null;

        if (isOpen) {
          // Open obligation: breathing wireframe amber shell + faint inner core
          primaryMat = new THREE.MeshStandardMaterial({
            color: bodyColorHex,
            emissive: bodyColorHex,
            emissiveIntensity: 0.7,
            wireframe: true,
            transparent: true,
            opacity: 0.9,
          });
          primaryMesh = new THREE.Mesh(new THREE.IcosahedronGeometry(0.32, 1), primaryMat);
          group.add(primaryMesh);

          innerCoreMat = new THREE.MeshBasicMaterial({
            color: bodyColorHex,
            transparent: true,
            opacity: 0.16,
          });
          const innerCore = new THREE.Mesh(new THREE.SphereGeometry(0.18, 18, 18), innerCoreMat);
          innerCore.raycast = () => {};
          group.add(innerCore);
        } else {
          const r = isEvidence ? 0.33 : isRecorded ? 0.18 : 0.27;
          primaryMat = new THREE.MeshStandardMaterial({
            color: bodyColorHex,
            emissive: bodyColorHex,
            emissiveIntensity: isOwed ? 0.72 : node.state === 'discharged' ? 0.52 : isEvidence ? 0.42 : 0.18,
            metalness: isRecorded ? palette.recordedMetalness : palette.bodyMetalness,
            roughness: isRecorded ? palette.hubRoughness : palette.roughness,
            wireframe: node.state === 'unknown',
            transparent: true,
            opacity: 1.0,
          });
          // A closed gem, a slotted ring and a square bearing remain distinguishable without color.
          let geometry;
          if (isOwed) geometry = new THREE.TorusGeometry(r * 0.90, r * 0.32, 9, 32, TAU * 0.83);
          else if (isRecorded) geometry = new THREE.BoxGeometry(r * 1.55, r * 1.55, r * 1.55);
          else if (isEvidence) geometry = new THREE.SphereGeometry(r, 28, 20);
          else if (node.state === 'unknown') geometry = new THREE.OctahedronGeometry(r, 0);
          else geometry = new THREE.IcosahedronGeometry(r * 1.12, 0);
          primaryMesh = new THREE.Mesh(geometry, primaryMat);
          if (isOwed) primaryMesh.rotation.set(-0.6, 0.16, 0.8);
          if (isRecorded) primaryMesh.rotation.set(0.28, 0.60, 0.18);
          group.add(primaryMesh);

          // Precision horological collar on evidence / discharged / recorded bodies
          if (isEvidence || isRecorded || node.state === 'discharged') {
            collarMat = new THREE.MeshStandardMaterial({
              color: palette.silver,
              metalness: palette.metalness,
              roughness: palette.roughness,
              transparent: true,
              opacity: isRecorded ? 0.85 : 0.62,
            });
            const collar = new THREE.Mesh(
              new THREE.TorusGeometry(r * 1.38, isRecorded ? 0.022 : 0.018, 10, 36),
              collarMat,
            );
            collar.rotation.x = Math.PI / 2 + 0.35;
            collar.raycast = () => {};
            group.add(collar);
          }
        }

        // Soft procedural radial glow sprite behind bright bodies (no bloom pass)
        const hasBrightGlow = !isRecorded && node.state !== 'unknown';
        const glowMat = new THREE.SpriteMaterial({
          map: glowTexture,
          color: bodyColorHex,
          transparent: true,
          opacity: hasBrightGlow ? palette.glowOpacity : 0.0,
          blending: palette.glowAdditive ? THREE.AdditiveBlending : THREE.NormalBlending,
          depthWrite: false,
        });
        const glowSprite = new THREE.Sprite(glowMat);
        const baseGlowSize = isEvidence ? 1.55 : isOpen || isOwed ? 1.35 : 1.28;
        glowSprite.scale.set(
          baseGlowSize * palette.glowScale,
          baseGlowSize * palette.glowScale,
          1,
        );
        glowSprite.raycast = () => {};
        group.add(glowSprite);

        const rec = {
          node,
          level: lvl,
          group,
          primaryMesh,
          primaryMat,
          innerCoreMat,
          collarMat,
          glowSprite,
          glowMat,
          hasBrightGlow,
          baseGlowSize,
          breathePhase: i * 1.15,
          isStale: false,
        };
        layer.nodes.push(rec);
        layer.nodeById.set(node.id, rec);
      }
    }

    // 2. Source Halo points (radius 8.2, one point per source)
    const rawSources = Array.isArray(dataset?.sources) ? dataset.sources : [];
    const sCount = rawSources.length;
    for (let i = 0; i < sCount; i += 1) {
      const src = rawSources[i];
      const angle = SOURCE_START_ANGLE + (i / Math.max(sCount, 1)) * TAU;
      const covered = Array.isArray(src.covered_by) && src.covered_by.length > 0;

      const group = new THREE.Group();
      group.position.set(
        Math.cos(angle) * SOURCE_HALO_RADIUS,
        0,
        Math.sin(angle) * SOURCE_HALO_RADIUS,
      );
      layer.mounts.source.add(group);

      const dotMat = new THREE.MeshStandardMaterial({
        color: palette.amethyst,
        emissive: palette.amethyst,
        emissiveIntensity: covered ? 0.55 : 0.12,
        metalness: 0.25,
        roughness: 0.35,
        transparent: true,
        wireframe: !covered,
        opacity: covered ? 0.96 : 0.55,
      });
      const dotMesh = new THREE.Mesh(
        new THREE.OctahedronGeometry(covered ? 0.20 : 0.16),
        dotMat,
      );
      dotMesh.raycast = () => {};
      group.add(dotMesh);

      const glowMat = new THREE.SpriteMaterial({
        map: glowTexture,
        color: palette.amethyst,
        transparent: true,
        opacity: covered ? palette.glowOpacity * 0.55 : 0.0,
        blending: palette.glowAdditive ? THREE.AdditiveBlending : THREE.NormalBlending,
        depthWrite: false,
      });
      const glowSprite = new THREE.Sprite(glowMat);
      glowSprite.scale.set(0.72 * palette.glowScale, 0.72 * palette.glowScale, 1);
      glowSprite.raycast = () => {};
      group.add(glowSprite);

      const sRec = {
        source: src,
        covered,
        group,
        dotMesh,
        dotMat,
        glowSprite,
        glowMat,
        isStale: false,
      };
      layer.sources.push(sRec);
      if (src.label) layer.sourceByKey.set(src.label, sRec);
      if (src.uid) layer.sourceByKey.set(src.uid, sRec);
    }

    // 3. Mutant satellites orbiting their parent quint body in umbra crimson (indexed per parent)
    const rawMutants = Array.isArray(dataset?.mutants) ? dataset.mutants : [];
    const parentMutantCounts = new Map();
    for (let i = 0; i < rawMutants.length; i += 1) {
      const m = rawMutants[i];
      const parentRec = layer.nodeById.get(m.parent);
      if (!parentRec) continue;

      const mIdx = parentMutantCounts.get(m.parent) || 0;
      parentMutantCounts.set(m.parent, mIdx + 1);

      const orbitRadius = 0.72 + mIdx * 0.24;
      const orbitTiltX = (22 + mIdx * 19) * DEG;
      const orbitTiltZ = (-16 + mIdx * 28) * DEG;

      const orbitPivot = new THREE.Group();
      orbitPivot.rotation.set(orbitTiltX, 0, orbitTiltZ);
      parentRec.group.add(orbitPivot);

      const trackMat = new THREE.MeshBasicMaterial({
        color: palette.umbra,
        transparent: true,
        opacity: 0.42,
      });
      const trackRing = new THREE.Mesh(
        new THREE.TorusGeometry(orbitRadius, 0.009, 8, 48),
        trackMat,
      );
      trackRing.rotation.x = Math.PI / 2;
      trackRing.raycast = () => {};
      orbitPivot.add(trackRing);

      const satMat = new THREE.MeshStandardMaterial({
        color: palette.umbra,
        emissive: palette.umbra,
        emissiveIntensity: 0.68 * palette.emissiveScale,
        metalness: palette.bodyMetalness,
        roughness: palette.roughness,
        transparent: true,
        opacity: 0.96,
      });
      const satMesh = new THREE.Mesh(new THREE.OctahedronGeometry(0.11, 0), satMat);
      satMesh.raycast = () => {};
      orbitPivot.add(satMesh);

      const glowMat = new THREE.SpriteMaterial({
        map: glowTexture,
        color: palette.umbra,
        transparent: true,
        opacity: palette.glowOpacity * 0.55,
        blending: palette.glowAdditive ? THREE.AdditiveBlending : THREE.NormalBlending,
        depthWrite: false,
      });
      const satGlow = new THREE.Sprite(glowMat);
      satGlow.scale.set(0.55 * palette.glowScale, 0.55 * palette.glowScale, 1);
      satGlow.raycast = () => {};
      satMesh.add(satGlow);

      const startAngle = mIdx * Math.PI + 0.6;
      satMesh.position.set(
        Math.cos(startAngle) * orbitRadius,
        0,
        Math.sin(startAngle) * orbitRadius,
      );

      layer.mutants.push({
        mutant: m,
        parentLevel: parentRec.level,
        orbitPivot,
        trackMat,
        satMesh,
        satMat,
        glowMat,
        orbitRadius,
        speed: 0.85 + mIdx * 0.32,
        angle: startAngle,
      });
    }

    // 4. Edge filaments
    const rawEdges = Array.isArray(dataset?.edges) ? dataset.edges : [];
    for (const edge of rawEdges) {
      const fromObj = resolveEndpointObject(layer, edge.from);
      const toObj = resolveEndpointObject(layer, edge.to);
      if (!fromObj || !toObj) continue;

      const edgeRec = createFilamentRecord(
        layer,
        edge.from,
        edge.to,
        edge.kind || 'row',
        fromObj,
        toObj,
        false,
      );
      layer.edges.push(edgeRec);
    }

    return layer;
  }

  function markStoryFocus(layer, record, isSource) {
    if (!record || layer.storyMarks.has(record.group)) return;
    const material = new THREE.MeshBasicMaterial({
      transparent: true,
      depthTest: false,
      depthWrite: false,
    });
    const marker = new THREE.Mesh(storyMarkGeom, material);
    marker.renderOrder = 48;
    marker.raycast = () => {};
    layer.mounts.storyMarks.add(marker);
    layer.storyMarks.set(record.group, { record, isSource, marker });
  }

  function resolveEndpointObject(layer, key) {
    const nRec = layer.nodeById.get(key);
    if (nRec) return { group: nRec.group, level: nRec.level, isSource: false };
    const sRec = layer.sourceByKey.get(key);
    if (sRec) return { group: sRec.group, level: -1, isSource: true };
    return null;
  }

  function createFilamentRecord(layer, fromId, toId, kind, fromObj, toObj, isSyntheticStale) {
    const positions = new Float32Array((FILAMENT_SEGMENTS + 1) * 3);
    const geom = new THREE.BufferGeometry();
    geom.setAttribute('position', new THREE.BufferAttribute(positions, 3));

    const mat = new THREE.LineBasicMaterial({
      color: getEdgeColorHex(kind, palette, isSyntheticStale),
      transparent: true,
      opacity: isSyntheticStale ? 1.0 : EDGE_BASE_OPACITY[kind] ?? 0.5,
      depthWrite: false,
    });
    const line = new THREE.Line(geom, mat);
    line.frustumCulled = false;
    line.raycast = () => {};
    layer.mounts.edges.add(line);

    // Subtle lateral arch offset separates bidirectional edges (e.g. models vs proof)
    // Reversing the edge already reverses its lateral normal.
    const archSign = kind === 'models' || kind === 'proof' ? 1 : 0;

    const edge = {
      from: fromId,
      to: toId,
      kind,
      fromObj,
      toObj,
      positions,
      geom,
      mat,
      line,
      archSign,
      isSyntheticStale,
      isStale: isSyntheticStale,
    };
    positionFilament(edge);
    return edge;
  }

  function positionFilament(e) {
    e.fromObj.group.getWorldPosition(tmpV1);
    e.toObj.group.getWorldPosition(tmpV2);

    // Compute graceful midpoint arc
    tmpMid.addVectors(tmpV1, tmpV2).multiplyScalar(0.5);
    const dist = tmpV1.distanceTo(tmpV2);
    const lift = Math.min(1.15, dist * 0.14);
    tmpMid.y += lift;
    if (e.archSign !== 0) {
      tmpTan.subVectors(tmpV2, tmpV1).cross(tmpUp);
      if (tmpTan.lengthSq() > 1e-4) {
        tmpTan.normalize();
        tmpMid.addScaledVector(tmpTan, e.archSign * Math.min(1.15, dist * 0.18));
      }
    }

    const pos = e.positions;
    for (let s = 0; s <= FILAMENT_SEGMENTS; s += 1) {
      const u = s / FILAMENT_SEGMENTS;
      const inv = 1 - u;
      const a = inv * inv;
      const b = 2 * inv * u;
      const c = u * u;
      const idx = s * 3;
      pos[idx] = a * tmpV1.x + b * tmpMid.x + c * tmpV2.x;
      pos[idx + 1] = a * tmpV1.y + b * tmpMid.y + c * tmpV2.y;
      pos[idx + 2] = a * tmpV1.z + b * tmpMid.z + c * tmpV2.z;
    }
    e.geom.attributes.position.needsUpdate = true;
  }

  function detachAndDisposeLayer(layer) {
    if (!layer) return;
    hubGroup.remove(layer.mounts[0]);
    ringRig[1].spinGroup.remove(layer.mounts[1]);
    ringRig[2].spinGroup.remove(layer.mounts[2]);
    ringRig[3].spinGroup.remove(layer.mounts[3]);
    sourceHaloGroup.remove(layer.mounts.source);
    orreryRoot.remove(layer.mounts.edges);
    orreryRoot.remove(layer.mounts.pulses);
    scene.remove(layer.mounts.storyMarks);
    for (const key of Object.keys(layer.mounts)) {
      disposeSubtree(layer.mounts[key], sharedResources);
    }
  }

  function clearStalePulses(layer) {
    if (!layer) return;
    for (const p of layer.pulseSprites) {
      layer.mounts.pulses.remove(p.sprite);
      p.mat.dispose();
    }
    layer.pulseSprites = [];

    for (const se of layer.staleExtraEdges) {
      layer.mounts.edges.remove(se.line);
      se.geom.dispose();
      se.mat.dispose();
    }
    layer.staleExtraEdges = [];
  }

  function syncStaleVisuals(layer) {
    if (!layer) return;
    clearStalePulses(layer);

    for (const rec of layer.nodes) {
      rec.isStale = staleRowIds.has(rec.node.id);
    }
    for (const sRec of layer.sources) {
      sRec.isStale = Boolean(
        staleSourceLabel &&
          (sRec.source.label === staleSourceLabel || sRec.source.uid === staleSourceLabel),
      );
    }

    const coveredByExistingEdge = new Set();
    for (const e of layer.edges) {
      const matchesSource =
        staleSourceLabel &&
        (e.from === staleSourceLabel || e.to === staleSourceLabel);
      const matchesRow =
        (e.from === staleSourceLabel && staleRowIds.has(e.to)) ||
        (e.to === staleSourceLabel && staleRowIds.has(e.from));
      e.isStale = Boolean(matchesSource && matchesRow);
      if (e.isStale) {
        coveredByExistingEdge.add(e.from === staleSourceLabel ? e.to : e.from);
      }
    }

    // Create dedicated crimson filament if a stale (source -> row) pair isn't already in edges
    if (staleSourceLabel && staleRowIds.size > 0) {
      const srcObj = resolveEndpointObject(layer, staleSourceLabel);
      if (srcObj) {
        for (const rowId of staleRowList) {
          if (coveredByExistingEdge.has(rowId)) continue;
          const rowObj = resolveEndpointObject(layer, rowId);
          if (!rowObj) continue;
          const extra = createFilamentRecord(
            layer,
            staleSourceLabel,
            rowId,
            'covers',
            srcObj,
            rowObj,
            true,
          );
          layer.staleExtraEdges.push(extra);
        }
      }
    }

    // Spawn traveling crimson light pulse beads along each stale filament
    const allStaleEdges = [
      ...layer.edges.filter((e) => e.isStale),
      ...layer.staleExtraEdges,
    ];
    for (const edge of allStaleEdges) {
      // Ensure pulse travels source -> covering row
      const reverse = edge.to === staleSourceLabel;
      for (let k = 0; k < PULSES_PER_STALE_EDGE; k += 1) {
        const mat = new THREE.SpriteMaterial({
          map: glowTexture,
          color: palette.umbra,
          transparent: true,
          opacity: isReducedMotion ? 0.0 : 0.95,
          blending: palette.glowAdditive ? THREE.AdditiveBlending : THREE.NormalBlending,
          depthWrite: false,
        });
        const sprite = new THREE.Sprite(mat);
        sprite.scale.set(0.46, 0.46, 1);
        sprite.visible = !isReducedMotion;
        sprite.raycast = () => {};
        layer.mounts.pulses.add(sprite);
        layer.pulseSprites.push({
          edge,
          reverse,
          phase: k / PULSES_PER_STALE_EDGE,
          sprite,
          mat,
        });
      }
    }
  }

  /**
   * Apply current theme palette to lights, rings, hub, backdrop, and all active layers.
   */
  function applyThemeToScene() {
    palette = PALETTES[currentTheme];
    renderer.setClearColor(palette.clearHex, 1);

    backdrop.material.uniforms.uInner.value.setHex(palette.backdropInner);
    backdrop.material.uniforms.uOuter.value.setHex(palette.backdropOuter);
    backdrop.material.uniforms.uRadial.value = palette.backdropRadial ? 1.0 : 0.0;

    ambientLight.color.setHex(palette.ambientColor);
    ambientLight.intensity = palette.ambientIntensity;
    hemiLight.color.setHex(palette.hemiSky);
    hemiLight.groundColor.setHex(palette.hemiGround);
    hemiLight.intensity = palette.hemiIntensity;
    keyLight.color.setHex(palette.keyColor);
    keyLight.intensity = palette.keyIntensity;
    rimLight.color.setHex(palette.rimColor);
    rimLight.intensity = palette.rimIntensity;
    warmLight.color.setHex(palette.warmColor);
    warmLight.intensity = palette.warmIntensity;

    spindleMat.color.setHex(palette.silverDim);
    spindleMat.metalness = palette.metalness;
    spindleMat.roughness = palette.roughness;
    hubMat.color.setHex(palette.hubColor);
    hubMat.emissive.setHex(palette.hubColor);
    hubMat.emissiveIntensity = palette.hubEmissiveIntensity;
    hubMat.metalness = palette.hubMetalness;
    hubMat.roughness = palette.hubRoughness;
    hubTrackMat.color.setHex(palette.silver);
    hubTrackMat.metalness = palette.metalness;
    hubTrackMat.roughness = palette.roughness;
    haloBezelMat.color.setHex(palette.amethyst);
    selectReticleMat.color.setHex(palette.silver);
    hoverReticleMat.color.setHex(palette.silverfire);

    for (const level of [1, 2, 3]) {
      const rig = ringRig[level];
      const mainColor =
        level === 1 ? palette.silver : level === 2 ? palette.silverfire : palette.amethyst;
      const innerColor =
        level === 1 ? palette.amber : level === 2 ? palette.silver : palette.silver;
      rig.mainMat.color.setHex(mainColor);
      rig.mainMat.emissive.setHex(mainColor);
      rig.mainMat.metalness = palette.metalness;
      rig.mainMat.roughness = palette.roughness;
      rig.innerMat.color.setHex(innerColor);
      rig.innerMat.emissive.setHex(innerColor);
      rig.innerMat.metalness = palette.metalness;
      rig.innerMat.roughness = palette.roughness;

      const tickMinor =
        level === 1 ? palette.amber : level === 2 ? palette.silverfire : palette.silver;
      const tickMajor =
        level === 1 ? palette.amber : level === 2 ? palette.silver : palette.amethyst;
      updateTickColors(
        rig.ticks,
        tickMinor,
        tickMajor,
        level === 1 ? palette.tickEmissiveL1 : palette.tickEmissiveOther,
        palette.metalness,
        palette.roughness,
      );
    }

    const layers = [...fadingOutLayers];
    if (activeLayer) layers.push(activeLayer);
    for (const layer of layers) {
      for (const rec of layer.nodes) {
        if (rec.node.state !== 'open') {
          rec.primaryMat.metalness =
            rec.node.state === 'recorded' ? palette.recordedMetalness : palette.bodyMetalness;
          rec.primaryMat.roughness =
            rec.node.state === 'recorded' ? palette.hubRoughness : palette.roughness;
        }
        rec.glowMat.blending = palette.glowAdditive
          ? THREE.AdditiveBlending
          : THREE.NormalBlending;
        rec.glowMat.needsUpdate = true;
        if (rec.collarMat) {
          rec.collarMat.color.setHex(palette.silver);
          rec.collarMat.metalness = palette.metalness;
          rec.collarMat.roughness = palette.roughness;
        }
      }
      for (const sRec of layer.sources) {
        sRec.dotMat.metalness = palette.bodyMetalness;
        sRec.dotMat.roughness = palette.roughness;
        sRec.glowMat.blending = palette.glowAdditive
          ? THREE.AdditiveBlending
          : THREE.NormalBlending;
        sRec.glowMat.needsUpdate = true;
      }
      for (const m of layer.mutants) {
        m.trackMat.color.setHex(palette.umbra);
        m.satMat.color.setHex(palette.umbra);
        m.satMat.emissive.setHex(palette.umbra);
        m.satMat.emissiveIntensity = 0.68 * palette.emissiveScale;
        m.satMat.metalness = palette.bodyMetalness;
        m.satMat.roughness = palette.roughness;
        m.glowMat.color.setHex(palette.umbra);
        m.glowMat.blending = palette.glowAdditive
          ? THREE.AdditiveBlending
          : THREE.NormalBlending;
        m.glowMat.needsUpdate = true;
      }
      for (const p of layer.pulseSprites) {
        p.mat.color.setHex(palette.umbra);
        p.mat.blending = palette.glowAdditive
          ? THREE.AdditiveBlending
          : THREE.NormalBlending;
        p.mat.needsUpdate = true;
      }
    }
  }

  /**
   * Update curved filament positions and dynamic opacities/colors for a layer.
   */
  function updateLayerFrame(layer, dt, elapsedS, nowMs) {
    // Cross-fade alpha progression
    if (layer.fading) {
      const t = clamp01((nowMs - layer.fadeStart) / DATASET_CROSSFADE_MS);
      const eased = easeOutExpo(t);
      layer.opacity = layer.fadeFrom + (layer.fadeTo - layer.fadeFrom) * eased;
      if (t >= 1) {
        layer.opacity = layer.fadeTo;
        layer.fading = false;
      }
    }
    const alpha = layer.opacity;
    const isPrimary = layer === activeLayer;
    const emScale = palette.emissiveScale;
    const storyMarks = layer.storyMarks;
    const query = isPrimary ? evidenceFocus : null;
    const storyActive = storyMarks.size > 0 || query !== null;
    const focused = group => storyMarks.has(group) || Boolean(query?.has(group));

    // 1. Update node bodies (breathing amber, stale crimson, selection boost, scope dimming)
    for (const rec of layer.nodes) {
      const isSelected = isPrimary && selectedId === rec.node.id;
      const isHovered = isPrimary && hoveredId === rec.node.id;
      const isFocused = focused(rec.group);
      const stale = isPrimary && rec.isStale;
      let levelVis = stale || isFocused ? 1.0 : getLevelVisibility(rec.level);
      if (storyActive && !isFocused && !stale && !isSelected && !isHovered) {
        levelVis = Math.max(0.16, levelVis * 0.38);
      }
      const colHex = getBodyColorHex(rec.node.state, palette, stale);

      rec.primaryMat.color.setHex(colHex);
      rec.primaryMat.emissive.setHex(colHex);
      if (rec.innerCoreMat) {
        rec.innerCoreMat.color.setHex(colHex);
      }

      const breathes = !stale && (rec.node.state === 'owed' || rec.node.state === 'open');
      let pulseFactor = 1.0;
      if (breathes) {
        pulseFactor = isReducedMotion
          ? 0.85
          : 0.55 + 0.45 * (0.5 + 0.5 * Math.sin((elapsedS / BREATHE_PERIOD_S) * TAU + rec.breathePhase));
      }

      if (stale) {
        rec.primaryMat.opacity = 1.0 * alpha;
        rec.primaryMat.emissiveIntensity =
          (isReducedMotion ? 0.9 : 0.78 + 0.22 * (0.5 + 0.5 * Math.sin(elapsedS * 4.5))) *
          Math.max(emScale, 0.58);
      } else if (breathes) {
        rec.primaryMat.opacity = (isFocused ? Math.max(0.9, pulseFactor) : pulseFactor) * levelVis * alpha;
        rec.primaryMat.emissiveIntensity = pulseFactor;
        if (rec.innerCoreMat) {
          rec.innerCoreMat.opacity = 0.18 * pulseFactor * levelVis * alpha;
        }
      } else {
        rec.primaryMat.opacity = levelVis * alpha;
        const baseEm =
          rec.node.state === 'discharged'
            ? 0.52
            : rec.node.state === 'evidence'
              ? 0.42
              : palette.hubEmissiveIntensity;
        rec.primaryMat.emissiveIntensity =
          baseEm * (isSelected ? 1.55 : isHovered ? 1.25 : 1.0) * (rec.node.state === 'recorded' ? 1.0 : emScale);
      }

      if (rec.collarMat) {
        rec.collarMat.opacity = (rec.node.state === 'recorded' ? 0.85 : 0.6) * levelVis * alpha;
      }

      // Give focused bodies the same scale lift as selected bodies.
      const targetScale = stale ? 1.2 : isSelected || isFocused ? 1.22 : isHovered ? 1.12 : 1.0;
      rec.primaryMesh.scale.setScalar(targetScale);

      // Additive / normal radial glow sprite
      rec.glowMat.color.setHex(colHex);
      if (stale) {
        rec.glowMat.opacity = Math.min(1.0, palette.glowOpacity * 1.35) * alpha;
        const gs = rec.baseGlowSize * 1.45 * palette.glowScale;
        rec.glowSprite.scale.set(gs, gs, 1);
      } else if (rec.hasBrightGlow || isSelected) {
        const glowMult = breathes ? pulseFactor : isSelected ? 1.35 : isHovered ? 1.15 : 1.0;
        rec.glowMat.opacity = palette.glowOpacity * glowMult * levelVis * alpha;
        const gs = rec.baseGlowSize * (isSelected ? 1.28 : 1.0) * palette.glowScale;
        rec.glowSprite.scale.set(gs, gs, 1);
      } else {
        rec.glowMat.opacity = 0;
      }
    }

    // 2. Update Source Halo markers (T9: dim to 15 % under a scope filter; 35 % in stale view)
    const sourceVis = activeScope !== 'all' ? 0.15 : activeView === 'stale' ? 0.35 : 1.0;
    for (const sRec of layer.sources) {
      const stale = isPrimary && sRec.isStale;
      const isFocused = focused(sRec.group) || hoveredId === sRec.source.label;
      const colHex = stale ? palette.umbra : palette.amethyst;
      sRec.dotMat.color.setHex(colHex);
      sRec.dotMat.emissive.setHex(colHex);
      if (stale) {
        sRec.dotMat.opacity = 1.0 * alpha;
        sRec.dotMat.emissiveIntensity = 1.0;
        sRec.dotMesh.scale.setScalar(1.7);
        sRec.glowMat.color.setHex(palette.umbra);
        sRec.glowMat.opacity = Math.min(1.0, palette.glowOpacity * 1.25) * alpha;
        const sg = 1.25 * palette.glowScale;
        sRec.glowSprite.scale.set(sg, sg, 1);
      } else {
        const baseOp = sRec.covered ? 0.96 : 0.6;
        const visibility = storyActive ? Math.max(0.24, sourceVis * 0.42) : sourceVis;
        sRec.dotMat.opacity = (isFocused ? 1.0 : baseOp * visibility) * alpha;
        sRec.dotMat.emissiveIntensity = isFocused || sRec.covered ? 0.55 : 0.1;
        sRec.dotMesh.scale.setScalar(isFocused ? 1.6 : 1.0);
        sRec.glowMat.color.setHex(palette.amethyst);
        sRec.glowMat.opacity = palette.glowOpacity * 0.5 * (isFocused ? 1.0 : sRec.covered ? visibility : 0) * alpha;
        const sg = 0.72 * palette.glowScale;
        sRec.glowSprite.scale.set(sg, sg, 1);
      }
    }

    // Billboard the marks and keep a readable minimum diameter on narrow canvases.
    const markSize = Math.tan(camera.fov * DEG / 2) * (hostWidth < 768 ? 18 : 14) / hostHeight;
    for (const { record, isSource, marker } of storyMarks.values()) {
      const stale = isPrimary && record.isStale;
      marker.material.color.setHex(isSource
        ? (stale ? palette.umbra : palette.amethyst)
        : getBodyColorHex(record.node.state, palette, stale));
      marker.material.opacity = alpha;
      record.group.getWorldPosition(marker.position);
      marker.quaternion.copy(camera.quaternion);
      const minRadius = camera.position.distanceTo(marker.position) * markSize;
      marker.scale.setScalar(Math.max(isSource ? 0.34 : 0.56, minRadius));
    }

    // 3. Update mutant satellites around their parent quint body
    for (const m of layer.mutants) {
      if (!isReducedMotion) {
        m.angle += m.speed * dt;
      }
      m.satMesh.position.set(
        Math.cos(m.angle) * m.orbitRadius,
        0,
        Math.sin(m.angle) * m.orbitRadius,
      );
      if (!isReducedMotion) {
        m.satMesh.rotation.y += 1.5 * dt;
      }
      const levelVis = getLevelVisibility(m.parentLevel);
      const mVis = storyActive
        ? (focused(m.orbitPivot.parent) ? 1.0 : Math.max(0.16, levelVis * 0.38))
        : levelVis;
      m.trackMat.opacity = 0.42 * mVis * alpha;
      m.satMat.opacity = 0.96 * mVis * alpha;
      m.glowMat.opacity = palette.glowOpacity * 0.55 * mVis * alpha;
    }

    // 4. Emphasize the selected typed edges.
    const allEdges =
      layer.staleExtraEdges.length > 0
        ? [...layer.edges, ...layer.staleExtraEdges]
        : layer.edges;

    for (const e of allEdges) {
      const stale = isPrimary && e.isStale;
      e.mat.color.setHex(getEdgeColorHex(e.kind, palette, stale));

      let op = EDGE_BASE_OPACITY[e.kind] ?? 0.5;
      const hasSelection = isPrimary && selectedId !== null;
      const touchesSelection = hasSelection && (e.from === selectedId || e.to === selectedId);
      if (stale) {
        op = 1.0;
      } else if (touchesSelection) {
        op = 1.0;
      } else if (storyActive) {
        const fromFocused = focused(e.fromObj.group);
        const toFocused = focused(e.toObj.group);
        op = fromFocused && toFocused ? 0.95 : fromFocused || toFocused ? op : Math.max(0.12, op * 0.32);
      } else if (hasSelection) {
        op = 0.12;
      } else if (activeScope !== 'all') {
        const touchesActive =
          e.fromObj.level === activeScope || e.toObj.level === activeScope;
        op = touchesActive ? op : op * 0.15;
      }
      e.local = isPrimary && (touchesSelection || stale || (storyActive && focused(e.fromObj.group) && focused(e.toObj.group)));
      e.mat.opacity = (e.local ? 1 : op * (storyActive || hasSelection ? 0.65 : 0.53)) * alpha;
    }

    // 5. Animate crimson stale pulse beads streaming from source -> covering row
    for (const p of layer.pulseSprites) {
      if (isReducedMotion) {
        p.sprite.visible = false;
        continue;
      }
      p.sprite.visible = true;
      const uRaw = (elapsedS * 0.62 + p.phase) % 1.0;
      const u = p.reverse ? 1.0 - uRaw : uRaw;
      const segF = u * FILAMENT_SEGMENTS;
      const i0 = Math.min(FILAMENT_SEGMENTS - 1, Math.floor(segF));
      const frac = segF - i0;
      const arr = p.edge.positions;
      const k0 = i0 * 3;
      const k1 = (i0 + 1) * 3;
      p.sprite.position.set(
        arr[k0] + (arr[k1] - arr[k0]) * frac,
        arr[k0 + 1] + (arr[k1 + 1] - arr[k0 + 1]) * frac,
        arr[k0 + 2] + (arr[k1 + 2] - arr[k0 + 2]) * frac,
      );
      // Taper intensity gently at endpoints
      const env = Math.sin(uRaw * Math.PI);
      p.mat.opacity = (0.35 + 0.65 * env) * alpha;
    }
  }

  // Project annotations into CSS pixels so their type stays crisp at every zoom.
  function toScreen(vec) {
    vec.project(camera);
    if (vec.z < -1 || vec.z > 1 || Math.abs(vec.x) > 1 || Math.abs(vec.y) > 1) return null;
    return { x: (vec.x + 1) * hostWidth / 2, y: (1 - vec.y) * hostHeight / 2 };
  }

  function measure(text) {
    const key = ink.font + text;
    if (!textWidths.has(key)) textWidths.set(key, ink.measureText(text).width);
    return textWidths.get(key);
  }

  function intersects(a, b, pad) {
    return a.x < b.x + b.w + pad && a.x + a.w + pad > b.x &&
      a.y < b.y + b.h + pad && a.y + a.h + pad > b.y;
  }

  function placeLabel(anchor, w, h, obstacles, leader) {
    const side = anchor.x > hostWidth / 2 ? 1 : -1;
    // Start away from the instrument's center, then try shorter callouts on either side.
    const above = anchor.y < hostHeight / 2 ? -1 : 1;
    for (const length of leader ? [13, 29, 48, 68] : [4, 12]) {
      for (const dx of [side, -side, 0]) {
        for (const dy of [above, -above]) {
          const box = { x: dx === 0 ? Math.max(6, Math.min(hostWidth - w - 6, anchor.x - w / 2)) : anchor.x + dx * length - (dx < 0 ? w : 0),
            y: anchor.y + dy * length - (dy < 0 ? h : 0), w, h };
          if (box.x < 6 || box.x + w > hostWidth - 6 || box.y < 6 || box.y + h > hostHeight - 6) continue;
          if (obstacles.some(other => intersects(box, other, 3))) continue;
          return box;
        }
      }
    }
    return null;
  }

  function drawAnnotations() {
    if (!ink) return;
    viewProjection.multiplyMatrices(camera.projectionMatrix, camera.matrixWorldInverse);
    if (!annotationsDirty && previousProjection.equals(viewProjection)) return;
    previousProjection.copy(viewProjection);
    annotationsDirty = false;
    ink.clearRect(0, 0, hostWidth, hostHeight);
    labelHits.length = 0;
    if (!activeLayer) return;

    const dark = currentTheme === 'midnight';
    const bg = dark ? '#0b1628' : '#f8f9fc';
    const textColor = dark ? '#f0f4fb' : '#1c2b3b';
    const secondary = dark ? '#bfcee4' : '#405269';
    const small = hostWidth < 485;
    const titleFont = '500 ' + (small ? 11 : 13) + 'px "JetBrains Mono", monospace';
    const detailFont = '500 ' + (small ? 10 : 11) + 'px Inter, sans-serif';
    const levelNames = ['Trust record', 'L1 · Bounded search', 'L2 · Model proof', 'L3 · Implementation'];
    const states = { discharged: 'Discharged', owed: 'Typed OWED', open: 'Open', evidence: 'Search evidence', recorded: 'Recorded', unknown: 'Audit unavailable' };
    const overview = !selectedId && !evidenceFocus && !activeLayer.storyMarks.size;
    const firstForLevel = new Set();
    const candidates = [];
    const obstacles = [];
    const panels = [];
    const localEndpoints = new Set();
    const localEdges = [...activeLayer.edges, ...activeLayer.staleExtraEdges].filter(edge => edge.local);
    const relations = [];

    for (const edge of localEdges) {
      localEndpoints.add(edge.fromObj.group);
      localEndpoints.add(edge.toObj.group);
      // Project adjacent points on the actual curve, retaining its direction under rotation.
      const index = Math.round(FILAMENT_SEGMENTS * (edge.kind === 'proof' ? 0.61 : 0.73));
      const a = toScreen(screenPoint.fromArray(edge.positions, (index - 1) * 3));
      const b = toScreen(screenPoint.fromArray(edge.positions, index * 3));
      if (!a || !b || Math.hypot(b.y - a.y, b.x - a.x) < 0.1) continue;
      const angle = Math.atan2(b.y - a.y, b.x - a.x);
      const color = '#' + getEdgeColorHex(edge.kind, palette, edge.isStale).toString(16).padStart(6, '0');
      ink.save();
      ink.translate(b.x, b.y);
      ink.rotate(angle);
      ink.beginPath();
      ink.moveTo(5, 0);
      ink.lineTo(-4, -3.5);
      ink.lineTo(-3, 0);
      ink.lineTo(-4, 3.5);
      ink.closePath();
      ink.fillStyle = color;
      ink.fill();
      ink.restore();
      relations.push({ anchor: b, edge });
    }

    const records = [...activeLayer.nodes, ...activeLayer.sources];
    for (const rec of records) {
      const point = toScreen(rec.group.getWorldPosition(screenPoint));
      if (!point) continue;
      const isSource = Boolean(rec.source);
      const id = isSource ? rec.source.label : rec.node.id;
      const category = isSource ? 'source' : rec.level;
      const pickable = activeScope === 'all' || rec.level === activeScope || rec.isStale ||
        activeLayer.storyMarks.has(rec.group) || evidenceFocus?.has(rec.group);
      if (pickable) labelHits.push({ ...point, id, isSource, body: true });
      // Keep annotation panels off the glyphs, including neighboring unlabelled records.
      obstacles.push({ x: point.x - 5, y: point.y - 5, w: 10, h: 10 });
      const first = !firstForLevel.has(category);
      if (first) firstForLevel.add(category);
      let priority = 0;
      if (id === hoveredId) priority = 9;
      else if (id === selectedId || rec.isStale) priority = 8;
      else if (evidenceFocus?.has(rec.group) || activeLayer.storyMarks.has(rec.group)) priority = 7;
      else if (localEndpoints.has(rec.group)) priority = 5;
      else if (overview && pickable && first && category !== 0) priority = 4;
      else if (overview && pickable && (magnification > 1.05 || activeScope !== 'all')) priority = 2;
      if (!priority) continue;
      let detail = isSource ? (rec.covered ? 'Covered source' : 'Uncovered source') : levelNames[rec.level];
      if (!isSource && (priority >= 7 || !overview)) {
        detail = (rec.level ? 'L' + rec.level + ' · ' : '') + (rec.isStale ? 'Stale source' : states[rec.node.state] || rec.node.state);
      }
      const hue = isSource ? palette.amethyst : getBodyColorHex(rec.node.state, palette, rec.isStale);
      candidates.push({ point, id, isSource, detail, priority, hue });
    }

    candidates.sort((a, b) => b.priority - a.priority);
    const limit = small ? 5 : 10;
    let count = 0;
    for (const item of candidates) {
      if (count >= limit) break;
      ink.font = titleFont;
      const primaryW = measure(item.id);
      ink.font = detailFont;
      const width = Math.ceil(Math.max(primaryW, measure(item.detail))) + 15;
      const height = small ? 31 : 36;
      let box = placeLabel(item.point, width, height, obstacles, true);
      if (!box && item.priority >= 4) {
        box = placeLabel(item.point, width, height, panels, true);
      }
      if (!box) continue;
      obstacles.push(box);
      panels.push(box);
      count++;
      const { x, y, w, h } = box;
      const color = '#' + item.hue.toString(16).padStart(6, '0');
      const sideAligned = item.point.x < x || item.point.x > x + w;
      const endX = sideAligned ? (item.point.x < x ? x : x + w) : item.point.x;
      const endY = sideAligned ? Math.min(Math.max(item.point.y, y + 7), y + h - 7) : item.point.y < y ? y : y + h;
      ink.strokeStyle = color;
      ink.lineWidth = 1;
      ink.beginPath();
      ink.moveTo(item.point.x, item.point.y);
      if (sideAligned) ink.lineTo(endX + (endX === x ? -5 : 5), endY);
      ink.lineTo(endX, endY);
      ink.stroke();
      ink.fillStyle = bg;
      ink.fillRect(x, y, w, h);
      ink.fillStyle = color;
      if (sideAligned) ink.fillRect(endX - 1, y, 2, h);
      else ink.fillRect(endX - 6, endY - 1, 12, 2);
      ink.textBaseline = 'top';
      ink.font = titleFont;
      ink.fillStyle = textColor;
      ink.fillText(item.id, x + 7, y + 3);
      ink.font = detailFont;
      ink.fillStyle = secondary;
      ink.fillText(item.detail, x + 7, y + (small ? 17 : 20));
      labelHits.push({ ...box, id: item.id, isSource: item.isSource });
    }

    // Name each visible relation where space permits; the inspector lists all local edges.
    ink.font = detailFont;
    ink.textBaseline = 'top';
    const shownKinds = new Set();
    for (const rel of relations) {
      const kind = rel.edge.kind;
      if (shownKinds.has(kind)) continue;
      const width = Math.ceil(measure(kind)) + 9;
      let box = placeLabel(rel.anchor, width, 17, obstacles, false);
      for (const fraction of [0.48, 0.3, 0.62]) {
        if (box) break;
        const offset = Math.round(fraction * FILAMENT_SEGMENTS) * 3;
        const anchor = toScreen(screenPoint.fromArray(rel.edge.positions, offset));
        if (anchor) box = placeLabel(anchor, width, 17, obstacles, false);
      }
      if (!box) continue;
      shownKinds.add(kind);
      obstacles.push(box);
      ink.fillStyle = bg;
      ink.fillRect(box.x, box.y, box.w, box.h);
      ink.fillStyle = textColor;
      ink.fillText(kind, box.x + 4, box.y + 2);
    }
  }

  // --- Main render & animation loop ---
  let rafId = 0;
  let singleFrameId = 0;
  let disposed = false;
  let contextLost = false;
  let inViewport = true;
  let tabVisible = typeof document === 'undefined' ? true : !document.hidden;
  let lastFrameMs = performance.now();
  let elapsedSeconds = 0;

  function shouldRunContinuousLoop() {
    if (disposed || contextLost || !inViewport || !tabVisible) return false;
    if (!isReducedMotion) return true;
    // Even under reduced motion, only finish active cross-fade if any (though cross-fade is instant under reducedMotion)
    return camAnimating || fadingOutLayers.length > 0 || (activeLayer && activeLayer.fading);
  }

  function renderFrame(nowMs) {
    if (disposed || contextLost) return;
    const dt = Math.min(0.05, Math.max(0, (nowMs - lastFrameMs) / 1000));
    lastFrameMs = nowMs;
    if (!isReducedMotion) {
      elapsedSeconds += dt;
    }

    // Keep row positions fixed while the visitor reads or picks a relationship.
    for (const level of [1, 2, 3]) {
      const rig = ringRig[level];
      const targetOp = getLevelVisibility(level);
      rig.levelOpacity += (targetOp - rig.levelOpacity) * (isReducedMotion ? 1.0 : Math.min(1, dt * 8));
      rig.mainMat.opacity = palette.ringOpacity * rig.levelOpacity;
      rig.innerMat.opacity = 0.55 * rig.levelOpacity;
      rig.ticks.material.opacity = 0.94 * rig.levelOpacity;
    }

    // Dim trust hub & source halo consistently (15 % under scope; 35 % other rings in stale view)
    const hubVis = getLevelVisibility(0);
    hubMat.opacity = hubVis;
    hubTrackMat.opacity = 0.78 * hubVis;
    spindleMat.opacity = 0.62 * (activeScope === 'all' && activeView !== 'stale' ? 1.0 : 0.35);
    haloBezelMat.opacity =
      palette.haloRingOpacity * (activeScope === 'all' || staleSourceLabel ? 1.0 : 0.15);

    // 2. Ease between walkthrough views, then apply the visitor's orbit and zoom.
    if (camAnimating) {
      const t = clamp01((nowMs - camAnimStart) / CAMERA_TRANSITION_MS);
      const e = easeOutExpo(t);
      camBasePos.lerpVectors(camStartPos, camEndPos, e);
      camCurrentTarget.lerpVectors(camStartTarget, camEndTarget, e);
      camera.fov = camStartFov + (camEndFov - camStartFov) * e;
      camera.updateProjectionMatrix();
      if (t >= 1) {
        camAnimating = false;
      }
    }
    updateCameraPose();

    // Update world matrices once before reading body positions for filaments & reticles
    orreryRoot.updateMatrixWorld(true);

    // 3. Update active & cross-fading dataset layers
    if (activeLayer) {
      updateLayerFrame(activeLayer, dt, elapsedSeconds, nowMs);
    }
    for (let i = fadingOutLayers.length - 1; i >= 0; i -= 1) {
      const old = fadingOutLayers[i];
      updateLayerFrame(old, dt, elapsedSeconds, nowMs);
      if (!old.fading && old.opacity <= 0.005) {
        detachAndDisposeLayer(old);
        fadingOutLayers.splice(i, 1);
      }
    }

    // 4. Update billboarded selection & hover reticles
    if (activeLayer && selectedId) {
      const sRec = activeLayer.nodeById.get(selectedId);
      if (sRec) {
        sRec.group.getWorldPosition(tmpV3);
        selectReticle.position.copy(tmpV3);
        selectReticle.quaternion.copy(camera.quaternion);
        selectReticle.visible = true;
        selectReticleMat.color.setHex(sRec.isStale ? palette.umbra : palette.silver);
      } else {
        selectReticle.visible = false;
      }
    } else {
      selectReticle.visible = false;
    }

    if (activeLayer && hoveredId && hoveredId !== selectedId) {
      const hRec = activeLayer.nodeById.get(hoveredId) || activeLayer.sourceByKey.get(hoveredId);
      if (hRec) {
        hRec.group.getWorldPosition(tmpV3);
        hoverReticle.position.copy(tmpV3);
        hoverReticle.quaternion.copy(camera.quaternion);
        hoverReticle.visible = true;
      } else {
        hoverReticle.visible = false;
      }
    } else {
      hoverReticle.visible = false;
    }

    renderer.render(scene, camera);
    drawAnnotations();
  }

  function loop(nowMs) {
    rafId = 0;
    if (disposed) return;
    renderFrame(nowMs);
    if (shouldRunContinuousLoop()) {
      rafId = window.requestAnimationFrame(loop);
    }
  }

  function startLoopIfNeeded() {
    if (disposed || rafId !== 0) return;
    if (shouldRunContinuousLoop()) {
      lastFrameMs = performance.now();
      rafId = window.requestAnimationFrame(loop);
    }
  }

  function stopLoop() {
    if (rafId !== 0) {
      window.cancelAnimationFrame(rafId);
      rafId = 0;
    }
    if (singleFrameId !== 0) {
      window.cancelAnimationFrame(singleFrameId);
      singleFrameId = 0;
    }
  }

  function requestRender() {
    annotationsDirty = true;
    if (disposed) return;
    if (shouldRunContinuousLoop()) {
      startLoopIfNeeded();
      return;
    }
    if (singleFrameId !== 0) return;
    singleFrameId = window.requestAnimationFrame((nowMs) => {
      singleFrameId = 0;
      renderFrame(nowMs);
    });
  }

  // --- Sizing via ResizeObserver (dpr capped at 2) ---
  function updateSize() {
    if (disposed) return;
    const rect = host.getBoundingClientRect();
    const w = Math.max(Math.round(rect.width || host.clientWidth || 320), 1);
    const h = Math.max(Math.round(rect.height || host.clientHeight || 240), 1);
    hostWidth = w;
    hostHeight = h;
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    renderer.setPixelRatio(dpr);
    renderer.setSize(w, h, false);
    annotations.width = Math.round(w * dpr);
    annotations.height = Math.round(h * dpr);
    ink?.setTransform(dpr, 0, 0, dpr, 0, 0);
    annotationsDirty = true;
    camera.aspect = w / h;
    camera.updateProjectionMatrix();

    if (camAnimating && activeLayer?.storyMarks.size) {
      transitionCameraTo(activeView);
    } else if (!camAnimating && (activeLayer?.storyMarks.size || activeView === 'hero' || activeView === 'top' || activeView === 'stale')) {
      const goal = resolveCameraPreset(activeView);
      camBasePos.copy(goal.pos);
      camCurrentTarget.copy(goal.target);
      if (Math.abs(camera.fov - goal.fov) > 0.01) {
        camera.fov = goal.fov;
        camera.updateProjectionMatrix();
      }
      updateCameraPose();
    }
    requestRender();
  }

  const resizeObserver =
    typeof ResizeObserver !== 'undefined' ? new ResizeObserver(updateSize) : null;
  if (resizeObserver) {
    resizeObserver.observe(host);
  }
  updateSize();

  // --- Viewport visibility & tab visibility pause ---
  const intersectionObserver =
    typeof IntersectionObserver !== 'undefined'
      ? new IntersectionObserver(
          (entries) => {
            const entry = entries[0];
            inViewport = entry ? entry.isIntersecting : true;
            if (inViewport) {
              startLoopIfNeeded();
              requestRender();
            } else {
              stopLoop();
            }
          },
          { threshold: 0.01 },
        )
      : null;
  if (intersectionObserver) {
    intersectionObserver.observe(host);
  }

  function onVisibilityChange() {
    tabVisible = !document.hidden;
    if (tabVisible) {
      lastFrameMs = performance.now();
      startLoopIfNeeded();
      requestRender();
    } else {
      stopLoop();
    }
  }
  document.addEventListener('visibilitychange', onVisibilityChange);

  function onReducedMotionChange(ev) {
    isReducedMotion = Boolean(reducedMotion || ev.matches);
    if (activeLayer) {
      for (const p of activeLayer.pulseSprites) {
        p.sprite.visible = !isReducedMotion;
      }
    }
    if (isReducedMotion) {
      stopLoop();
      if (activeLayer?.fading) {
        activeLayer.opacity = activeLayer.fadeTo;
        activeLayer.fading = false;
      }
      for (const layer of fadingOutLayers) detachAndDisposeLayer(layer);
      fadingOutLayers = [];
      transitionCameraTo(activeView, true);
    } else if (activeLayer?.storyMarks.size) {
      transitionCameraTo(activeView);
    } else {
      startLoopIfNeeded();
    }
  }
  if (mql && typeof mql.addEventListener === 'function') {
    mql.addEventListener('change', onReducedMotionChange);
  }

  // Pick in display pixels. This keeps even a small source diamond reachable by touch.
  let gesture = null;
  canvas.style.touchAction = 'pan-y pinch-zoom';

  function pickAt(event) {
    if (!activeLayer || activeLayer.opacity < 0.5) return null;
    const rect = canvas.getBoundingClientRect();
    const x = event.clientX - rect.left;
    const y = event.clientY - rect.top;
    const touch = event.pointerType === 'touch';
    let closest = null;
    let distance = touch ? 22 : 12;
    for (const hit of labelHits) {
      if (!hit.body) {
        if (x >= hit.x && x <= hit.x + hit.w && y >= hit.y && y <= hit.y + hit.h) return hit;
        continue;
      }
      const d = Math.hypot(hit.x - x, hit.y - y);
      if (d < distance) {
        closest = hit;
        distance = d;
      }
    }
    return closest;
  }

  function onPointerMove(ev) {
    if (disposed) return;
    if (gesture && ev.pointerId === gesture.id) {
      const dx = ev.clientX - gesture.x;
      const dy = ev.clientY - gesture.y;
      if (gesture.dragged || Math.hypot(dx, dy) > 6) {
        gesture.dragged = true;
        orbitYaw = gesture.yaw - dx * 4 / hostWidth;
        orbitPitch = THREE.MathUtils.clamp(gesture.pitch + dy * 3 / hostHeight, -1.8, 1.8);
        canvas.style.cursor = 'grabbing';
        requestRender();
      }
      return;
    }
    if (ev.target !== canvas || ev.pointerType === 'touch') return;
    const picked = pickAt(ev);
    const id = picked?.id || null;
    if (id !== hoveredId) {
      hoveredId = id;
      emit('hover', { id: picked?.isSource ? null : id });
      canvas.style.cursor = picked ? 'pointer' : 'grab';
      requestRender();
    }
  }

  function onPointerLeave() {
    if (disposed || gesture || hoveredId === null) return;
    hoveredId = null;
    emit('hover', { id: null });
    canvas.style.cursor = 'grab';
    requestRender();
  }

  function onPointerDown(ev) {
    if (disposed || ev.button !== 0 || !ev.isPrimary) return;
    gesture = { id: ev.pointerId, x: ev.clientX, y: ev.clientY, yaw: orbitYaw, pitch: orbitPitch, dragged: false };
    canvas.setPointerCapture(ev.pointerId);
  }

  function onPointerCancel(ev) {
    if (gesture?.id !== ev.pointerId) return;
    gesture = null;
    canvas.style.cursor = 'grab';
  }

  function onPointerUp(ev) {
    if (disposed || gesture?.id !== ev.pointerId) return;
    const moved = gesture.dragged || Math.hypot(ev.clientX - gesture.x, ev.clientY - gesture.y) > 6;
    onPointerCancel(ev);
    if (moved) return;
    const picked = pickAt(ev);
    if (picked?.isSource) {
      host.dispatchEvent(new CustomEvent('mars-source-pick', { detail: { id: picked.id } }));
    } else {
      selectedId = picked?.id || null;
      emit('select', { id: selectedId });
    }
    requestRender();
  }

  function onContextLost(ev) {
    ev.preventDefault();
    contextLost = true;
    stopLoop();
  }

  function onContextRestored() {
    if (disposed) return;
    contextLost = false;
    applyThemeToScene();
    updateSize();
    startLoopIfNeeded();
    requestRender();
  }

  host.addEventListener('pointermove', onPointerMove);
  host.addEventListener('pointerleave', onPointerLeave);
  canvas.addEventListener('pointerdown', onPointerDown);
  canvas.addEventListener('pointerup', onPointerUp);
  canvas.addEventListener('lostpointercapture', onPointerCancel);
  canvas.addEventListener('pointercancel', onPointerCancel);
  canvas.addEventListener('webglcontextlost', onContextLost);
  canvas.addEventListener('webglcontextrestored', onContextRestored);

  // Initial synchronous frame so canvas is never blank at startup
  renderFrame(performance.now());
  startLoopIfNeeded();

  let readyDispatched = false;
  queueMicrotask(() => {
    if (disposed) return;
    readyDispatched = true;
    emit('ready', { renderer: rendererLabel });
  });

  // --- Public Orrery API ---
  return {
    setDataset(dataset) {
      if (disposed || !dataset) return;
      const isFirst = currentDataset === null;
      const hadStoryFocus = activeLayer?.storyMarks.size > 0;
      currentDataset = dataset;
      evidenceFocus = null;
      resetOrbit();
      annotationsDirty = true;
      selectedId = null;
      hoveredId = null;
      staleRowIds = new Set();
      staleRowList = [];
      staleSourceLabel = null;
      canvas.style.cursor = 'grab';

      if (activeLayer) {
        if (isReducedMotion) {
          detachAndDisposeLayer(activeLayer);
        } else {
          activeLayer.fadeStart = performance.now();
          activeLayer.fadeFrom = activeLayer.opacity;
          activeLayer.fadeTo = 0.0;
          activeLayer.fading = true;
          fadingOutLayers.push(activeLayer);
        }
        activeLayer = null;
      }

      const startAlpha = isFirst || isReducedMotion ? 1.0 : 0.0;
      activeLayer = buildDatasetLayer(dataset, startAlpha);
      if (startAlpha < 1.0) {
        activeLayer.fadeStart = performance.now();
        activeLayer.fadeFrom = 0.0;
        activeLayer.fadeTo = 1.0;
        activeLayer.fading = true;
      }
      if (hadStoryFocus) transitionCameraTo(activeView);
      // Render immediately so any synchronous inspector / screenshot sees the new dataset cleanly
      renderFrame(performance.now());
      startLoopIfNeeded();
    },

    setTheme(nextTheme) {
      if (disposed) return;
      const normalized = nextTheme === 'vellum' ? 'vellum' : 'midnight';
      if (normalized === currentTheme) return;
      currentTheme = normalized;
      annotationsDirty = true;
      applyThemeToScene();
      renderFrame(performance.now());
      requestRender();
    },

    setScope(scope) {
      if (disposed) return;
      let normalized = 'all';
      if (scope === 1 || scope === '1') normalized = 1;
      else if (scope === 2 || scope === '2') normalized = 2;
      else if (scope === 3 || scope === '3') normalized = 3;
      activeScope = normalized;

      const targetView =
        normalized === 1
          ? 'level1'
          : normalized === 2
            ? 'level2'
            : normalized === 3
              ? 'level3'
              : 'hero';
      transitionCameraTo(targetView, false);
    },

    selectNode(id) {
      if (disposed) return;
      selectedId = typeof id === 'string' && id.length > 0 ? id : null;
      requestRender();
    },

    setStoryFocus(focus) {
      if (disposed || !activeLayer) return;
      const layer = activeLayer;
      const hadStoryFocus = layer.storyMarks.size > 0;
      for (const { marker } of layer.storyMarks.values()) {
        layer.mounts.storyMarks.remove(marker);
        marker.material.dispose();
      }
      layer.storyMarks.clear();

      if (Array.isArray(focus?.nodeIds)) {
        for (const id of focus.nodeIds) markStoryFocus(layer, layer.nodeById.get(id), false);
      }
      if (Array.isArray(focus?.sourceIds)) {
        for (const id of focus.sourceIds) markStoryFocus(layer, layer.sourceByKey.get(id), true);
      }
      if ((hadStoryFocus || layer.storyMarks.size > 0) && activeView !== 'hero' && activeView !== 'top') {
        transitionCameraTo(activeView);
      } else {
        requestRender();
      }
    },

    setStale(rowIds, sourceLabel) {
      if (disposed) return;
      const list = Array.isArray(rowIds) ? rowIds.filter((r) => typeof r === 'string' && r.length > 0) : [];
      staleRowList = list;
      staleRowIds = new Set(list);
      staleSourceLabel = typeof sourceLabel === 'string' && sourceLabel.length > 0 ? sourceLabel : null;
      if (activeLayer) {
        syncStaleVisuals(activeLayer);
      }
      renderFrame(performance.now());
      requestRender();
    },

    clearStale() {
      if (disposed) return;
      staleRowIds = new Set();
      staleRowList = [];
      staleSourceLabel = null;
      if (activeLayer) {
        syncStaleVisuals(activeLayer);
      }
      if (activeView === 'stale') {
        transitionCameraTo(activeScope === 'all' ? 'hero' : `level${activeScope}`, false);
      } else {
        renderFrame(performance.now());
        requestRender();
      }
    },

    setView(name) {
      if (disposed) return;
      const raw = String(name || 'hero');
      const normalized = VALID_VIEWS.has(raw) ? raw : 'hero';
      transitionCameraTo(normalized, false);
    },

    // The page still supplies scroll progress. Inspection keeps the camera anchored.
    setScrollProgress() {},

    focusEvidence(focus) {
      if (disposed || !activeLayer) return;
      evidenceFocus = focus ? new Set() : null;
      if (focus) {
        for (const id of focus.rowIds || []) {
          const record = activeLayer.nodeById.get(id);
          if (record) evidenceFocus.add(record.group);
        }
        for (const id of focus.sourceIds || []) {
          const record = activeLayer.sourceByKey.get(id);
          if (record) evidenceFocus.add(record.group);
        }
      }
      requestRender();
    },

    resetView() {
      if (!disposed) transitionCameraTo(activeView, true);
    },

    zoomBy(factor) {
      if (!disposed && Number.isFinite(factor) && factor > 0) {
        magnification = THREE.MathUtils.clamp(magnification * factor, 0.65, 3);
        requestRender();
      }
    },

    on(event, cb) {
      if (disposed || typeof cb !== 'function') return () => {};
      const set = listeners[event];
      if (!set) return () => {};
      set.add(cb);
      if (event === 'ready' && readyDispatched) {
        queueMicrotask(() => {
          if (!disposed && set.has(cb)) {
            try {
              cb({ renderer: rendererLabel });
            } catch {
              // ignore
            }
          }
        });
      }
      return () => {
        set.delete(cb);
      };
    },

    dispose() {
      if (disposed) return;
      disposed = true;
      stopLoop();
      annotations.remove();

      if (resizeObserver) resizeObserver.disconnect();
      if (intersectionObserver) intersectionObserver.disconnect();
      document.removeEventListener('visibilitychange', onVisibilityChange);
      if (mql && typeof mql.removeEventListener === 'function') {
        mql.removeEventListener('change', onReducedMotionChange);
      }
      host.removeEventListener('pointermove', onPointerMove);
      host.removeEventListener('pointerleave', onPointerLeave);
      canvas.removeEventListener('pointerdown', onPointerDown);
      canvas.removeEventListener('pointerup', onPointerUp);
      canvas.removeEventListener('lostpointercapture', onPointerCancel);
      canvas.removeEventListener('pointercancel', onPointerCancel);
      canvas.removeEventListener('webglcontextlost', onContextLost);
      canvas.removeEventListener('webglcontextrestored', onContextRestored);

      if (activeLayer) {
        detachAndDisposeLayer(activeLayer);
        activeLayer = null;
      }
      for (const old of fadingOutLayers) {
        detachAndDisposeLayer(old);
      }
      fadingOutLayers = [];

      disposeSubtree(scene, sharedResources);
      for (const res of sharedResources) {
        if (res && typeof res.dispose === 'function') {
          res.dispose();
        }
      }
      sharedResources.clear();

      for (const key of Object.keys(listeners)) {
        listeners[key].clear();
      }

      try {
        renderer.forceContextLoss();
      } catch {
        // Ignore if context is already lost
      }
      renderer.dispose();
    },
  };
}
