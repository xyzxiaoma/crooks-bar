import * as THREE from 'three';

/**
 * Procedural PBR CanvasTextures for a warm, tactile, Liar's Bar-grade speakeasy.
 */

export function createWoodTextures(): { map: THREE.CanvasTexture; bumpMap: THREE.CanvasTexture } {
  const w = 512;
  const h = 512;
  const diffCanvas = document.createElement('canvas');
  diffCanvas.width = w;
  diffCanvas.height = h;
  const ctx = diffCanvas.getContext('2d')!;

  const bumpCanvas = document.createElement('canvas');
  bumpCanvas.width = w;
  bumpCanvas.height = h;
  const bCtx = bumpCanvas.getContext('2d')!;

  // Rich warm mahogany base
  ctx.fillStyle = '#4a2918';
  ctx.fillRect(0, 0, w, h);
  bCtx.fillStyle = '#808080';
  bCtx.fillRect(0, 0, w, h);

  // Subtle plank seams & flowing wood grain
  for (let i = 0; i < 240; i++) {
    const y = (i / 240) * h;
    const tone = 42 + Math.sin(i * 0.35) * 14 + (Math.random() - 0.5) * 14;
    ctx.strokeStyle = `rgba(${Math.floor(tone + 34)}, ${Math.floor(tone + 8)}, ${Math.floor(tone * 0.65)}, 0.42)`;
    ctx.lineWidth = 1.5 + Math.random() * 2.5;
    ctx.beginPath();
    ctx.moveTo(0, y);
    for (let x = 0; x <= w; x += 32) {
      const wave = Math.sin(x * 0.015 + i * 0.25) * 3.5;
      ctx.lineTo(x, y + wave);
    }
    ctx.stroke();

    const bVal = Math.floor(110 + Math.random() * 45);
    bCtx.strokeStyle = `rgb(${bVal},${bVal},${bVal})`;
    bCtx.lineWidth = 1.5;
    bCtx.beginPath();
    bCtx.moveTo(0, y);
    bCtx.lineTo(w, y);
    bCtx.stroke();
  }

  // Plank divider lines
  for (let p = 1; p < 4; p++) {
    const py = (p * h) / 4;
    ctx.strokeStyle = 'rgba(18, 8, 4, 0.72)';
    ctx.lineWidth = 3;
    ctx.beginPath();
    ctx.moveTo(0, py);
    ctx.lineTo(w, py);
    ctx.stroke();

    bCtx.strokeStyle = '#181818';
    bCtx.lineWidth = 4;
    bCtx.beginPath();
    bCtx.moveTo(0, py);
    bCtx.lineTo(w, py);
    bCtx.stroke();
  }

  const map = new THREE.CanvasTexture(diffCanvas);
  map.colorSpace = THREE.SRGBColorSpace;
  map.wrapS = map.wrapT = THREE.RepeatWrapping;

  const bumpMap = new THREE.CanvasTexture(bumpCanvas);
  bumpMap.wrapS = bumpMap.wrapT = THREE.RepeatWrapping;

  return { map, bumpMap };
}

