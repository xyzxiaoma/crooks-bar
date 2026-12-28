import * as THREE from 'three';
import type { CharacterId } from '@crooks-bar/game-core';

export type CharacterMood = 'idle' | 'peek' | 'slam' | 'shiver' | 'smug' | 'dead';

export class CharacterRig {
  public readonly root = new THREE.Group();
  public readonly characterId: CharacterId;
  private readonly torso = new THREE.Group();
  private readonly neckPivot = new THREE.Group();
  private readonly headGroup = new THREE.Group();
  private readonly rightArm = new THREE.Group();
  private readonly leftArm = new THREE.Group();
  private readonly specialParts: {
    glasses?: THREE.Group;
    comb?: THREE.Group;
    leftEar?: THREE.Object3D;
    rightEar?: THREE.Object3D;
    leftPupil?: THREE.Object3D;
    rightPupil?: THREE.Object3D;
    fedora?: THREE.Object3D;
    cigarEmber?: THREE.Mesh;
  } = {};

  private mood: CharacterMood = 'idle';
  private moodTimer = 0;
  private lookTarget = new THREE.Vector3(0, 1.1, 0);
  private currentNeckStretch = 1;
  private deadProgress = 0;
  private phaseOffset = Math.random() * Math.PI * 2;

  constructor(characterId: CharacterId) {
    this.characterId = characterId;
    this.buildSuitBody(characterId);
    this.neckPivot.position.set(0, 1.24, 0);
    this.torso.add(this.neckPivot);

    this.headGroup.position.set(0, 0.16, 0);
    this.neckPivot.add(this.headGroup);
    this.buildCharacterHead(characterId);

    this.root.add(this.torso);
  }

  private buildSuitBody(id: CharacterId): void {
    const suitColors: Record<CharacterId, number> = {
      'don-porky': 0x24262e,
      clucky: 0x6b4726,
      'madame-foxy': 0x61192a,
      'deadpan-shiba': 0x8a795c,
    };
    const tieColors: Record<CharacterId, number> = {
      'don-porky': 0x7a1c24,
      clucky: 0xc92c28,
      'madame-foxy': 0xd8a84e,
      'deadpan-shiba': 0x262123,
    };

    const suitMat = new THREE.MeshStandardMaterial({
      color: suitColors[id],
      roughness: 0.78,
      metalness: 0.08,
    });
    const shirtMat = new THREE.MeshStandardMaterial({ color: 0xe6dec8, roughness: 0.85 });
    const tieMat = new THREE.MeshStandardMaterial({ color: tieColors[id], roughness: 0.55 });

    const widthScale = id === 'don-porky' ? 1.28 : id === 'clucky' ? 0.78 : id === 'madame-foxy' ? 0.88 : 1.0;

    // Broad stylized shoulders & torso
    const chest = new THREE.Mesh(
      new THREE.CylinderGeometry(0.46 * widthScale, 0.36 * widthScale, 0.88, 12),
      suitMat
    );
    chest.position.y = 0.78;
    chest.castShadow = true;
    chest.receiveShadow = true;
    this.torso.add(chest);

    // Shirt V-front
    const shirt = new THREE.Mesh(new THREE.BoxGeometry(0.24, 0.42, 0.12), shirtMat);
    shirt.position.set(0, 0.96, 0.34 * widthScale);
    this.torso.add(shirt);

    // Tie or bow tie
    if (id === 'clucky') {
      const bowL = new THREE.Mesh(new THREE.ConeGeometry(0.08, 0.16, 4), tieMat);
      bowL.rotation.z = -Math.PI / 2;
      bowL.position.set(-0.08, 1.12, 0.4 * widthScale);
      const bowR = new THREE.Mesh(new THREE.ConeGeometry(0.08, 0.16, 4), tieMat);
      bowR.rotation.z = Math.PI / 2;
      bowR.position.set(0.08, 1.12, 0.4 * widthScale);
      this.torso.add(bowL, bowR);
    } else if (id === 'madame-foxy') {
      // Fur shawl trim
      const shawl = new THREE.Mesh(
        new THREE.TorusGeometry(0.32, 0.085, 10, 18),
        new THREE.MeshStandardMaterial({ color: 0x2d1812, roughness: 0.92 })
      );
      shawl.rotation.x = Math.PI / 2;
      shawl.position.set(0, 1.18, 0.02);
      this.torso.add(shawl);
    } else {
      const tie = new THREE.Mesh(new THREE.BoxGeometry(0.09, 0.38, 0.04), tieMat);
      tie.position.set(0, 0.92, 0.41 * widthScale);
      this.torso.add(tie);
    }

    // Arms resting near table edge
    const armGeo = new THREE.CylinderGeometry(0.11, 0.095, 0.65, 10);
    const lArmMesh = new THREE.Mesh(armGeo, suitMat);
    lArmMesh.position.set(0, -0.22, 0.2);
    lArmMesh.rotation.x = -0.85;
    this.leftArm.position.set(-0.48 * widthScale, 1.02, 0.05);
    this.leftArm.add(lArmMesh);

    const rArmMesh = new THREE.Mesh(armGeo, suitMat);
    rArmMesh.position.set(0, -0.22, 0.2);
    rArmMesh.rotation.x = -0.85;
    this.rightArm.position.set(0.48 * widthScale, 1.02, 0.05);
    this.rightArm.add(rArmMesh);

    this.torso.add(this.leftArm, this.rightArm);
  }

