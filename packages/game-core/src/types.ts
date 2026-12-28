export type CharacterId = 'don-porky' | 'clucky' | 'madame-foxy' | 'deadpan-shiba';

export type ItemType = 'GOLD' | 'BOMB' | 'SNIPE' | 'ROBIN_HOOD';

export type CheatCardType = 'PEEK' | 'SWAP';

export type GamePhase =
  | 'MERCHANT_PEEK_AND_PRICE'
  | 'BUYER_DECISION'
  | 'BOX_REVEAL'
  | 'SNIPE_TARGET'
  | 'ROULETTE'
  | 'RENT_COLLECTION'
  | 'GAME_OVER';

export interface RevolverState {
  /** Number of triggers pulled so far (0..5). */
  shotsFired: number;
  /** Total chambers in the cylinder (always 6). */
  totalChambers: number;
  /** Secret chamber index (0..5) holding the single live round. */
  bulletSlot: number;
}

export interface PlayerState {
  id: string;
  seat: 0 | 1 | 2 | 3;
  name: string;
  characterId: CharacterId;
  isHuman: boolean;
  chips: number;
  alive: boolean;
  revolver: RevolverState;
  cheatCards: CheatCardType[];
  /** Number of rounds survived / stats */
  stats: {
    boxesBought: number;
    bombsSurvived: number;
    profitsEarned: number;
    swindlesLanded: number;
  };
}

export interface MysteryBoxState {
  actualItem: ItemType;
  /** Only meaningful when actualItem === 'GOLD' (1000 or 1200). */
  goldValue: number;
  /** Whether someone tampered with the box via 🎭 掉包计 this round. */
  swappedBy: string | null;
  /** Player IDs who currently know the real contents of the box. */
  knownBy: string[];
}

export interface RentOutcome {
  playerId: string;
  paid: boolean;
  amountPaid: number;
  needsRoulette: boolean;
}

export interface RoundResolution {
  kind: 'BOUGHT' | 'UNSOLD';
  buyerId: string | null;
  merchantId: string;
  pricePaid: number;
  revealedItem: ItemType;
  goldValue: number;
  swapped: boolean;
  /** For ROBIN_HOOD: who chips were swapped with (if any). */
  robinHoodTargetId?: string | null;
  /** Summary headline for UI */
  headline: string;
}

export interface GameEvent {
  id: number;
  type:
    | 'GAME_STARTED'
    | 'NIGHT_STARTED'
    | 'ROUND_STARTED'
    | 'MERCHANT_PRICED'
    | 'CHEAT_PEEK'
    | 'CHEAT_SWAP'
    | 'BUYER_PASSED'
    | 'BOX_BOUGHT'
    | 'BOX_UNSOLD'
    | 'SNIPE_CHOSEN'
    | 'ROULETTE_CLICK'
    | 'ROULETTE_BANG'
    | 'RENT_PAID'
    | 'RENT_DEFAULTED'
    | 'SPEECH'
    | 'GAME_OVER';
  actorId?: string;
  targetId?: string;
  text: string;
  amount?: number;
  item?: ItemType;
}

export interface GameState {
  seed: number;
  rngState: number;
  phase: GamePhase;
  night: number;
  /** 1..3 within each night */
  roundInNight: number;
  totalRound: number;
  rentAmount: number;
  players: PlayerState[];
  merchantId: string;
  box: MysteryBoxState;
  askingPrice: number;
  /** Remaining clockwise buyers who haven't acted this round */
  buyerQueue: string[];
  currentBuyerId: string | null;
  /** Pending resolution info while displaying BOX_REVEAL */
  lastResolution: RoundResolution | null;
  /** Who holds the gun in ROULETTE phase */
  rouletteTargetId: string | null;
  rouletteReason: 'BOMB' | 'SNIPE' | 'UNSOLD_BOMB' | 'RENT' | null;
  /** Who is choosing a target in SNIPE_TARGET phase */
  snipeShooterId: string | null;
  /** Queue of alive players who still owe rent roulette during RENT_COLLECTION */
  rentQueue: string[];
  rentOutcomes: RentOutcome[];
  /** Winner player ID once phase === 'GAME_OVER' */
  winnerId: string | null;
  /** Event log for UI / animation director */
  events: GameEvent[];
  nextEventId: number;
}

export type GameAction =
  | { type: 'SET_PRICE'; playerId: string; price: number; useSwap?: boolean }
  | { type: 'USE_PEEK'; playerId: string }
  | { type: 'USE_SWAP'; playerId: string }
  | { type: 'BUY_BOX'; playerId: string }
  | { type: 'PASS_BOX'; playerId: string }
  | { type: 'CONTINUE_AFTER_REVEAL' }
  | { type: 'CHOOSE_SNIPE_TARGET'; playerId: string; targetId: string }
  | { type: 'PULL_TRIGGER'; playerId: string }
  | { type: 'ADVANCE_RENT' };

export interface GameConfig {
  humanCharacterId: CharacterId;
  humanName?: string;
  seed?: number;
}