export function createFeltTableTexture(): { map: THREE.CanvasTexture; bumpMap: THREE.CanvasTexture } {
  const size = 1024;
  const canvas = document.createElement('canvas');
  canvas.width = size;
  canvas.height = size;
  const ctx = canvas.getContext('2d')!;

  const bumpCanvas = document.createElement('canvas');
  bumpCanvas.width = size;
  bumpCanvas.height = size;
  const bCtx = bumpCanvas.getContext('2d')!;

  // Warm illuminated emerald baize radial gradient
  const grad = ctx.createRadialGradient(size / 2, size / 2, 40, size / 2, size / 2, size * 0.52);
  grad.addColorStop(0, '#235e43');
  grad.addColorStop(0.55, '#194732');
  grad.addColorStop(1, '#0d291c');
  ctx.fillStyle = grad;
  ctx.fillRect(0, 0, size, size);

  bCtx.fillStyle = '#808080';
  bCtx.fillRect(0, 0, size, size);

  // Fine woven baize noise
  const imgData = ctx.getImageData(0, 0, size, size);
  const bData = bCtx.getImageData(0, 0, size, size);
  for (let i = 0; i < imgData.data.length; i += 4) {
    const n = (Math.random() - 0.5) * 14;
    imgData.data[i] = Math.max(0, Math.min(255, imgData.data[i] + n));
    imgData.data[i + 1] = Math.max(0, Math.min(255, imgData.data[i + 1] + n));
    imgData.data[i + 2] = Math.max(0, Math.min(255, imgData.data[i + 2] + n));
    const bv = 128 + n * 2.2;
    bData.data[i] = bData.data[i + 1] = bData.data[i + 2] = Math.max(0, Math.min(255, bv));
  }
  ctx.putImageData(imgData, 0, 0);
  bCtx.putImageData(bData, 0, 0);

  // Ornate Art Deco golden casino inlay rings
  const cx = size / 2;
  const cy = size / 2;
  ctx.strokeStyle = 'rgba(226, 179, 82, 0.52)';
  ctx.lineWidth = 4;
  ctx.beginPath();
  ctx.arc(cx, cy, size * 0.44, 0, Math.PI * 2);
  ctx.stroke();

  ctx.strokeStyle = 'rgba(226, 179, 82, 0.28)';
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.arc(cx, cy, size * 0.42, 0, Math.PI * 2);
  ctx.stroke();

  // Center auction box placement ring
  ctx.strokeStyle = 'rgba(226, 179, 82, 0.42)';
  ctx.lineWidth = 3;
  ctx.setLineDash([12, 8]);
  ctx.beginPath();
  ctx.arc(cx, cy, size * 0.16, 0, Math.PI * 2);
  ctx.stroke();
  ctx.setLineDash([]);

  // Subtle compass tick marks for the 4 seats
  ctx.strokeStyle = 'rgba(226, 179, 82, 0.35)';
  ctx.lineWidth = 3;
  for (let i = 0; i < 4; i++) {
    const a = (i * Math.PI) / 2;
    ctx.beginPath();
    ctx.moveTo(cx + Math.cos(a) * size * 0.38, cy + Math.sin(a) * size * 0.38);
    ctx.lineTo(cx + Math.cos(a) * size * 0.44, cy + Math.sin(a) * size * 0.44);
    ctx.stroke();
  }

  const map = new THREE.CanvasTexture(canvas);
  map.colorSpace = THREE.SRGBColorSpace;
  const bumpMap = new THREE.CanvasTexture(bumpCanvas);
  return { map, bumpMap };
}

export function createBrickWallTexture(): { map: THREE.CanvasTexture; bumpMap: THREE.CanvasTexture } {
  const w = 512;
  const h = 512;
  const canvas = document.createElement('canvas');
  canvas.width = w;
  canvas.height = h;
  const ctx = canvas.getContext('2d')!;

  const bump = document.createElement('canvas');
  bump.width = w;
  bump.height = h;
  const bCtx = bump.getContext('2d')!;

  // Dark mortar
  ctx.fillStyle = '#1b1310';
  ctx.fillRect(0, 0, w, h);
  bCtx.fillStyle = '#202020';
  bCtx.fillRect(0, 0, w, h);

  const rows = 12;
  const cols = 6;
  const bh = h / rows;
  const bw = w / cols;

  for (let r = 0; r < rows; r++) {
    const offset = (r % 2) * (bw / 2);
    for (let c = -1; c <= cols; c++) {
      const x = c * bw + offset + 3;
      const y = r * bh + 3;
      const red = 66 + Math.floor(Math.random() * 28);
      const green = 34 + Math.floor(Math.random() * 14);
      const blue = 26 + Math.floor(Math.random() * 10);
      ctx.fillStyle = `rgb(${red},${green},${blue})`;
      ctx.fillRect(x, y, bw - 6, bh - 6);

      const bv = 155 + Math.floor(Math.random() * 55);
      bCtx.fillStyle = `rgb(${bv},${bv},${bv})`;
      bCtx.fillRect(x, y, bw - 6, bh - 6);
    }
  }

  const map = new THREE.CanvasTexture(canvas);
  map.colorSpace = THREE.SRGBColorSpace;
  map.wrapS = map.wrapT = THREE.RepeatWrapping;
  map.repeat.set(3, 2);

  const bumpMap = new THREE.CanvasTexture(bump);
  bumpMap.wrapS = bumpMap.wrapT = THREE.RepeatWrapping;
  bumpMap.repeat.set(3, 2);
  return { map, bumpMap };
}

