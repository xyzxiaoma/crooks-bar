import * as THREE from 'three';
import { EffectComposer } from 'three/examples/jsm/postprocessing/EffectComposer.js';
import { RenderPass } from 'three/examples/jsm/postprocessing/RenderPass.js';
import { UnrealBloomPass } from 'three/examples/jsm/postprocessing/UnrealBloomPass.js';
import { OutputPass } from 'three/examples/jsm/postprocessing/OutputPass.js';
import type { CharacterId, GameState } from '@crooks-bar/game-core';
import { GlbCharacterRig, LandlordOwlGlbRig, type CharacterMood } from './GlbCharacterRig.js';
import {
  createBrickWallTexture,
  createFeltTableTexture,
  createSoftParticleTexture,
  createWarmTavernEnvironment,
  createWoodTextures,
} from './ProceduralTextures.js';
import {
  ChipStack3D,
  MysteryBox3D,
  Revolver3D,
  buildAshtray,
  buildWhiskeyGlass,
} from './Props3D.js';

interface SeatLayout {
  seat: 0 | 1 | 2 | 3;
  pos: THREE.Vector3;
  rotY: number;
  boxAnchor: THREE.Vector3;
  chipAnchor: THREE.Vector3;
  glassAnchor: THREE.Vector3;
}

const TABLE_HEIGHT = 0.9;

/**
 * Intimate Liar's Bar seating around a compact 1.24m pub table
 * so ALL 3 opponents + back bar + CROOK'S BAR neon sign sit prominently in frame!
 */
const SEAT_LAYOUTS: SeatLayout[] = [
  // Seat 0: Human player (6 o'clock)
  {
    seat: 0,
    pos: new THREE.Vector3(0, 0, 1.62),
    rotY: Math.PI,
    boxAnchor: new THREE.Vector3(0, 0, 0.62),
    chipAnchor: new THREE.Vector3(-0.56, 0, 0.78),
    glassAnchor: new THREE.Vector3(0.58, 0, 0.74),
  },
  // Seat 1: Left opponent (9 o'clock — angled slightly toward camera so face is crystal clear!)
  {
    seat: 1,
    pos: new THREE.Vector3(-1.46, 0, -0.22),
    rotY: Math.PI * 0.42,
    boxAnchor: new THREE.Vector3(-0.66, 0, -0.05),
    chipAnchor: new THREE.Vector3(-0.76, 0, -0.54),
    glassAnchor: new THREE.Vector3(-0.82, 0, 0.42),
  },
  // Seat 2: Across opponent (12 o'clock — hero center across the table)
  {
    seat: 2,
    pos: new THREE.Vector3(0, 0, -1.56),
    rotY: 0,
    boxAnchor: new THREE.Vector3(0, 0, -0.66),
    chipAnchor: new THREE.Vector3(0.54, 0, -0.78),
    glassAnchor: new THREE.Vector3(-0.56, 0, -0.76),
  },
  // Seat 3: Right opponent (3 o'clock — angled slightly toward camera!)
  {
    seat: 3,
    pos: new THREE.Vector3(1.46, 0, -0.22),
    rotY: -Math.PI * 0.42,
    boxAnchor: new THREE.Vector3(0.66, 0, -0.05),
    chipAnchor: new THREE.Vector3(0.76, 0, 0.46),
    glassAnchor: new THREE.Vector3(0.8, 0, -0.52),
  },
];

export class TavernScene {
  private readonly renderer: THREE.WebGLRenderer;
  private readonly composer: EffectComposer;
  private readonly scene: THREE.Scene;
  private readonly camera: THREE.PerspectiveCamera;
  private readonly clock = new THREE.Clock();
  private readonly textureLoader = new THREE.TextureLoader();

  private readonly woodMat: THREE.MeshStandardMaterial;
  private readonly lampGroup = new THREE.Group();
  private readonly mainLampLight: THREE.PointLight;
  private readonly dustPoints: THREE.Points;
  private readonly smokeSprites: { sprite: THREE.Sprite; offset: number; speed: number }[] = [];
  private readonly mysteryBox: MysteryBox3D;
  private readonly revolver = new Revolver3D();
  private readonly landlordOwl = new LandlordOwlGlbRig();

