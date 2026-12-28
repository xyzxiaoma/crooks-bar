import {
  CHARACTERS,
  LANDLORD_OWL,
  MAX_ASKING_PRICE,
  MIN_ASKING_PRICE,
  PRICE_STEP,
  ROUNDS_PER_NIGHT,
  canPlayerAffordCurrentBox,
  getAlivePlayers,
  getPlayer,
  getRevolverOddsText,
  type CheatCardType,
  type GameAction,
  type GameState,
} from '@crooks-bar/game-core';
import { sound } from '../audio/sound.js';
import {
  ICON_CHIP,
  ICON_CROWN,
  ICON_EXIT,
  ICON_OWL,
  ICON_RULES,
  ICON_VOLUME_OFF,
  ICON_VOLUME_ON,
  getCleanItemTitle,
  renderCheatArtSvg,
  renderCylinderSvg,
  renderItemEmblemSvg,
} from './icons.js';

interface SpeechCaption {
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
  private activeCaptions = new Map<string, SpeechCaption>();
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
    this.activeCaptions.clear();
    document.body.classList.remove('tension-roulette');
  }

  public resetSession(): void {
    this.lastRenderedEventId = 0;
    this.activeCaptions.clear();
    this.draftPrice = 500;
    this.draftUseSwap = false;
    this.showRulesModal = false;
    this.lastPhaseKey = '';
    document.body.classList.remove('tension-roulette');
  }

  public setBuyerTimer(remaining: number, total: number): void {
    this.buyerTimeRemaining = remaining;
    this.buyerTimeTotal = total;
    const fill = this.container.querySelector<HTMLElement>('.fuse-fill');
    const label = this.container.querySelector<HTMLElement>('.timer-sec');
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
        this.activeCaptions.set(ev.actorId, {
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
    const layer = this.container.querySelector<HTMLElement>('#caption-layer');
    if (!layer) return;

    let html = '';
    for (const [actorId, b] of this.activeCaptions.entries()) {
      if (now > b.expiresAt) {
        this.activeCaptions.delete(actorId);
        continue;
      }
      const pos = this.callbacks.getScreenPos(actorId);
      if (!pos.visible) continue;
      html += `
        <div class="noir-caption" style="left:${pos.x}px; top:${pos.y}px;">
          “${escapeHtml(b.text)}”
        </div>
      `;
    }
    layer.innerHTML = html;
  }

  public render(state: GameState): void {
    this.ingestNewEvents(state);
    document.body.classList.toggle('tension-roulette', state.phase === 'ROULETTE');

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

    const topLeftHtml = `
      <div class="game-night-plaque">
        <span class="night-main">第 ${state.night} 夜 · ${state.roundInNight}/${ROUNDS_PER_NIGHT} 轮</span>
        <span class="rent-meter ${rentShort ? 'short' : ''}">
          ${ICON_OWL}
          <span>房租</span>
          <strong>${state.rentAmount}</strong>
        </span>
      </div>
    `;

    const topRightHtml = `
      <div class="game-sys-bar">
        <button class="sys-icon-btn" id="btn-toggle-mute" title="音效开关">
          ${sound.isMuted() ? ICON_VOLUME_OFF : ICON_VOLUME_ON}
        </button>
        <button class="sys-icon-btn" id="btn-toggle-rules" title="酒馆法则">
          ${ICON_RULES}
        </button>
        <button class="sys-icon-btn" id="btn-lobby" title="返回标题">
          ${ICON_EXIT}
        </button>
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

        const roleText = !p.alive
          ? '出局'
          : isMerchant
            ? '掌柜'
            : p.id === state.currentBuyerId
              ? '抉择中'
              : '';

        return `
          <div class="crook-plate seat-${p.seat} ${isActing ? 'acting' : ''} ${!p.alive ? 'dead' : ''}">
            <div class="plate-portrait">
              <img src="${profile.portraitUrl}" alt="${p.name}" />
              ${isMerchant && p.alive ? `<span class="merchant-crown-pin">${ICON_CROWN}</span>` : ''}
            </div>
            <div class="plate-meta">
              <div class="plate-top">
                <span class="plate-name">${escapeHtml(p.name)}</span>
                ${roleText ? `<span class="plate-role ${!p.alive ? 'dead-tag' : ''}">${roleText}</span>` : ''}
              </div>
              <div class="plate-numbers">
                <span class="chip-num">${ICON_CHIP}${p.chips}</span>
                <span class="drum-stat">${renderCylinderSvg(p.revolver.shotsFired, p.revolver.totalChambers, 18)}${getRevolverOddsText(p)}</span>
              </div>
            </div>
          </div>
        `;
      })
      .join('');

    const handHtml = this.buildCheatHand(state);
    const subtitleHtml = this.buildSubtitle(state);
    const railHtml = this.buildCommandRail(state);
    const modalHtml = this.buildModal(state);

    this.container.innerHTML = `
      ${topLeftHtml}
      ${topRightHtml}
      ${seatsHtml}
      <div id="caption-layer"></div>
      ${subtitleHtml}
      ${railHtml}
      ${handHtml}
      ${modalHtml}
    `;

    this.bindEvents(state);
    this.updateBubbles();
  }

  private buildCheatHand(state: GameState): string {
    const human = getPlayer(state, 'p0');
    if (!human.alive || human.cheatCards.length === 0 || state.phase === 'GAME_OVER') {
      return '';
    }

    const isMerchantTurn = state.phase === 'MERCHANT_PEEK_AND_PRICE' && state.merchantId === 'p0';
    const isBuyerTurn = state.phase === 'BUYER_DECISION' && state.currentBuyerId === 'p0';
    const alreadyPeeked = state.box.knownBy.includes('p0');

    const cardsHtml = human.cheatCards
      .map((card: CheatCardType, idx: number) => {
        const usable =
          (card === 'PEEK' && isBuyerTurn && !alreadyPeeked) ||
          (card === 'SWAP' && (isMerchantTurn || isBuyerTurn));
        const armed = card === 'SWAP' && isMerchantTurn && this.draftUseSwap;
        const title = card === 'PEEK' ? '偷窥镜' : '掉包计';
        const hint =
          card === 'PEEK'
            ? isBuyerTurn
              ? alreadyPeeked
                ? '已看穿真相'
                : '点击偷看盒内'
              : '买方回合可用'
            : isMerchantTurn
              ? armed
                ? '已武装·推盒掉包'
                : '点击武装掉包'
              : isBuyerTurn
                ? '点击换成炸弹'
                : '出价或买方可用';

        return `
          <button
            class="hand-card ${usable ? 'usable' : 'disabled'} ${armed ? 'armed' : ''}"
            data-hand-card="${card}"
            data-hand-idx="${idx}"
            ${usable ? '' : 'disabled'}
          >
            <div class="hand-card-inner">
              <span class="seal-kicker">${card}</span>
              ${renderCheatArtSvg(card)}
              <div>
                <div class="hand-card-title">${title}</div>
                <div class="hand-card-hint">${hint}</div>
              </div>
            </div>
          </button>
        `;
      })
      .join('');

    return `<div class="cheat-hand-fan">${cardsHtml}</div>`;
  }

  private buildSubtitle(state: GameState): string {
    if (state.phase === 'RENT_COLLECTION' || state.phase === 'GAME_OVER') return '';
    const last = [...state.events].reverse().find((e) => e.type !== 'SPEECH');
    if (!last) return '';
    const clean = stripLeadingSymbols(last.text);
    return `<div class="cinema-subtitle">${escapeHtml(clean)}</div>`;
  }

  private buildCommandRail(state: GameState): string {
    const human = getPlayer(state, 'p0');
    if (state.phase === 'RENT_COLLECTION' || state.phase === 'GAME_OVER') return '';

    // 1. Merchant pricing
    if (state.phase === 'MERCHANT_PEEK_AND_PRICE') {
      const merchant = getPlayer(state, state.merchantId);
      if (!merchant.isHuman) {
        return `
          <div class="command-rail">
            <div class="wait-banner"><strong>${escapeHtml(merchant.name)}</strong> 正在窥视黑匣子并盘算报价……</div>
          </div>
        `;
      }

      const item = state.box.actualItem;
      const isDanger = item === 'BOMB' || item === 'SNIPE';
      return `
        <div class="command-rail ${isDanger ? 'danger-rail' : ''}">
          <div class="rail-split">
            <div class="secret-seal">
              ${renderItemEmblemSvg(item)}
              <div>
                <div class="seal-kicker">掌柜秘窥 · ONLY YOU SEE THIS</div>
                <div class="seal-title ${isDanger ? 'danger' : ''}">${getCleanItemTitle(item, state.box.goldValue)}</div>
              </div>
            </div>
            <div class="wager-control">
              <button class="step-btn" id="btn-price-down" ${this.draftPrice <= MIN_ASKING_PRICE ? 'disabled' : ''}>−</button>
              <div class="wager-value-box">${this.draftPrice}</div>
              <button class="step-btn" id="btn-price-up" ${this.draftPrice >= MAX_ASKING_PRICE ? 'disabled' : ''}>+</button>
            </div>
          </div>
          <div class="rail-split">
            <div class="chip-presets">
              ${[300, 500, 700, 900, 1200]
                .map(
                  (v) =>
                    `<button class="chip-medallion ${this.draftPrice === v ? 'selected' : ''}" data-preset="${v}">${v}</button>`
                )
                .join('')}
            </div>
            <button class="game-btn ${this.draftUseSwap ? 'crimson' : 'brass'}" id="btn-confirm-price" style="flex:0 0 auto; min-width: 210px;">
              ${this.draftUseSwap ? `掉包并定价 ${this.draftPrice}` : `拍桌定价 ${this.draftPrice}`}
            </button>
          </div>
        </div>
      `;
    }

    // 2. Buyer decision
    if (state.phase === 'BUYER_DECISION' && state.currentBuyerId) {
      const buyer = getPlayer(state, state.currentBuyerId);
      const merchant = getPlayer(state, state.merchantId);

      if (!buyer.isHuman) {
        return `
          <div class="command-rail">
            <div class="wait-banner">
              <strong>${escapeHtml(buyer.name)}</strong> 正在审视报价 <strong>${state.askingPrice}</strong>（掌柜：${escapeHtml(merchant.name)}）
            </div>
          </div>
        `;
      }

      const canAfford = canPlayerAffordCurrentBox(state, human.id);
      const knowsTruth = state.box.knownBy.includes(human.id);

      return `
        <div class="command-rail">
          <div class="fuse-track"><div class="fuse-fill" style="width:${(this.buyerTimeRemaining / this.buyerTimeTotal) * 100}%"></div></div>
          <div class="rail-split">
            <div class="secret-seal" style="border-right:none; padding-right:0;">
              ${knowsTruth ? renderItemEmblemSvg(state.box.actualItem) : ''}
              <div>
                <div class="seal-kicker">
                  ${knowsTruth ? '偷窥镜真相 · REVEALED' : `掌柜 ${escapeHtml(merchant.name)} 推来黑匣子`}
                </div>
                <div class="seal-title ${knowsTruth && state.box.actualItem === 'BOMB' ? 'danger' : ''}">
                  ${knowsTruth ? getCleanItemTitle(state.box.actualItem, state.box.goldValue) : `当前一口价 · ${state.askingPrice}`}
                </div>
              </div>
            </div>
            <div class="wager-value-box timer-sec" style="min-width:52px; font-size:18px; color:var(--ash);">
              ${Math.ceil(this.buyerTimeRemaining)}s
            </div>
          </div>
          <div class="rail-actions">
            <button class="game-btn emerald" id="btn-buy" ${canAfford ? '' : 'disabled'}>
              ${canAfford ? `买下开盒 · −${state.askingPrice}` : `筹码不足 (${state.askingPrice})`}
            </button>
            <button class="game-btn iron" id="btn-pass">
              跳过传给下家 (−50)
            </button>
          </div>
        </div>
      `;
    }

    // 3. Box Reveal
    if (state.phase === 'BOX_REVEAL' && state.lastResolution) {
      const res = state.lastResolution;
      const isDanger = res.revealedItem === 'BOMB' || res.revealedItem === 'SNIPE';
      return `
        <div class="command-rail ${isDanger ? 'danger-rail' : ''}">
          <div class="rail-split">
            <div class="secret-seal" style="border-right:none;">
              ${renderItemEmblemSvg(res.revealedItem)}
              <div>
                <div class="seal-kicker">${res.swapped ? '已遭掉包 · SABOTAGED' : '开盒结算 · REVEAL'}</div>
                <div class="seal-title ${isDanger ? 'danger' : ''}">${escapeHtml(stripLeadingSymbols(res.headline))}</div>
              </div>
            </div>
            <button class="game-btn brass" id="btn-continue-reveal" style="flex:0 0 auto; min-width:110px;">继续</button>
          </div>
        </div>
      `;
    }

    // 4. Snipe Target
    if (state.phase === 'SNIPE_TARGET' && state.snipeShooterId) {
      const shooter = getPlayer(state, state.snipeShooterId);
      if (!shooter.isHuman) {
        return `
          <div class="command-rail danger-rail">
            <div class="wait-banner"><strong>${escapeHtml(shooter.name)}</strong> 正在挑选【借刀杀人】的目标……</div>
          </div>
        `;
      }
      const targets = getAlivePlayers(state).filter((p) => p.id !== human.id);
      return `
        <div class="command-rail danger-rail">
          <div class="seal-kicker" style="color:#ff8b82;">借刀杀人 · CHOOSE YOUR TARGET</div>
          <div class="snipe-targets">
            ${targets
              .map((t) => {
                const prof = CHARACTERS[t.characterId];
                return `
                  <button class="snipe-card" data-snipe-target="${t.id}">
                    <img src="${prof.portraitUrl}" alt="${t.name}" />
                    <div>
                      <div class="plate-name">${escapeHtml(t.name)}</div>
                      <div style="font-size:11px; color:var(--ash);">筹码 ${t.chips} · 弹巢 ${getRevolverOddsText(t)}</div>
                    </div>
                  </button>
                `;
              })
              .join('')}
          </div>
        </div>
      `;
    }

    // 5. Roulette
    if (state.phase === 'ROULETTE' && state.rouletteTargetId) {
      const target = getPlayer(state, state.rouletteTargetId);
      const odds = getRevolverOddsText(target);
      if (!target.isHuman) {
        return `
          <div class="command-rail danger-rail">
            <div class="wait-banner" style="color:#ff9e96;">
              <strong>${escapeHtml(target.name)}</strong> 颤抖着将左轮抵住太阳穴（实弹率 ${odds}）……
            </div>
          </div>
        `;
      }
      return `
        <div class="command-rail danger-rail">
          <div class="rail-split">
            <div class="secret-seal" style="border-right:none;">
              ${renderCylinderSvg(target.revolver.shotsFired, target.revolver.totalChambers, 36)}
              <div>
                <div class="seal-kicker" style="color:#ff8b82;">RUSSIAN ROULETTE · 命运轮盘</div>
                <div class="seal-title danger">当前实弹率 ${odds}</div>
              </div>
            </div>
            <button class="game-btn crimson" id="btn-pull-trigger" style="flex:0 0 auto; min-width:200px;">
              扣动扳机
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
        <div class="ledger-overlay">
          <div class="ledger-sheet">
            <div class="ledger-title">酒馆法则 · HOUSE RULES</div>
            <div class="ledger-rows" style="text-align:left; font-size:13px; line-height:1.75; gap:8px;">
              <div><strong style="color:var(--brass-bright);">一、掌柜定价</strong>：偷看黑匣子后定一口价（200~1200）推给下家。</div>
              <div><strong style="color:var(--brass-bright);">二、顺时针传盒</strong>：买下开盒，或跳过降价 50。全员跳过时金币没收，<strong>炸弹退回掌柜自吃</strong>。</div>
              <div><strong style="color:var(--brass-bright);">三、拍品池</strong>：纯金筹码 (+1000/1200) · 定时炸弹 · 借刀杀人 · 劫富济贫。</div>
              <div><strong style="color:var(--brass-bright);">四、老千手牌</strong>：点击右下角卡牌即可发动偷窥镜或掉包计。</div>
              <div><strong style="color:var(--brass-bright);">五、三轮收租</strong>：房租 1000 → 1500 → 2200，交不起清零并扣扳机，活到最后获胜。</div>
            </div>
            <button class="game-btn brass" id="btn-close-rules" style="width:100%;">继续牌局</button>
          </div>
        </div>
      `;
    }

    if (state.phase === 'RENT_COLLECTION') {
      const rows = state.rentOutcomes
        .map((o) => {
          const p = getPlayer(state, o.playerId);
          return `
            <div class="ledger-row ${o.paid ? '' : 'defaulted'}">
              <strong>${escapeHtml(p.name)}</strong>
              <span>${o.paid ? `已结清 ${o.amountPaid} 筹码` : `无力偿付 · 没收余额并扣动扳机`}</span>
            </div>
          `;
        })
        .join('');

      const nextLabel =
        state.rentQueue.length > 0
          ? `执行欠租惩罚（余 ${state.rentQueue.length} 人）`
          : `进入第 ${state.night + 1} 夜`;

      return `
        <div class="ledger-overlay">
          <div class="ledger-sheet">
            <img class="ledger-portrait" src="${LANDLORD_OWL.portraitUrl}" alt="猫头鹰房东" />
            <div class="ledger-title">第 ${state.night} 夜 · 收租账单</div>
            <div class="ledger-sub">“房租 ${state.rentAmount}——给钱，或者听响。”</div>
            <div class="ledger-rows">${rows}</div>
            <button class="game-btn brass" id="btn-advance-rent" style="width:100%;">${nextLabel}</button>
          </div>
        </div>
      `;
    }

    if (state.phase === 'GAME_OVER') {
      const winner = state.winnerId ? getPlayer(state, state.winnerId) : null;
      const profile = winner ? CHARACTERS[winner.characterId] : null;
      const human = getPlayer(state, 'p0');
      const humanWon = winner?.isHuman ?? false;

      return `
        <div class="ledger-overlay">
          <div class="ledger-sheet">
            ${profile ? `<img class="ledger-portrait" src="${profile.portraitUrl}" alt="${winner?.name}" />` : ''}
            <div class="ledger-title" style="color:${humanWon ? 'var(--brass-bright)' : '#ff8b82'};">
              ${humanWon ? '唯一幸存者 · VICTORY' : '牌局终结 · TABLE CLOSED'}
            </div>
            <div style="font-size:15px;">
              今晚赢家：<strong>${winner ? escapeHtml(winner.name) : '无人生还'}</strong>
              ${winner ? `（剩余 ${winner.chips} 筹码）` : ''}
            </div>
            <div class="ledger-sub">
              坚持至第 ${state.night} 夜 · 买入 ${human.stats.boxesBought} 次 · 坑人 ${human.stats.swindlesLanded} 次 · 空枪逃生 ${human.stats.bombsSurvived} 次
            </div>
            <div class="rail-actions" style="width:100%;">
              <button class="game-btn brass" id="btn-rematch">再来一局</button>
              <button class="game-btn iron" id="btn-go-lobby">返回标题</button>
            </div>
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

    this.container.querySelector('#btn-price-down')?.addEventListener('click', () => {
      this.draftPrice = Math.max(MIN_ASKING_PRICE, this.draftPrice - PRICE_STEP);
      this.render(state);
    });
    this.container.querySelector('#btn-price-up')?.addEventListener('click', () => {
      this.draftPrice = Math.min(MAX_ASKING_PRICE, this.draftPrice + PRICE_STEP);
      this.render(state);
    });

    this.container.querySelectorAll<HTMLButtonElement>('[data-preset]').forEach((btn) => {
      btn.addEventListener('click', () => {
        this.draftPrice = Number(btn.dataset.preset);
        this.render(state);
      });
    });

    this.container.querySelectorAll<HTMLButtonElement>('[data-hand-card]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const card = btn.dataset.handCard as CheatCardType;
        if (card === 'PEEK') {
          this.callbacks.onAction({ type: 'USE_PEEK', playerId: 'p0' });
        } else if (card === 'SWAP') {
          if (state.phase === 'MERCHANT_PEEK_AND_PRICE' && state.merchantId === 'p0') {
            this.draftUseSwap = !this.draftUseSwap;
            sound.playCheatWhisper();
            this.render(state);
          } else {
            this.callbacks.onAction({ type: 'USE_SWAP', playerId: 'p0' });
          }
        }
      });
    });

    this.container.querySelector('#btn-confirm-price')?.addEventListener('click', () => {
      this.callbacks.onAction({
        type: 'SET_PRICE',
        playerId: 'p0',
        price: this.draftPrice,
        useSwap: this.draftUseSwap,
      });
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

function stripLeadingSymbols(text: string): string {
  return text.replace(/^[\p{Extended_Pictographic}\uFE0F\s]+/gu, '').trim();
}

function escapeHtml(raw: string): string {
  return raw
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');
}