export function createSoftParticleTexture(innerColor = 'rgba(255, 222, 165, 0.9)', outerColor = 'rgba(255, 190, 100, 0)'): THREE.CanvasTexture {
  const size = 128;
  const canvas = document.createElement('canvas');
  canvas.width = size;
  canvas.height = size;
  const ctx = canvas.getContext('2d')!;
  const grad = ctx.createRadialGradient(size / 2, size / 2, 2, size / 2, size / 2, size / 2);
  grad.addColorStop(0, innerColor);
  grad.addColorStop(0.4, innerColor.replace('0.9', '0.35'));
  grad.addColorStop(1, outerColor);
  ctx.fillStyle = grad;
  ctx.fillRect(0, 0, size, size);
  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

/**
 * Generates a warm speakeasy PBR IBL environment map via PMREMGenerator
 * so brass, steel, glass, wood, and 3D GLB character models catch rich warm reflections!
 */
export function createWarmTavernEnvironment(renderer: THREE.WebGLRenderer): THREE.Texture {
  const pmrem = new THREE.PMREMGenerator(renderer);
  pmrem.compileEquirectangularShader();

  const envScene = new THREE.Scene();
  envScene.background = new THREE.Color(0x2a1a12);

  // Warm overhead amber chandelier bounce
  const topLight = new THREE.Mesh(
    new THREE.PlaneGeometry(12, 12),
    new THREE.MeshBasicMaterial({ color: 0xffc26e, side: THREE.DoubleSide })
  );
  topLight.position.set(0, 6, 0);
  topLight.rotation.x = Math.PI / 2;
  envScene.add(topLight);

  // Warm crimson-gold bar neon bounce (back wall)
  const backNeon = new THREE.Mesh(
    new THREE.PlaneGeometry(10, 4),
    new THREE.MeshBasicMaterial({ color: 0xe66a35, side: THREE.DoubleSide })
  );
  backNeon.position.set(0, 2.5, -7);
  envScene.add(backNeon);

  // Warm left & right sconce fill panels
  const sideMat = new THREE.MeshBasicMaterial({ color: 0xd9904c, side: THREE.DoubleSide });
  const leftPanel = new THREE.Mesh(new THREE.PlaneGeometry(5, 5), sideMat);
  leftPanel.position.set(-7, 2.2, 1);
  leftPanel.rotation.y = Math.PI / 2;
  envScene.add(leftPanel);

  const rightPanel = new THREE.Mesh(new THREE.PlaneGeometry(5, 5), sideMat);
  rightPanel.position.set(7, 2.2, 1);
  rightPanel.rotation.y = -Math.PI / 2;
  envScene.add(rightPanel);

  // Subtle emerald felt bounce from below
  const floorBounce = new THREE.Mesh(
    new THREE.PlaneGeometry(12, 12),
    new THREE.MeshBasicMaterial({ color: 0x1a3b2a, side: THREE.DoubleSide })
  );
  floorBounce.position.set(0, -4, 0);
  floorBounce.rotation.x = -Math.PI / 2;
  envScene.add(floorBounce);

  const envRT = pmrem.fromScene(envScene, 0.04);
  pmrem.dispose();
  return envRT.texture;
}
