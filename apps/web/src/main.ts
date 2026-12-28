import './styles.css';
import {
  createGame,
  decideAiAction,
  dispatchAction,
  type CharacterId,
  type GameAction,
  type GameState,
} from '@crooks-bar/game-core';
import { sound } from './audio/sound.js';
import { TavernScene } from './scene/TavernScene.js';
import { HudOverlay } from './ui/HudOverlay.js';
import { LobbyOverlay } from './ui/LobbyOverlay.js';

const HUMAN_BUYER_SECONDS = 15;

class CrooksBarApp {
  private readonly scene: TavernScene;
  private readonly lobby: LobbyOverlay;
  private readonly hud: HudOverlay;

  private state: GameState | null = null;
  private lastCharacterId: CharacterId = 'deadpan-shiba';
  private aiTimer: number | null = null;
  private revealAutoTimer: number | null = null;
  private buyerCountdownTimer: number | null = null;
  private buyerTimeRemaining = HUMAN_BUYER_SECONDS;
  private bubbleLoopId = 0;

  constructor() {
    const canvas = document.getElementById('scene-canvas') as HTMLCanvasElement;
    const lobbyRoot = document.getElementById('lobby-root') as HTMLElement;
    const hudRoot = document.getElementById('hud-root') as HTMLElement;

    this.scene = new TavernScene(canvas);
    this.hud = new HudOverlay(hudRoot, {
      onAction: (action) => this.handleAction(action),
      onRematch: () => this.startMatch(this.lastCharacterId),
      onBackToLobby: () => this.returnToLobby(),
      getScreenPos: (id) => this.scene.getPlayerScreenPos(id),
    });
    this.hud.hide();

    // Seed background preview table in lobby with the 4 crooks
    const preview = createGame({ humanCharacterId: 'deadpan-shiba', seed: 1001 });
    this.scene.setupPlayers(preview.players);

    this.lobby = new LobbyOverlay(lobbyRoot, (charId) => {
      sound.unlock();
      this.startMatch(charId);
    });

    this.startBubblePositionLoop();
  }

  private startMatch(characterId: CharacterId): void {
    this.clearTimers();
    this.lastCharacterId = characterId;
    this.state = createGame({ humanCharacterId: characterId });

    this.lobby.hide();
    this.hud.resetSession();
    this.hud.show();

    this.scene.setupPlayers(this.state.players);
    this.scene.syncState(this.state);
    this.hud.render(this.state);
    this.scheduleNextAutomaticStep();
  }

  private returnToLobby(): void {
    this.clearTimers();
    this.state = null;
    this.hud.hide();
    this.lobby.show();
  }

  private handleAction(action: GameAction): void {
    if (!this.state) return;
    this.clearTimers();

    const prevPhase = this.state.phase;
    const prevEventCount = this.state.nextEventId;
    try {
      this.state = dispatchAction(this.state, action);
    } catch (err) {
      console.warn('Action rejected:', action, err);
      return;
    }

    // Trigger juicy 3D animations & WebAudio SFX based on what just happened!
    this.triggerJuice(action, prevPhase, prevEventCount, this.state);

    this.scene.syncState(this.state);
    this.hud.render(this.state);
    this.scheduleNextAutomaticStep();
  }

  private triggerJuice(
    action: GameAction,
    _prevPhase: string,
    prevEventId: number,
    nextState: GameState
  ): void {
    const newEvents = nextState.events.filter((e) => e.id >= prevEventId);

    if (action.type === 'SET_PRICE') {
      sound.playTableSlam();
      sound.playBoxSlide();
      this.scene.triggerTableSlam();
      this.scene.setCharacterMood(action.playerId, 'slam', 0.9);
      if (action.useSwap) sound.playCheatWhisper();
    } else if (action.type === 'PASS_BOX') {
      sound.playBoxSlide();
    } else if (action.type === 'USE_PEEK' || action.type === 'USE_SWAP') {
      sound.playCheatWhisper();
      this.scene.setCharacterMood(action.playerId, 'peek', 1.2);
    } else if (action.type === 'BUY_BOX') {
      const item = nextState.lastResolution?.revealedItem;
      if (item === 'GOLD' || item === 'ROBIN_HOOD') {
        sound.playCoinJackpot();
      } else {
        sound.playBombReveal();
      }
    } else if (action.type === 'PULL_TRIGGER') {
      const banged = newEvents.some((e) => e.type === 'ROULETTE_BANG');
      if (banged) {
        sound.playGunshotBang();
        this.scene.triggerRevolverBang();
      } else {
        sound.playTriggerClick();
        this.scene.triggerRevolverClick();
      }
    }

    if (nextState.phase === 'ROULETTE') {
      sound.playCylinderSpin();
      this.scene.triggerRevolverSpin();
    } else if (nextState.phase === 'RENT_COLLECTION' && newEvents.some((e) => e.type === 'RENT_PAID' || e.type === 'RENT_DEFAULTED')) {
      sound.playRentBell();
    }
  }

  private scheduleNextAutomaticStep(): void {
    if (!this.state) return;

    // Auto-advance BOX_REVEAL after 3.2s if user doesn't click Continue
    if (this.state.phase === 'BOX_REVEAL') {
      this.revealAutoTimer = window.setTimeout(() => {
        if (this.state?.phase === 'BOX_REVEAL') {
          this.handleAction({ type: 'CONTINUE_AFTER_REVEAL' });
        }
      }, 3400);
      return;
    }

    // Human buyer 15s countdown (auto-passes on timeout to keep pace lively)
    if (this.state.phase === 'BUYER_DECISION' && this.state.currentBuyerId === 'p0') {
      this.buyerTimeRemaining = HUMAN_BUYER_SECONDS;
      this.hud.setBuyerTimer(this.buyerTimeRemaining, HUMAN_BUYER_SECONDS);
      this.buyerCountdownTimer = window.setInterval(() => {
        this.buyerTimeRemaining -= 0.15;
        this.hud.setBuyerTimer(this.buyerTimeRemaining, HUMAN_BUYER_SECONDS);
        if (this.buyerTimeRemaining <= 0 && this.state?.phase === 'BUYER_DECISION' && this.state.currentBuyerId === 'p0') {
          this.handleAction({ type: 'PASS_BOX', playerId: 'p0' });
        }
      }, 150);
      return;
    }

    // Check if an AI player needs to act next
    const aiAction = decideAiAction(this.state);
    if (aiAction) {
      const delayMs =
        aiAction.type === 'PULL_TRIGGER'
          ? 1650
          : aiAction.type === 'SET_PRICE'
            ? 1500
            : aiAction.type === 'CHOOSE_SNIPE_TARGET'
              ? 1400
              : 1300;
      this.aiTimer = window.setTimeout(() => {
        this.handleAction(aiAction);
      }, delayMs);
    }
  }

  private startBubblePositionLoop(): void {
    const tick = () => {
      this.bubbleLoopId = requestAnimationFrame(tick);
      if (this.state) {
        this.hud.updateBubbles();
      }
    };
    tick();
  }

  private clearTimers(): void {
    if (this.aiTimer !== null) {
      clearTimeout(this.aiTimer);
      this.aiTimer = null;
    }
    if (this.revealAutoTimer !== null) {
      clearTimeout(this.revealAutoTimer);
      this.revealAutoTimer = null;
    }
    if (this.buyerCountdownTimer !== null) {
      clearInterval(this.buyerCountdownTimer);
      this.buyerCountdownTimer = null;
    }
  }

  public dispose(): void {
    this.clearTimers();
    cancelAnimationFrame(this.bubbleLoopId);
    this.scene.dispose();
  }
}

new CrooksBarApp();
