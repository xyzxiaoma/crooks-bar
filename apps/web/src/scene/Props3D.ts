import * as THREE from 'three';
import type { ItemType } from '@crooks-bar/game-core';

export class MysteryBox3D {
  public readonly group = new THREE.Group();
  private readonly lidPivot = new THREE.Group();
  private readonly innerLight: THREE.PointLight;
  private readonly itemMeshes: Record<ItemType, THREE.Group>;
  private readonly sparkMesh: THREE.Mesh;

  private targetPos = new THREE.Vector3(0, 0, 0);
  private targetYaw = 0;
  private targetLidAngle = 0;
  private currentLidAngle = 0;
  private currentItem: ItemType = 'GOLD';
  private revealPulse = 0;

  constructor(woodMap?: THREE.Texture, woodBump?: THREE.Texture) {
    const woodMat = new THREE.MeshStandardMaterial({
      color: 0x2a160e,
      map: woodMap ?? null,
      bumpMap: woodBump ?? null,
      bumpScale: 0.02,
      roughness: 0.82,
      metalness: 0.08,
    });
    const velvetMat = new THREE.MeshStandardMaterial({
      color: 0x5c1118,
      roughness: 0.92,
      metalness: 0.02,
    });
    const brassMat = new THREE.MeshStandardMaterial({
      color: 0xc99a3e,
      roughness: 0.36,
      metalness: 0.84,
    });

    // Ornate carved wooden lower chest (compact to fit intimate table)
    const w = 0.48;
    const h = 0.21;
    const d = 0.36;

    const floor = new THREE.Mesh(new THREE.BoxGeometry(w, 0.04, d), woodMat);
    floor.position.y = 0.02;
    floor.castShadow = true;
    floor.receiveShadow = true;
    this.group.add(floor);

    // Velvet interior cushion
    const cushion = new THREE.Mesh(new THREE.BoxGeometry(w - 0.07, 0.03, d - 0.07), velvetMat);
    cushion.position.y = 0.05;
    this.group.add(cushion);

    const frontWall = new THREE.Mesh(new THREE.BoxGeometry(w, h, 0.035), woodMat);
    frontWall.position.set(0, h / 2 + 0.02, d / 2 - 0.018);
    frontWall.castShadow = true;
    this.group.add(frontWall);

    const backWall = new THREE.Mesh(new THREE.BoxGeometry(w, h, 0.035), woodMat);
    backWall.position.set(0, h / 2 + 0.02, -d / 2 + 0.018);
    backWall.castShadow = true;
    this.group.add(backWall);

    const leftWall = new THREE.Mesh(new THREE.BoxGeometry(0.035, h, d - 0.07), woodMat);
    leftWall.position.set(-w / 2 + 0.018, h / 2 + 0.02, 0);
    leftWall.castShadow = true;
    this.group.add(leftWall);

    const rightWall = new THREE.Mesh(new THREE.BoxGeometry(0.035, h, d - 0.07), woodMat);
    rightWall.position.set(w / 2 - 0.018, h / 2 + 0.02, 0);
    rightWall.castShadow = true;
    this.group.add(rightWall);

    // Brass corner brackets + decorative base trim + rivets
    const cornerGeo = new THREE.BoxGeometry(0.055, h + 0.03, 0.055);
    for (const sx of [-1, 1]) {
      for (const sz of [-1, 1]) {
        const corner = new THREE.Mesh(cornerGeo, brassMat);
        corner.position.set(sx * (w / 2 - 0.015), h / 2 + 0.02, sz * (d / 2 - 0.015));
        this.group.add(corner);
      }
    }
    const baseBand = new THREE.Mesh(new THREE.BoxGeometry(w + 0.025, 0.028, d + 0.025), brassMat);
    baseBand.position.y = 0.016;
    this.group.add(baseBand);

    // Front brass lock plate + keyhole
    const clasp = new THREE.Mesh(new THREE.BoxGeometry(0.11, 0.095, 0.024), brassMat);
    clasp.position.set(0, h * 0.78, d / 2 + 0.008);
    this.group.add(clasp);

    // Hinged beveled lid
    this.lidPivot.position.set(0, h + 0.02, -d / 2);
    const lidMain = new THREE.Mesh(new THREE.BoxGeometry(w + 0.02, 0.06, d + 0.02), woodMat);
    lidMain.position.set(0, 0.03, d / 2);
    lidMain.castShadow = true;
    this.lidPivot.add(lidMain);

    const lidCap = new THREE.Mesh(new THREE.BoxGeometry(w - 0.06, 0.03, d - 0.06), woodMat);
    lidCap.position.set(0, 0.07, d / 2);
    this.lidPivot.add(lidCap);

    const lidTrim = new THREE.Mesh(new THREE.BoxGeometry(w + 0.035, 0.022, d + 0.035), brassMat);
    lidTrim.position.set(0, 0.012, d / 2);
    this.lidPivot.add(lidTrim);

    // Brass top filigree straps
    for (const sx of [-0.14, 0.14]) {
      const strap = new THREE.Mesh(new THREE.BoxGeometry(0.035, 0.092, d + 0.03), brassMat);
      strap.position.set(sx, 0.044, d / 2);
      this.lidPivot.add(strap);
    }
    this.group.add(this.lidPivot);

    // Interior dramatic glow light
    this.innerLight = new THREE.PointLight(0xffcf55, 0, 2.4, 1.6);
    this.innerLight.position.set(0, 0.24, 0);
    this.group.add(this.innerLight);

    // --- 4 Swappable Interior Item Props ---
    const goldGroup = new THREE.Group();
    const goldMat = new THREE.MeshStandardMaterial({
      color: 0xffd24d,
      emissive: 0x704300,
      emissiveIntensity: 0.7,
      roughness: 0.18,
      metalness: 0.95,
    });
    for (let i = 0; i < 8; i++) {
      const coin = new THREE.Mesh(new THREE.CylinderGeometry(0.052, 0.052, 0.02, 16), goldMat);
      coin.position.set((i % 3 - 1) * 0.095, 0.08 + Math.floor(i / 3) * 0.028, ((i * 5) % 3 - 1) * 0.045);
      goldGroup.add(coin);
    }
    const bar = new THREE.Mesh(new THREE.BoxGeometry(0.2, 0.07, 0.095), goldMat);
    bar.position.set(0, 0.11, 0);
    bar.rotation.y = 0.22;
    goldGroup.add(bar);

    const bombGroup = new THREE.Group();
    const bombMat = new THREE.MeshStandardMaterial({
      color: 0x1c1d22,
      roughness: 0.3,
      metalness: 0.72,
    });
    const sphere = new THREE.Mesh(new THREE.SphereGeometry(0.115, 22, 18), bombMat);
    sphere.position.set(0, 0.15, 0);
    bombGroup.add(sphere);
    const cap = new THREE.Mesh(new THREE.CylinderGeometry(0.036, 0.045, 0.045, 12), brassMat);
    cap.position.set(0, 0.27, 0);
    bombGroup.add(cap);
    const fuse = new THREE.Mesh(
      new THREE.CylinderGeometry(0.011, 0.011, 0.11, 8),
      new THREE.MeshStandardMaterial({ color: 0xd4b681, roughness: 0.9 })
    );
    fuse.position.set(0.03, 0.32, 0);
    fuse.rotation.z = -0.45;
    bombGroup.add(fuse);
    this.sparkMesh = new THREE.Mesh(
      new THREE.OctahedronGeometry(0.036, 0),
      new THREE.MeshBasicMaterial({ color: 0xff8022 })
    );
    this.sparkMesh.position.set(0.068, 0.37, 0);
    bombGroup.add(this.sparkMesh);

    const snipeGroup = new THREE.Group();
    const crimsonBrass = new THREE.MeshStandardMaterial({
      color: 0xff3b3b,
      emissive: 0x991111,
      emissiveIntensity: 0.9,
      roughness: 0.25,
      metalness: 0.75,
    });
    const ring = new THREE.Mesh(new THREE.TorusGeometry(0.1, 0.018, 10, 26), crimsonBrass);
    ring.position.set(0, 0.17, 0);
    ring.rotation.x = Math.PI / 2;
    snipeGroup.add(ring);
    const crossH = new THREE.Mesh(new THREE.BoxGeometry(0.24, 0.018, 0.018), crimsonBrass);
    crossH.position.set(0, 0.17, 0);
    const crossV = new THREE.Mesh(new THREE.BoxGeometry(0.018, 0.018, 0.24), crimsonBrass);
    crossV.position.set(0, 0.17, 0);
    snipeGroup.add(crossH, crossV);

    const robinGroup = new THREE.Group();
    const emeraldMat = new THREE.MeshStandardMaterial({
      color: 0x32de84,
      emissive: 0x0e6b38,
      emissiveIntensity: 0.8,
      roughness: 0.28,
      metalness: 0.55,
    });
    const sack = new THREE.Mesh(new THREE.DodecahedronGeometry(0.11, 1), emeraldMat);
    sack.position.set(0, 0.15, 0);
    sack.scale.set(1, 1.15, 0.9);
    robinGroup.add(sack);
    const tie = new THREE.Mesh(new THREE.TorusGeometry(0.056, 0.016, 8, 16), goldMat);
    tie.position.set(0, 0.24, 0);
    tie.rotation.x = Math.PI / 2;
    robinGroup.add(tie);

    this.itemMeshes = {
      GOLD: goldGroup,
      BOMB: bombGroup,
      SNIPE: snipeGroup,
      ROBIN_HOOD: robinGroup,
    };

    Object.values(this.itemMeshes).forEach((g) => {
      g.visible = false;
      this.group.add(g);
    });
    this.setItem('GOLD');
  }