  private buildCharacterHead(id: CharacterId): void {
    const neckMat = new THREE.MeshStandardMaterial({
      color:
        id === 'don-porky'
          ? 0x353237
          : id === 'clucky'
            ? 0xe9ddc7
            : id === 'madame-foxy'
              ? 0xc44f22
              : 0xd98c45,
      roughness: 0.85,
    });
    const neckHeight = id === 'clucky' ? 0.36 : 0.2;
    const neck = new THREE.Mesh(
      new THREE.CylinderGeometry(id === 'clucky' ? 0.08 : 0.14, 0.14, neckHeight, 10),
      neckMat
    );
    neck.position.y = neckHeight * 0.4;
    this.neckPivot.add(neck);
    this.headGroup.position.y = neckHeight + 0.12;

    if (id === 'don-porky') this.buildDonPorkyHead();
    else if (id === 'clucky') this.buildCluckyHead();
    else if (id === 'madame-foxy') this.buildMadameFoxyHead();
    else this.buildDeadpanShibaHead();
  }

  private buildDonPorkyHead(): void {
    const furMat = new THREE.MeshStandardMaterial({ color: 0x343138, roughness: 0.88 });
    const snoutMat = new THREE.MeshStandardMaterial({ color: 0x996b6e, roughness: 0.72 });
    const goldMat = new THREE.MeshStandardMaterial({ color: 0xffcb3d, roughness: 0.2, metalness: 0.95 });
    const ivoryMat = new THREE.MeshStandardMaterial({ color: 0xf4ead2, roughness: 0.4 });
    const darkMat = new THREE.MeshStandardMaterial({ color: 0x111114, roughness: 0.25, metalness: 0.5 });

    // Chunky boar skull
    const head = new THREE.Mesh(new THREE.SphereGeometry(0.34, 16, 14), furMat);
    head.scale.set(1.12, 1.0, 1.08);
    head.castShadow = true;
    this.headGroup.add(head);

    // Big pig snout
    const snout = new THREE.Mesh(new THREE.CylinderGeometry(0.14, 0.17, 0.24, 14), snoutMat);
    snout.rotation.x = Math.PI / 2;
    snout.position.set(0, -0.04, 0.32);
    this.headGroup.add(snout);

    for (const sx of [-0.055, 0.055]) {
      const nostril = new THREE.Mesh(new THREE.SphereGeometry(0.032, 8, 8), darkMat);
      nostril.position.set(sx, -0.04, 0.44);
      this.headGroup.add(nostril);
    }

    // Ivory tusk left + 24K GOLD TOOTH right!
    const tuskL = new THREE.Mesh(new THREE.ConeGeometry(0.038, 0.16, 8), ivoryMat);
    tuskL.position.set(-0.14, -0.1, 0.34);
    tuskL.rotation.z = 0.35;
    const goldTooth = new THREE.Mesh(new THREE.ConeGeometry(0.044, 0.17, 8), goldMat);
    goldTooth.position.set(0.14, -0.1, 0.35);
    goldTooth.rotation.z = -0.35;
    this.headGroup.add(tuskL, goldTooth);

    // Pointed boar ears
    for (const sx of [-1, 1]) {
      const ear = new THREE.Mesh(new THREE.ConeGeometry(0.1, 0.22, 6), furMat);
      ear.position.set(sx * 0.28, 0.26, -0.02);
      ear.rotation.z = -sx * 0.42;
      this.headGroup.add(ear);
    }

    // Crooked round mafia sunglasses
    const glasses = new THREE.Group();
    glasses.position.set(0, 0.09, 0.32);
    glasses.rotation.z = -0.08;
    const lensMat = new THREE.MeshStandardMaterial({ color: 0x0b0b0e, roughness: 0.12, metalness: 0.85 });
    for (const sx of [-0.11, 0.11]) {
      const lens = new THREE.Mesh(new THREE.CylinderGeometry(0.085, 0.085, 0.02, 16), lensMat);
      lens.rotation.x = Math.PI / 2;
      lens.position.x = sx;
      const rim = new THREE.Mesh(new THREE.TorusGeometry(0.085, 0.012, 8, 16), goldMat);
      rim.position.x = sx;
      glasses.add(lens, rim);
    }
    const bridge = new THREE.Mesh(new THREE.BoxGeometry(0.08, 0.015, 0.015), goldMat);
    glasses.add(bridge);
    this.headGroup.add(glasses);
    this.specialParts.glasses = glasses;

    // Thick cigar with glowing ember
    const cigar = new THREE.Mesh(
      new THREE.CylinderGeometry(0.028, 0.025, 0.26, 10),
      new THREE.MeshStandardMaterial({ color: 0x613a1c, roughness: 0.9 })
    );
    cigar.rotation.x = Math.PI / 2;
    cigar.rotation.z = -0.25;
    cigar.position.set(0.12, -0.14, 0.44);
    this.headGroup.add(cigar);

    const ember = new THREE.Mesh(
      new THREE.SphereGeometry(0.03, 8, 8),
      new THREE.MeshBasicMaterial({ color: 0xff5a18 })
    );
    ember.position.set(0.15, -0.14, 0.57);
    this.headGroup.add(ember);
    this.specialParts.cigarEmber = ember;
  }

