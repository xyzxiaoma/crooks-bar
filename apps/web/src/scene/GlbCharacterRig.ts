import * as THREE from 'three';
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';
import type { CharacterId } from '@crooks-bar/game-core';

export type CharacterMood = 'idle' | 'peek' | 'slam' | 'shiver' | 'smug' | 'dead';

const sharedLoader = new GLTFLoader();

function enhanceModelMaterials(root: THREE.Object3D): void {
  root.traverse((obj) => {
    if (obj instanceof THREE.Mesh) {
      obj.castShadow = true;
      obj.receiveShadow = true;
      const mats = Array.isArray(obj.material) ? obj.material : [obj.material];
      for (const m of mats) {
        if (m instanceof THREE.MeshStandardMaterial || m instanceof THREE.MeshPhysicalMaterial) {
          m.envMapIntensity = 1.25;
          // Ensure painted character textures aren't overly plastic/glossy or pitch black
          if (m.roughness < 0.35) m.roughness = 0.55;
          if (m.metalness > 0.5) m.metalness = 0.25;
          m.needsUpdate = true;
        }
      }
    }
  });
}

function normalizeBustToSeat(model: THREE.Object3D, targetHeight: number): void {
  const box = new THREE.Box3().setFromObject(model);
  const size = new THREE.Vector3();
  const center = new THREE.Vector3();
  box.getSize(size);
  box.getCenter(center);

  const maxDim = Math.max(size.y, 0.001);
  const scale = targetHeight / maxDim;
  model.scale.setScalar(scale);

  // Recompute after scaling so bottom-center rests cleanly at local (0, 0, 0)
  const scaledBox = new THREE.Box3().setFromObject(model);
  const scaledCenter = new THREE.Vector3();
  scaledBox.getCenter(scaledCenter);
  model.position.x -= scaledCenter.x;
  model.position.z -= scaledCenter.z;
  model.position.y -= scaledBox.min.y;
}

/**
 * High-craft 3D character rig backed by a sculpted GLB bust mesh + wooden tavern chair
 * and expressive Liar's Bar squash/stretch, lean-in, head-tracking, shiver, and death collapse!
 */
export class GlbCharacterRig {
  public readonly root = new THREE.Group();
  public readonly characterId: CharacterId;
  private readonly animPivot = new THREE.Group();
  private readonly modelHolder = new THREE.Group();
  private readonly chairGroup = new THREE.Group();
  private readonly rimLight: THREE.PointLight;

  private mood: CharacterMood = 'idle';
  private moodTimer = 0;
  private lookTarget = new THREE.Vector3(0, 1.15, 0);
  private currentStretch = 1;
  private deadProgress = 0;
  private phaseOffset = Math.random() * Math.PI * 2;
  private headHeight = 1.62;

  constructor(characterId: CharacterId, woodMat: THREE.Material) {
    this.characterId = characterId;

    // Build a classy vintage mahogany saloon chair behind each crook
    this.buildChair(woodMat);
    this.root.add(this.chairGroup);

    // Character sits cleanly at chest/table level
    this.animPivot.position.set(0, 0.72, 0.08);
    this.animPivot.add(this.modelHolder);
    this.root.add(this.animPivot);

    // Subtle dedicated warm rim/face light so each crook's 3D sculpt pops cleanly!
    const accentHex =
      characterId === 'don-porky'
        ? 0xffbd66
        : characterId === 'clucky'
          ? 0xff9e66
          : characterId === 'madame-foxy'
            ? 0xff8a7a
            : 0xffcc88;
    this.rimLight = new THREE.PointLight(accentHex, 2.2, 2.6, 1.5);
    this.rimLight.position.set(0, 1.85, 0.75);
    this.root.add(this.rimLight);

    this.loadGlb(`/assets/models/${characterId}.glb`);
  }

  private buildChair(woodMat: THREE.Material): void {
    const leatherMat = new THREE.MeshStandardMaterial({
      color: 0x3b1814,
      roughness: 0.62,
      metalness: 0.08,
    });
    // Backrest posts
    for (const sx of [-0.28, 0.28]) {
      const post = new THREE.Mesh(new THREE.CylinderGeometry(0.03, 0.034, 1.38, 10), woodMat);
      post.position.set(sx, 0.72, -0.34);
      post.castShadow = true;
      this.chairGroup.add(post);
    }
    // Curved top rail
    const topRail = new THREE.Mesh(new THREE.BoxGeometry(0.66, 0.12, 0.07), woodMat);
    topRail.position.set(0, 1.38, -0.34);
    this.chairGroup.add(topRail);

    // Tufted crimson leather cushion back
    const cushion = new THREE.Mesh(new THREE.BoxGeometry(0.52, 0.56, 0.08), leatherMat);
    cushion.position.set(0, 1.02, -0.32);
    this.chairGroup.add(cushion);
  }

  private loadGlb(url: string): void {
    sharedLoader.load(
      url,
      (gltf) => {
        const model = gltf.scene;
        enhanceModelMaterials(model);
        // Scale bust to rich Liar's Bar proportions (height ~0.96m above waist)
        const targetHeight =
          this.characterId === 'clucky'
            ? 1.04
            : this.characterId === 'don-porky'
              ? 0.98
              : 0.96;
        normalizeBustToSeat(model, targetHeight);
        this.headHeight = 0.72 + targetHeight * 0.88;
        this.modelHolder.clear();
        this.modelHolder.add(model);
      },
      undefined,
      (err) => {
        console.warn(`Failed to load GLB ${url}:`, err);
      }
    );
  }

