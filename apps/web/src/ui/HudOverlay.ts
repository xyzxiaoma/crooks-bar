import {
  CHARACTERS,
  LANDLORD_OWL,
  MAX_ASKING_PRICE,
  MIN_ASKING_PRICE,
  PRICE_STEP,
  ROUNDS_PER_NIGHT,
  canPlayerAffordCurrentBox,
  getAlivePlayers,
  getCheatCardDisplayName,
  getItemDisplayName,
  getPlayer,
  getRevolverOddsText,
  type GameAction,
  type GameState,
} from '@crooks-bar/game-core';
import { sound } from '../audio/sound.js';

interface SpeechBubbleItem {
  actorId: string;
  text: string;
  expiresAt: number;
}

export interface HudCallbacks {
  onAction: (action: GameAction) => void;
  onRematch: () => void;
  onBackToLobby: () => void;
  getScreenPos: (playerId: string) => { x: number; y: number; visible: boolean };
}

export class HudOverlay {
  private readonly container: HTMLElement;
  private readonly callbacks: HudCallbacks;
  private draftPrice = 500;
  private draftUseSwap = false;
  private showRulesModal = false;
  private activeBubbles = new Map<string, SpeechBubbleItem>();
  private lastRenderedEventId = 0;
  private buyerTimeRemaining = 0;
  private buyerTimeTotal = 15;
  private lastPhaseKey = '';

  constructor(container: HTMLElement, callbacks: HudCallbacks) {
    this.container = container;
    this.callbacks = callbacks;
  }

  public show(): void {
    this.container.style.display = 'block';
  }

  public hide(): void {
    this.container.style.display = 'none';
    this.activeBubbles.clear();
  }

  public resetSession(): void {
    this.lastRenderedEventId = 0;
    this.activeBubbles.clear();
    this.draftPrice = 500;
    this.draftUseSwap = false;
    this.showRulesModal = false;
    this.lastPhaseKey = '';
  }

  public setBuyerTimer(remaining: number, total: number): void {
    this.buyerTimeRemaining = remaining;
    this.buyerTimeTotal = total;
    const fill = this.container.querySelector<HTMLElement>('.timer-fill');
    const label = this.container.querySelector<HTMLElement>('.timer-text');
    if (fill) {
      fill.style.width = `${Math.max(0, Math.min(100, (remaining / total) * 100))}%`;
    }
    if (label) {
      label.textContent = `${Math.ceil(remaining)}s`;
    }
  }

  public ingestNewEvents(state: GameState): void {
    const now = performance.now();
    for (const ev of state.events) {
      if (ev.id <= this.lastRenderedEventId) continue;
      this.lastRenderedEventId = ev.id;
      if (ev.type === 'SPEECH' && ev.actorId) {
        this.activeBubbles.set(ev.actorId, {
          actorId: ev.actorId,
          text: ev.text,
          expiresAt: now + 3800,
        });
        if (ev.actorId !== 'landlord-owl') {
          const pl = state.players.find((p) => p.id === ev.actorId);
          if (pl) sound.playCharacterChirp(pl.characterId);
        }
      }
    }
  }

  public updateBubbles(): void {
    const now = performance.now();
    const layer = this.container.querySelector<HTMLElement>('#bubble-layer');
    if (!layer) return;

    let html = '';
    for (const [actorId, b] of this.activeBubbles.entries()) {
      if (now > b.expiresAt) {
        this.activeBubbles.delete(actorId);
        continue;
      }
      const pos = this.callbacks.getScreenPos(actorId);
      if (!pos.visible) continue;
      html += `
        <div class="speech-bubble" style="left:${pos.x}px; top:${pos.y}px;">
          ${escapeHtml(b.text)}
        </div>
      `;
    }
    layer.innerHTML = html;
  }

