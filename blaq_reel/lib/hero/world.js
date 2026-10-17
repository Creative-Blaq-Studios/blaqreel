// The worlds hero scenes stand in: what is behind and under the objects,
// the light, and what shiny surfaces reflect. Each preset's mood picks one
// and may tune it (`world` in the preset or the scene).
import * as THREE from 'three';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';

const v3 = (a) => new THREE.Vector3(a[0], a[1], a[2]);

function canvas(w, h, draw) {
  const c = document.createElement('canvas');
  c.width = w; c.height = h;
  draw(c.getContext('2d'), w, h);
  return c;
}

const css = (c) => `#${c.getHexString(THREE.SRGBColorSpace)}`;

// A soft round glow, white in the middle and clear at the edge.
function haloTexture() {
  const t = new THREE.CanvasTexture(canvas(512, 512, (g, w) => {
    // An alpha map is read from the green channel: grey on black.
    g.fillStyle = '#000';
    g.fillRect(0, 0, w, w);
    const r = g.createRadialGradient(w / 2, w / 2, 0, w / 2, w / 2, w / 2);
    for (let i = 0; i <= 10; i++) { const v = Math.round(255 * Math.pow(1 - i / 10, 2.2)); r.addColorStop(i / 10, `rgb(${v},${v},${v})`); }
    g.fillStyle = r;
    g.fillRect(0, 0, w, w);
  }));
  t.colorSpace = THREE.NoColorSpace;
  return t;
}

// A softly mottled grey for a surface's roughness, the same on every run.
function grainTexture() {
  let seed = 7;
  const rand = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
  const t = new THREE.CanvasTexture(canvas(512, 512, (g, w) => {
    const im = g.createImageData(w, w);
    for (let i = 0; i < im.data.length; i += 4) {
      const v = 150 + Math.round(rand() * 50);
      im.data[i] = im.data[i + 1] = im.data[i + 2] = v; im.data[i + 3] = 255;
    }
    g.putImageData(im, 0, 0);
    g.filter = 'blur(1.2px)';
    g.drawImage(g.canvas, 0, 0);
  }));
  t.colorSpace = THREE.NoColorSpace;
  t.wrapS = t.wrapT = THREE.RepeatWrapping;
  t.repeat.set(6, 6);
  return t;
}

// A dark room for reflections: an overhead softbox, a white strip on one
// side and a strip in the accent on the other.
function darkRoom(renderer, accent, k = 1) {
  const pmrem = new THREE.PMREMGenerator(renderer);
  const s = new THREE.Scene();
  s.background = new THREE.Color(0x010101);
  const panel = (w, h, color, i, pos) => {
    const m = new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshBasicMaterial({ color: new THREE.Color(color).multiplyScalar(i * k), side: THREE.DoubleSide }));
    m.position.set(...pos);
    m.lookAt(0, 0, 0);
    s.add(m);
  };
  panel(7, 2.2, 0xffffff, 5, [0, 7, 3]);
  panel(1.6, 6, 0xffffff, 3.5, [-7, 1, 2]);
  panel(1.6, 6, accent, 3.0, [7, 0.5, -1]);
  const tex = pmrem.fromScene(s, 0.015).texture;
  pmrem.dispose();
  return tex;
}

function room(renderer) {
  const pmrem = new THREE.PMREMGenerator(renderer);
  const tex = pmrem.fromScene(new RoomEnvironment(renderer), 0.03).texture;
  pmrem.dispose();
  return tex;
}

function keyLight(intensity, pos, radius, mapSize = 2048, color = 0xffffff, extent = 5) {
  const L = new THREE.DirectionalLight(color, intensity);
  L.castShadow = true;
  L.shadow.mapSize.set(mapSize, mapSize);
  Object.assign(L.shadow.camera, { left: -extent, right: extent, top: extent, bottom: -extent, near: 0.5, far: 30 });
  L.shadow.bias = -0.0004;
  L.shadow.normalBias = 0.015;
  L.position.copy(v3(pos));
  return { light: L, base: v3(pos), radius };
}

