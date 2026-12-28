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

  constructor() {
    // Dark mahogany wood body
    const woodMat = new THREE.MeshStandardMaterial({
      color: 0x1e1410,
      roughness: 0.72,
      metalness: 0.12,
    });
    const brassMat = new THREE.MeshStandardMaterial({
      color: 0xd4a44a,
      roughness: 0.3,
      metalness: 0.82,
    });

    // Hollow-looking lower chest (4 walls + floor)
    const floor = new THREE.Mesh(new THREE.BoxGeometry(0.68, 0.06, 0.5), woodMat);
    floor.position.y = 0.03;
    floor.castShadow = true;
    floor.receiveShadow = true;
    this.group.add(floor);

    const frontWall = new THREE.Mesh(new THREE.BoxGeometry(0.68, 0.28, 0.05), woodMat);
    frontWall.position.set(0, 0.17, 0.225);
    frontWall.castShadow = true;
    this.group.add(frontWall);

    const backWall = new THREE.Mesh(new THREE.BoxGeometry(0.68, 0.28, 0.05), woodMat);
    backWall.position.set(0, 0.17, -0.225);
    backWall.castShadow = true;
    this.group.add(backWall);

    const leftWall = new THREE.Mesh(new THREE.BoxGeometry(0.05, 0.28, 0.4), woodMat);
    leftWall.position.set(-0.315, 0.17, 0);
    leftWall.castShadow = true;
    this.group.add(leftWall);

    const rightWall = new THREE.Mesh(new THREE.BoxGeometry(0.05, 0.28, 0.4), woodMat);
    rightWall.position.set(0.315, 0.17, 0);
    rightWall.castShadow = true;
    this.group.add(rightWall);

    // Brass corner trims
    const cornerGeo = new THREE.BoxGeometry(0.08, 0.3, 0.08);
    for (const sx of [-1, 1]) {
      for (const sz of [-1, 1]) {
        const corner = new THREE.Mesh(cornerGeo, brassMat);
        corner.position.set(sx * 0.32, 0.16, sz * 0.225);
        this.group.add(corner);
      }
    }

    // Front brass keyhole clasp
    const clasp = new THREE.Mesh(new THREE.BoxGeometry(0.14, 0.12, 0.03), brassMat);
    clasp.position.set(0, 0.23, 0.26);
    this.group.add(clasp);

    // Hinged lid
    this.lidPivot.position.set(0, 0.31, -0.25);
    const lid = new THREE.Mesh(new THREE.BoxGeometry(0.7, 0.08, 0.52), woodMat);
    lid.position.set(0, 0.04, 0.25);
    lid.castShadow = true;
    this.lidPivot.add(lid);

    const lidTrim = new THREE.Mesh(new THREE.BoxGeometry(0.72, 0.03, 0.54), brassMat);
    lidTrim.position.set(0, 0.015, 0.25);
    this.lidPivot.add(lidTrim);
    this.group.add(this.lidPivot);

    // Interior glow light
    this.innerLight = new THREE.PointLight(0xffc955, 0, 2.8, 2);
    this.innerLight.position.set(0, 0.28, 0);
    this.group.add(this.innerLight);

    // --- 4 Swappable Interior Item Props ---
    const goldGroup = new THREE.Group();
    const goldMat = new THREE.MeshStandardMaterial({
      color: 0xffcc44,
      emissive: 0x553300,
      roughness: 0.22,
      metalness: 0.9,
    });
    for (let i = 0; i < 7; i++) {
      const coin = new THREE.Mesh(new THREE.CylinderGeometry(0.08, 0.08, 0.03, 14), goldMat);
      coin.position.set((i % 3 - 1) * 0.14, 0.09 + Math.floor(i / 3) * 0.045, ((i * 7) % 3 - 1) * 0.07);
      goldGroup.add(coin);
    }
    const bar = new THREE.Mesh(new THREE.BoxGeometry(0.28, 0.1, 0.13), goldMat);
    bar.position.set(0, 0.14, 0);
    bar.rotation.y = 0.2;
    goldGroup.add(bar);

    const bombGroup = new THREE.Group();
    const bombMat = new THREE.MeshStandardMaterial({
      color: 0x1a1a1d,
      roughness: 0.38,
      metalness: 0.55,
    });
    const sphere = new THREE.Mesh(new THREE.SphereGeometry(0.16, 18, 16), bombMat);
    sphere.position.set(0, 0.2, 0);
    bombGroup.add(sphere);
    const cap = new THREE.Mesh(new THREE.CylinderGeometry(0.05, 0.06, 0.06, 10), brassMat);
    cap.position.set(0, 0.36, 0);
    bombGroup.add(cap);
    const fuse = new THREE.Mesh(
      new THREE.CylinderGeometry(0.015, 0.015, 0.14, 6),
      new THREE.MeshStandardMaterial({ color: 0xc9ab78, roughness: 0.9 })
    );
    fuse.position.set(0.04, 0.43, 0);
    fuse.rotation.z = -0.45;
    bombGroup.add(fuse);
    this.sparkMesh = new THREE.Mesh(
      new THREE.OctahedronGeometry(0.045, 0),
      new THREE.MeshBasicMaterial({ color: 0xff6a1a })
    );
    this.sparkMesh.position.set(0.09, 0.49, 0);
    bombGroup.add(this.sparkMesh);

    const snipeGroup = new THREE.Group();
    const crimsonBrass = new THREE.MeshStandardMaterial({
      color: 0xe84238,
      emissive: 0x450808,
      roughness: 0.25,
      metalness: 0.7,
    });
    const ring = new THREE.Mesh(new THREE.TorusGeometry(0.14, 0.025, 10, 24), crimsonBrass);
    ring.position.set(0, 0.22, 0);
    ring.rotation.x = Math.PI / 2;
    snipeGroup.add(ring);
    const crossH = new THREE.Mesh(new THREE.BoxGeometry(0.34, 0.025, 0.025), crimsonBrass);
    crossH.position.set(0, 0.22, 0);
    const crossV = new THREE.Mesh(new THREE.BoxGeometry(0.025, 0.025, 0.34), crimsonBrass);
    crossV.position.set(0, 0.22, 0);
    snipeGroup.add(crossH, crossV);

    const robinGroup = new THREE.Group();
    const emeraldMat = new THREE.MeshStandardMaterial({
      color: 0x2ec474,
      emissive: 0x0b3b20,
      roughness: 0.3,
      metalness: 0.5,
    });
    const sack = new THREE.Mesh(new THREE.DodecahedronGeometry(0.16, 1), emeraldMat);
    sack.position.set(0, 0.2, 0);
    sack.scale.set(1, 1.15, 0.9);
    robinGroup.add(sack);
    const tie = new THREE.Mesh(new THREE.TorusGeometry(0.08, 0.022, 8, 16), goldMat);
    tie.position.set(0, 0.33, 0);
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
      this.targetLidAngle = -0.42;
    } else {
      this.targetLidAngle = -1.68;
      this.revealPulse = 1.0;
    }
  }

  public update(dt: number, elapsed: number): void {
    const smooth = 1 - Math.exp(-dt * 7.5);
    this.group.position.x = THREE.MathUtils.lerp(this.group.position.x, this.targetPos.x, smooth);
    this.group.position.z = THREE.MathUtils.lerp(this.group.position.z, this.targetPos.z, smooth);

    // Smooth angle lerp
    let diff = this.targetYaw - this.group.rotation.y;
    while (diff > Math.PI) diff -= Math.PI * 2;
    while (diff < -Math.PI) diff += Math.PI * 2;
    this.group.rotation.y += diff * smooth;

    this.currentLidAngle = THREE.MathUtils.lerp(this.currentLidAngle, this.targetLidAngle, 1 - Math.exp(-dt * 9));
    this.lidPivot.rotation.x = this.currentLidAngle;

    const openFactor = Math.min(1, Math.abs(this.currentLidAngle) / 1.2);
    if (this.currentItem === 'GOLD') {
      this.innerLight.color.setHex(0xffc94d);
    } else if (this.currentItem === 'BOMB') {
      this.innerLight.color.setHex(0xff381c);
    } else if (this.currentItem === 'SNIPE') {
      this.innerLight.color.setHex(0xff2e5f);
    } else {
      this.innerLight.color.setHex(0x36e086);
    }

    this.revealPulse = Math.max(0, this.revealPulse - dt * 1.4);
    this.innerLight.intensity = openFactor * (2.6 + Math.sin(elapsed * 9) * 0.45 + this.revealPulse * 2.2);

    // Animate bomb spark & floating special icons
    this.sparkMesh.rotation.y += dt * 12;
    const sparkScale = 0.8 + Math.sin(elapsed * 26) * 0.35;
    this.sparkMesh.scale.setScalar(sparkScale);
    this.itemMeshes.SNIPE.rotation.y = elapsed * 2.2;
    this.itemMeshes.ROBIN_HOOD.position.y = Math.sin(elapsed * 4) * 0.025;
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
      color: 0x3b3f48,
      roughness: 0.28,
      metalness: 0.88,
    });
    const darkMetalMat = new THREE.MeshStandardMaterial({
      color: 0x1c1e24,
      roughness: 0.4,
      metalness: 0.8,
    });
    const gripMat = new THREE.MeshStandardMaterial({
      color: 0x5c341d,
      roughness: 0.65,
      metalness: 0.08,
    });
    const brassMat = new THREE.MeshStandardMaterial({
      color: 0xd9a94e,
      roughness: 0.25,
      metalness: 0.88,
    });

    // Barrel
    const barrel = new THREE.Mesh(new THREE.CylinderGeometry(0.032, 0.036, 0.48, 12), steelMat);
    barrel.rotation.x = Math.PI / 2;
    barrel.position.set(0, 0.11, 0.28);
    barrel.castShadow = true;
    this.group.add(barrel);

    // Frame
    const frame = new THREE.Mesh(new THREE.BoxGeometry(0.065, 0.12, 0.24), steelMat);
    frame.position.set(0, 0.08, -0.02);
    this.group.add(frame);

    // 6-chamber rotating cylinder
    this.cylinder = new THREE.Group();
    this.cylinder.position.set(0, 0.1, 0.01);
    const drum = new THREE.Mesh(new THREE.CylinderGeometry(0.072, 0.072, 0.14, 16), darkMetalMat);
    drum.rotation.x = Math.PI / 2;
    this.cylinder.add(drum);
    for (let i = 0; i < 6; i++) {
      const a = (i / 6) * Math.PI * 2;
      const hole = new THREE.Mesh(new THREE.CylinderGeometry(0.018, 0.018, 0.145, 8), i === 0 ? brassMat : steelMat);
      hole.rotation.x = Math.PI / 2;
      hole.position.set(Math.cos(a) * 0.043, Math.sin(a) * 0.043, 0);
      this.cylinder.add(hole);
    }
    this.group.add(this.cylinder);

    // Wooden handle grip
    const grip = new THREE.Mesh(new THREE.BoxGeometry(0.058, 0.22, 0.095), gripMat);
    grip.position.set(0, -0.05, -0.14);
    grip.rotation.x = 0.34;
    this.group.add(grip);

    // Hammer
    this.hammer = new THREE.Mesh(new THREE.BoxGeometry(0.025, 0.07, 0.04), brassMat);
    this.hammer.position.set(0, 0.16, -0.13);
    this.group.add(this.hammer);

    // Muzzle flash
    this.muzzleFlash = new THREE.Mesh(
      new THREE.OctahedronGeometry(0.14, 0),
      new THREE.MeshBasicMaterial({ color: 0xffa833, transparent: true, opacity: 0.9 })
    );
    this.muzzleFlash.position.set(0, 0.11, 0.56);
    this.muzzleFlash.visible = false;
    this.group.add(this.muzzleFlash);

    this.muzzleLight = new THREE.PointLight(0xff8c24, 0, 5, 2);
    this.muzzleLight.position.set(0, 0.12, 0.56);
    this.group.add(this.muzzleLight);
  }

  public spinCylinder(): void {
    this.cylinderSpinVel = 18;
  }

  public triggerClick(): void {
    this.hammerAngle = -0.65;
    this.recoil = 0.15;
  }

  public triggerBang(): void {
    this.hammerAngle = -0.8;
    this.recoil = 0.75;
    this.flashTimer = 0.18;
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
      this.muzzleFlash.scale.setScalar(0.8 + this.flashTimer * 5);
      this.muzzleLight.intensity = 10 * (this.flashTimer / 0.18);
    } else {
      this.muzzleFlash.visible = false;
      this.muzzleLight.intensity = 0;
    }
  }
}