  public render(state: GameState): void {
    this.ingestNewEvents(state);

    const phaseKey = `${state.totalRound}:${state.phase}:${state.currentBuyerId}:${state.merchantId}`;
    if (phaseKey !== this.lastPhaseKey) {
      this.lastPhaseKey = phaseKey;
      if (state.phase === 'MERCHANT_PEEK_AND_PRICE' && state.merchantId === 'p0') {
        this.draftPrice = 500;
        this.draftUseSwap = false;
      }
    }

    const human = getPlayer(state, 'p0');
    const rentShort = human.alive && human.chips < state.rentAmount;

    const topBarHtml = `
      <div class="hud-topbar">
        <div class="hud-pill">
          <img class="brand-mini" src="/assets/branding/logo-crest-badge.jpg" alt="Crook's Bar" />
          <strong>第 ${state.night} 夜 · 第 ${state.roundInNight}/${ROUNDS_PER_NIGHT} 轮</strong>
          <span class="divider"></span>
          <span class="${rentShort ? 'rent-warn' : ''}">
            🦉 本夜房租：${state.rentAmount} ${rentShort ? '(筹码不足!)' : '(安全)'}
          </span>
        </div>
        <div class="hud-pill">
          <button class="preset-btn" id="btn-toggle-mute">${sound.isMuted() ? '🔇 静音' : '🔊 音效'}</button>
          <button class="preset-btn" id="btn-toggle-rules">📜 规则</button>
          <button class="preset-btn" id="btn-lobby">🚪 返回大厅</button>
        </div>
      </div>
    `;

    const seatsHtml = state.players
      .map((p) => {
        const profile = CHARACTERS[p.characterId];
        const isMerchant = p.id === state.merchantId;
        const isActing =
          (state.phase === 'MERCHANT_PEEK_AND_PRICE' && p.id === state.merchantId) ||
          (state.phase === 'BUYER_DECISION' && p.id === state.currentBuyerId) ||
          (state.phase === 'ROULETTE' && p.id === state.rouletteTargetId) ||
          (state.phase === 'SNIPE_TARGET' && p.id === state.snipeShooterId);

        const roleLabel = !p.alive
          ? '💀 出局'
          : isMerchant
            ? '🎩 掌柜'
            : p.id === state.currentBuyerId
              ? '👀 考虑中'
              : '';

        const cardsText = p.isHuman
          ? p.cheatCards.map((c) => getCheatCardDisplayName(c)).join(' · ') || '无老千牌'
          : `🃏 ${p.cheatCards.length} 张牌`;

        return `
          <div class="seat-badge seat-${p.seat} ${isActing ? 'active-turn' : ''} ${!p.alive ? 'dead' : ''}">
            <img class="seat-avatar" src="${profile.portraitUrl}" alt="${p.name}" />
            <div class="seat-info">
              <div class="seat-name-row">
                <span>${escapeHtml(p.name)}</span>
                ${roleLabel ? `<span class="role-tag">${roleLabel}</span>` : ''}
              </div>
              <div class="seat-stats">
                <span class="chips-val">💰 ${p.chips}</span>
                <span class="revolver-val">🔫 ${getRevolverOddsText(p)}</span>
              </div>
              <div style="font-size:11px; color: var(--muted);">${cardsText}</div>
            </div>
          </div>
        `;
      })
      .join('');

    const recentEvents = state.events
      .filter((e) => e.type !== 'SPEECH')
      .slice(-7)
      .map((e) => `<div class="event-line">${escapeHtml(e.text)}</div>`)
      .join('');

    const dockHtml = this.buildActionDock(state);
    const modalHtml = this.buildModal(state);

    this.container.innerHTML = `
      ${topBarHtml}
      ${seatsHtml}
      <div id="bubble-layer"></div>
      ${dockHtml}
      <div class="event-feed">${recentEvents}</div>
      ${modalHtml}
    `;

    this.bindEvents(state);
    this.updateBubbles();
  }