  private buildCluckyHead(): void {
    const featherMat = new THREE.MeshStandardMaterial({ color: 0xefe2ca, roughness: 0.85 });
    const combMat = new THREE.MeshStandardMaterial({ color: 0xd92626, roughness: 0.5 });
    const beakMat = new THREE.MeshStandardMaterial({ color: 0xefa524, roughness: 0.45 });
    const brassMat = new THREE.MeshStandardMaterial({ color: 0xd9a848, roughness: 0.28, metalness: 0.85 });
    const eyeWhiteMat = new THREE.MeshStandardMaterial({ color: 0xffffff, roughness: 0.2 });
    const pupilMat = new THREE.MeshBasicMaterial({ color: 0x101014 });

    // Skinny rooster head
    const head = new THREE.Mesh(new THREE.SphereGeometry(0.24, 14, 12), featherMat);
    head.scale.set(0.92, 1.15, 1.0);
    head.castShadow = true;
    this.headGroup.add(head);

    // Giant lopsided crimson mohawk comb!
    const comb = new THREE.Group();
    comb.position.set(0, 0.24, 0.02);
    comb.rotation.z = 0.16;
    for (let i = 0; i < 4; i++) {
      const lobe = new THREE.Mesh(new THREE.SphereGeometry(0.085 - i * 0.01, 10, 10), combMat);
      lobe.scale.set(0.55, 1.5, 0.95);
      lobe.position.set(0, 0.07 + (i === 1 ? 0.05 : 0), 0.1 - i * 0.09);
      comb.add(lobe);
    }
    this.headGroup.add(comb);
    this.specialParts.comb = comb;

    // Beak & wattles
    const beak = new THREE.Mesh(new THREE.ConeGeometry(0.08, 0.26, 8), beakMat);
    beak.rotation.x = Math.PI / 2 + 0.14;
    beak.position.set(0, -0.04, 0.28);
    this.headGroup.add(beak);

    for (const sx of [-0.055, 0.055]) {
      const wattle = new THREE.Mesh(new THREE.SphereGeometry(0.055, 8, 8), combMat);
      wattle.scale.set(0.7, 1.4, 0.7);
      wattle.position.set(sx, -0.18, 0.18);
      this.headGroup.add(wattle);
    }

    // Mismatched crazy wide eyes behind thick bottle-bottom spectacles!
    const glasses = new THREE.Group();
    glasses.position.set(0, 0.06, 0.22);
    const eyeSizes = [0.09, 0.115]; // Deliberately mismatched for unhinged comedy!
    [-0.1, 0.1].forEach((x, idx) => {
      const sz = eyeSizes[idx];
      const sclera = new THREE.Mesh(new THREE.SphereGeometry(sz, 12, 12), eyeWhiteMat);
      sclera.position.set(x, 0, -0.02);
      const pupil = new THREE.Mesh(new THREE.SphereGeometry(sz * 0.34, 10, 10), pupilMat);
      pupil.position.set(x + (idx === 0 ? 0.01 : -0.01), idx === 0 ? -0.01 : 0.015, sz * 0.82);
      const rim = new THREE.Mesh(new THREE.TorusGeometry(sz + 0.012, 0.014, 8, 18), brassMat);
      rim.position.set(x, 0, 0.04);
      glasses.add(sclera, pupil, rim);
      if (idx === 0) this.specialParts.leftPupil = pupil;
      else this.specialParts.rightPupil = pupil;
    });
    this.headGroup.add(glasses);
    this.specialParts.glasses = glasses;
  }

