import { describe, expect, it } from 'vitest';
import {
  INITIAL_CHIPS,
  PASS_DISCOUNT,
  createGame,
  decideAiAction,
  dispatchAction,
  getAlivePlayers,
  getRentForNight,
} from './index.js';

describe('@crooks-bar/game-core engine', () => {
  it('initializes 4 players with 1000 chips, 6-chamber revolvers, and 1 cheat card each', () => {
    const state = createGame({ humanCharacterId: 'deadpan-shiba', seed: 42 });
    expect(state.players).toHaveLength(4);
    expect(state.players[0].isHuman).toBe(true);
    expect(state.players[0].characterId).toBe('deadpan-shiba');
    expect(new Set(state.players.map((p) => p.characterId)).size).toBe(4);
    for (const p of state.players) {
      expect(p.chips).toBe(INITIAL_CHIPS);
      expect(p.alive).toBe(true);
      expect(p.revolver.totalChambers).toBe(6);
      expect(p.revolver.shotsFired).toBe(0);
      expect(p.cheatCards).toHaveLength(1);
    }
    expect(state.phase).toBe('MERCHANT_PEEK_AND_PRICE');
    expect(state.merchantId).toBe('p0');
  });

  it('reduces price by 50 on each PASS and returns unsold GOLD to tavern confiscation', () => {
    let state = createGame({ humanCharacterId: 'don-porky', seed: 101 });
    state.box.actualItem = 'GOLD';
    state.box.goldValue = 1200;

    state = dispatchAction(state, { type: 'SET_PRICE', playerId: 'p0', price: 600 });
    expect(state.phase).toBe('BUYER_DECISION');
    expect(state.currentBuyerId).toBe('p1');
    expect(state.askingPrice).toBe(600);

    state = dispatchAction(state, { type: 'PASS_BOX', playerId: 'p1' });
    expect(state.currentBuyerId).toBe('p2');
    expect(state.askingPrice).toBe(600 - PASS_DISCOUNT);

    state = dispatchAction(state, { type: 'PASS_BOX', playerId: 'p2' });
    expect(state.currentBuyerId).toBe('p3');
    expect(state.askingPrice).toBe(600 - PASS_DISCOUNT * 2);

    state = dispatchAction(state, { type: 'PASS_BOX', playerId: 'p3' });
    expect(state.phase).toBe('BOX_REVEAL');
    expect(state.lastResolution?.kind).toBe('UNSOLD');
    expect(state.players[0].chips).toBe(1000); // Merchant got 0 income

    state = dispatchAction(state, { type: 'CONTINUE_AFTER_REVEAL' });
    expect(state.phase).toBe('MERCHANT_PEEK_AND_PRICE');
    expect(state.roundInNight).toBe(2);
    expect(state.merchantId).toBe('p1'); // Clockwise merchant rotation
  });

  it('forces merchant into ROULETTE if a BOMB goes unsold', () => {
    let state = createGame({ humanCharacterId: 'clucky', seed: 7 });
    state.box.actualItem = 'BOMB';
    state.box.goldValue = 0;

    state = dispatchAction(state, { type: 'SET_PRICE', playerId: 'p0', price: 450 });
    state = dispatchAction(state, { type: 'PASS_BOX', playerId: 'p1' });
    state = dispatchAction(state, { type: 'PASS_BOX', playerId: 'p2' });
    state = dispatchAction(state, { type: 'PASS_BOX', playerId: 'p3' });
    state = dispatchAction(state, { type: 'CONTINUE_AFTER_REVEAL' });

    expect(state.phase).toBe('ROULETTE');
    expect(state.rouletteTargetId).toBe('p0');
    expect(state.rouletteReason).toBe('UNSOLD_BOMB');
  });

  it('supports PEEK and SWAP cheat cards accurately', () => {
    let state = createGame({ humanCharacterId: 'madame-foxy', seed: 99 });
    state.box.actualItem = 'GOLD';
    state.box.goldValue = 1000;
    state.players[1].cheatCards = ['PEEK', 'SWAP'];

    state = dispatchAction(state, { type: 'SET_PRICE', playerId: 'p0', price: 500 });
    expect(state.box.knownBy).not.toContain('p1');

    state = dispatchAction(state, { type: 'USE_PEEK', playerId: 'p1' });
    expect(state.box.knownBy).toContain('p1');
    expect(state.players[1].cheatCards).toEqual(['SWAP']);

    state = dispatchAction(state, { type: 'USE_SWAP', playerId: 'p1' });
    expect(state.box.actualItem).toBe('BOMB');
    expect(state.box.swappedBy).toBe('p1');
    expect(state.players[1].cheatCards).toEqual([]);
  });

  it('resolves ROBIN_HOOD and SNIPE items properly', () => {
    let state = createGame({ humanCharacterId: 'don-porky', seed: 12 });
    state.players[1].chips = 400;
    state.players[2].chips = 2000;
    state.box.actualItem = 'ROBIN_HOOD';

    state = dispatchAction(state, { type: 'SET_PRICE', playerId: 'p0', price: 300 });
    state = dispatchAction(state, { type: 'BUY_BOX', playerId: 'p1' });
    // p1 paid 300 (down to 100), then swapped with richest p2 (2000) -> p1 has 2000, p2 has 100
    expect(state.players[1].chips).toBe(2000);
    expect(state.players[2].chips).toBe(100);
    expect(state.players[0].chips).toBe(1300);

    state = dispatchAction(state, { type: 'CONTINUE_AFTER_REVEAL' });
    state.players[2].chips = 500;
    state.box.actualItem = 'SNIPE';
    state = dispatchAction(state, { type: 'SET_PRICE', playerId: 'p1', price: 200 });
    state = dispatchAction(state, { type: 'BUY_BOX', playerId: 'p2' });
    expect(state.phase).toBe('BOX_REVEAL');

    state = dispatchAction(state, { type: 'CONTINUE_AFTER_REVEAL' });
    expect(state.phase).toBe('SNIPE_TARGET');
    expect(state.snipeShooterId).toBe('p2');

    state = dispatchAction(state, { type: 'CHOOSE_SNIPE_TARGET', playerId: 'p2', targetId: 'p1' });
    expect(state.phase).toBe('ROULETTE');
    expect(state.rouletteTargetId).toBe('p1');
    expect(state.rouletteReason).toBe('SNIPE');
  });

  it('rejects BUY_BOX when buyer has insufficient chips', () => {
    let state = createGame({ humanCharacterId: 'don-porky', seed: 12 });
    state.players[1].chips = 150;
    state = dispatchAction(state, { type: 'SET_PRICE', playerId: 'p0', price: 300 });
    expect(() => dispatchAction(state, { type: 'BUY_BOX', playerId: 'p1' })).toThrow();
  });

  it('collects rent after 3 rounds and sends defaulters to roulette with 0 chips', () => {
    let state = createGame({ humanCharacterId: 'don-porky', seed: 55 });
    state.roundInNight = 3;
    state.players[0].chips = 1500;
    state.players[1].chips = 600; // Cannot afford 1000 rent
    state.players[2].chips = 1200;
    state.players[3].chips = 1000;
    state.box.actualItem = 'GOLD';
    state.box.goldValue = 1000;

    state = dispatchAction(state, { type: 'SET_PRICE', playerId: 'p0', price: 500 });
    state = dispatchAction(state, { type: 'PASS_BOX', playerId: 'p1' });
    state = dispatchAction(state, { type: 'PASS_BOX', playerId: 'p2' });
    state = dispatchAction(state, { type: 'PASS_BOX', playerId: 'p3' });
    state = dispatchAction(state, { type: 'CONTINUE_AFTER_REVEAL' });

    expect(state.phase).toBe('RENT_COLLECTION');
    expect(state.players[0].chips).toBe(500);
    expect(state.players[1].chips).toBe(0);
    expect(state.rentQueue).toEqual(['p1']);

    state = dispatchAction(state, { type: 'ADVANCE_RENT' });
    expect(state.phase).toBe('ROULETTE');
    expect(state.rouletteTargetId).toBe('p1');
    expect(state.rouletteReason).toBe('RENT');
    expect(getRentForNight(2)).toBe(1500);
  });

  it('simulates a full 4-AI match smoothly to GAME_OVER without stalling', () => {
    let state = createGame({ humanCharacterId: 'don-porky', seed: 2026 });
    // Let AI play all 4 seats to stress-test the entire state machine
    state.players.forEach((p) => {
      p.isHuman = false;
    });

    let steps = 0;
    let prng = 777;
    const detRand = () => {
      prng = (prng * 1664525 + 1013904223) >>> 0;
      return prng / 4294967296;
    };

    while (state.phase !== 'GAME_OVER' && steps < 400) {
      steps++;
      if (state.phase === 'BOX_REVEAL') {
        state = dispatchAction(state, { type: 'CONTINUE_AFTER_REVEAL' });
      } else if (state.phase === 'RENT_COLLECTION') {
        state = dispatchAction(state, { type: 'ADVANCE_RENT' });
      } else {
        const action = decideAiAction(state, detRand);
        expect(action).not.toBeNull();
        state = dispatchAction(state, action!);
      }
    }

    expect(state.phase).toBe('GAME_OVER');
    expect(getAlivePlayers(state).length).toBeLessThanOrEqual(1);
    expect(state.winnerId).not.toBeNull();
  });
});