  private buildActionDock(state: GameState): string {
    const human = getPlayer(state, 'p0');

    if (state.phase === 'RENT_COLLECTION' || state.phase === 'GAME_OVER') {
      return '';
    }

    // 1. Merchant pricing phase
    if (state.phase === 'MERCHANT_PEEK_AND_PRICE') {
      const merchant = getPlayer(state, state.merchantId);
      if (!merchant.isHuman) {
        return `
          <div class="action-dock">
            <div class="dock-title">🎩 ${escapeHtml(merchant.name)} 正在偷看黑匣子并盘算定价……</div>
            <div class="dock-header"><span>盯紧他的表情，看看这老狐狸打算怎么坑人！</span></div>
          </div>
        `;
      }

      const item = state.box.actualItem;
      const isDanger = item === 'BOMB' || item === 'SNIPE';
      const tip =
        item === 'GOLD'
          ? '标个诱人价双赢！标太高没人买会被酒馆没收。'
          : item === 'BOMB'
            ? '演戏骗下家买走！全员跳过的话炸弹会退回来让你自己吃枪子！'
            : item === 'SNIPE'
              ? '心理反转！谁买就能指定别人开枪——不妨标天价逼大家跳过！'
              : '买家会和全场首富换钱！看你是不是首富决定标低还是标天价。';

      const hasSwap = human.cheatCards.includes('SWAP');

      return `
        <div class="action-dock">
          <div class="dock-header">
            <span class="dock-title">🎩 你是本轮掌柜 · 秘密偷看黑匣子</span>
            <span>仅你可见</span>
          </div>
          <div class="secret-box-banner ${isDanger ? 'danger' : ''}">
            <strong>盒内真相：${getItemDisplayName(item, state.box.goldValue)}</strong>
            <span style="font-size:12px; color:var(--muted);">${tip}</span>
          </div>
          <div class="price-controls">
            <div class="price-slider-row">
              <input id="price-slider" type="range" min="${MIN_ASKING_PRICE}" max="${MAX_ASKING_PRICE}" step="${PRICE_STEP}" value="${this.draftPrice}" />
              <div class="price-readout">💰 ${this.draftPrice}</div>
            </div>
            <div class="preset-row">
              ${[300, 500, 700, 900, 1200]
                .map((v) => `<button class="preset-btn" data-preset="${v}">${v}</button>`)
                .join('')}
              ${
                hasSwap
                  ? `<button class="preset-btn" id="btn-merchant-swap" style="border-color:${
                      this.draftUseSwap ? '#ff6347' : 'rgba(212,164,74,0.4)'
                    }; background:${this.draftUseSwap ? 'rgba(207,59,56,0.35)' : ''};">
                      🎭 推盒时顺手掉包成炸弹：${this.draftUseSwap ? '已开启' : '未开启'}
                    </button>`
                  : ''
              }
            </div>
          </div>
          <div class="button-row">
            <button class="btn btn-gold" id="btn-confirm-price">
              📦 拍桌定价 ${this.draftPrice}，推给下家！
            </button>
          </div>
        </div>
      `;
    }

    // 2. Buyer decision phase
    if (state.phase === 'BUYER_DECISION' && state.currentBuyerId) {
      const buyer = getPlayer(state, state.currentBuyerId);
      const merchant = getPlayer(state, state.merchantId);

      if (!buyer.isHuman) {
        return `
          <div class="action-dock">
            <div class="dock-header">
              <span class="dock-title">📦 ${escapeHtml(buyer.name)} 正在犹豫是否花 💰 ${state.askingPrice} 买下……</span>
              <span>掌柜：${escapeHtml(merchant.name)}</span>
            </div>
            <div style="font-size:13px; color:var(--muted);">
              若跳过，黑匣子将降价 50 继续顺时针滑向下一位买家。
            </div>
          </div>
        `;
      }

      const canAfford = canPlayerAffordCurrentBox(state, human.id);
      const knowsTruth = state.box.knownBy.includes(human.id);
      const hasPeek = human.cheatCards.includes('PEEK') && !knowsTruth;
      const hasSwap = human.cheatCards.includes('SWAP');

      return `
        <div class="action-dock">
          <div class="dock-header">
            <span class="dock-title">📦 轮到你决定！掌柜 ${escapeHtml(merchant.name)} 报价 💰 ${state.askingPrice}</span>
            <span class="timer-text" style="color:var(--gold-bright); font-weight:800;">${Math.ceil(this.buyerTimeRemaining)}s</span>
          </div>
          <div class="timer-bar"><div class="timer-fill" style="width:${(this.buyerTimeRemaining / this.buyerTimeTotal) * 100}%"></div></div>
          ${
            knowsTruth
              ? `<div class="secret-box-banner ${state.box.actualItem === 'BOMB' ? 'danger' : ''}">
                  <strong>👁️ 偷窥结果：${getItemDisplayName(state.box.actualItem, state.box.goldValue)}</strong>
                </div>`
              : ''
          }
          ${
            hasPeek || hasSwap
              ? `<div class="cheat-row">
                  ${hasPeek ? `<button class="btn btn-ghost" id="btn-use-peek" style="padding:7px 14px; font-size:13px;">👁️ 使用偷窥镜（看真相）</button>` : ''}
                  ${hasSwap ? `<button class="btn btn-ghost" id="btn-use-swap" style="padding:7px 14px; font-size:13px;">🎭 发动掉包计（换成炸弹再跳过！）</button>` : ''}
                </div>`
              : ''
          }
          <div class="button-row">
            <button class="btn btn-emerald" id="btn-buy" ${canAfford ? '' : 'disabled'}>
              ${canAfford ? `💰 买下开盒！（-${state.askingPrice}）` : `💰 筹码不足（需 ${state.askingPrice}）`}
            </button>
            <button class="btn btn-ghost" id="btn-pass">
              👋 跳过，降价推给下家
            </button>
          </div>
        </div>
      `;
    }