export class ChipStack3D {
  public readonly group = new THREE.Group();
  private readonly chipMeshes: THREE.Mesh[] = [];
  private readonly chipGeo = new THREE.CylinderGeometry(0.11, 0.11, 0.028, 18);
  private readonly mats: THREE.MeshStandardMaterial[];

  constructor(crestTexture?: THREE.Texture) {
    this.mats = [
      new THREE.MeshStandardMaterial({ color: 0xb8292f, roughness: 0.4, metalness: 0.2 }),
      new THREE.MeshStandardMaterial({ color: 0xd9a13b, roughness: 0.3, metalness: 0.65, map: crestTexture ?? null }),
      new THREE.MeshStandardMaterial({ color: 0x252832, roughness: 0.42, metalness: 0.25 }),
    ];

    // Pre-create up to 24 chips across 3 neat stacks
    for (let i = 0; i < 24; i++) {
      const stackIdx = Math.floor(i / 8);
      const level = i % 8;
      const mesh = new THREE.Mesh(this.chipGeo, this.mats[stackIdx % this.mats.length]);
      const angle = (stackIdx - 1) * 0.95;
      mesh.position.set(Math.sin(angle) * 0.24, 0.014 + level * 0.03, Math.cos(angle) * 0.12 - 0.1);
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