  private buildMadameFoxyHead(): void {
    const foxMat = new THREE.MeshStandardMaterial({ color: 0xc94f22, roughness: 0.78 });
    const creamMat = new THREE.MeshStandardMaterial({ color: 0xf4e5cf, roughness: 0.85 });
    const hatMat = new THREE.MeshStandardMaterial({ color: 0x161418, roughness: 0.65 });
    const amberMat = new THREE.MeshBasicMaterial({ color: 0xf0ad2e });
    const darkMat = new THREE.MeshBasicMaterial({ color: 0x111114 });

    // Sleek fox skull
    const head = new THREE.Mesh(new THREE.SphereGeometry(0.26, 16, 14), foxMat);
    head.scale.set(1.06, 0.96, 1.05);
    head.castShadow = true;
    this.headGroup.add(head);

    // Pointed muzzle
    const snout = new THREE.Mesh(new THREE.ConeGeometry(0.11, 0.32, 10), foxMat);
    snout.rotation.x = Math.PI / 2;
    snout.position.set(0, -0.05, 0.32);
    this.headGroup.add(snout);

    const cheek = new THREE.Mesh(new THREE.SphereGeometry(0.18, 12, 10), creamMat);
    cheek.scale.set(1.25, 0.6, 0.85);
    cheek.position.set(0, -0.1, 0.14);
    this.headGroup.add(cheek);

    const nose = new THREE.Mesh(new THREE.SphereGeometry(0.036, 8, 8), darkMat);
    nose.position.set(0, -0.04, 0.47);
    this.headGroup.add(nose);

    // Tall pointed fox ears (can flatten into airplane ears when terrified!)
    const earGeo = new THREE.ConeGeometry(0.095, 0.32, 6);
    const leftEar = new THREE.Mesh(earGeo, foxMat);
    leftEar.position.set(-0.2, 0.31, -0.02);
    leftEar.rotation.z = 0.24;
    const rightEar = new THREE.Mesh(earGeo, foxMat);
    rightEar.position.set(0.2, 0.31, -0.02);
    rightEar.rotation.z = -0.24;
    this.headGroup.add(leftEar, rightEar);
    this.specialParts.leftEar = leftEar;
    this.specialParts.rightEar = rightEar;

    // Jaunty 1920s tilted pillbox hat
    const hat = new THREE.Mesh(new THREE.CylinderGeometry(0.15, 0.16, 0.1, 16), hatMat);
    hat.position.set(-0.04, 0.27, 0.04);
    hat.rotation.z = 0.22;
    this.headGroup.add(hat);

    // Sly amber eyes
    for (const sx of [-0.1, 0.1]) {
      const eye = new THREE.Mesh(new THREE.SphereGeometry(0.045, 10, 10), amberMat);
      eye.scale.set(1.2, 0.65, 0.6);
      eye.position.set(sx, 0.05, 0.23);
      const pupil = new THREE.Mesh(new THREE.SphereGeometry(0.02, 8, 8), darkMat);
      pupil.position.set(sx, 0.05, 0.26);
      this.headGroup.add(eye, pupil);
    }

    // Long cigarette holder
    const holder = new THREE.Mesh(new THREE.CylinderGeometry(0.01, 0.012, 0.34, 8), hatMat);
    holder.rotation.x = Math.PI / 2 - 0.18;
    holder.rotation.z = 0.28;
    holder.position.set(-0.14, -0.1, 0.42);
    this.headGroup.add(holder);
  }