  public setItem(item: ItemType): void {
    this.currentItem = item;
    (Object.keys(this.itemMeshes) as ItemType[]).forEach((k) => {
      this.itemMeshes[k].visible = k === item;
    });
  }

  public slideTo(x: number, z: number, yaw = 0): void {
    this.targetPos.set(x, 0, z);
    this.targetYaw = yaw;
  }

  public setLidMode(mode: 'closed' | 'peek' | 'open'): void {
    if (mode === 'closed') {
      this.targetLidAngle = 0;
    } else if (mode === 'peek') {
      this.targetLidAngle = -0.48;
    } else {
      this.targetLidAngle = -1.72;
      this.revealPulse = 1.0;
    }
  }

  public update(dt: number, elapsed: number): void {
    const smooth = 1 - Math.exp(-dt * 7.5);
    this.group.position.x = THREE.MathUtils.lerp(this.group.position.x, this.targetPos.x, smooth);
    this.group.position.z = THREE.MathUtils.lerp(this.group.position.z, this.targetPos.z, smooth);

    let diff = this.targetYaw - this.group.rotation.y;
    while (diff > Math.PI) diff -= Math.PI * 2;
    while (diff < -Math.PI) diff += Math.PI * 2;
    this.group.rotation.y += diff * smooth;

    this.currentLidAngle = THREE.MathUtils.lerp(this.currentLidAngle, this.targetLidAngle, 1 - Math.exp(-dt * 9));
    this.lidPivot.rotation.x = this.currentLidAngle;

    const openFactor = Math.min(1, Math.abs(this.currentLidAngle) / 1.15);
    if (this.currentItem === 'GOLD') this.innerLight.color.setHex(0xffd24d);
    else if (this.currentItem === 'BOMB') this.innerLight.color.setHex(0xff3b1f);
    else if (this.currentItem === 'SNIPE') this.innerLight.color.setHex(0xff2e5f);
    else this.innerLight.color.setHex(0x36e888);

    this.revealPulse = Math.max(0, this.revealPulse - dt * 1.4);
    this.innerLight.intensity = openFactor * (3.2 + Math.sin(elapsed * 9) * 0.5 + this.revealPulse * 2.5);

    this.sparkMesh.rotation.y += dt * 14;
    this.sparkMesh.scale.setScalar(0.85 + Math.sin(elapsed * 28) * 0.35);
    this.itemMeshes.SNIPE.rotation.y = elapsed * 2.4;
    this.itemMeshes.ROBIN_HOOD.position.y = Math.sin(elapsed * 4) * 0.02;
  }
}

