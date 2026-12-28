import * as THREE from 'three';
import type { CharacterId, GameState } from '@crooks-bar/game-core';
import { CharacterRig, LandlordOwlRig, type CharacterMood } from './CharacterRig.js';
import { ChipStack3D, MysteryBox3D, Revolver3D } from './Props3D.js';

interface SeatLayout {
  seat: 0 | 1 | 2 | 3;
  pos: THREE.Vector3;
  rotY: number;
  boxAnchor: THREE.Vector3;
  chipAnchor: THREE.Vector3;
}

const SEAT_LAYOUTS: SeatLayout[] = [
  // Seat 0: Human player (bottom / 6 o'clock)
  {
    seat: 0,
    pos: new THREE.Vector3(0, 0, 2.75),
    rotY: Math.PI,
    boxAnchor: new THREE.Vector3(0, 0, 1.05),
    chipAnchor: new THREE.Vector3(-0.78, 0, 1.28),
  },
  // Seat 1: Left (9 o'clock — clockwise next!)
  {
    seat: 1,
    pos: new THREE.Vector3(-2.65, 0, 0),
    rotY: Math.PI / 2,
    boxAnchor: new THREE.Vector3(-1.05, 0, 0),
    chipAnchor: new THREE.Vector3(-1.26, 0, -0.78),
  },
  // Seat 2: Across / Top (12 o'clock)
  {
    seat: 2,
    pos: new THREE.Vector3(0, 0, -2.65),
    rotY: 0,
    boxAnchor: new THREE.Vector3(0, 0, -1.05),
    chipAnchor: new THREE.Vector3(0.78, 0, -1.26),
  },
  // Seat 3: Right (3 o'clock)
  {
    seat: 3,
    pos: new THREE.Vector3(2.65, 0, 0),
    rotY: -Math.PI / 2,
    boxAnchor: new THREE.Vector3(1.05, 0, 0),
    chipAnchor: new THREE.Vector3(1.26, 0, 0.78),
  },
];

const TABLE_HEIGHT = 1.02;

export class TavernScene {
  private readonly renderer: THREE.WebGLRenderer;
  private readonly scene: THREE.Scene;
  private readonly camera: THREE.PerspectiveCamera;
  private readonly clock = new THREE.Clock();
  private readonly textureLoader = new THREE.TextureLoader();

  private readonly lampGroup = new THREE.Group();
  private readonly lampLight: THREE.SpotLight;
  private readonly dustPoints: THREE.Points;
  private readonly mysteryBox = new MysteryBox3D();
  private readonly revolver = new Revolver3D();
  private readonly landlordOwl = new LandlordOwlRig();

  private characterRigs = new Map<string, { seat: number; rig: CharacterRig }>();
  private chipStacks = new Map<string, ChipStack3D>();

  private camTargetPos = new THREE.Vector3(0, 2.78, 3.85);
  private camTargetLook = new THREE.Vector3(0, 1.25, -0.35);
  private currentCamLook = new THREE.Vector3(0, 1.25, -0.35);
  private screenShake = 0;
  private rafId = 0;
  private crestTexture: THREE.Texture;

