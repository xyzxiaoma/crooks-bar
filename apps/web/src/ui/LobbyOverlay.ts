import { CHARACTER_ORDER, CHARACTERS, type CharacterId } from '@crooks-bar/game-core';

export class LobbyOverlay {
  private selectedId: CharacterId = 'deadpan-shiba';
  private container: HTMLElement;
  private onStart: (characterId: CharacterId) => void;

  constructor(container: HTMLElement, onStart: (characterId: CharacterId) => void) {
    this.container = container;
    this.onStart = onStart;
    this.render();
  }

  public show(): void {
    this.container.style.display = 'block';
    this.render();
  }

  public hide(): void {
    this.container.style.display = 'none';
  }

  private render(): void {
    const cardsHtml = CHARACTER_ORDER.map((id) => {
      const c = CHARACTERS[id];
      const selected = id === this.selectedId;
      return `
        <button class="char-card ${selected ? 'selected' : ''}" data-char="${id}">
          ${selected ? '<span class="selected-pill">已选</span>' : ''}
          <img src="${c.portraitUrl}" alt="${c.title}" />
          <div class="char-card-body">
            <div class="char-card-name">${c.title}</div>
            <div class="char-card-species">${c.species} · ${c.englishName}</div>
            <div class="char-card-quote">${c.tagline}</div>
          </div>
        </button>
      `;
    }).join('');

    this.container.innerHTML = `
      <div class="lobby-backdrop">
        <div class="lobby-card">
          <img class="lobby-logo" src="/assets/branding/logo-bilingual-sign.jpg" alt="奸商酒馆 Crook's Bar" />
          <div class="lobby-subtitle">
            4 人荒诞复古酒馆心理博弈 · 选角纯外观绝对公平，3 位 AI 老油条各有专属奸商演技
          </div>

          <div class="character-grid">
            ${cardsHtml}
          </div>

          <div class="rules-strip">
            <div>
              <strong>1. 掌柜偷看定一口价</strong>
              每轮顺时针坐庄，偷看黑匣子（💰金币 / 💣炸弹 / 🔫借刀 / 💸劫富）后标价推给下家。
            </div>
            <div>
              <strong>2. 顺时针逼宫传盒</strong>
              买家二选一：买下当场开盒，或跳过并降价 50 推给下家。全跳过炸弹会退回掌柜自吃！
            </div>
            <div>
              <strong>3. 三轮收租 + 6发左轮</strong>
              每过 3 轮猫头鹰房东收租（1000→1500→2200），交不起余额清零并扣扳机。活到最后者胜！
            </div>
          </div>

          <button class="btn btn-gold" id="btn-start-match" style="min-width: 260px; font-size: 17px;">
            🎩 推门入座 · 开启酒馆之夜
          </button>
        </div>
      </div>
    `;

    this.container.querySelectorAll<HTMLButtonElement>('.char-card').forEach((btn) => {
      btn.addEventListener('click', () => {
        const id = btn.dataset.char as CharacterId | undefined;
        if (id) {
          this.selectedId = id;
          this.render();
        }
      });
    });

    this.container.querySelector('#btn-start-match')?.addEventListener('click', () => {
      this.onStart(this.selectedId);
    });
  }
}