export class Revolver3D {
  public readonly group = new THREE.Group();
  private readonly cylinder: THREE.Group;
  private readonly hammer: THREE.Mesh;
  private readonly muzzleLight: THREE.PointLight;
  private readonly muzzleFlash: THREE.Mesh;

  private cylinderSpinVel = 0;
  private recoil = 0;
  private flashTimer = 0;
  private hammerAngle = 0;

  constructor() {
    const steelMat = new THREE.MeshStandardMaterial({
      color: 0x5c6473,
      roughness: 0.22,
      metalness: 0.94,
    });
    const darkMetalMat = new THREE.MeshStandardMaterial({
      color: 0x2a2d36,
      roughness: 0.3,
      metalness: 0.88,
    });
    const gripMat = new THREE.MeshStandardMaterial({
      color: 0x6b3a20,
      roughness: 0.52,
      metalness: 0.08,
    });
    const brassMat = new THREE.MeshStandardMaterial({
      color: 0xe6b550,
      roughness: 0.2,
      metalness: 0.95,
    });

    // Octagonal blued-steel barrel + ejector rod + front sight
    const barrel = new THREE.Mesh(new THREE.CylinderGeometry(0.028, 0.032, 0.44, 8), steelMat);
    barrel.rotation.x = Math.PI / 2;
    barrel.position.set(0, 0.11, 0.26);
    barrel.castShadow = true;
    this.group.add(barrel);

    const ejector = new THREE.Mesh(new THREE.CylinderGeometry(0.012, 0.012, 0.3, 8), darkMetalMat);
    ejector.rotation.x = Math.PI / 2;
    ejector.position.set(0, 0.068, 0.22);
    this.group.add(ejector);

    const sight = new THREE.Mesh(new THREE.BoxGeometry(0.012, 0.03, 0.045), brassMat);
    sight.position.set(0, 0.145, 0.44);
    this.group.add(sight);

    // Frame & trigger guard
    const frame = new THREE.Mesh(new THREE.BoxGeometry(0.058, 0.11, 0.22), steelMat);
    frame.position.set(0, 0.08, -0.02);
    this.group.add(frame);

    const triggerGuard = new THREE.Mesh(new THREE.TorusGeometry(0.045, 0.009, 8, 16), darkMetalMat);
    triggerGuard.rotation.y = Math.PI / 2;
    triggerGuard.position.set(0, 0.0, -0.01);
    this.group.add(triggerGuard);

    // 6-chamber rotating cylinder
    this.cylinder = new THREE.Group();
    this.cylinder.position.set(0, 0.1, 0.01);
    const drum = new THREE.Mesh(new THREE.CylinderGeometry(0.066, 0.066, 0.135, 18), darkMetalMat);
    drum.rotation.x = Math.PI / 2;
    this.cylinder.add(drum);
    for (let i = 0; i < 6; i++) {
      const a = (i / 6) * Math.PI * 2;
      const hole = new THREE.Mesh(new THREE.CylinderGeometry(0.016, 0.016, 0.14, 10), i === 0 ? brassMat : steelMat);
      hole.rotation.x = Math.PI / 2;
      hole.position.set(Math.cos(a) * 0.04, Math.sin(a) * 0.04, 0);
      this.cylinder.add(hole);
    }
    this.group.add(this.cylinder);

    // Rosewood grip + brass inlay
    const grip = new THREE.Mesh(new THREE.BoxGeometry(0.054, 0.21, 0.09), gripMat);
    grip.position.set(0, -0.05, -0.13);
    grip.rotation.x = 0.36;
    this.group.add(grip);

    // Hammer
    this.hammer = new THREE.Mesh(new THREE.BoxGeometry(0.022, 0.065, 0.036), brassMat);
    this.hammer.position.set(0, 0.155, -0.12);
    this.group.add(this.hammer);

    // Muzzle flash
    this.muzzleFlash = new THREE.Mesh(
      new THREE.OctahedronGeometry(0.14, 0),
      new THREE.MeshBasicMaterial({ color: 0xffb338, transparent: true, opacity: 0.95 })
    );
    this.muzzleFlash.position.set(0, 0.11, 0.52);
    this.muzzleFlash.visible = false;
    this.group.add(this.muzzleFlash);

    this.muzzleLight = new THREE.PointLight(0xff9429, 0, 6, 1.5);
    this.muzzleLight.position.set(0, 0.12, 0.52);
    this.group.add(this.muzzleLight);
  }