    // 3. Box reveal phase
    if (state.phase === 'BOX_REVEAL' && state.lastResolution) {
      const res = state.lastResolution;
      const isDanger = res.revealedItem === 'BOMB' || res.revealedItem === 'SNIPE';
      return `
        <div class="action-dock">
          <div class="dock-title">${isDanger ? '💥 黑匣子揭晓！' : '✨ 黑匣子揭晓！'}</div>
          <div class="secret-box-banner ${isDanger ? 'danger' : ''}">
            <strong>${escapeHtml(res.headline)}</strong>
            ${res.swapped ? '<span class="role-tag">🎭 遭掉包!</span>' : ''}
          </div>
          <div class="button-row">
            <button class="btn btn-gold" id="btn-continue-reveal">继续 →</button>
          </div>
        </div>
      `;
    }

    // 4. Snipe Target selection
    if (state.phase === 'SNIPE_TARGET' && state.snipeShooterId) {
      const shooter = getPlayer(state, state.snipeShooterId);
      if (!shooter.isHuman) {
        return `
          <div class="action-dock">
            <div class="dock-title">🔫 ${escapeHtml(shooter.name)} 正在挑选【借刀杀人】的倒霉蛋……</div>
          </div>
        `;
      }
      const targets = getAlivePlayers(state).filter((p) => p.id !== human.id);
      return `
        <div class="action-dock">
          <div class="dock-title">🔫 借刀杀人！指定一名对手立刻对自己扣动扳机：</div>
          <div class="snipe-grid">
            ${targets
              .map((t) => {
                const prof = CHARACTERS[t.characterId];
                return `
                  <button class="snipe-btn" data-snipe-target="${t.id}">
                    <img src="${prof.portraitUrl}" alt="${t.name}" />
                    <strong>${escapeHtml(t.name)}</strong>
                    <span style="font-size:11px; color:var(--muted);">💰${t.chips} · 🔫${getRevolverOddsText(t)}</span>
                  </button>
                `;
              })
              .join('')}
          </div>
        </div>
      `;
    }

    // 5. Roulette phase
    if (state.phase === 'ROULETTE' && state.rouletteTargetId) {
      const target = getPlayer(state, state.rouletteTargetId);
      const odds = getRevolverOddsText(target);
      if (!target.isHuman) {
        return `
          <div class="action-dock">
            <div class="dock-title" style="color:#ff7e78;">🔫 ${escapeHtml(target.name)} 颤抖着举起了左轮（中弹率 ${odds}）……</div>
          </div>
        `;
      }
      return `
        <div class="action-dock">
          <div class="dock-title" style="color:#ff7e78;">🔫 命运轮盘！你必须对自己扣动扳机（当前中弹率 ${odds}）</div>
          <div class="button-row">
            <button class="btn btn-crimson" id="btn-pull-trigger" style="font-size:17px;">
              💥 闭眼扣动扳机！
            </button>
          </div>
        </div>
      `;
    }

