import type { CheatCardType, ItemType } from '@crooks-bar/game-core';

/**
 * Custom engraved SVG icons for authentic Steam game HUD (zero raw emojis!).
 */

export const ICON_CHIP = `<svg class="svg-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9"><circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="5" stroke-dasharray="2.5 2"/><path d="M12 3v3M12 18v3M3 12h3M18 12h3"/></svg>`;

export const ICON_CROWN = `<svg class="svg-icon" viewBox="0 0 24 24" fill="currentColor"><path d="M4 17h16v2H4zm1-2L3 7l5 3 4-6 4 6 5-3-2 8H5z"/></svg>`;

export const ICON_SKULL = `<svg class="svg-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9"><path d="M12 3a7 7 0 0 0-7 7c0 2.6 1.4 4.8 3 6v3h8v-3c1.6-1.2 3-3.4 3-6a7 7 0 0 0-7-7z"/><circle cx="9.5" cy="10.5" r="1.4" fill="currentColor"/><circle cx="14.5" cy="10.5" r="1.4" fill="currentColor"/><path d="M10 19v-2M14 19v-2"/></svg>`;

export const ICON_VOLUME_ON = `<svg class="svg-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9"><path d="M11 5L6 9H3v6h3l5 4V5z"/><path d="M15.5 8.5a5 5 0 0 1 0 7M18.5 5.5a9 9 0 0 1 0 13"/></svg>`;

export const ICON_VOLUME_OFF = `<svg class="svg-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9"><path d="M11 5L6 9H3v6h3l5 4V5z"/><path d="M22 9l-6 6M16 9l6 6"/></svg>`;

export const ICON_RULES = `<svg class="svg-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9"><path d="M4 5.5A2.5 2.5 0 0 1 6.5 3H20v16H6.5A2.5 2.5 0 0 0 4 21.5V5.5z"/><path d="M8 7h8M8 11h8M8 15h5"/></svg>`;

export const ICON_EXIT = `<svg class="svg-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9"><path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/><path d="M16 17l5-5-5-5M21 12H9"/></svg>`;

export const ICON_OWL = `<svg class="svg-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><path d="M5 4l3 3a7 7 0 0 1 8 0l3-3v6a7 7 0 0 1-14 0V4z"/><circle cx="9.2" cy="11" r="2.1"/><circle cx="14.8" cy="11" r="2.1"/><path d="M12 13l-1.2 2h2.4L12 13z"/></svg>`;

/** Dynamic 6-chamber revolver drum SVG showing spent chambers vs remaining live tension. */
export function renderCylinderSvg(shotsFired: number, totalChambers = 6, size = 22): string {
  const holes: string[] = [];
  for (let i = 0; i < totalChambers; i++) {
    const a = (i / totalChambers) * Math.PI * 2 - Math.PI / 2;
    const cx = (12 + Math.cos(a) * 5.6).toFixed(2);
    const cy = (12 + Math.sin(a) * 5.6).toFixed(2);
    const spent = i < shotsFired;
    holes.push(
      spent
        ? `<circle cx="${cx}" cy="${cy}" r="1.9" fill="#2a1f1b" stroke="#6b564a" stroke-width="0.9"/>`
        : `<circle cx="${cx}" cy="${cy}" r="2.0" fill="#e55248" stroke="#ffb399" stroke-width="0.6"/>`
    );
  }
  return `<svg width="${size}" height="${size}" viewBox="0 0 24 24" class="cylinder-svg" aria-label="Revolver Cylinder"><circle cx="12" cy="12" r="10.2" fill="#1c1614" stroke="#c89a48" stroke-width="1.4"/><circle cx="12" cy="12" r="1.6" fill="#c89a48"/>${holes.join('')}</svg>`;
}

export function renderItemEmblemSvg(item: ItemType): string {
  switch (item) {
    case 'GOLD':
      return `<svg class="emblem-svg gold" viewBox="0 0 36 36" fill="none" stroke="currentColor" stroke-width="2"><ellipse cx="18" cy="24" rx="11" ry="4.5"/><path d="M7 24v-5c0 2.5 4.9 4.5 11 4.5s11-2 11-4.5v5"/><ellipse cx="18" cy="18" rx="11" ry="4.5"/><path d="M10 13l4-5h8l4 5"/></svg>`;
    case 'BOMB':
      return `<svg class="emblem-svg danger" viewBox="0 0 36 36" fill="none" stroke="currentColor" stroke-width="2"><circle cx="16" cy="22" r="9.5" fill="rgba(220,56,48,0.18)"/><path d="M21 13.5l2.5-3.5M23.5 10c2-2 5-1.5 6 0.5"/><path d="M29 6l1 3M32 9l-3 1M26 5l1 2.5" stroke="#ffb84d" stroke-width="2.2"/></svg>`;
    case 'SNIPE':
      return `<svg class="emblem-svg danger" viewBox="0 0 36 36" fill="none" stroke="currentColor" stroke-width="2"><circle cx="18" cy="18" r="10"/><circle cx="18" cy="18" r="4"/><path d="M18 4v6M18 26v6M4 18h6M26 18h6"/></svg>`;
    case 'ROBIN_HOOD':
      return `<svg class="emblem-svg emerald" viewBox="0 0 36 36" fill="none" stroke="currentColor" stroke-width="2"><path d="M8 14h20l-4-5M28 22H8l4 5"/><circle cx="18" cy="18" r="4.5"/></svg>`;
  }
}

export function renderCheatArtSvg(card: CheatCardType): string {
  if (card === 'PEEK') {
    return `<svg class="card-art-svg" viewBox="0 0 48 48" fill="none" stroke="currentColor" stroke-width="2.1"><path d="M4 24s8-12 20-12 20 12 20 12-8 12-20 12S4 24 4 24z"/><circle cx="24" cy="24" r="6"/><circle cx="24" cy="24" r="2.2" fill="currentColor"/></svg>`;
  }
  return `<svg class="card-art-svg" viewBox="0 0 48 48" fill="none" stroke="currentColor" stroke-width="2.1"><path d="M10 14h28v11c0 8-6 13-14 15-8-2-14-7-14-15V14z"/><path d="M16 21l4 2M32 21l-4 2M18 30c3.5 3 8.5 3 12 0"/></svg>`;
}

export function getCleanItemTitle(item: ItemType, goldValue = 1000): string {
  switch (item) {
    case 'GOLD':
      return `纯金筹码箱 +${goldValue}`;
    case 'BOMB':
      return '定时炸弹';
    case 'SNIPE':
      return '借刀杀人';
    case 'ROBIN_HOOD':
      return '劫富济贫';
  }
}
