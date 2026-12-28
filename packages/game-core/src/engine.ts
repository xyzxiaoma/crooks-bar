import { CHARACTER_ORDER, CHARACTERS, LANDLORD_OWL } from './characters.js';
import type {
  CheatCardType,
  GameAction,
  GameConfig,
  GameEvent,
  GameState,
  ItemType,
  MysteryBoxState,
  PlayerState,
  RentOutcome,
  RoundResolution,
} from './types.js';

export const INITIAL_CHIPS = 1000;
export const ROUNDS_PER_NIGHT = 3;
export const MIN_ASKING_PRICE = 200;
export const MAX_ASKING_PRICE = 1200;
export const PRICE_STEP = 50;
export const PASS_DISCOUNT = 50;
export const MIN_PASSED_PRICE = 100;
export const MAX_CHEAT_CARDS = 3;

export function getRentForNight(night: number): number {
  if (night <= 1) return 1000;
  if (night === 2) return 1500;
  if (night === 3) return 2200;
  return 2200 + (night - 3) * 800;
}

/** Deterministic PRNG (Mulberry32 step). Returns [float in [0,1), nextState]. */
export function nextRandom(rngState: number): [number, number] {
  let t = (rngState + 0x6d2b79f5) | 0;
  const nextState = t;
  t = Math.imul(t ^ (t >>> 15), t | 1);
  t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
  const value = ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  return [value, nextState];
}

function pickFrom<T>(arr: readonly T[], rngState: number): [T, number] {
  const [r, next] = nextRandom(rngState);
  const idx = Math.min(arr.length - 1, Math.floor(r * arr.length));
  return [arr[idx], next];
}

function rollCheatCard(rngState: number): [CheatCardType, number] {
  const [r, next] = nextRandom(rngState);
  return [r < 0.55 ? 'PEEK' : 'SWAP', next];
}

function rollBoxContents(rngState: number): [MysteryBoxState, number] {
  const [r, s1] = nextRandom(rngState);
  let actualItem: ItemType;
  let goldValue = 0;
  let s2 = s1;

  if (r < 0.42) {
    actualItem = 'GOLD';
    const [rGold, sGold] = nextRandom(s1);
    goldValue = rGold < 0.55 ? 1000 : 1200;
    s2 = sGold;
  } else if (r < 0.76) {
    actualItem = 'BOMB';
  } else if (r < 0.9) {
    actualItem = 'SNIPE';
  } else {
    actualItem = 'ROBIN_HOOD';
  }

  return [
    {
      actualItem,
      goldValue,
      swappedBy: null,
      knownBy: [],
    },
    s2,
  ];
}

export function getAlivePlayers(state: GameState): PlayerState[] {
  return state.players.filter((p) => p.alive);
}

export function getPlayer(state: GameState, playerId: string): PlayerState {
  const p = state.players.find((pl) => pl.id === playerId);
  if (!p) throw new Error(`Unknown player: ${playerId}`);
  return p;
}

export function getItemDisplayName(item: ItemType, goldValue = 1000): string {
  switch (item) {
    case 'GOLD':
      return `💰 巨额金币 (+${goldValue})`;
    case 'BOMB':
      return '💣 定时炸弹';
    case 'SNIPE':
      return '🔫 借刀杀人';
    case 'ROBIN_HOOD':
      return '💸 劫富济贫';
  }
}

export function getCheatCardDisplayName(card: CheatCardType): string {
  return card === 'PEEK' ? '👁️ 偷窥镜' : '🎭 掉包计';
}

export function getRevolverOddsText(player: PlayerState): string {
  const remaining = Math.max(1, player.revolver.totalChambers - player.revolver.shotsFired);
  return `1/${remaining}`;
}