  private buildDeadpanShibaHead(): void {
    const gingerMat = new THREE.MeshStandardMaterial({ color: 0xd98a3c, roughness: 0.85 });
    const creamMat = new THREE.MeshStandardMaterial({ color: 0xf7ecd7, roughness: 0.88 });
    const fedoraMat = new THREE.MeshStandardMaterial({ color: 0x26252b, roughness: 0.72 });
    const pipeMat = new THREE.MeshStandardMaterial({ color: 0x5c3318, roughness: 0.5 });
    const eyeWhiteMat = new THREE.MeshStandardMaterial({ color: 0xffffff, roughness: 0.2 });
    const darkMat = new THREE.MeshBasicMaterial({ color: 0x111114 });

    // Round fluffy Shiba Inu face
    const head = new THREE.Mesh(new THREE.SphereGeometry(0.31, 16, 14), gingerMat);
    head.scale.set(1.12, 0.96, 1.0);
    head.castShadow = true;
    this.headGroup.add(head);

    const cheeks = new THREE.Mesh(new THREE.SphereGeometry(0.24, 14, 12), creamMat);
    cheeks.scale.set(1.2, 0.72, 0.9);
    cheeks.position.set(0, -0.09, 0.12);
    this.headGroup.add(cheeks);

    const muzzle = new THREE.Mesh(new THREE.BoxGeometry(0.16, 0.12, 0.18), creamMat);
    muzzle.position.set(0, -0.07, 0.29);
    this.headGroup.add(muzzle);

    const nose = new THREE.Mesh(new THREE.SphereGeometry(0.042, 8, 8), darkMat);
    nose.position.set(0, -0.03, 0.39);
    this.headGroup.add(nose);

    // Triangular Shiba ears
    for (const sx of [-1, 1]) {
      const ear = new THREE.Mesh(new THREE.ConeGeometry(0.09, 0.2, 6), gingerMat);
      ear.position.set(sx * 0.23, 0.26, -0.02);
      ear.rotation.z = -sx * 0.25;
      this.headGroup.add(ear);
    }

    // Battered detective fedora
    const fedora = new THREE.Group();
    fedora.position.set(0, 0.26, 0.02);
    fedora.rotation.x = 0.08;
    const brim = new THREE.Mesh(new THREE.CylinderGeometry(0.42, 0.44, 0.03, 20), fedoraMat);
    const crown = new THREE.Mesh(new THREE.CylinderGeometry(0.24, 0.28, 0.18, 16), fedoraMat);
    crown.position.y = 0.1;
    fedora.add(brim, crown);
    this.headGroup.add(fedora);
    this.specialParts.fedora = fedora;

    // Iconic Doge Side-Eye deadpan eyes!
    [-0.11, 0.11].forEach((x, idx) => {
      const sclera = new THREE.Mesh(new THREE.SphereGeometry(0.05, 10, 10), eyeWhiteMat);
      sclera.scale.set(1.2, 0.65, 0.55);
      sclera.position.set(x, 0.05, 0.28);
      const pupil = new THREE.Mesh(new THREE.SphereGeometry(0.026, 8, 8), darkMat);
      pupil.position.set(x + 0.02, 0.05, 0.305); // Side-eye offset!
      this.headGroup.add(sclera, pupil);
      if (idx === 0) this.specialParts.leftPupil = pupil;
      else this.specialParts.rightPupil = pupil;
    });

    // Classic curved wooden pipe
    const stem = new THREE.Mesh(new THREE.CylinderGeometry(0.012, 0.012, 0.24, 8), darkMat);
    stem.rotation.x = Math.PI / 2 + 0.15;
    stem.rotation.z = 0.3;
    stem.position.set(-0.12, -0.12, 0.4);
    const bowl = new THREE.Mesh(new THREE.CylinderGeometry(0.045, 0.036, 0.1, 10), pipeMat);
    bowl.position.set(-0.18, -0.1, 0.51);
    this.headGroup.add(stem, bowl);
  }