  private characterRigs = new Map<string, { seat: number; rig: GlbCharacterRig }>();
  private chipStacks = new Map<string, ChipStack3D>();

  private camTargetPos = new THREE.Vector3(0, 1.92, 2.38);
  private camTargetLook = new THREE.Vector3(0, 1.32, -0.78);
  private currentCamLook = new THREE.Vector3(0, 1.32, -0.78);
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
    this.renderer.toneMappingExposure = 1.14;

    this.scene = new THREE.Scene();
    this.scene.background = new THREE.Color(0x160e0a);
    this.scene.fog = new THREE.FogExp2(0x160e0a, 0.048);

    // Crucial: PBR warm tavern IBL environment map so NOTHING ever reflects pure black!
    this.scene.environment = createWarmTavernEnvironment(this.renderer);

    this.camera = new THREE.PerspectiveCamera(52, window.innerWidth / window.innerHeight, 0.1, 35);
    this.camera.position.copy(this.camTargetPos);
    this.camera.lookAt(this.camTargetLook);

    // Post-processing pipeline with tasteful warm UnrealBloom
    this.composer = new EffectComposer(this.renderer);
    this.composer.addPass(new RenderPass(this.scene, this.camera));
    const bloom = new UnrealBloomPass(
      new THREE.Vector2(window.innerWidth, window.innerHeight),
      0.18,
      0.5,
      0.92
    );
    this.composer.addPass(bloom);
    this.composer.addPass(new OutputPass());

    this.crestTexture = this.textureLoader.load('/assets/branding/logo-crest-badge.jpg');
    this.crestTexture.colorSpace = THREE.SRGBColorSpace;

    const woodTex = createWoodTextures();
    this.woodMat = new THREE.MeshStandardMaterial({
      color: 0x8a5436,
      map: woodTex.map,
      bumpMap: woodTex.bumpMap,
      bumpScale: 0.02,
      roughness: 0.58,
      metalness: 0.1,
    });

    // Warm cinematic ambient fill
    const hemi = new THREE.HemisphereLight(0xffcf94, 0x2b1912, 0.95);
    this.scene.add(hemi);

    // Overhead warm Edison chandelier light
    this.mainLampLight = new THREE.PointLight(0xffb866, 9.5, 11, 1.55);
    this.mainLampLight.castShadow = true;
    this.mainLampLight.shadow.mapSize.set(1024, 1024);
    this.mainLampLight.shadow.bias = -0.001;

    this.buildTavernEnvironment(woodTex);
    this.dustPoints = this.buildSoftDustMotes();
    this.scene.add(this.dustPoints);

    // Table props
    this.mysteryBox = new MysteryBox3D(woodTex.map, woodTex.bumpMap);
    this.mysteryBox.group.position.y = TABLE_HEIGHT;
    this.scene.add(this.mysteryBox.group);

    this.revolver.group.position.set(0.35, TABLE_HEIGHT + 0.08, 0.35);
    this.revolver.group.visible = false;
    this.scene.add(this.revolver.group);

    // Landlord Owl perched behind the bar counter slightly right of center so his silhouette never clashes with Seat 2!
    this.landlordOwl.root.position.set(0.62, 1.06, -3.15);
    this.scene.add(this.landlordOwl.root);