function cloneState(state: GameState): GameState {
  return {
    ...state,
    players: state.players.map((p) => ({
      ...p,
      revolver: { ...p.revolver },
      cheatCards: [...p.cheatCards],
      stats: { ...p.stats },
    })),
    box: {
      ...state.box,
      knownBy: [...state.box.knownBy],
    },
    buyerQueue: [...state.buyerQueue],
    lastResolution: state.lastResolution ? { ...state.lastResolution } : null,
    rentQueue: [...state.rentQueue],
    rentOutcomes: state.rentOutcomes.map((o) => ({ ...o })),
    events: [...state.events],
  };
}

function pushEvent(
  state: GameState,
  event: Omit<GameEvent, 'id'>
): void {
  state.events.push({
    ...event,
    id: state.nextEventId++,
  });
  // Keep log bounded to last 60 events
  if (state.events.length > 60) {
    state.events = state.events.slice(-60);
  }
}

function pushCharacterQuip(
  state: GameState,
  playerId: string,
  category: keyof (typeof CHARACTERS)['don-porky']['quips']
): void {
  const player = getPlayer(state, playerId);
  const profile = CHARACTERS[player.characterId];
  const lines = profile.quips[category];
  if (!lines || lines.length === 0) return;
  const [line, nextRng] = pickFrom(lines, state.rngState);
  state.rngState = nextRng;
  pushEvent(state, {
    type: 'SPEECH',
    actorId: playerId,
    text: line,
  });
}

function getNextAliveSeatAfter(players: PlayerState[], currentSeat: number): PlayerState {
  for (let offset = 1; offset <= players.length; offset++) {
    const candidate = players[(currentSeat + offset) % players.length];
    if (candidate.alive) return candidate;
  }
  throw new Error('No alive players remain');
}

function buildClockwiseBuyerQueue(players: PlayerState[], merchantId: string): string[] {
  const merchant = players.find((p) => p.id === merchantId);
  if (!merchant) return [];
  const queue: string[] = [];
  for (let offset = 1; offset < players.length; offset++) {
    const candidate = players[(merchant.seat + offset) % players.length];
    if (candidate.alive && candidate.id !== merchantId) {
      queue.push(candidate.id);
    }
  }
  return queue;
}

function dealNightCheatCards(state: GameState): void {
  for (const player of state.players) {
    if (!player.alive) continue;
    if (player.cheatCards.length < MAX_CHEAT_CARDS) {
      const [card, nextRng] = rollCheatCard(state.rngState);
      state.rngState = nextRng;
      player.cheatCards.push(card);
    }
  }
}

function startNewRound(state: GameState, nextMerchantId: string): void {
  const [box, nextRng] = rollBoxContents(state.rngState);
  state.rngState = nextRng;
  box.knownBy = [nextMerchantId];

  state.merchantId = nextMerchantId;
  state.box = box;
  state.askingPrice = 500;
  state.buyerQueue = buildClockwiseBuyerQueue(state.players, nextMerchantId);
  state.currentBuyerId = null;
  state.lastResolution = null;
  state.rouletteTargetId = null;
  state.rouletteReason = null;
  state.snipeShooterId = null;
  state.phase = 'MERCHANT_PEEK_AND_PRICE';

  const merchant = getPlayer(state, nextMerchantId);
  pushEvent(state, {
    type: 'ROUND_STARTED',
    actorId: nextMerchantId,
    text: `第 ${state.night} 夜 · 第 ${state.roundInNight}/${ROUNDS_PER_NIGHT} 轮：${merchant.name} 坐庄当掌柜！`,
  });
}

function checkGameOver(state: GameState): boolean {
  const alive = getAlivePlayers(state);
  if (alive.length <= 1) {
    state.phase = 'GAME_OVER';
    state.winnerId = alive[0]?.id ?? null;
    state.currentBuyerId = null;
    state.rouletteTargetId = null;
    state.snipeShooterId = null;
    const winnerText = alive[0]
      ? `🏆 ${alive[0].name} 笑到了最后，成为《奸商酒馆》今晚的唯一幸存者！`
      : '酒馆鸦雀无声，无人生还……';
    pushEvent(state, {
      type: 'GAME_OVER',
      actorId: state.winnerId ?? undefined,
      text: winnerText,
    });
    return true;
  }
  return false;
}