  public spinCylinder(): void {
    this.cylinderSpinVel = 20;
  }

  public triggerClick(): void {
    this.hammerAngle = -0.65;
    this.recoil = 0.15;
  }

  public triggerBang(): void {
    this.hammerAngle = -0.82;
    this.recoil = 0.78;
    this.flashTimer = 0.2;
  }

  public update(dt: number): void {
    if (this.cylinderSpinVel > 0.05) {
      this.cylinder.rotation.z += this.cylinderSpinVel * dt;
      this.cylinderSpinVel *= Math.exp(-dt * 3.8);
    }
    this.hammerAngle = THREE.MathUtils.lerp(this.hammerAngle, 0, 1 - Math.exp(-dt * 12));
    this.hammer.rotation.x = this.hammerAngle;

    this.recoil = THREE.MathUtils.lerp(this.recoil, 0, 1 - Math.exp(-dt * 9));
    this.group.rotation.x = -this.recoil * 0.65;

    if (this.flashTimer > 0) {
      this.flashTimer -= dt;
      this.muzzleFlash.visible = true;
      this.muzzleFlash.scale.setScalar(0.85 + this.flashTimer * 5.2);
      this.muzzleLight.intensity = 12 * (this.flashTimer / 0.2);
    } else {
      this.muzzleFlash.visible = false;
      this.muzzleLight.intensity = 0;
    }
  }
}

export class ChipStack3D {
  public readonly group = new THREE.Group();
  private readonly chipMeshes: THREE.Mesh[] = [];
  private readonly chipGeo = new THREE.CylinderGeometry(0.072, 0.072, 0.02, 20);
  private readonly mats: THREE.MeshStandardMaterial[];

