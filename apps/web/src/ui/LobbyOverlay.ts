import { CHARACTER_ORDER, CHARACTERS, type CharacterId } from '@crooks-bar/game-core';

export class LobbyOverlay {
  private selectedId: CharacterId = 'deadpan-shiba';
  private showRules = false;
  private container: HTMLElement;
  private onStart: (characterId: CharacterId) => void;

  constructor(container: HTMLElement, onStart: (characterId: CharacterId) => void) {
    this.container = container;
    this.onStart = onStart;
    this.render();
  }

  public show(): void {
    this.container.style.display = 'block';
    this.showRules = false;
    this.render();
  }

  public hide(): void {
    this.container.style.display = 'none';
  }

  private render(): void {
    const activeChar = CHARACTERS[this.selectedId];
    const rosterHtml = CHARACTER_ORDER.map((id) => {
      const c = CHARACTERS[id];
      const active = id === this.selectedId;
      return `
        <button class="roster-slot ${active ? 'active' : ''}" data-char="${id}">
          <img src="${c.portraitUrl}" alt="${c.title}" />
          <div class="roster-slot-label">${c.name}</div>
        </button>
      `;
    }).join('');

    const rulesModal = this.showRules
      ? `
        <div class="ledger-overlay" id="lobby-rules-overlay">
          <div class="ledger-sheet">
            <div class="ledger-title">酒馆法则 · HOUSE RULES</div>
            <div class="ledger-rows" style="text-align:left; font-size:13px; line-height:1.75; gap:8px;">
              <div><strong style="color:var(--brass-bright);">一、掌柜偷看定一口价</strong>：每轮顺时针坐庄，偷看黑匣子（纯金筹码 / 定时炸弹 / 借刀杀人 / 劫富济贫）后定价推给下家。</div>
              <div><strong style="color:var(--brass-bright);">二、顺时针逼宫传盒</strong>：买家仅需二选一——买下当场开盒，或跳过降价 50 推给下家。若全员跳过，金币没收，<strong>炸弹退回掌柜自吃枪子</strong>。</div>
              <div><strong style="color:var(--brass-bright);">三、黑市老千牌</strong>：每夜全员获发 1 张牌——<strong>偷窥镜</strong>可提前偷看盒内真相，<strong>掉包计</strong>可将盒内暗换成炸弹。</div>
              <div><strong style="color:var(--brass-bright);">四、三轮收租 · 6 发左轮</strong>：每过 3 轮猫头鹰房东收租（1000 → 1500 → 2200），交不起余额清零并扣动扳机。唯一幸存者获胜。</div>
            </div>
            <button class="game-btn brass" id="btn-close-lobby-rules" style="width:100%;">返回标题</button>
          </div>
        </div>
      `
      : '';

    this.container.innerHTML = `
      <div class="steam-title-screen">
        <div class="title-top-row">
          <div class="title-brand-col">
            <img class="title-sign-img" src="/assets/branding/logo-bilingual-sign.jpg" alt="奸商酒馆 · Crook's Bar" />
            <div class="title-tagline">
              四人桌面心理博弈 · 黑匣子推销 · 六发俄罗斯轮盘<br />
              SELECT YOUR CROOK · BLUFF OR PULL THE TRIGGER
            </div>

            <nav class="steam-menu-nav">
              <button class="steam-menu-item primary" id="btn-start-match">
                <span class="menu-cn">推门入座</span>
                <span class="menu-en">PLAY SOLO TABLE</span>
              </button>
              <button class="steam-menu-item" id="btn-open-rules">
                <span class="menu-cn">酒馆法则</span>
                <span class="menu-en">HOUSE RULES</span>
              </button>
            </nav>
          </div>

          <aside class="char-dossier">
            <div class="dossier-kicker">SELECTED CROOK · 出战角色</div>
            <div class="dossier-name">${activeChar.title}</div>
            <div class="dossier-sub">${activeChar.species} · ${activeChar.englishName}</div>
            <div class="dossier-quote">${activeChar.tagline}</div>
          </aside>
        </div>

        <div class="title-bottom-roster">
          <div class="roster-strip">${rosterHtml}</div>
          <div class="version-stamp">CROOK'S BAR · BUILD 0.2 · 3D TABLETOP EDITION</div>
        </div>
      </div>
      ${rulesModal}
    `;

    this.container.querySelectorAll<HTMLButtonElement>('.roster-slot').forEach((btn) => {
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

    this.container.querySelector('#btn-open-rules')?.addEventListener('click', () => {
      this.showRules = true;
      this.render();
    });

    this.container.querySelector('#btn-close-lobby-rules')?.addEventListener('click', () => {
      this.showRules = false;
      this.render();
    });
  }
}