function finishRoundOrStartRent(state: GameState): void {
  if (checkGameOver(state)) return;

  if (state.roundInNight >= ROUNDS_PER_NIGHT) {
    // Trigger Landlord Owl rent collection
    const rent = state.rentAmount;
    const outcomes: RentOutcome[] = [];
    const rentRouletteQueue: string[] = [];

    const [owlQuote, nextRng] = pickFrom(LANDLORD_OWL.rentQuotes, state.rngState);
    state.rngState = nextRng;
    pushEvent(state, {
      type: 'SPEECH',
      actorId: 'landlord-owl',
      text: owlQuote,
    });

    for (const player of state.players) {
      if (!player.alive) continue;
      if (player.chips >= rent) {
        player.chips -= rent;
        outcomes.push({
          playerId: player.id,
          paid: true,
          amountPaid: rent,
          needsRoulette: false,
        });
        pushEvent(state, {
          type: 'RENT_PAID',
          actorId: player.id,
          amount: rent,
          text: `${player.name} 交清了 ${rent} 筹码房租，躲过一劫。`,
        });
      } else {
        const seized = player.chips;
        player.chips = 0;
        outcomes.push({
          playerId: player.id,
          paid: false,
          amountPaid: seized,
          needsRoulette: true,
        });
        rentRouletteQueue.push(player.id);
        pushEvent(state, {
          type: 'RENT_DEFAULTED',
          actorId: player.id,
          amount: seized,
          text: `${player.name} 交不起 ${rent} 房租！余额清零，必须立刻吃一发左轮！`,
        });
      }
    }

    state.rentOutcomes = outcomes;
    state.rentQueue = rentRouletteQueue;
    state.phase = 'RENT_COLLECTION';
    state.currentBuyerId = null;
    state.rouletteTargetId = null;
    state.rouletteReason = null;
    return;
  }

  // Otherwise advance to next round within the same night
  state.roundInNight += 1;
  state.totalRound += 1;
  const prevMerchant = getPlayer(state, state.merchantId);
  const nextMerchant = getNextAliveSeatAfter(state.players, prevMerchant.seat);
  startNewRound(state, nextMerchant.id);
}

function advanceToNextNight(state: GameState): void {
  if (checkGameOver(state)) return;

  state.night += 1;
  state.roundInNight = 1;
  state.totalRound += 1;
  state.rentAmount = getRentForNight(state.night);
  state.rentOutcomes = [];
  state.rentQueue = [];

  dealNightCheatCards(state);
  pushEvent(state, {
    type: 'NIGHT_STARTED',
    text: `🌙 第 ${state.night} 夜降临！本夜房租升至 ${state.rentAmount}，全员获发 1 张黑市老千牌。`,
  });

  const prevMerchant = getPlayer(state, state.merchantId);
  const nextMerchant = getNextAliveSeatAfter(state.players, prevMerchant.seat);
  startNewRound(state, nextMerchant.id);
}