    window.addEventListener('resize', this.handleResize);
    this.animate();
  }

  private buildTavernEnvironment(woodTex: { map: THREE.CanvasTexture; bumpMap: THREE.CanvasTexture }): void {
    const feltTex = createFeltTableTexture();
    const brickTex = createBrickWallTexture();

    const floorMat = new THREE.MeshStandardMaterial({
      color: 0x3b2418,
      map: woodTex.map,
      roughness: 0.78,
      metalness: 0.05,
    });
    const wallMat = new THREE.MeshStandardMaterial({
      color: 0x805140,
      map: brickTex.map,
      bumpMap: brickTex.bumpMap,
      bumpScale: 0.03,
      roughness: 0.85,
    });
    const feltMat = new THREE.MeshStandardMaterial({
      map: feltTex.map,
      bumpMap: feltTex.bumpMap,
      bumpScale: 0.008,
      roughness: 0.88,
      metalness: 0.02,
    });
    const brassMat = new THREE.MeshStandardMaterial({
      color: 0xc9983c,
      roughness: 0.36,
      metalness: 0.82,
    });
    const darkIronMat = new THREE.MeshStandardMaterial({
      color: 0x242120,
      roughness: 0.45,
      metalness: 0.8,
    });

    // Hardwood floor
    const floor = new THREE.Mesh(new THREE.PlaneGeometry(18, 18), floorMat);
    floor.rotation.x = -Math.PI / 2;
    floor.receiveShadow = true;
    this.scene.add(floor);

    // Intimate Round Speakeasy Card Table (radius 1.24m)
    const pedestal = new THREE.Mesh(new THREE.CylinderGeometry(0.28, 0.56, TABLE_HEIGHT, 18), this.woodMat);
    pedestal.position.y = TABLE_HEIGHT / 2;
    this.scene.add(pedestal);

    const tableWood = new THREE.Mesh(new THREE.CylinderGeometry(1.26, 1.2, 0.11, 44), this.woodMat);
    tableWood.position.y = TABLE_HEIGHT - 0.055;
    tableWood.receiveShadow = true;
    tableWood.castShadow = true;
    this.scene.add(tableWood);

    const brassRim = new THREE.Mesh(new THREE.TorusGeometry(1.24, 0.026, 12, 56), brassMat);
    brassRim.rotation.x = Math.PI / 2;
    brassRim.position.y = TABLE_HEIGHT + 0.002;
    this.scene.add(brassRim);

    const feltTop = new THREE.Mesh(new THREE.CylinderGeometry(1.13, 1.13, 0.016, 44), feltMat);
    feltTop.position.y = TABLE_HEIGHT;
    feltTop.receiveShadow = true;
    this.scene.add(feltTop);

    // Whiskey tumblers at every seat + brass ashtray with rising cigar smoke!
    for (const seat of SEAT_LAYOUTS) {
      const glass = buildWhiskeyGlass();
      glass.position.set(seat.glassAnchor.x, TABLE_HEIGHT + 0.008, seat.glassAnchor.z);
      this.scene.add(glass);
    }
    const ashtray = buildAshtray();
    ashtray.position.set(-0.34, TABLE_HEIGHT + 0.008, 0.22);
    this.scene.add(ashtray);
    this.buildSmokeWisps(-0.37, TABLE_HEIGHT + 0.07, 0.25);

    // Cozy Speakeasy Walls (back + angled side walls so room feels enclosed & warm!)
    const backWall = new THREE.Mesh(new THREE.PlaneGeometry(12, 6.5), wallMat);
    backWall.position.set(0, 3.0, -3.95);
    this.scene.add(backWall);

    const leftWall = new THREE.Mesh(new THREE.PlaneGeometry(10, 6.5), wallMat);
    leftWall.position.set(-4.6, 3.0, -0.5);
    leftWall.rotation.y = Math.PI / 2;
    this.scene.add(leftWall);

    const rightWall = new THREE.Mesh(new THREE.PlaneGeometry(10, 6.5), wallMat);
    rightWall.position.set(4.6, 3.0, -0.5);
    rightWall.rotation.y = -Math.PI / 2;
    this.scene.add(rightWall);

    // Lower wooden wainscoting trim along the back wall
    const wainscot = new THREE.Mesh(new THREE.BoxGeometry(11, 1.35, 0.08), this.woodMat);
    wainscot.position.set(0, 0.68, -3.9);
    this.scene.add(wainscot);

    // Back Bar Counter & Shelving
    const barCounter = new THREE.Mesh(new THREE.BoxGeometry(5.6, 1.05, 0.65), this.woodMat);
    barCounter.position.set(0, 0.52, -2.85);
    barCounter.castShadow = true;
    barCounter.receiveShadow = true;
    this.scene.add(barCounter);

    const barTop = new THREE.Mesh(new THREE.BoxGeometry(5.75, 0.06, 0.74), brassMat);
    barTop.position.set(0, 1.06, -2.85);
    this.scene.add(barTop);

    // Wooden liquor shelves resting flush against back wall (left & right of Landlord Owl!)
    for (const side of [-1, 1]) {
      const shelf = new THREE.Mesh(new THREE.BoxGeometry(1.9, 0.06, 0.34), this.woodMat);
      shelf.position.set(side * 1.75, 1.56, -3.72);
      this.scene.add(shelf);

      const bottleColors = [0xc96c1a, 0x2c8c4a, 0xa8242e, 0xd49b2a, 0x5c2240];
      for (let b = 0; b < 5; b++) {
        const bx = side * (1.02 + b * 0.36);
        const color = bottleColors[(b + (side > 0 ? 2 : 0)) % bottleColors.length];
        const bottle = this.buildLiquorBottle(color);
        bottle.position.set(bx, 1.59, -3.7);
        this.scene.add(bottle);
      }

      // Warm vintage wall sconce above each liquor shelf!
      const sconceBack = new THREE.Mesh(new THREE.CylinderGeometry(0.08, 0.08, 0.04, 14), brassMat);
      sconceBack.rotation.x = Math.PI / 2;
      sconceBack.position.set(side * 2.55, 2.38, -3.9);
      const sconceGlobe = new THREE.Mesh(
        new THREE.SphereGeometry(0.11, 14, 12),
        new THREE.MeshBasicMaterial({ color: 0xffdf99 })
      );
      sconceGlobe.position.set(side * 2.55, 2.38, -3.78);
      this.scene.add(sconceBack, sconceGlobe);

      const sconceLight = new THREE.PointLight(0xffaa4c, 5.5, 6.5, 1.5);
      sconceLight.position.set(side * 2.55, 2.38, -3.45);
      this.scene.add(sconceLight);
    }

    // MOUNT OUR REAL GENERATED NEON LOGO CLEARLY VISIBLE ON THE BACK WALL!
    const neonTex = this.textureLoader.load('/assets/branding/logo-neon-tavern.jpg');
    neonTex.colorSpace = THREE.SRGBColorSpace;
    const signFrame = new THREE.Mesh(new THREE.BoxGeometry(2.65, 1.52, 0.08), darkIronMat);
    signFrame.position.set(0, 2.66, -3.9);
    this.scene.add(signFrame);

    const neonPlane = new THREE.Mesh(
      new THREE.PlaneGeometry(2.5, 1.4),
      new THREE.MeshBasicMaterial({ map: neonTex })
    );
    neonPlane.position.set(0, 2.66, -3.85);
    this.scene.add(neonPlane);

    const signGlow = new THREE.PointLight(0xff8433, 6.5, 6.5, 1.5);
    signGlow.position.set(0, 2.55, -3.25);
    this.scene.add(signGlow);

    // Hanging Antique Brass Cage Edison Pendant Lamp (clean, high enough to frame neon sign!)
    this.lampGroup.position.set(0, 3.92, -0.05);
    const cord = new THREE.Mesh(new THREE.CylinderGeometry(0.012, 0.012, 1.15, 8), darkIronMat);
    cord.position.y = -0.58;
    this.lampGroup.add(cord);

    const shade = new THREE.Mesh(
      new THREE.ConeGeometry(0.32, 0.22, 24, 1, true),
      new THREE.MeshStandardMaterial({ color: 0x1e2b22, roughness: 0.35, metalness: 0.72, side: THREE.DoubleSide })
    );
    shade.position.y = -1.2;
    this.lampGroup.add(shade);

    const shadeRim = new THREE.Mesh(new THREE.TorusGeometry(0.32, 0.014, 8, 28), brassMat);
    shadeRim.rotation.x = Math.PI / 2;
    shadeRim.position.y = -1.31;
    this.lampGroup.add(shadeRim);

    const bulb = new THREE.Mesh(
      new THREE.SphereGeometry(0.075, 14, 12),
      new THREE.MeshBasicMaterial({ color: 0xfff0c2 })
    );
    bulb.position.y = -1.28;
    this.lampGroup.add(bulb);

    this.mainLampLight.position.set(0, -1.38, 0);
    this.lampGroup.add(this.mainLampLight);
    this.scene.add(this.lampGroup);
  }

  private buildLiquorBottle(colorHex: number): THREE.Group {
    const g = new THREE.Group();
    const glassMat = new THREE.MeshStandardMaterial({
      color: colorHex,
      emissive: colorHex,
      emissiveIntensity: 0.06,
      roughness: 0.22,
      metalness: 0.18,
    });
    const labelMat = new THREE.MeshStandardMaterial({ color: 0xb89e72, roughness: 0.9 });
    const body = new THREE.Mesh(new THREE.CylinderGeometry(0.052, 0.055, 0.22, 12), glassMat);
    body.position.y = 0.11;
    const shoulder = new THREE.Mesh(new THREE.SphereGeometry(0.052, 12, 8), glassMat);
    shoulder.position.y = 0.22;
    const neck = new THREE.Mesh(new THREE.CylinderGeometry(0.018, 0.022, 0.11, 10), glassMat);
    neck.position.y = 0.29;
    const label = new THREE.Mesh(new THREE.CylinderGeometry(0.054, 0.054, 0.09, 12, 1, true), labelMat);
    label.position.y = 0.12;
    g.add(body, shoulder, neck, label);
    return g;
  }

  private buildSoftDustMotes(): THREE.Points {
    const count = 65;
    const positions = new Float32Array(count * 3);
    for (let i = 0; i < count; i++) {
      positions[i * 3] = (Math.random() - 0.5) * 3.8;
      positions[i * 3 + 1] = 1.0 + Math.random() * 2.1;
      positions[i * 3 + 2] = (Math.random() - 0.5) * 3.8;
    }
    const geo = new THREE.BufferGeometry();
    geo.setAttribute('position', new THREE.BufferAttribute(positions, 3));
    const mat = new THREE.PointsMaterial({
      map: createSoftParticleTexture('rgba(255, 226, 165, 0.9)', 'rgba(255, 190, 100, 0)'),
      size: 0.055,
      transparent: true,
      opacity: 0.55,
      blending: THREE.AdditiveBlending,
      depthWrite: false,
    });
    return new THREE.Points(geo, mat);
  }

  private buildSmokeWisps(x: number, y: number, z: number): void {
    const smokeTex = createSoftParticleTexture('rgba(220, 210, 195, 0.35)', 'rgba(200, 190, 180, 0)');
    for (let i = 0; i < 6; i++) {
      const mat = new THREE.SpriteMaterial({
        map: smokeTex,
        transparent: true,
        opacity: 0.24,
        depthWrite: false,
      });
      const sprite = new THREE.Sprite(mat);
      sprite.position.set(x, y, z);
      sprite.scale.setScalar(0.18);
      this.scene.add(sprite);
      this.smokeSprites.push({ sprite, offset: i / 6, speed: 0.16 + Math.random() * 0.06 });
    }
  }

  public setupPlayers(players: { id: string; seat: 0 | 1 | 2 | 3; characterId: CharacterId; chips: number }[]): void {
    this.characterRigs.forEach(({ rig }) => this.scene.remove(rig.root));
    this.chipStacks.forEach((stack) => this.scene.remove(stack.group));
    this.characterRigs.clear();
    this.chipStacks.clear();

    for (const p of players) {
      const layout = SEAT_LAYOUTS[p.seat];
      const rig = new GlbCharacterRig(p.characterId, this.woodMat);
      rig.root.position.copy(layout.pos);
      rig.root.rotation.y = layout.rotY;
      rig.root.visible = p.seat !== 0;
      this.scene.add(rig.root);
      this.characterRigs.set(p.id, { seat: p.seat, rig });

      const chips = new ChipStack3D(this.crestTexture);
      chips.group.position.set(layout.chipAnchor.x, TABLE_HEIGHT + 0.008, layout.chipAnchor.z);
      chips.setChips(p.chips);
      this.scene.add(chips.group);
      this.chipStacks.set(p.id, chips);
    }
  }

  public syncState(state: GameState): void {
    for (const p of state.players) {
      this.chipStacks.get(p.id)?.setChips(p.chips);
      const entry = this.characterRigs.get(p.id);
      if (entry && !p.alive) {
        entry.rig.setMood('dead');
      }
    }

    this.mysteryBox.setItem(state.box.actualItem);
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
        // Keep ALL 3 opponents + neon sign clearly framed while box sits right in front of you!
        this.camTargetPos.set(0, 1.88, 2.38);
        this.camTargetLook.set(0, 1.24, -0.72);
      } else {
        this.camTargetPos.set(-merchantLayout.pos.x * 0.14, 1.86, 2.32);
        this.camTargetLook.set(merchantLayout.pos.x * 0.48, 1.38, merchantLayout.pos.z * 0.55 - 0.25);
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
        this.camTargetPos.set(0, 1.86, 2.36);
        this.camTargetLook.set(0, 1.24, -0.68);
      } else {
        this.camTargetPos.set(-buyerLayout.pos.x * 0.15, 1.86, 2.3);
        this.camTargetLook.set(buyerLayout.pos.x * 0.5, 1.38, buyerLayout.pos.z * 0.55 - 0.25);
      }
    } else if (state.phase === 'BOX_REVEAL') {
      this.revolver.group.visible = false;
      this.mysteryBox.slideTo(0, 0, 0);
      this.mysteryBox.setLidMode('open');
      this.focusAllHeadsOn(new THREE.Vector3(0, TABLE_HEIGHT + 0.18, 0));
      this.camTargetPos.set(0, 1.78, 1.92);
      this.camTargetLook.set(0, 1.06, -0.1);
    } else if (state.phase === 'SNIPE_TARGET') {
      this.revolver.group.visible = true;
      this.revolver.group.position.set(0, TABLE_HEIGHT + 0.1, 0.22);
      this.revolver.group.rotation.set(0, Math.PI, 0);
      this.camTargetPos.set(0, 1.92, 2.42);
      this.camTargetLook.set(0, 1.34, -0.78);
    } else if (state.phase === 'ROULETTE' && state.rouletteTargetId) {
      const targetSeat = state.players.find((p) => p.id === state.rouletteTargetId)?.seat ?? 0;
      const targetLayout = SEAT_LAYOUTS[targetSeat];
      this.revolver.group.visible = true;
      this.revolver.group.position.set(targetLayout.boxAnchor.x, TABLE_HEIGHT + 0.28, targetLayout.boxAnchor.z);
      this.revolver.group.rotation.set(0, targetLayout.rotY + Math.PI, 0);
      this.setCharacterMood(state.rouletteTargetId, 'shiver', 4.0);
      this.focusAllHeadsOn(targetLayout.pos);

      if (targetSeat === 0) {
        this.camTargetPos.set(0, 1.72, 1.98);
        this.camTargetLook.set(0, 1.15, 0.35);
      } else {
        this.camTargetPos.set(targetLayout.pos.x * 0.18, 1.78, 1.88);
        this.camTargetLook.set(targetLayout.pos.x * 0.72, 1.44, targetLayout.pos.z * 0.72);
      }
    } else if (state.phase === 'RENT_COLLECTION') {
      this.revolver.group.visible = false;
      this.mysteryBox.setLidMode('closed');
      this.mysteryBox.slideTo(0, 0, 0);
      this.focusAllHeadsOn(new THREE.Vector3(0, 1.8, -3.2));
      this.camTargetPos.set(0, 1.88, 1.35);
      this.camTargetLook.set(0, 1.72, -3.2);
    } else if (state.phase === 'GAME_OVER') {
      this.revolver.group.visible = false;
      this.camTargetPos.set(0, 2.05, 2.55);
      this.camTargetLook.set(0, 1.42, -1.0);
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
    this.screenShake = 0.07;
  }

  public triggerRevolverBang(): void {
    this.revolver.triggerBang();
    this.screenShake = 0.34;
  }

  public triggerTableSlam(): void {
    this.screenShake = 0.1;
  }

  private focusAllHeadsOn(worldTarget: THREE.Vector3): void {
    const target = worldTarget.clone();
    target.y = Math.max(1.15, target.y);
    this.characterRigs.forEach(({ rig }) => rig.setLookTarget(target));
  }

  public getPlayerScreenPos(playerId: string): { x: number; y: number; visible: boolean } {
    if (playerId === 'landlord-owl') {
      const p = new THREE.Vector3(0, 2.15, -3.15);
      p.project(this.camera);
      return {
        x: (p.x * 0.5 + 0.5) * window.innerWidth,
        y: (-p.y * 0.5 + 0.5) * window.innerHeight,
        visible: p.z < 1,
      };
    }

    const entry = this.characterRigs.get(playerId);
    if (!entry) return { x: window.innerWidth / 2, y: window.innerHeight - 220, visible: true };
    if (entry.seat === 0) {
      return { x: window.innerWidth / 2, y: window.innerHeight - 215, visible: true };
    }

    const headPos = entry.rig.getHeadWorldPosition();
    headPos.project(this.camera);
    return {
      x: THREE.MathUtils.clamp((headPos.x * 0.5 + 0.5) * window.innerWidth, 140, window.innerWidth - 140),
      y: THREE.MathUtils.clamp((-headPos.y * 0.5 + 0.5) * window.innerHeight, 84, window.innerHeight - 190),
      visible: headPos.z < 1,
    };
  }

  private handleResize = (): void => {
    const w = window.innerWidth;
    const h = window.innerHeight;
    this.camera.aspect = w / h;
    this.camera.updateProjectionMatrix();
    this.renderer.setSize(w, h);
    this.composer.setSize(w, h);
  };

  private animate = (): void => {
    this.rafId = requestAnimationFrame(this.animate);
    const dt = Math.min(0.05, this.clock.getDelta());
    const elapsed = this.clock.elapsedTime;

    // Gentle overhead lamp sway & warm Edison flicker
    this.lampGroup.rotation.z = Math.sin(elapsed * 1.05) * 0.032;
    this.lampGroup.rotation.x = Math.cos(elapsed * 0.8) * 0.02;
    this.mainLampLight.intensity = 9.5 + Math.sin(elapsed * 11) * 0.4 + Math.cos(elapsed * 23) * 0.25;

    // Lazy golden dust drift
    this.dustPoints.rotation.y = elapsed * 0.025;

    // Rising cigar smoke wisps from ashtray
    for (const s of this.smokeSprites) {
      const cycle = (elapsed * s.speed + s.offset) % 1;
      s.sprite.position.y = TABLE_HEIGHT + 0.06 + cycle * 0.72;
      s.sprite.position.x = -0.37 + Math.sin(elapsed * 1.4 + s.offset * 6) * 0.06 * cycle;
      s.sprite.scale.setScalar(0.1 + cycle * 0.34);
      (s.sprite.material as THREE.SpriteMaterial).opacity = Math.sin(cycle * Math.PI) * 0.28;
    }

    // Smooth camera director + punchy screen shake
    const camSmooth = 1 - Math.exp(-dt * 3.8);
    this.camera.position.lerp(this.camTargetPos, camSmooth);
    this.currentCamLook.lerp(this.camTargetLook, camSmooth);

    if (this.screenShake > 0.004) {
      this.camera.position.x += (Math.random() - 0.5) * this.screenShake;
      this.camera.position.y += (Math.random() - 0.5) * this.screenShake;
      this.screenShake *= Math.exp(-dt * 12);
    }
    this.camera.lookAt(this.currentCamLook);

    this.mysteryBox.update(dt, elapsed);
    this.revolver.update(dt);
    this.landlordOwl.update(dt, elapsed);
    this.characterRigs.forEach(({ rig }) => rig.update(dt, elapsed));

    this.composer.render();
  };

  public dispose(): void {
    cancelAnimationFrame(this.rafId);
    window.removeEventListener('resize', this.handleResize);
    this.renderer.dispose();
  }
}