  public setLookTarget(worldPos: THREE.Vector3): void {
    this.lookTarget.copy(worldPos);
  }

  public setMood(mood: CharacterMood, duration = 2.0): void {
    this.mood = mood;
    this.moodTimer = mood === 'dead' || mood === 'idle' ? 0 : duration;
  }

  public getHeadWorldPosition(out = new THREE.Vector3()): THREE.Vector3 {
    this.headGroup.getWorldPosition(out);
    out.y += 0.42;
    return out;
  }

  public update(dt: number, elapsed: number): void {
    if (this.moodTimer > 0 && this.mood !== 'dead') {
      this.moodTimer -= dt;
      if (this.moodTimer <= 0) {
        this.mood = 'idle';
      }
    }

    // Handle death collapse onto the table!
    if (this.mood === 'dead') {
      this.deadProgress = Math.min(1, this.deadProgress + dt * 2.4);
      this.torso.rotation.x = THREE.MathUtils.lerp(0, 1.12, this.deadProgress);
      this.torso.rotation.z = THREE.MathUtils.lerp(0, 0.26, this.deadProgress);
      this.torso.position.y = THREE.MathUtils.lerp(0, -0.22, this.deadProgress);
      return;
    }

    // Subtle idle breathing + comedic slam/shiver torso motion
    const breath = Math.sin(elapsed * 2.2 + this.phaseOffset) * 0.022;
    let targetTorsoX = 0;
    let targetTorsoY = breath;

    if (this.mood === 'slam') {
      targetTorsoX = 0.24;
      targetTorsoY = -0.06;
    } else if (this.mood === 'peek') {
      targetTorsoX = 0.28;
    } else if (this.mood === 'shiver') {
      targetTorsoX = -0.05;
      this.torso.rotation.z = Math.sin(elapsed * 42) * 0.065;
    } else {
      this.torso.rotation.z = THREE.MathUtils.lerp(this.torso.rotation.z, 0, dt * 6);
    }

    this.torso.rotation.x = THREE.MathUtils.lerp(this.torso.rotation.x, targetTorsoX, 1 - Math.exp(-dt * 8));
    this.torso.position.y = THREE.MathUtils.lerp(this.torso.position.y, targetTorsoY, 1 - Math.exp(-dt * 8));

    // Liar's Bar signature NECK STRETCH! (Clucky stretches absurdly far!)
    const targetStretch =
      this.mood === 'peek'
        ? this.characterId === 'clucky'
          ? 1.75
          : 1.24
        : this.mood === 'shiver' && this.characterId === 'clucky'
          ? 1.38
          : 1.0;
    this.currentNeckStretch = THREE.MathUtils.lerp(this.currentNeckStretch, targetStretch, 1 - Math.exp(-dt * 7));
    this.neckPivot.scale.y = this.currentNeckStretch;

    // Head-tracking IK toward lookTarget
    const localTarget = this.root.worldToLocal(this.lookTarget.clone());
    const desiredYaw = THREE.MathUtils.clamp(Math.atan2(localTarget.x, localTarget.z), -0.95, 0.95);
    const desiredPitch = THREE.MathUtils.clamp(-Math.atan2(localTarget.y - 1.5, Math.hypot(localTarget.x, localTarget.z) + 0.1), -0.35, 0.4);

    this.neckPivot.rotation.y = THREE.MathUtils.lerp(this.neckPivot.rotation.y, desiredYaw, 1 - Math.exp(-dt * 6));
    this.headGroup.rotation.x = THREE.MathUtils.lerp(this.headGroup.rotation.x, desiredPitch, 1 - Math.exp(-dt * 6));

    // Character-specific comedy micro-animations!
    if (this.characterId === 'don-porky' && this.specialParts.glasses) {
      const targetTilt = this.mood === 'slam' || this.mood === 'shiver' ? -0.34 : -0.08;
      this.specialParts.glasses.rotation.z = THREE.MathUtils.lerp(this.specialParts.glasses.rotation.z, targetTilt, dt * 8);
      if (this.specialParts.cigarEmber) {
        const glow = 0.85 + Math.sin(elapsed * 8) * 0.25;
        this.specialParts.cigarEmber.scale.setScalar(glow);
      }
    }

    if (this.characterId === 'clucky' && this.specialParts.comb) {
      const jitter = this.mood === 'shiver' || this.mood === 'peek' ? 0.24 : 0.05;
      this.specialParts.comb.rotation.z = 0.16 + Math.sin(elapsed * 22) * jitter;
    }

    if (this.characterId === 'madame-foxy' && this.specialParts.leftEar && this.specialParts.rightEar) {
      // Airplane ears when shivering with the revolver!
      const earSpread = this.mood === 'shiver' ? 1.15 : 0.24;
      this.specialParts.leftEar.rotation.z = THREE.MathUtils.lerp(this.specialParts.leftEar.rotation.z, earSpread, dt * 8);
      this.specialParts.rightEar.rotation.z = THREE.MathUtils.lerp(this.specialParts.rightEar.rotation.z, -earSpread, dt * 8);
    }

    if (this.characterId === 'deadpan-shiba') {
      if (this.specialParts.fedora) {
        const pullDown = this.mood === 'shiver' ? 0.34 : 0.08;
        this.specialParts.fedora.rotation.x = THREE.MathUtils.lerp(this.specialParts.fedora.rotation.x, pullDown, dt * 6);
      }
      // Side-eye Doge pupil slide!
      if (this.specialParts.leftPupil && this.specialParts.rightPupil) {
        const slide = Math.sin(elapsed * 0.9) * 0.015 + THREE.MathUtils.clamp(desiredYaw * 0.03, -0.025, 0.025);
        this.specialParts.leftPupil.position.x = -0.11 + slide;
        this.specialParts.rightPupil.position.x = 0.11 + slide;
      }
    }
  }
}