export function createGame(config: GameConfig): GameState {
  const seed = config.seed ?? (Date.now() & 0x7fffffff);
  let rngState = seed || 1337;

  // Put human in seat 0, fill remaining 3 seats with the other 3 characters
  const otherCharacters = CHARACTER_ORDER.filter((id) => id !== config.humanCharacterId);
  const orderedCharacters = [config.humanCharacterId, ...otherCharacters];

  const players: PlayerState[] = orderedCharacters.map((charId, idx) => {
    const profile = CHARACTERS[charId];
    const [rBullet, s1] = nextRandom(rngState);
    rngState = s1;
    const bulletSlot = Math.floor(rBullet * 6);
    const isHuman = idx === 0;
    return {
      id: `p${idx}`,
      seat: idx as 0 | 1 | 2 | 3,
      name: isHuman ? (config.humanName?.trim() || `${profile.name} (你)`) : profile.name,
      characterId: charId,
      isHuman,
      chips: INITIAL_CHIPS,
      alive: true,
      revolver: {
        shotsFired: 0,
        totalChambers: 6,
        bulletSlot,
      },
      cheatCards: [],
      stats: {
        boxesBought: 0,
        bombsSurvived: 0,
        profitsEarned: 0,
        swindlesLanded: 0,
      },
    };
  });

  // Pick a random starting merchant (or seat 0? Random keeps every match fresh, or seat 0 so human gets instant agency!)
  // Let's make human seat 0 start as merchant on Round 1 so the player immediately experiences peeking & pricing!
  const startingMerchantId = players[0].id;

  const state: GameState = {
    seed,
    rngState,
    phase: 'MERCHANT_PEEK_AND_PRICE',
    night: 1,
    roundInNight: 1,
    totalRound: 1,
    rentAmount: getRentForNight(1),
    players,
    merchantId: startingMerchantId,
    box: {
      actualItem: 'GOLD',
      goldValue: 1000,
      swappedBy: null,
      knownBy: [startingMerchantId],
    },
    askingPrice: 500,
    buyerQueue: [],
    currentBuyerId: null,
    lastResolution: null,
    rouletteTargetId: null,
    rouletteReason: null,
    snipeShooterId: null,
    rentQueue: [],
    rentOutcomes: [],
    winnerId: null,
    events: [],
    nextEventId: 1,
  };

  dealNightCheatCards(state);
  pushEvent(state, {
    type: 'GAME_STARTED',
    text: `欢迎来到《奸商酒馆》！初始 1000 筹码，第 1 夜房租 ${state.rentAmount}，每人获发 1 张老千牌。`,
  });
  startNewRound(state, startingMerchantId);

  return state;
}

export function canPlayerAffordCurrentBox(state: GameState, playerId: string): boolean {
  const player = getPlayer(state, playerId);
  return player.alive && player.chips >= state.askingPrice;
}