  public setLookTarget(worldPos: THREE.Vector3): void {
    this.lookTarget.copy(worldPos);
  }

  public setMood(mood: CharacterMood, duration = 2.0): void {
    this.mood = mood;
    this.moodTimer = mood === 'dead' || mood === 'idle' ? 0 : duration;
  }

  public getHeadWorldPosition(out = new THREE.Vector3()): THREE.Vector3 {
    out.set(0, this.headHeight + 0.16, 0.1);
    this.root.localToWorld(out);
    return out;
  }

  public update(dt: number, elapsed: number): void {
    if (this.moodTimer > 0 && this.mood !== 'dead') {
      this.moodTimer -= dt;
      if (this.moodTimer <= 0) {
        this.mood = 'idle';
      }
    }

    if (this.mood === 'dead') {
      this.deadProgress = Math.min(1, this.deadProgress + dt * 2.5);
      this.animPivot.rotation.x = THREE.MathUtils.lerp(0, 1.08, this.deadProgress);
      this.animPivot.rotation.z = THREE.MathUtils.lerp(0, 0.22, this.deadProgress);
      this.animPivot.position.y = THREE.MathUtils.lerp(0.72, 0.42, this.deadProgress);
      this.rimLight.intensity = THREE.MathUtils.lerp(2.2, 0.2, this.deadProgress);
      return;
    }

    const breath = Math.sin(elapsed * 2.1 + this.phaseOffset) * 0.018;
    const sway = Math.cos(elapsed * 1.3 + this.phaseOffset) * 0.025;

    let targetLeanX = 0.02;
    let targetRollZ = sway;
    let targetPosY = 0.72 + breath;
    let targetStretch = 1.0;

    if (this.mood === 'peek') {
      targetLeanX = 0.24;
      targetStretch = this.characterId === 'clucky' ? 1.24 : 1.1;
    } else if (this.mood === 'slam') {
      targetLeanX = 0.22;
      targetPosY = 0.66;
      targetStretch = 0.94;
    } else if (this.mood === 'shiver') {
      targetLeanX = -0.06;
      targetRollZ = Math.sin(elapsed * 44) * 0.075;
      targetStretch = this.characterId === 'clucky' ? 1.14 : 1.03;
    } else if (this.mood === 'smug') {
      targetLeanX = -0.08;
      targetRollZ = Math.sin(elapsed * 6) * 0.06;
    }

    const smooth = 1 - Math.exp(-dt * 8);
    this.animPivot.rotation.x = THREE.MathUtils.lerp(this.animPivot.rotation.x, targetLeanX, smooth);
    this.animPivot.rotation.z = THREE.MathUtils.lerp(this.animPivot.rotation.z, targetRollZ, smooth);
    this.animPivot.position.y = THREE.MathUtils.lerp(this.animPivot.position.y, targetPosY, smooth);

    this.currentStretch = THREE.MathUtils.lerp(this.currentStretch, targetStretch, smooth);
    this.modelHolder.scale.set(
      1 / Math.sqrt(this.currentStretch),
      this.currentStretch,
      1 / Math.sqrt(this.currentStretch)
    );

    // Smooth Liar's Bar look-at yaw tracking toward active speaker/box
    const localTarget = this.root.worldToLocal(this.lookTarget.clone());
    const desiredYaw = THREE.MathUtils.clamp(Math.atan2(localTarget.x, localTarget.z), -0.68, 0.68);
    this.animPivot.rotation.y = THREE.MathUtils.lerp(this.animPivot.rotation.y, desiredYaw, 1 - Math.exp(-dt * 5.2));
  }
}

export class LandlordOwlGlbRig {
  public readonly root = new THREE.Group();
  private readonly modelHolder = new THREE.Group();
  private readonly spotlight: THREE.PointLight;
  private activeRentMode = false;

  constructor() {
    this.root.add(this.modelHolder);
    this.spotlight = new THREE.PointLight(0xffb84d, 1.4, 3.8, 1.5);
    this.spotlight.position.set(0, 1.4, 0.95);
    this.root.add(this.spotlight);

    sharedLoader.load(
      '/assets/models/landlord-owl.glb',
      (gltf) => {
        const model = gltf.scene;
        enhanceModelMaterials(model);
        normalizeBustToSeat(model, 1.08);
        this.modelHolder.clear();
        this.modelHolder.add(model);
      },
      undefined,
      (err) => console.warn('Failed to load Landlord Owl GLB:', err)
    );
  }

  public setRentMode(active: boolean): void {
    this.activeRentMode = active;
  }

  public update(dt: number, elapsed: number): void {
    // Creepy-funny 180-degree owl swivel on Rent Night!
    const targetYaw = this.activeRentMode ? 0 : Math.PI * 0.78;
    const targetTilt = this.activeRentMode ? Math.sin(elapsed * 2.6) * 0.08 : 0.02;
    this.modelHolder.rotation.y = THREE.MathUtils.lerp(this.modelHolder.rotation.y, targetYaw, 1 - Math.exp(-dt * 4.2));
    this.modelHolder.rotation.z = THREE.MathUtils.lerp(this.modelHolder.rotation.z, targetTilt, 1 - Math.exp(-dt * 5));
    this.spotlight.intensity = THREE.MathUtils.lerp(this.spotlight.intensity, this.activeRentMode ? 5.5 : 1.4, dt * 4);
  }
}