export class LandlordOwlRig {
  public readonly root = new THREE.Group();
  private readonly headGroup = new THREE.Group();
  private readonly leftEye: THREE.Mesh;
  private readonly rightEye: THREE.Mesh;
  private activeRentMode = false;

  constructor() {
    const featherMat = new THREE.MeshStandardMaterial({ color: 0x4b3626, roughness: 0.88 });
    const vestMat = new THREE.MeshStandardMaterial({ color: 0x1c4530, roughness: 0.78 });
    const brassMat = new THREE.MeshStandardMaterial({ color: 0xe3b450, roughness: 0.25, metalness: 0.9 });
    const eyeMat = new THREE.MeshBasicMaterial({ color: 0xffc633 });

    const body = new THREE.Mesh(new THREE.CylinderGeometry(0.38, 0.42, 0.95, 12), vestMat);
    body.position.y = 0.48;
    this.root.add(body);

    this.headGroup.position.set(0, 1.15, 0);
    const head = new THREE.Mesh(new THREE.SphereGeometry(0.34, 14, 12), featherMat);
    head.scale.set(1.06, 0.95, 0.95);
    this.headGroup.add(head);

    // Horned owl ear tufts
    for (const sx of [-1, 1]) {
      const tuft = new THREE.Mesh(new THREE.ConeGeometry(0.08, 0.26, 5), featherMat);
      tuft.position.set(sx * 0.24, 0.28, 0.04);
      tuft.rotation.z = -sx * 0.55;
      this.headGroup.add(tuft);
    }

    const beak = new THREE.Mesh(new THREE.ConeGeometry(0.06, 0.16, 6), brassMat);
    beak.rotation.x = Math.PI / 2 + 0.4;
    beak.position.set(0, -0.05, 0.34);
    this.headGroup.add(beak);

    this.leftEye = new THREE.Mesh(new THREE.SphereGeometry(0.072, 10, 10), eyeMat);
    this.leftEye.position.set(-0.13, 0.06, 0.29);
    this.rightEye = new THREE.Mesh(new THREE.SphereGeometry(0.072, 10, 10), eyeMat);
    this.rightEye.position.set(0.13, 0.06, 0.29);
    this.headGroup.add(this.leftEye, this.rightEye);

    // Brass monocle on right eye!
    const monocle = new THREE.Mesh(new THREE.TorusGeometry(0.095, 0.014, 8, 18), brassMat);
    monocle.position.set(0.13, 0.06, 0.34);
    this.headGroup.add(monocle);

    // Start facing away (dozing behind bar)
    this.headGroup.rotation.y = Math.PI;
    this.root.add(this.headGroup);
  }

  public setRentMode(active: boolean): void {
    this.activeRentMode = active;
  }

  public update(dt: number, elapsed: number): void {
    // Creepy-funny 180-degree owl head swivel when Rent Night begins!
    const targetYaw = this.activeRentMode ? 0 : Math.PI * 0.85;
    const targetTilt = this.activeRentMode ? Math.sin(elapsed * 2.5) * 0.14 : 0.05;
    this.headGroup.rotation.y = THREE.MathUtils.lerp(this.headGroup.rotation.y, targetYaw, 1 - Math.exp(-dt * 4.5));
    this.headGroup.rotation.z = THREE.MathUtils.lerp(this.headGroup.rotation.z, targetTilt, 1 - Math.exp(-dt * 5));
    const eyeScale = this.activeRentMode ? 1.2 : 0.7;
    this.leftEye.scale.setScalar(eyeScale);
    this.rightEye.scale.setScalar(eyeScale);
  }
}