  constructor(crestTexture?: THREE.Texture) {
    this.mats = [
      new THREE.MeshStandardMaterial({ color: 0xc92c34, roughness: 0.35, metalness: 0.25 }),
      new THREE.MeshStandardMaterial({ color: 0xe6b54a, roughness: 0.24, metalness: 0.78, map: crestTexture ?? null }),
      new THREE.MeshStandardMaterial({ color: 0x262933, roughness: 0.38, metalness: 0.3 }),
    ];

    for (let i = 0; i < 24; i++) {
      const stackIdx = Math.floor(i / 8);
      const level = i % 8;
      const mesh = new THREE.Mesh(this.chipGeo, this.mats[stackIdx % this.mats.length]);
      const angle = (stackIdx - 1) * 1.05;
      mesh.position.set(Math.sin(angle) * 0.16, 0.01 + level * 0.022, Math.cos(angle) * 0.09 - 0.06);
      mesh.castShadow = true;
      mesh.receiveShadow = true;
      this.group.add(mesh);
      this.chipMeshes.push(mesh);
    }
  }

  public setChips(amount: number): void {
    const visibleCount = Math.min(this.chipMeshes.length, Math.max(0, Math.ceil(amount / 120)));
    for (let i = 0; i < this.chipMeshes.length; i++) {
      this.chipMeshes[i].visible = i < visibleCount;
    }
  }
}

/** Cut-glass whiskey tumbler with glowing amber bourbon & ice cubes on a brass coaster. */
export function buildWhiskeyGlass(): THREE.Group {
  const g = new THREE.Group();
  const coaster = new THREE.Mesh(
    new THREE.CylinderGeometry(0.068, 0.072, 0.008, 18),
    new THREE.MeshStandardMaterial({ color: 0xb88635, roughness: 0.32, metalness: 0.85 })
  );
  coaster.position.y = 0.004;
  g.add(coaster);

  const glassMat = new THREE.MeshPhysicalMaterial({
    color: 0xffffff,
    roughness: 0.08,
    metalness: 0.05,
    transmission: 0.82,
    transparent: true,
    opacity: 0.52,
    ior: 1.5,
  });
  const tumbler = new THREE.Mesh(new THREE.CylinderGeometry(0.052, 0.044, 0.115, 16, 1, true), glassMat);
  tumbler.position.y = 0.065;
  g.add(tumbler);

  const bourbon = new THREE.Mesh(
    new THREE.CylinderGeometry(0.046, 0.041, 0.056, 16),
    new THREE.MeshStandardMaterial({
      color: 0xc96c16,
      emissive: 0x451c00,
      emissiveIntensity: 0.45,
      roughness: 0.15,
      metalness: 0.1,
    })
  );
  bourbon.position.y = 0.038;
  g.add(bourbon);

  const ice = new THREE.Mesh(
    new THREE.BoxGeometry(0.032, 0.032, 0.032),
    new THREE.MeshStandardMaterial({ color: 0xeaf4ff, roughness: 0.12, transparent: true, opacity: 0.72 })
  );
  ice.position.set(0.008, 0.062, -0.006);
  ice.rotation.set(0.35, 0.5, 0.2);
  g.add(ice);

  return g;
}

/** Vintage brass tavern ashtray with resting glowing cigar. */
export function buildAshtray(): THREE.Group {
  const g = new THREE.Group();
  const brass = new THREE.MeshStandardMaterial({ color: 0xc9963e, roughness: 0.28, metalness: 0.88 });
  const rim = new THREE.Mesh(new THREE.TorusGeometry(0.078, 0.015, 10, 22), brass);
  rim.rotation.x = Math.PI / 2;
  rim.position.y = 0.02;
  const dish = new THREE.Mesh(new THREE.CylinderGeometry(0.075, 0.065, 0.02, 20), brass);
  dish.position.y = 0.01;
  g.add(rim, dish);

  const cigar = new THREE.Mesh(
    new THREE.CylinderGeometry(0.011, 0.01, 0.14, 10),
    new THREE.MeshStandardMaterial({ color: 0x5c361a, roughness: 0.88 })
  );
  cigar.rotation.z = Math.PI / 2 - 0.12;
  cigar.rotation.y = 0.45;
  cigar.position.set(0.03, 0.036, 0.01);
  g.add(cigar);

  const ember = new THREE.Mesh(
    new THREE.SphereGeometry(0.012, 8, 8),
    new THREE.MeshBasicMaterial({ color: 0xff5e1a })
  );
  ember.position.set(-0.03, 0.028, 0.04);
  g.add(ember);
  return g;
}