export function dispatchAction(prevState: GameState, action: GameAction): GameState {
  const state = cloneState(prevState);

  switch (action.type) {
    case 'SET_PRICE': {
      if (state.phase !== 'MERCHANT_PEEK_AND_PRICE') {
        throw new Error(`Invalid phase for SET_PRICE: ${state.phase}`);
      }
      if (action.playerId !== state.merchantId) {
        throw new Error('Only the merchant can set the price');
      }

      const clampedPrice = Math.max(
        MIN_ASKING_PRICE,
        Math.min(MAX_ASKING_PRICE, Math.round(action.price / PRICE_STEP) * PRICE_STEP)
      );
      const merchant = getPlayer(state, state.merchantId);

      if (action.useSwap) {
        const swapIdx = merchant.cheatCards.indexOf('SWAP');
        if (swapIdx === -1) {
          throw new Error('Merchant does not hold a SWAP card');
        }
        merchant.cheatCards.splice(swapIdx, 1);
        state.box.actualItem = 'BOMB';
        state.box.goldValue = 0;
        state.box.swappedBy = merchant.id;
        state.box.knownBy = [merchant.id];
        pushEvent(state, {
          type: 'CHEAT_SWAP',
          actorId: merchant.id,
          text: `${merchant.name} 推盒瞬间手腕微动……（盒内已被秘密掉包！）`,
        });
      }

      state.askingPrice = clampedPrice;
      state.buyerQueue = buildClockwiseBuyerQueue(state.players, state.merchantId);
      state.currentBuyerId = state.buyerQueue[0] ?? null;
      state.phase = 'BUYER_DECISION';

      pushEvent(state, {
        type: 'MERCHANT_PRICED',
        actorId: merchant.id,
        amount: clampedPrice,
        text: `${merchant.name} 拍桌定价 ${clampedPrice} 筹码，把黑匣子推给下家！`,
      });

      if (state.box.actualItem === 'GOLD') {
        pushCharacterQuip(state, merchant.id, 'pitchGold');
      } else if (state.box.actualItem === 'BOMB') {
        pushCharacterQuip(state, merchant.id, 'pitchBomb');
      } else {
        pushCharacterQuip(state, merchant.id, 'pitchSpecial');
      }

      return state;
    }

    case 'USE_PEEK': {
      if (state.phase !== 'BUYER_DECISION' || action.playerId !== state.currentBuyerId) {
        throw new Error('USE_PEEK only allowed for the active buyer');
      }
      const buyer = getPlayer(state, action.playerId);
      const idx = buyer.cheatCards.indexOf('PEEK');
      if (idx === -1) throw new Error('Buyer does not hold a PEEK card');

      buyer.cheatCards.splice(idx, 1);
      if (!state.box.knownBy.includes(buyer.id)) {
        state.box.knownBy.push(buyer.id);
      }

      pushEvent(state, {
        type: 'CHEAT_PEEK',
        actorId: buyer.id,
        text: `${buyer.name} 掏出 👁️ 偷窥镜，偷偷掀开盒缝瞄了一眼！`,
      });
      pushCharacterQuip(state, buyer.id, 'peekShock');
      return state;
    }

    case 'USE_SWAP': {
      const canMerchantSwap =
        state.phase === 'MERCHANT_PEEK_AND_PRICE' && action.playerId === state.merchantId;
      const canBuyerSwap =
        state.phase === 'BUYER_DECISION' && action.playerId === state.currentBuyerId;

      if (!canMerchantSwap && !canBuyerSwap) {
        throw new Error('USE_SWAP only allowed on your active turn');
      }

      const actor = getPlayer(state, action.playerId);
      const idx = actor.cheatCards.indexOf('SWAP');
      if (idx === -1) throw new Error('Player does not hold a SWAP card');

      actor.cheatCards.splice(idx, 1);
      state.box.actualItem = 'BOMB';
      state.box.goldValue = 0;
      state.box.swappedBy = actor.id;
      // Previous peekers no longer know the fresh swap unless they are the swapper
      state.box.knownBy = [actor.id];

      pushEvent(state, {
        type: 'CHEAT_SWAP',
        actorId: actor.id,
        text: `${actor.name} 趁人不备发动 🎭 掉包计，盒里被悄悄换成了定时炸弹！`,
      });
      pushCharacterQuip(state, actor.id, 'swapEvil');
      return state;
    }

    case 'BUY_BOX': {
      if (state.phase !== 'BUYER_DECISION' || action.playerId !== state.currentBuyerId) {
        throw new Error('BUY_BOX only allowed for the active buyer');
      }
      const buyer = getPlayer(state, action.playerId);
      const merchant = getPlayer(state, state.merchantId);
      if (buyer.chips < state.askingPrice) {
        throw new Error('Buyer cannot afford the asking price');
      }

      const paid = state.askingPrice;
      buyer.chips -= paid;
      merchant.chips += paid;
      buyer.stats.boxesBought += 1;

      const item = state.box.actualItem;
      const goldValue = state.box.goldValue;
      let robinHoodTargetId: string | null = null;
      let headline = '';

      if (item === 'GOLD') {
        buyer.chips += goldValue;
        const net = goldValue - paid;
        if (net > 0) buyer.stats.profitsEarned += net;
        headline = `${buyer.name} 花 ${paid} 买下黑匣子，开出 💰 ${goldValue} 金币（净赚 ${net >= 0 ? '+' : ''}${net}）！`;
      } else if (item === 'BOMB') {
        merchant.stats.swindlesLanded += 1;
        headline = `💥 惨遭套路！${buyer.name} 花 ${paid} 买到一颗 💣 定时炸弹！`;
      } else if (item === 'SNIPE') {
        headline = `🔫 局势反转！${buyer.name} 开出【借刀杀人】，可指定任意一人立刻开枪！`;
      } else if (item === 'ROBIN_HOOD') {
        const alive = getAlivePlayers(state);
        const others = alive.filter((p) => p.id !== buyer.id);
        let richest = buyer;
        for (const p of others) {
          if (p.chips > richest.chips) {
            richest = p;
          }
        }
        if (richest.id !== buyer.id) {
          robinHoodTargetId = richest.id;
          const buyerChips = buyer.chips;
          buyer.chips = richest.chips;
          richest.chips = buyerChips;
          headline = `💸 劫富济贫！${buyer.name} 与首富 ${richest.name} 互换了全部筹码！`;
        } else {
          headline = `💸 劫富济贫！结果 ${buyer.name} 自己就是首富，换了个寂寞……`;
        }
      }

      const resolution: RoundResolution = {
        kind: 'BOUGHT',
        buyerId: buyer.id,
        merchantId: merchant.id,
        pricePaid: paid,
        revealedItem: item,
        goldValue,
        swapped: state.box.swappedBy !== null,
        robinHoodTargetId,
        headline,
      };
      state.lastResolution = resolution;
      state.phase = 'BOX_REVEAL';

      pushEvent(state, {
        type: 'BOX_BOUGHT',
        actorId: buyer.id,
        targetId: merchant.id,
        amount: paid,
        item,
        text: headline,
      });

      if (item === 'BOMB') {
        pushCharacterQuip(state, merchant.id, 'swindleSuccess');
      } else {
        pushCharacterQuip(state, buyer.id, 'buyBold');
      }

      return state;
    }

    case 'PASS_BOX': {
      if (state.phase !== 'BUYER_DECISION' || action.playerId !== state.currentBuyerId) {
        throw new Error('PASS_BOX only allowed for the active buyer');
      }
      const buyer = getPlayer(state, action.playerId);
      pushCharacterQuip(state, buyer.id, 'passSuspicious');

      const remaining = state.buyerQueue.slice(1);
      state.buyerQueue = remaining;

      if (remaining.length > 0) {
        state.askingPrice = Math.max(MIN_PASSED_PRICE, state.askingPrice - PASS_DISCOUNT);
        state.currentBuyerId = remaining[0];
        pushEvent(state, {
          type: 'BUYER_PASSED',
          actorId: buyer.id,
          amount: state.askingPrice,
          text: `${buyer.name} 嫌贵跳过！黑匣子滑给下家，价格降至 ${state.askingPrice}。`,
        });
        return state;
      }

      // Everyone passed -> unsold fallback back to merchant!
      state.currentBuyerId = null;
      const merchant = getPlayer(state, state.merchantId);
      const item = state.box.actualItem;
      const headline =
        item === 'BOMB'
          ? `💣 无人上钩！炸弹退回掌柜 ${merchant.name} 手中，自作自受必须开枪！`
          : `📦 全部流拍！盒内 ${getItemDisplayName(item, state.box.goldValue)} 被酒馆没收，${merchant.name} 颗粒无收！`;

      state.lastResolution = {
        kind: 'UNSOLD',
        buyerId: null,
        merchantId: merchant.id,
        pricePaid: 0,
        revealedItem: item,
        goldValue: state.box.goldValue,
        swapped: state.box.swappedBy !== null,
        headline,
      };
      state.phase = 'BOX_REVEAL';

      pushEvent(state, {
        type: 'BOX_UNSOLD',
        actorId: merchant.id,
        item,
        text: headline,
      });

      if (item === 'BOMB') {
        pushCharacterQuip(state, merchant.id, 'bombSelf');
      }

      return state;
    }

    case 'CONTINUE_AFTER_REVEAL': {
      if (state.phase !== 'BOX_REVEAL' || !state.lastResolution) {
        throw new Error('CONTINUE_AFTER_REVEAL only valid in BOX_REVEAL phase');
      }
      const res = state.lastResolution;

      if (res.kind === 'BOUGHT') {
        if (res.revealedItem === 'BOMB' && res.buyerId) {
          state.phase = 'ROULETTE';
          state.rouletteTargetId = res.buyerId;
          state.rouletteReason = 'BOMB';
          return state;
        }
        if (res.revealedItem === 'SNIPE' && res.buyerId) {
          state.phase = 'SNIPE_TARGET';
          state.snipeShooterId = res.buyerId;
          return state;
        }
        // GOLD or ROBIN_HOOD: round ends cleanly
        finishRoundOrStartRent(state);
        return state;
      }

      // UNSOLD
      if (res.revealedItem === 'BOMB') {
        state.phase = 'ROULETTE';
        state.rouletteTargetId = res.merchantId;
        state.rouletteReason = 'UNSOLD_BOMB';
        return state;
      }

      // Non-bomb unsold -> confiscated, end round
      finishRoundOrStartRent(state);
      return state;
    }

    case 'CHOOSE_SNIPE_TARGET': {
      if (state.phase !== 'SNIPE_TARGET' || action.playerId !== state.snipeShooterId) {
        throw new Error('CHOOSE_SNIPE_TARGET only valid for snipe shooter');
      }
      const target = getPlayer(state, action.targetId);
      if (!target.alive || target.id === action.playerId) {
        throw new Error('Snipe target must be another alive player');
      }
      const shooter = getPlayer(state, action.playerId);

      pushEvent(state, {
        type: 'SNIPE_CHOSEN',
        actorId: shooter.id,
        targetId: target.id,
        text: `🔫 ${shooter.name} 把枪口指向了 ${target.name}！`,
      });

      state.phase = 'ROULETTE';
      state.rouletteTargetId = target.id;
      state.rouletteReason = 'SNIPE';
      state.snipeShooterId = null;
      return state;
    }

    case 'PULL_TRIGGER': {
      if (state.phase !== 'ROULETTE' || action.playerId !== state.rouletteTargetId) {
        throw new Error('PULL_TRIGGER only valid for the roulette target');
      }
      const victim = getPlayer(state, action.playerId);
      const isLiveRound = victim.revolver.shotsFired === victim.revolver.bulletSlot;
      const reason = state.rouletteReason;

      if (isLiveRound) {
        victim.alive = false;
        victim.revolver.shotsFired += 1;
        pushEvent(state, {
          type: 'ROULETTE_BANG',
          actorId: victim.id,
          text: `💥 砰！！实弹击发——${victim.name} 当场倒在牌桌上！`,
        });
        pushCharacterQuip(state, victim.id, 'rouletteDie');
      } else {
        victim.revolver.shotsFired += 1;
        victim.stats.bombsSurvived += 1;
        const oddsNow = getRevolverOddsText(victim);
        pushEvent(state, {
          type: 'ROULETTE_CLICK',
          actorId: victim.id,
          text: `🔫 咔哒——空枪！${victim.name} 捡回一条命（下次概率升至 ${oddsNow}）。`,
        });
        pushCharacterQuip(state, victim.id, 'rouletteSurvive');
      }

      state.rouletteTargetId = null;
      state.rouletteReason = null;

      if (checkGameOver(state)) {
        return state;
      }

      if (reason === 'RENT') {
        // Continue remaining rent defaulters or advance to next night
        if (state.rentQueue.length > 0) {
          state.phase = 'RENT_COLLECTION';
          return state;
        }
        advanceToNextNight(state);
        return state;
      }

      finishRoundOrStartRent(state);
      return state;
    }

    case 'ADVANCE_RENT': {
      if (state.phase !== 'RENT_COLLECTION') {
        throw new Error('ADVANCE_RENT only valid in RENT_COLLECTION phase');
      }
      if (state.rentQueue.length > 0) {
        const nextDefaulterId = state.rentQueue.shift()!;
        const defaulter = getPlayer(state, nextDefaulterId);
        if (defaulter.alive) {
          pushCharacterQuip(state, defaulter.id, 'rentBroke');
          state.phase = 'ROULETTE';
          state.rouletteTargetId = defaulter.id;
          state.rouletteReason = 'RENT';
          return state;
        }
      }
      advanceToNextNight(state);
      return state;
    }
  }
}