    return '';
  }

  private buildModal(state: GameState): string {
    if (this.showRulesModal) {
      return `
        <div class="center-modal">
          <h2 style="color:var(--gold-bright);">📜 《奸商酒馆》核心规则</h2>
          <div style="text-align:left; font-size:13px; line-height:1.65; color:var(--cream);">
            <p><strong>1. 掌柜定一口价：</strong>每轮顺时针轮流当掌柜，偷看黑匣子后定价 200~1200 推给下家。</p>
            <p><strong>2. 顺时针传盒：</strong>买家可选【买下】或【跳过】（跳过后标价降 50，最低 100）。若全员跳过，金币被没收，<strong>炸弹退回掌柜自己吃枪子！</strong></p>
            <p><strong>3. 4 种盒内拍品：</strong>💰金币(+1000/1200)、💣炸弹(立刻吃枪)、🔫借刀杀人(指定任意对手吃枪)、💸劫富济贫(与首富互换筹码)。</p>
            <p><strong>4. 2 张黑市老千牌：</strong>每夜发 1 张：👁️偷窥镜（买家偷看真相）、🎭掉包计（将盒内暗换成炸弹）。</p>
            <p><strong>5. 三轮收租：</strong>每 3 轮猫头鹰房东收租（1000→1500→2200），交不起余额清零并扣扳机，活到最后者胜！</p>
          </div>
          <button class="btn btn-gold" id="btn-close-rules">明白，继续牌局</button>
        </div>
      `;
    }

    if (state.phase === 'RENT_COLLECTION') {
      const rows = state.rentOutcomes
        .map((o) => {
          const p = getPlayer(state, o.playerId);
          return `
            <div class="rent-row ${o.paid ? '' : 'defaulted'}">
              <strong>${escapeHtml(p.name)}</strong>
              <span>${o.paid ? `✅ 交清 ${o.amountPaid} 房租` : `💀 差钱赖账！清零并吃一发左轮`}</span>
            </div>
          `;
        })
        .join('');

      const nextLabel =
        state.rentQueue.length > 0
          ? `🔫 执行欠租惩罚（剩余 ${state.rentQueue.length} 人）`
          : `🌙 进入第 ${state.night + 1} 夜（领新老千牌）`;

      return `
        <div class="center-modal">
          <img class="modal-portrait" src="${LANDLORD_OWL.portraitUrl}" alt="猫头鹰房东" />
          <h2 style="color:var(--gold-bright);">🦉 第 ${state.night} 夜收租结算（房租 ${state.rentAmount}）</h2>
          <div style="font-size:13px; color:var(--muted);">“房租时间到——给钱，或者听响。”</div>
          <div class="rent-list">${rows}</div>
          <button class="btn btn-gold" id="btn-advance-rent" style="width:100%;">${nextLabel}</button>
        </div>
      `;
    }

    if (state.phase === 'GAME_OVER') {
      const winner = state.winnerId ? getPlayer(state, state.winnerId) : null;
      const profile = winner ? CHARACTERS[winner.characterId] : null;
      const human = getPlayer(state, 'p0');
      const humanWon = winner?.isHuman ?? false;

      return `
        <div class="center-modal">
          ${profile ? `<img class="modal-portrait" src="${profile.portraitUrl}" alt="${winner?.name}" />` : ''}
          <h2 style="color:${humanWon ? 'var(--gold-bright)' : '#ff7e78'};">
            ${humanWon ? '🏆 大获全胜！今晚你统治了酒馆！' : '💀 牌局终结！胜者已诞生'}
          </h2>
          <div style="font-size:15px;">
            唯一幸存者：<strong>${winner ? escapeHtml(winner.name) : '无人生还'}</strong>
            ${winner ? `（剩余 💰 ${winner.chips} 筹码）` : ''}
          </div>
          <div style="font-size:12px; color:var(--muted);">
            你的战绩：坚持到第 ${state.night} 夜 · 买入 ${human.stats.boxesBought} 次 · 坑人成功 ${human.stats.swindlesLanded} 次 · 空枪逃生 ${human.stats.bombsSurvived} 次
          </div>
          <div class="button-row" style="width:100%;">
            <button class="btn btn-gold" id="btn-rematch">🔁 再来一局</button>
            <button class="btn btn-ghost" id="btn-go-lobby">🎭 换个角色</button>
          </div>
        </div>
      `;
    }

    return '';
  }

  private bindEvents(state: GameState): void {
    this.container.querySelector('#btn-toggle-mute')?.addEventListener('click', () => {
      sound.setMuted(!sound.isMuted());
      this.render(state);
    });
    this.container.querySelector('#btn-toggle-rules')?.addEventListener('click', () => {
      this.showRulesModal = true;
      this.render(state);
    });
    this.container.querySelector('#btn-close-rules')?.addEventListener('click', () => {
      this.showRulesModal = false;
      this.render(state);
    });
    this.container.querySelector('#btn-lobby')?.addEventListener('click', () => {
      this.callbacks.onBackToLobby();
    });

    const slider = this.container.querySelector<HTMLInputElement>('#price-slider');
    if (slider) {
      slider.addEventListener('input', () => {
        this.draftPrice = Number(slider.value);
        const readout = this.container.querySelector('.price-readout');
        if (readout) readout.textContent = `💰 ${this.draftPrice}`;
        const confirmBtn = this.container.querySelector('#btn-confirm-price');
        if (confirmBtn) confirmBtn.textContent = `📦 拍桌定价 ${this.draftPrice}，推给下家！`;
      });
    }

    this.container.querySelectorAll<HTMLButtonElement>('[data-preset]').forEach((btn) => {
      btn.addEventListener('click', () => {
        this.draftPrice = Number(btn.dataset.preset);
        this.render(state);
      });
    });

    this.container.querySelector('#btn-merchant-swap')?.addEventListener('click', () => {
      this.draftUseSwap = !this.draftUseSwap;
      this.render(state);
    });

    this.container.querySelector('#btn-confirm-price')?.addEventListener('click', () => {
      this.callbacks.onAction({
        type: 'SET_PRICE',
        playerId: 'p0',
        price: this.draftPrice,
        useSwap: this.draftUseSwap,
      });
    });

    this.container.querySelector('#btn-use-peek')?.addEventListener('click', () => {
      this.callbacks.onAction({ type: 'USE_PEEK', playerId: 'p0' });
    });

    this.container.querySelector('#btn-use-swap')?.addEventListener('click', () => {
      this.callbacks.onAction({ type: 'USE_SWAP', playerId: 'p0' });
    });

    this.container.querySelector('#btn-buy')?.addEventListener('click', () => {
      this.callbacks.onAction({ type: 'BUY_BOX', playerId: 'p0' });
    });

    this.container.querySelector('#btn-pass')?.addEventListener('click', () => {
      this.callbacks.onAction({ type: 'PASS_BOX', playerId: 'p0' });
    });

    this.container.querySelector('#btn-continue-reveal')?.addEventListener('click', () => {
      this.callbacks.onAction({ type: 'CONTINUE_AFTER_REVEAL' });
    });

    this.container.querySelectorAll<HTMLButtonElement>('[data-snipe-target]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const targetId = btn.dataset.snipeTarget;
        if (targetId) {
          this.callbacks.onAction({ type: 'CHOOSE_SNIPE_TARGET', playerId: 'p0', targetId });
        }
      });
    });

    this.container.querySelector('#btn-pull-trigger')?.addEventListener('click', () => {
      this.callbacks.onAction({ type: 'PULL_TRIGGER', playerId: 'p0' });
    });

    this.container.querySelector('#btn-advance-rent')?.addEventListener('click', () => {
      this.callbacks.onAction({ type: 'ADVANCE_RENT' });
    });

    this.container.querySelector('#btn-rematch')?.addEventListener('click', () => {
      this.callbacks.onRematch();
    });

    this.container.querySelector('#btn-go-lobby')?.addEventListener('click', () => {
      this.callbacks.onBackToLobby();
    });
  }
}

function escapeHtml(raw: string): string {
  return raw
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');
}