  constructor(canvas: HTMLCanvasElement) {
    this.renderer = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: 'high-performance' });
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
    this.renderer.setSize(window.innerWidth, window.innerHeight);
    this.renderer.shadowMap.enabled = true;
    this.renderer.shadowMap.type = THREE.PCFSoftShadowMap;
    this.renderer.toneMapping = THREE.ACESFilmicToneMapping;
    this.renderer.toneMappingExposure = 1.18;

    this.scene = new THREE.Scene();
    this.scene.background = new THREE.Color(0x0c0908);
    this.scene.fog = new THREE.FogExp2(0x0c0908, 0.068);

    this.camera = new THREE.PerspectiveCamera(48, window.innerWidth / window.innerHeight, 0.1, 45);
    this.camera.position.copy(this.camTargetPos);
    this.camera.lookAt(this.camTargetLook);

    this.crestTexture = this.textureLoader.load('/assets/branding/logo-crest-badge.jpg');
    this.crestTexture.colorSpace = THREE.SRGBColorSpace;

    // Warm moody ambient + rim fill
    const ambient = new THREE.HemisphereLight(0x6b4b32, 0x120d0c, 0.65);
    this.scene.add(ambient);

    // Overhead swinging pendant lamp spotlight
    this.lampLight = new THREE.SpotLight(0xffb85c, 42, 16, Math.PI / 3.2, 0.58, 1.4);
    this.lampLight.castShadow = true;
    this.lampLight.shadow.mapSize.set(1024, 1024);
    this.lampLight.shadow.bias = -0.0008;

    this.buildTavernEnvironment();
    this.dustPoints = this.buildDustMotes();
    this.scene.add(this.dustPoints);

    // Table props
    this.mysteryBox.group.position.y = TABLE_HEIGHT;
    this.scene.add(this.mysteryBox.group);

    this.revolver.group.position.set(0.55, TABLE_HEIGHT + 0.08, 0.65);
    this.revolver.group.visible = false;
    this.scene.add(this.revolver.group);

    // Landlord Owl behind the bar
    this.landlordOwl.root.position.set(0, 0.95, -5.05);
    this.scene.add(this.landlordOwl.root);

    window.addEventListener('resize', this.handleResize);
    this.animate();
  }

  private buildTavernEnvironment(): void {
    const woodMat = new THREE.MeshStandardMaterial({ color: 0x2c1b12, roughness: 0.78, metalness: 0.08 });
    const darkWoodMat = new THREE.MeshStandardMaterial({ color: 0x1a110d, roughness: 0.86 });
    const feltMat = new THREE.MeshStandardMaterial({ color: 0x143828, roughness: 0.94, metalness: 0.02 });
    const brassMat = new THREE.MeshStandardMaterial({ color: 0xc99a42, roughness: 0.34, metalness: 0.82 });

    // Wooden floor
    const floor = new THREE.Mesh(new THREE.PlaneGeometry(24, 24), darkWoodMat);
    floor.rotation.x = -Math.PI / 2;
    floor.receiveShadow = true;
    this.scene.add(floor);

    // Round Tavern Card Table
    const tableBase = new THREE.Mesh(new THREE.CylinderGeometry(0.45, 0.75, TABLE_HEIGHT, 16), woodMat);
    tableBase.position.y = TABLE_HEIGHT / 2;
    this.scene.add(tableBase);

    const tableOuter = new THREE.Mesh(new THREE.CylinderGeometry(2.05, 1.98, 0.14, 36), woodMat);
    tableOuter.position.y = TABLE_HEIGHT - 0.07;
    tableOuter.receiveShadow = true;
    tableOuter.castShadow = true;
    this.scene.add(tableOuter);

    const brassRim = new THREE.Mesh(new THREE.TorusGeometry(2.03, 0.035, 10, 48), brassMat);
    brassRim.rotation.x = Math.PI / 2;
    brassRim.position.y = TABLE_HEIGHT;
    this.scene.add(brassRim);

    const feltTop = new THREE.Mesh(new THREE.CylinderGeometry(1.86, 1.86, 0.02, 36), feltMat);
    feltTop.position.y = TABLE_HEIGHT;
    feltTop.receiveShadow = true;
    this.scene.add(feltTop);

    // Center inlay ring
    const centerRing = new THREE.Mesh(
      new THREE.RingGeometry(0.48, 0.51, 36),
      new THREE.MeshBasicMaterial({ color: 0xd4a44a, transparent: true, opacity: 0.32, side: THREE.DoubleSide })
    );
    centerRing.rotation.x = -Math.PI / 2;
    centerRing.position.y = TABLE_HEIGHT + 0.012;
    this.scene.add(centerRing);

    // Back Tavern Wall & Bar Counter
    const backWall = new THREE.Mesh(new THREE.PlaneGeometry(16, 9), darkWoodMat);
    backWall.position.set(0, 4.2, -6.2);
    this.scene.add(backWall);

    const barCounter = new THREE.Mesh(new THREE.BoxGeometry(7.2, 1.15, 0.9), woodMat);
    barCounter.position.set(0, 0.58, -4.6);
    this.scene.add(barCounter);

    // Backlit Liquor Bottles on Shelves (ambient speakeasy mood!)
    const bottleColors = [0x9e321a, 0xc78926, 0x26633b, 0x6b2234];
    for (let i = -5; i <= 5; i++) {
      if (Math.abs(i) <= 1) continue; // Keep clear behind Landlord Owl
      const bMat = new THREE.MeshStandardMaterial({
        color: bottleColors[Math.abs(i) % bottleColors.length],
        emissive: bottleColors[Math.abs(i) % bottleColors.length],
        emissiveIntensity: 0.25,
        roughness: 0.2,
      });
      const bottle = new THREE.Mesh(new THREE.CylinderGeometry(0.08, 0.1, 0.45, 10), bMat);
      bottle.position.set(i * 0.56, 1.85, -5.8);
      this.scene.add(bottle);
    }

    // MOUNT OUR REAL GENERATED NEON LOGO ON THE BACK TAVERN WALL!
    const neonTex = this.textureLoader.load('/assets/branding/logo-neon-tavern.jpg');
    neonTex.colorSpace = THREE.SRGBColorSpace;
    const neonPlane = new THREE.Mesh(
      new THREE.PlaneGeometry(4.3, 2.42),
      new THREE.MeshBasicMaterial({ map: neonTex })
    );
    neonPlane.position.set(0, 3.65, -6.08);
    this.scene.add(neonPlane);

    const signGlow = new THREE.PointLight(0xff7b2e, 7, 8, 2);
    signGlow.position.set(0, 3.5, -5.1);
    this.scene.add(signGlow);

    // Swinging Overhead Pendant Lamp
    this.lampGroup.position.set(0, 5.2, 0);
    const cord = new THREE.Mesh(new THREE.CylinderGeometry(0.015, 0.015, 1.65, 6), darkWoodMat);
    cord.position.y = -0.82;
    this.lampGroup.add(cord);

    const shade = new THREE.Mesh(
      new THREE.ConeGeometry(0.48, 0.34, 18, 1, true),
      new THREE.MeshStandardMaterial({ color: 0x1a1816, roughness: 0.4, metalness: 0.75, side: THREE.DoubleSide })
    );
    shade.position.y = -1.72;
    this.lampGroup.add(shade);

    const bulb = new THREE.Mesh(
      new THREE.SphereGeometry(0.11, 10, 10),
      new THREE.MeshBasicMaterial({ color: 0xffe4a0 })
    );
    bulb.position.y = -1.82;
    this.lampGroup.add(bulb);

    // Soft volumetric light cone
    const cone = new THREE.Mesh(
      new THREE.ConeGeometry(2.35, 3.4, 24, 1, true),
      new THREE.MeshBasicMaterial({
        color: 0xffc266,
        transparent: true,
        opacity: 0.055,
        depthWrite: false,
        blending: THREE.AdditiveBlending,
        side: THREE.DoubleSide,
      })
    );
    cone.position.y = -3.45;
    this.lampGroup.add(cone);

    this.lampLight.position.set(0, -1.85, 0);
    this.lampLight.target.position.set(0, 0, 0);
    this.lampGroup.add(this.lampLight);
    this.lampGroup.add(this.lampLight.target);
    this.scene.add(this.lampGroup);
  }

  private buildDustMotes(): THREE.Points {
    const count = 90;
    const positions = new Float32Array(count * 3);
    for (let i = 0; i < count; i++) {
      positions[i * 3] = (Math.random() - 0.5) * 6;
      positions[i * 3 + 1] = 1.0 + Math.random() * 3.2;
      positions[i * 3 + 2] = (Math.random() - 0.5) * 6;
    }
    const geo = new THREE.BufferGeometry();
    geo.setAttribute('position', new THREE.BufferAttribute(positions, 3));
    const mat = new THREE.PointsMaterial({
      color: 0xffd58a,
      size: 0.045,
      transparent: true,
      opacity: 0.45,
      blending: THREE.AdditiveBlending,
      depthWrite: false,
    });
    return new THREE.Points(geo, mat);
  }

  public setupPlayers(players: { id: string; seat: 0 | 1 | 2 | 3; characterId: CharacterId; chips: number }[]): void {
    // Clear previous rigs
    this.characterRigs.forEach(({ rig }) => this.scene.remove(rig.root));
    this.chipStacks.forEach((stack) => this.scene.remove(stack.group));
    this.characterRigs.clear();
    this.chipStacks.clear();

    for (const p of players) {
      const layout = SEAT_LAYOUTS[p.seat];
      const rig = new CharacterRig(p.characterId);
      rig.root.position.copy(layout.pos);
      rig.root.rotation.y = layout.rotY;
      // Hide Seat 0 (Human) torso in first-person camera so it never clips the lens!
      rig.root.visible = p.seat !== 0;
      this.scene.add(rig.root);
      this.characterRigs.set(p.id, { seat: p.seat, rig });

      const chips = new ChipStack3D(this.crestTexture);
      chips.group.position.set(layout.chipAnchor.x, TABLE_HEIGHT + 0.01, layout.chipAnchor.z);
      chips.setChips(p.chips);
      this.scene.add(chips.group);
      this.chipStacks.set(p.id, chips);
    }
  }

  public syncState(state: GameState): void {
    // Update chip stack heights & death state
    for (const p of state.players) {
      const stack = this.chipStacks.get(p.id);
      stack?.setChips(p.chips);

      const entry = this.characterRigs.get(p.id);
      if (entry && !p.alive) {
        entry.rig.setMood('dead');
      }
    }

    // Update box contents visually (only revealed to player when open or peeking)
    this.mysteryBox.setItem(state.box.actualItem);

    // Position box, revolver, camera & character head tracking per phase!
    const merchantSeat = state.players.find((p) => p.id === state.merchantId)?.seat ?? 0;
    const merchantLayout = SEAT_LAYOUTS[merchantSeat];

    this.landlordOwl.setRentMode(state.phase === 'RENT_COLLECTION');

    if (state.phase === 'MERCHANT_PEEK_AND_PRICE') {
      this.revolver.group.visible = false;
      this.mysteryBox.slideTo(merchantLayout.boxAnchor.x, merchantLayout.boxAnchor.z, merchantLayout.rotY);
      const isHumanMerchant = state.merchantId === 'p0';
      this.mysteryBox.setLidMode(isHumanMerchant ? 'peek' : 'closed');
      this.setCharacterMood(state.merchantId, 'peek', 3.0);
      this.focusAllHeadsOn(merchantLayout.pos);

      if (isHumanMerchant) {
        this.camTargetPos.set(0, 2.48, 3.25);
        this.camTargetLook.set(0, 1.15, 0.55);
      } else {
        this.camTargetPos.set(merchantLayout.pos.x * -0.18, 2.7, 3.72);
        this.camTargetLook.set(merchantLayout.pos.x * 0.55, 1.45, merchantLayout.pos.z * 0.55);
      }
    } else if (state.phase === 'BUYER_DECISION' && state.currentBuyerId) {
      this.revolver.group.visible = false;
      const buyerSeat = state.players.find((p) => p.id === state.currentBuyerId)?.seat ?? 0;
      const buyerLayout = SEAT_LAYOUTS[buyerSeat];
      const humanKnows = state.box.knownBy.includes('p0') && state.currentBuyerId === 'p0';
      this.mysteryBox.slideTo(buyerLayout.boxAnchor.x, buyerLayout.boxAnchor.z, buyerLayout.rotY);
      this.mysteryBox.setLidMode(humanKnows ? 'peek' : 'closed');
      this.focusAllHeadsOn(buyerLayout.pos);

      if (buyerSeat === 0) {
        this.camTargetPos.set(0, 2.52, 3.35);
        this.camTargetLook.set(0, 1.18, 0.35);
      } else {
        this.camTargetPos.set(-buyerLayout.pos.x * 0.16, 2.68, 3.7);
        this.camTargetLook.set(buyerLayout.pos.x * 0.58, 1.45, buyerLayout.pos.z * 0.58);
      }
    } else if (state.phase === 'BOX_REVEAL') {
      this.revolver.group.visible = false;
      this.mysteryBox.slideTo(0, 0, 0);
      this.mysteryBox.setLidMode('open');
      this.focusAllHeadsOn(new THREE.Vector3(0, TABLE_HEIGHT + 0.2, 0));
      this.camTargetPos.set(0, 2.42, 2.75);
      this.camTargetLook.set(0, 1.16, 0);
    } else if (state.phase === 'SNIPE_TARGET') {
      this.revolver.group.visible = true;
      this.revolver.group.position.set(0, TABLE_HEIGHT + 0.12, 0.35);
      this.revolver.group.rotation.set(0, Math.PI, 0);
      this.camTargetPos.set(0, 2.8, 3.85);
      this.camTargetLook.set(0, 1.38, -0.5);
    } else if (state.phase === 'ROULETTE' && state.rouletteTargetId) {
      const targetSeat = state.players.find((p) => p.id === state.rouletteTargetId)?.seat ?? 0;
      const targetLayout = SEAT_LAYOUTS[targetSeat];
      this.revolver.group.visible = true;
      this.revolver.group.position.set(targetLayout.boxAnchor.x, TABLE_HEIGHT + 0.32, targetLayout.boxAnchor.z);
      this.revolver.group.rotation.set(0, targetLayout.rotY + Math.PI, 0);
      this.setCharacterMood(state.rouletteTargetId, 'shiver', 4.0);
      this.focusAllHeadsOn(targetLayout.pos);

      if (targetSeat === 0) {
        this.camTargetPos.set(0, 2.25, 2.95);
        this.camTargetLook.set(0, 1.25, 0.7);
      } else {
        this.camTargetPos.set(targetLayout.pos.x * 0.25, 2.38, 2.85 + targetLayout.pos.z * 0.22);
        this.camTargetLook.set(targetLayout.pos.x * 0.72, 1.52, targetLayout.pos.z * 0.72);
      }
    } else if (state.phase === 'RENT_COLLECTION') {
      this.revolver.group.visible = false;
      this.mysteryBox.setLidMode('closed');
      this.mysteryBox.slideTo(0, 0, 0);
      this.focusAllHeadsOn(new THREE.Vector3(0, 2.1, -5.0));
      // Dramatic camera pan to Landlord Owl behind the bar!
      this.camTargetPos.set(0, 2.55, 2.15);
      this.camTargetLook.set(0, 2.05, -4.9);
    } else if (state.phase === 'GAME_OVER') {
      this.revolver.group.visible = false;
      this.camTargetPos.set(0, 3.2, 4.4);
      this.camTargetLook.set(0, 1.5, -1.2);
    }
  }

  public setCharacterMood(playerId: string, mood: CharacterMood, duration = 2.0): void {
    const entry = this.characterRigs.get(playerId);
    if (entry) entry.rig.setMood(mood, duration);
  }

  public triggerRevolverSpin(): void {
    this.revolver.spinCylinder();
  }

  public triggerRevolverClick(): void {
    this.revolver.triggerClick();
    this.screenShake = 0.08;
  }

  public triggerRevolverBang(): void {
    this.revolver.triggerBang();
    this.screenShake = 0.42;
  }

  public triggerTableSlam(): void {
    this.screenShake = 0.14;
  }

  private focusAllHeadsOn(worldTarget: THREE.Vector3): void {
    const target = worldTarget.clone();
    target.y = Math.max(1.25, target.y);
    this.characterRigs.forEach(({ rig }) => {
      rig.setLookTarget(target);
    });
  }

  /** Project a player's head position to 2D viewport coordinates for speech bubbles. */
  public getPlayerScreenPos(playerId: string): { x: number; y: number; visible: boolean } {
    if (playerId === 'landlord-owl') {
      const p = new THREE.Vector3(0, 2.6, -5.05);
      p.project(this.camera);
      return {
        x: (p.x * 0.5 + 0.5) * window.innerWidth,
        y: (-p.y * 0.5 + 0.5) * window.innerHeight,
        visible: p.z < 1,
      };
    }

    const entry = this.characterRigs.get(playerId);
    if (!entry) return { x: window.innerWidth / 2, y: window.innerHeight * 0.72, visible: true };
    if (entry.seat === 0) {
      return { x: window.innerWidth / 2, y: window.innerHeight - 235, visible: true };
    }

    const headPos = entry.rig.getHeadWorldPosition();
    headPos.project(this.camera);
    return {
      x: THREE.MathUtils.clamp((headPos.x * 0.5 + 0.5) * window.innerWidth, 120, window.innerWidth - 120),
      y: THREE.MathUtils.clamp((-headPos.y * 0.5 + 0.5) * window.innerHeight, 95, window.innerHeight - 190),
      visible: headPos.z < 1,
    };
  }

  private handleResize = (): void => {
    this.camera.aspect = window.innerWidth / window.innerHeight;
    this.camera.updateProjectionMatrix();
    this.renderer.setSize(window.innerWidth, window.innerHeight);
  };

  private animate = (): void => {
    this.rafId = requestAnimationFrame(this.animate);
    const dt = Math.min(0.05, this.clock.getDelta());
    const elapsed = this.clock.elapsedTime;

    // Gentle overhead lamp sway & warm candle flicker
    this.lampGroup.rotation.z = Math.sin(elapsed * 1.1) * 0.045;
    this.lampGroup.rotation.x = Math.cos(elapsed * 0.85) * 0.028;
    this.lampLight.intensity = 41 + Math.sin(elapsed * 13) * 1.4 + Math.cos(elapsed * 29) * 0.8;

    // Drifting tavern dust motes
    this.dustPoints.rotation.y = elapsed * 0.035;

    // Smooth camera director + screen shake
    const camSmooth = 1 - Math.exp(-dt * 3.6);
    this.camera.position.lerp(this.camTargetPos, camSmooth);
    this.currentCamLook.lerp(this.camTargetLook, camSmooth);

    if (this.screenShake > 0.005) {
      this.camera.position.x += (Math.random() - 0.5) * this.screenShake;
      this.camera.position.y += (Math.random() - 0.5) * this.screenShake;
      this.screenShake *= Math.exp(-dt * 12);
    }
    this.camera.lookAt(this.currentCamLook);

    this.mysteryBox.update(dt, elapsed);
    this.revolver.update(dt);
    this.landlordOwl.update(dt, elapsed);
    this.characterRigs.forEach(({ rig }) => rig.update(dt, elapsed));

    this.renderer.render(this.scene, this.camera);
  };

  public dispose(): void {
    cancelAnimationFrame(this.rafId);
    window.removeEventListener('resize', this.handleResize);
    this.renderer.dispose();
  }
}