// The studio sweep: floor curving up into the wall, as a photo studio's
// paper roll.
function sweepGeometry(floorY, wallZ, R) {
  const prof = [];
  prof.push([14, floorY]);
  prof.push([wallZ + R + 2, floorY]);
  for (let i = 0; i <= 24; i++) {
    const a = (i / 24) * (Math.PI / 2);
    prof.push([wallZ + R - R * Math.sin(a), floorY + R - R * Math.cos(a)]);
  }
  prof.push([wallZ, floorY + R + 3]);
  prof.push([wallZ, 16]);
  const xs = [-30, 30], pos = [], idx = [];
  for (const [z, y] of prof) for (const x of xs) pos.push(x, y, z);
  for (let i = 0; i < prof.length - 1; i++) {
    const a = i * 2, b = a + 1, c = a + 2, d = a + 3;
    idx.push(a, c, b, b, c, d);
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  g.setIndex(idx);
  g.computeVertexNormals();
  return g;
}

// A floor that is brightest under the objects and falls away to exactly
// the background, so it meets the dark with no band at the horizon.
function poolTexture(centre, edge) {
  const t = new THREE.CanvasTexture(canvas(1024, 1024, (g, w) => {
    const r = g.createRadialGradient(w / 2, w / 2, 0, w / 2, w / 2, w / 2);
    r.addColorStop(0, css(centre));
    r.addColorStop(0.35, css(centre.clone().lerp(edge, 0.45)));
    r.addColorStop(0.75, css(edge));
    r.addColorStop(1, css(edge));
    g.fillStyle = r;
    g.fillRect(0, 0, w, w);
  }));
  t.colorSpace = THREE.SRGBColorSpace;
  return t;
}

function shadowCatcher(y, opacity) {
  const m = new THREE.Mesh(new THREE.PlaneGeometry(60, 60), new THREE.ShadowMaterial({ opacity }));
  m.rotation.x = -Math.PI / 2;
  m.position.y = y;
  m.receiveShadow = true;
  return m;
}

// Builds world [w] (its `kind` and tuning) into [scene]. [colour] turns a
// colour name into a colour; [transparent] leaves the background clear and
// keeps only the shadows on the ground. Returns the lights to soften by
// sampling, the ground's height for contact shadows, and the look of the
// final image (exposure, bloom, vignette).
export function buildWorld(w, scene, renderer, colour, transparent) {
  const accent = colour('accent');
  const out = { lights: [], ground: null, exposure: w.exposure ?? 1, bloom: [0.1, 0.4, 2.5], vignette: 0.1, clear: null };
  const lights = (list) => list.forEach((L) => { scene.add(L.light, L.light.target); out.lights.push(L); });
  switch (w.kind) {
    case 'sweep': {
      const floorY = w.floor ?? -1.7, wallZ = w.wall ?? -3.2;
      const bg = colour(w.color ?? 'paper-deep');
      scene.environment = room(renderer);
      scene.environmentIntensity = w.env ?? 0.3;
      out.clear = bg;
      if (transparent) scene.add(shadowCatcher(floorY, 0.3));
      else {
        const m = new THREE.Mesh(sweepGeometry(floorY, wallZ, w.curve ?? 1.8), new THREE.MeshStandardMaterial({ color: bg, roughness: 0.95 }));
        m.receiveShadow = true;
        scene.add(m);
      }
      lights([keyLight(w.keyIntensity ?? 1.7, w.key ?? [-5, 2.9, 3.4], w.keyRadius ?? 1.6)]);
      const fill = keyLight(0.9, [2.5, 6, 3.5], 3.0, 1024, 0xfff6e6);
      fill.light.shadow.normalBias = 0.02;
      lights([fill]);
      out.ground = { y: floorY, height: w.contactHeight ?? 1.6, opacity: w.contact ?? 0.45 };
      out.bloom = [w.bloom ?? 0.1, 0.4, 2.5];
      out.vignette = 0.12;
      break;
    }
    case 'floor': {
      const floorY = w.floor ?? -1.7;
      const bg = colour(w.color ?? 'mix(ink, #000000, 0.7)');
      scene.environment = darkRoom(renderer, accent);
      scene.environmentIntensity = w.env ?? 0.9;
      out.clear = bg;
      if (!transparent) scene.fog = new THREE.Fog(bg, 10, 20);
      if (transparent) scene.add(shadowCatcher(floorY, 0.45));
      else {
        // Matte (no sheen): the rim lights behind would otherwise glance
        // off it at the horizon as a grey band. Dark enough that the key
        // leaves a pool under the objects.
        const centre = bg.clone().lerp(colour('ink-soft'), 0.5);
        const floor = new THREE.Mesh(new THREE.PlaneGeometry(26, 26), new THREE.MeshLambertMaterial({ map: poolTexture(centre, bg) }));
        floor.rotation.x = -Math.PI / 2;
        floor.position.y = floorY;
        floor.receiveShadow = true;
        scene.add(floor);
        const halo = new THREE.Mesh(new THREE.PlaneGeometry(6.5, 4.6), new THREE.MeshBasicMaterial({ color: colour(w.glow ?? 'accent').multiplyScalar(w.haloIntensity ?? 0.11), alphaMap: haloTexture(), transparent: true, blending: THREE.AdditiveBlending, depthWrite: false, fog: false }));
        halo.position.set(...(w.halo ?? [-0.1, 0, -1.9]));
        scene.add(halo);
      }
      lights([keyLight(w.keyIntensity ?? 2.6, w.key ?? [-3.5, 5, 5], w.keyRadius ?? 1.2)]);
      const rimA = new THREE.DirectionalLight(new THREE.Color('#e6ecff'), 2.4); rimA.position.set(4, 3, -5);
      const rimB = new THREE.DirectionalLight(colour(w.glow ?? 'accent'), 2.0); rimB.position.set(-5, 1.5, -4);
      scene.add(rimA, rimB);
      out.ground = { y: floorY, height: w.contactHeight ?? 1.4, opacity: w.contact ?? 0.7 };
      out.exposure = w.exposure ?? 1.05;
      out.bloom = [w.bloom ?? 0.6, 0.55, 2.2];
      out.vignette = 0.28;
      break;
    }
    case 'desk': {
      const bg = colour(w.color ?? 'mix(accent, paper, 0.5)');
      scene.environment = room(renderer);
      scene.environmentIntensity = w.env ?? 0.32;
      out.clear = bg;
      if (transparent) scene.add(shadowCatcher(0, 0.35));
      else {
        const desk = new THREE.Mesh(new THREE.PlaneGeometry(40, 40), new THREE.MeshStandardMaterial({ color: bg, roughness: 0.85, roughnessMap: grainTexture(), metalness: 0 }));
        desk.rotation.x = -Math.PI / 2;
        desk.receiveShadow = true;
        scene.add(desk);
      }
      lights([keyLight(w.keyIntensity ?? 2.1, w.key ?? [-3.2, 8, 2.4], w.keyRadius ?? 1.8, 2048, 0xfffaf0, 4)]);
      const fill = keyLight(0.55, [3, 9, -2], 3.5, 1024, 0xf2f4ff, 4);
      fill.light.shadow.normalBias = 0.02;
      lights([fill]);
      out.ground = { y: 0, height: w.contactHeight ?? 0.7, opacity: w.contact ?? 0.75 };
      out.bloom = [w.bloom ?? 0.08, 0.4, 2.6];
      out.vignette = 0.2;
      break;
    }
    case 'void':
    default: {
      const top = colour(w.color ?? 'mix(ink, #000000, 0.55)');
      const glow = colour(w.glow ?? 'accent');
      scene.environment = darkRoom(renderer, accent, 1.2);
      scene.environmentIntensity = w.env ?? 1.0;
      out.clear = top;
      if (!transparent) {
        // A dark ground with a low wash of the accent: screen-fixed, as a
        // backdrop far out of focus would be.
        const t = new THREE.CanvasTexture(canvas(1280, 720, (g, cw, ch) => {
          g.fillStyle = css(top);
          g.fillRect(0, 0, cw, ch);
          const [gx, gy] = w.wash ?? [0.72, 0.78];
          const r = g.createRadialGradient(cw * gx, ch * gy, 0, cw * gx, ch * gy, cw * 0.62);
          const c = glow.clone();
          r.addColorStop(0, `rgba(${Math.round(c.r * 255)},${Math.round(c.g * 255)},${Math.round(c.b * 255)},${w.washStrength ?? 0.32})`);
          r.addColorStop(1, 'rgba(0,0,0,0)');
          g.fillStyle = r;
          g.fillRect(0, 0, cw, ch);
        }));
        t.colorSpace = THREE.SRGBColorSpace;
        scene.background = t;
      }
      lights([keyLight(w.keyIntensity ?? 2.4, w.key ?? [-2.5, 4.5, 3.5], w.keyRadius ?? 0.9, 2048, 0xffffff, 4)]);
      const rim = new THREE.DirectionalLight(glow, 2.6); rim.position.set(3, 1, -4);
      const cool = new THREE.DirectionalLight(new THREE.Color('#dfe6ff'), 1.4); cool.position.set(-4, 2, -3);
      scene.add(rim, cool);
      out.exposure = w.exposure ?? 1.05;
      out.bloom = [w.bloom ?? 0.35, 0.5, 2.2];
      out.vignette = 0.3;
      break;
    }
  }
  if (!scene.background && !transparent) scene.background = out.clear;
  if (w.exposure != null) out.exposure = w.exposure;
  return out;
}

// Contact shadows: the darkness right under and around what is near the
// ground, which a shadow map's soft light cannot give. The casters are
// drawn from below by their height over the ground (darker the lower),
// blurred, and laid on the ground as a dark film.
export function contactShadows(renderer, ground, size = 14, res = 1024) {
  const group = new THREE.Group();
  group.position.y = ground.y + 0.003;
  const rt = new THREE.WebGLRenderTarget(res, res, { type: THREE.HalfFloatType });
  const rtBlur = new THREE.WebGLRenderTarget(res, res, { type: THREE.HalfFloatType });
  rt.texture.generateMipmaps = rtBlur.texture.generateMipmaps = false;
  const plane = new THREE.Mesh(new THREE.PlaneGeometry(size, size).rotateX(Math.PI / 2), new THREE.MeshBasicMaterial({ map: rt.texture, opacity: ground.opacity, transparent: true, depthWrite: false, toneMapped: false, fog: false }));
  plane.renderOrder = 1;
  plane.scale.y = -1;
  group.add(plane);
  const cam = new THREE.OrthographicCamera(-size / 2, size / 2, size / 2, -size / 2, 0, ground.height);
  cam.rotation.x = Math.PI / 2;
  group.add(cam);
  const depth = new THREE.MeshDepthMaterial();
  depth.onBeforeCompile = (s) => {
    s.fragmentShader = s.fragmentShader.replace('gl_FragColor = vec4( vec3( 1.0 - fragCoordZ ), opacity );', 'float hz = 1.0 - fragCoordZ; gl_FragColor = vec4( vec3( 0.0 ), hz * hz );');
  };
  depth.depthTest = false;
  depth.depthWrite = false;
  depth.side = THREE.DoubleSide;
  const blurMat = (dir) => new THREE.ShaderMaterial({
    uniforms: { t: { value: null }, d: { value: new THREE.Vector2() } },
    vertexShader: 'varying vec2 vUv; void main(){ vUv = uv; gl_Position = vec4(position.xy, 0.0, 1.0); }',
    fragmentShader: `uniform sampler2D t; uniform vec2 d; varying vec2 vUv;
      void main(){ vec4 s = vec4(0.0); float w[5]; w[0]=0.2270270270; w[1]=0.1945945946; w[2]=0.1216216216; w[3]=0.0540540541; w[4]=0.0162162162;
        s += texture2D(t, vUv) * w[0];
        for (int i = 1; i < 5; i++) { s += texture2D(t, vUv + d * float(i)) * w[i]; s += texture2D(t, vUv - d * float(i)) * w[i]; }
        gl_FragColor = s; }`,
    depthTest: false, depthWrite: false,
  });
  const hBlur = blurMat(), vBlur = blurMat();
  const quad = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), hBlur);
  const quadScene = new THREE.Scene();
  quadScene.add(quad);
  const quadCam = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 1);
  const blur = (amount) => {
    hBlur.uniforms.t.value = rt.texture; hBlur.uniforms.d.value.set(amount / res, 0);
    quad.material = hBlur; renderer.setRenderTarget(rtBlur); renderer.render(quadScene, quadCam);
    vBlur.uniforms.t.value = rtBlur.texture; vBlur.uniforms.d.value.set(0, amount / res);
    quad.material = vBlur; renderer.setRenderTarget(rt); renderer.render(quadScene, quadCam);
  };
  return {
    group,
    // Draws the film for the objects as they are now.
    update(scene) {
      const shown = [];
      for (const c of scene.children) { shown.push([c, c.visible]); c.visible = c.userData.contact === true; }
      const bg = scene.background, fog = scene.fog;
      scene.background = null; scene.fog = null;
      scene.overrideMaterial = depth;
      const clear = renderer.getClearColor(new THREE.Color()), alpha = renderer.getClearAlpha();
      renderer.setClearColor(0x000000, 0);
      renderer.setRenderTarget(rt);
      renderer.clear();
      renderer.render(scene, cam);
      scene.overrideMaterial = null;
      scene.background = bg; scene.fog = fog;
      for (const [c, v] of shown) c.visible = v;
      blur(2.2);
      blur(1.2);
      renderer.setRenderTarget(null);
      renderer.setClearColor(clear, alpha);
    },
  };
}
