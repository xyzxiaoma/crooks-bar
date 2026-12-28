import { CHARACTERS } from './characters.js';
import {
  MAX_ASKING_PRICE,
  MIN_ASKING_PRICE,
  PRICE_STEP,
  canPlayerAffordCurrentBox,
  getAlivePlayers,
  getPlayer,
} from './engine.js';
import type { GameAction, GameState } from './types.js';

function roundToStep(value: number): number {
  const stepped = Math.round(value / PRICE_STEP) * PRICE_STEP;
  return Math.max(MIN_ASKING_PRICE, Math.min(MAX_ASKING_PRICE, stepped));
}

function jitter(magnitude: number, rand = Math.random): number {
  return (rand() * 2 - 1) * magnitude;
}

/**
 * Decide the next action for the currently active AI player (if any).
 * Returns null if a human player is expected to act or game is over.
 */
export function decideAiAction(state: GameState, rand: () => number = Math.random): GameAction | null {
  switch (state.phase) {
    case 'MERCHANT_PEEK_AND_PRICE': {
      const merchant = getPlayer(state, state.merchantId);
      if (merchant.isHuman) return null;

      const profile = CHARACTERS[merchant.characterId].aiStyle;
      const item = state.box.actualItem;
      const aliveBuyers = getAlivePlayers(state).filter((p) => p.id !== merchant.id);
      const maxBuyerChips = Math.max(200, ...aliveBuyers.map((p) => p.chips));

      let useSwap = false;
      let targetPrice = 550;

      // Should AI secretly swap the box into a BOMB?
      const hasSwap = merchant.cheatCards.includes('SWAP');
      if (hasSwap && item !== 'BOMB') {
        if (item === 'SNIPE' && rand() < 0.72) {
          useSwap = true;
        } else if (item === 'ROBIN_HOOD' && merchant.chips >= maxBuyerChips && rand() < 0.8) {
          useSwap = true;
        } else if (item === 'GOLD' && rand() < 0.25 * profile.chaos) {
          useSwap = true;
        }
      }

      const effectiveItem = useSwap ? 'BOMB' : item;

      if (effectiveItem === 'GOLD') {
        // Price attractively enough to sell while maximizing profit
        const goldVal = state.box.goldValue || 1000;
        const base = goldVal * (0.48 + profile.greed * 0.22);
        targetPrice = base + jitter(150 * (0.4 + profile.chaos), rand);
        // Avoid pricing above what every buyer can afford
        targetPrice = Math.min(targetPrice, Math.max(MIN_ASKING_PRICE, maxBuyerChips));
      } else if (effectiveItem === 'BOMB') {
        // Skilled bluffers price bombs like believable gold (450~650); clumsy/greedy ones overprice or underprice suspiciously
        const base =
          profile.bluffSkill > 0.75
            ? 500 + jitter(100, rand)
            : 350 + profile.greed * 280 + jitter(180 * (0.5 + profile.chaos), rand);
        targetPrice = Math.min(base, Math.max(MIN_ASKING_PRICE, maxBuyerChips));
      } else if (effectiveItem === 'SNIPE') {
        // Merchant usually wants everyone to PASS so nobody shoots them! Price sky-high!
        targetPrice = 950 + profile.greed * 250 + jitter(100 * profile.chaos, rand);
      } else if (effectiveItem === 'ROBIN_HOOD') {
        const isMerchantRichest = aliveBuyers.every((p) => merchant.chips >= p.chips);
        if (isMerchantRichest) {
          // Don't let anyone buy Robin Hood!
          targetPrice = 1050 + jitter(150, rand);
        } else {
          // Tempt a poor player to buy and hurt the rich leader
          targetPrice = 350 + jitter(120, rand);
        }
      }

      return {
        type: 'SET_PRICE',
        playerId: merchant.id,
        price: roundToStep(targetPrice),
        useSwap,
      };
    }

    case 'BUYER_DECISION': {
      if (!state.currentBuyerId) return null;
      const buyer = getPlayer(state, state.currentBuyerId);
      if (buyer.isHuman) return null;

      const profile = CHARACTERS[buyer.characterId].aiStyle;
      const canAfford = canPlayerAffordCurrentBox(state, buyer.id);
      const knowsTruth = state.box.knownBy.includes(buyer.id);

      // 1. Consider using PEEK card if blind and price is tempting / high stakes
      if (!knowsTruth && buyer.cheatCards.includes('PEEK') && canAfford) {
        const peekChance = state.askingPrice <= 650 ? 0.45 : 0.28;
        if (rand() < peekChance) {
          return { type: 'USE_PEEK', playerId: buyer.id };
        }
      }

      // 2. If AI knows the truth (via PEEK)
      if (knowsTruth) {
        const item = state.box.actualItem;
        if (item === 'GOLD') {
          if (canAfford && state.askingPrice < state.box.goldValue - 50) {
            return { type: 'BUY_BOX', playerId: buyer.id };
          }
          return { type: 'PASS_BOX', playerId: buyer.id };
        }
        if (item === 'BOMB') {
          return { type: 'PASS_BOX', playerId: buyer.id };
        }
        if (item === 'SNIPE') {
          if (canAfford && state.askingPrice <= 700) {
            return { type: 'BUY_BOX', playerId: buyer.id };
          }
          return { type: 'PASS_BOX', playerId: buyer.id };
        }
        if (item === 'ROBIN_HOOD') {
          const richest = Math.max(...getAlivePlayers(state).map((p) => p.chips));
          if (canAfford && richest - (buyer.chips - state.askingPrice) >= 350) {
            return { type: 'BUY_BOX', playerId: buyer.id };
          }
          return { type: 'PASS_BOX', playerId: buyer.id };
        }
      }

      // 3. Blind buyer considering SWAP sabotage right before passing to next buyer!
      if (
        buyer.cheatCards.includes('SWAP') &&
        state.buyerQueue.length > 1 &&
        state.askingPrice <= 500 &&
        rand() < 0.24
      ) {
        return { type: 'USE_SWAP', playerId: buyer.id };
      }

      if (!canAfford) {
        return { type: 'PASS_BOX', playerId: buyer.id };
      }

      // 4. Blind probabilistic evaluation based on price, rent pressure, and character personality
      const rentDeficit = Math.max(0, state.rentAmount - buyer.chips);
      const urgencyBonus =
        rentDeficit > 0 ? (state.roundInNight >= 3 ? 0.34 : 0.16) : 0;

      // Very cheap prices (<= 250) feel either like a desperate bomb dump OR a steal
      const suspiciouslyCheapPenalty = state.askingPrice <= 250 ? -0.18 : 0;
      const priceAttractiveness = Math.max(0, (850 - state.askingPrice) / 700); // 0..~1

      const buyProbability =
        0.12 +
        priceAttractiveness * 0.42 +
        profile.riskAppetite * 0.22 +
        urgencyBonus +
        suspiciouslyCheapPenalty +
        jitter(0.18 * profile.chaos, rand);

      if (rand() < buyProbability) {
        return { type: 'BUY_BOX', playerId: buyer.id };
      }

      return { type: 'PASS_BOX', playerId: buyer.id };
    }

    case 'SNIPE_TARGET': {
      if (!state.snipeShooterId) return null;
      const shooter = getPlayer(state, state.snipeShooterId);
      if (shooter.isHuman) return null;

      const targets = getAlivePlayers(state).filter((p) => p.id !== shooter.id);
      if (targets.length === 0) return null;

      // Prefer shooting the merchant who tried to scam them, or the richest threat
      targets.sort((a, b) => {
        const scoreA = a.chips + (a.id === state.merchantId ? 400 : 0) + a.revolver.shotsFired * 150;
        const scoreB = b.chips + (b.id === state.merchantId ? 400 : 0) + b.revolver.shotsFired * 150;
        return scoreB - scoreA;
      });

      const chosen = rand() < 0.78 ? targets[0] : targets[Math.floor(rand() * targets.length)];
      return {
        type: 'CHOOSE_SNIPE_TARGET',
        playerId: shooter.id,
        targetId: chosen.id,
      };
    }

    case 'ROULETTE': {
      if (!state.rouletteTargetId) return null;
      const target = getPlayer(state, state.rouletteTargetId);
      if (target.isHuman) return null;

      return {
        type: 'PULL_TRIGGER',
        playerId: target.id,
      };
    }

    default:
      return null;
  }
}
