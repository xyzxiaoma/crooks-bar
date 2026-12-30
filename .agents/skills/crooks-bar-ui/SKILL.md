---
name: crooks-bar-ui
description: >-
  Project-specific UI/UX art direction, Godot 4.3 Control/Theme/Tween architecture,
  asset usage, anti-patterns, and visual polish rules for 《奸商酒馆 · Crook's Bar》.
  Use whenever creating, refactoring, styling, animating, or reviewing any 2D UI,
  HUD, title screen, pause menu, rules/guide overlay, rent cinematic, keycap legend,
  or diegetic tabletop UI in crooks-bar.
---

# Crook's Bar (`奸商酒馆`) — Project UI Design & Engineering Skill

You are designing and building UI for **《奸商酒馆 · Crook's Bar》**, a 4-player first-person 3D dark-comedy retro tavern bluffing & Russian roulette game built in **Godot 4.3 (Forward+)** (`1600x900`, `canvas_items`, `expand`).

Reference aesthetic benchmarks: **Liar's Bar** (restraint, first-person tabletop presence, physical keycaps), **Buckshot Roulette** (tactile suspense, brutal clarity), **Inscryption** (warm kerosene tavern mood, handmade physical props).

Always pair this skill with `godot-ui-control` (Godot 4 Control/Theme engineering) and `game-ui-ux` (HUD hierarchy & input ergonomics). Where they conflict, **this skill wins**.

---

## 1. Visual Constitution (Victorian Speakeasy × Noir Casino)

### Color Palette (Locked Tokens)
Never invent generic web blue/purple gradients, pure `#000000`, or flat gray SaaS boxes. Use only this calibrated palette:

| Token | Hex | Godot `Color` | Usage |
| :--- | :--- | :--- | :--- |
| `INK_DEEP` | `#0E0906` | `Color(0.055, 0.035, 0.024)` | Soft scrims, curtain fades, deep wood shadows |
| `WOOD_DARK` | `#1C130D` | `Color(0.110, 0.075, 0.051)` | Secondary panel fill, keycap body |
| `BRASS_DIM` | `#8F6B35` | `Color(0.561, 0.420, 0.208)` | Subtle borders, dividers, inactive frames |
| `BRASS_GOLD` | `#E0B45A` | `Color(0.878, 0.706, 0.353)` | Primary accents, active focus, pricing, chips |
| `BRASS_HOT` | `#FCE29B` | `Color(0.988, 0.886, 0.608)` | Hover glow, major splash headlines |
| `PARCHMENT` | `#EFE6D5` | `Color(0.937, 0.902, 0.835)` | Primary readable body & HUD text |
| `ASH_MUTED` | `#A99B84` | `Color(0.663, 0.608, 0.518)` | Subtitles, hints, secondary metadata |
| `FELT_SAFE` | `#46B87A` | `Color(0.275, 0.722, 0.478)` | Positive profit, Robin Hood, safe buy CTA |
| `BLOOD_DANGER` | `#D93D34` | `Color(0.851, 0.239, 0.204)` | Bomb, roulette odds, snipe lock, rent shortage |
| `BLOOD_DARK` | `#520B09` | `Color(0.322, 0.043, 0.035)` | Tension vignette, danger tint |

### Typography Hierarchy (Mandatory Dual-Font Pairing)
Both fonts are already in `godot/assets/fonts/` — **use both intentionally**:
- **Chinese headings & copy**: `res://assets/fonts/NotoSerifSC.ttf` (`wght: 600` for body/subtitles, `wght: 700` for headlines).
- **English, currency (`$1,200`), roulette odds (`1/6`), keycaps (`SPACE`, `TAB`, `E`, `F`), Roman/Night numerals**: `res://assets/fonts/Cinzel.ttf` (`FontVariation` with crisp tracking).
- **Tabular / jitter-free numbers**: When prices or chips animate rapidly, keep fixed horizontal alignment or right/center-pinned containers so digits never make neighboring labels jitter.
- **Legibility without ugly outlines**: **NEVER** slap `outline_size >= 5` on body or HUD text. Use a subtle **1–2 px dark drop shadow (`alpha 0.85`)** plus a **localized soft radial/linear dark gradient scrim** behind HUD corners so text reads cleanly over both dark wood and bright warm lantern highlights.

### Existing Art Assets You MUST Actually Use
Do not ignore bespoke art already sitting in `godot/assets/` in favor of bare `StyleBoxFlat` rectangles:
- `res://assets/branding/logo-bilingual-sign.jpg` — Title screen hanging sign
- `res://assets/branding/logo-crest-badge.jpg` — Crest/seal ornament, chip emblem, loading/victory seal
- `res://assets/ui/panel-ledger-raw.jpg` — Brass-and-wood ledger frame for modal sheets / guide / victory ledger (preprocess to clean alpha PNG before using in `StyleBoxTexture` 9-Slice)
- `res://assets/ui/button-brass-raw.jpg` — Tactile brass-framed wooden button texture (preprocess to clean alpha PNG for `StyleBoxTexture` 9-Slice)
- `res://assets/ui/card-peek.jpg` & `res://assets/ui/card-swap.jpg` — Actual hand-painted tarot cheat cards (display as real mini cards in bottom-left hand dock and in the Guide, NOT plain text strings)
- `res://assets/characters/*.jpg` — Framed character portraits for roster selection & scoreboard

---

## 2. Strict Anti-Patterns (Instant Rejection List)

If a UI change introduces any of the following, **stop and redo it**:

1. **NO system emojis anywhere in game UI** (`💰`, `💣`, `🎯`, `⚖`, `👁`, `🎭`). Replace with cohesive vintage monochrome/brass etched vector/PNG icons, custom `Control._draw()` glyphs, or existing art thumbnails (`card-peek`, `card-swap`).
2. **NO ASCII/Unicode fake widgets**:
   - Never draw revolver chambers as `○ ○ ● ● ● ●` text. Render a real **6-chamber brass revolver cylinder widget** (`Control._draw()` or custom texture) showing spent vs. live chambers.
   - Never draw the price selector as bare `◀   $450   ▶` text. Build a **brass price plaque / ledger dial** with tactile chevron indicators and animated value scaling.
   - Never use raw `◆` bullets as the only menu focus indicator; combine subtle brass accent bar, left slide offset, warm highlight gradient, and sound feedback.
3. **NO bare flat black boxes** (`StyleBoxFlat` with 1 px uniform border and flat dark alpha) for major panels or cards when a 9-Slice brass texture, top/bottom double-rule engraving, or soft curtain scrim fits the speakeasy theme.
4. **NO heavy cartoon outlines** (`outline_size` 5–7) that make UI look like a cheap browser game subtitle overlay.
5. **NO runtime JPEG pixel-BFS cutout in GDScript** (`load_cutout_texture` flood-filling `.jpg` black pixels at runtime). Always export UI frames/logos/icons offline as clean alpha `.png` assets so edges have smooth anti-aliasing and zero black halos.
6. **NO zero-motion hard cuts** (`node.visible = true` / instant `label.text` swap on major beats). Every state change requires purposeful `create_tween()` choreography.
7. **NO monolithic UI construction inside `main.gd`**. Stop appending `Control.new()` blocks into `godot/scripts/main.gd`.

---

## 3. First-Person Tabletop HUD Discipline

Protect the 3D tavern viewport (`TavernWorld`): the animal characters' expressions, head-tracking IK, black box, and revolver are the star.

- **Center 60% Safe Playfield**: Always completely empty during normal play. Only transient **cinema beat banners** (reveal, bang/click, rent night, victory) may cross the center, and they must auto-fade smoothly.
- **Top-Left (Night & Rent Stamp)**: Compact two-line ledger stamp (`第 N 夜 · X/3 轮` + `房租 $1,000`). Only turns `BLOOD_DANGER` with a gentle pulse when player chips < rent. Backed by a subtle corner vignette scrim, no heavy box.
- **Top-Right (Quiet Utility Hints)**: Low-opacity (`0.68`) compact keycap hints (`TAB` 战况 / `F1` 图鉴 / `ESC` 菜单) that brighten on hover/press.
- **Bottom-Left (Physical Self Status Cluster)**:
  - **Chips**: Brass crest/coin glyph + `Cinzel` rolling dollar counter (`$1,000`) + floating delta popup (`+$1,000` / `-$450`).
  - **Revolver Cylinder**: Custom 6-chamber cylinder graphic + compact odds badge (`1/6`).
  - **Cheat Cards**: Render owned `card-peek` / `card-swap` as **tilted physical tarot cards peeking from the bottom edge**, subtly lifting + glowing brass when usable (`[F]`).
- **Bottom-Right (Physical Keycap Legend)**:
  - Keep the iconic contextual keycap stack (show **only currently valid actions**).
  - Style keycaps as **tactile vintage typewriter / obsidian-and-brass keys** (`Cinzel` lettering, beveled bottom rim, subtle inner highlight). When the player presses a key, briefly depress the matching keycap (`position.y += 2`, flash brass border).
- **Center-Bottom (Turn Decision Dock)**:
  - Visible **only** when the human player must act (`MERCHANT_PEEK_AND_PRICE`, `BUYER_DECISION`, `SNIPE_TARGET`, `ROULETTE`), or a single quiet whisper line during AI turns.
  - Uses a clean engraved brass double-rule plate or soft bottom curtain fade—never obscures the black box on the table.

---

## 4. Mandatory Juice & Motion Choreography (`Tween` + `SfxSynth`)

Read [`references/component-recipes.md`](./references/component-recipes.md) for ready-to-use Godot 4 GDScript patterns. Every UI interaction must obey these timing standards:

- **Overlay Open / Close (Pause, Guide, Game Over, Rent Bar)**:
  - Fade `modulate.a` `0.0 -> 1.0` + slide `14px` in `0.20s` (`Tween.EASE_OUT`, `Tween.TRANS_CUBIC`).
  - Close reverses in `0.14s` before setting `visible = false`.
- **Price Dial Tick (`A / D`)**:
  - Scale pulse `1.0 -> 1.14 -> 1.0` in `0.12s` (`TRANS_BACK`) + subtle `sfx.play("click")` or `slide`.
- **Chip Counter Change**:
  - Tween displayed integer over `0.35s` (`TRANS_QUART`) + spawn floating `+$X` (`FELT_SAFE`) or `-$X` (`BLOOD_DANGER`) label rising `28px` and fading over `0.85s`.
- **Cinema Splash Banner (Box Reveal / Bang / Click / Robin Hood)**:
  - Never raw floating text. Use a dark-ink horizontal ribbon with 1 px brass hairline top & bottom expanding horizontally (`scale.x: 0.85 -> 1.0`), headline fading in with `0.08s` slight scale settle (`1.06 -> 1.0`), holding `1.6s–2.2s`, then smoothly dissolving.
- **Roulette Suspense**:
  - Drive `tension_vignette` shader `intensity` with a slow heartbeat sine wave (`1.2 Hz`) during `ROULETTE`, spiking briefly on trigger pull.
- **Title Menu & Pause Focus**:
  - Focused item slides right `8px` smoothly via Tween (not instant margin jump) and warms to `BRASS_HOT`.

---

## 5. Godot 4 Architecture & Refactoring Rules

When touching UI in `crooks-bar`, progressively migrate away from `godot/scripts/main.gd`:

- **Shared Theme & Style Helpers**: Centralize fonts, colors, 9-Slice `StyleBoxTexture`, and button/keycap factories in `godot/scripts/ui/` (e.g., `ui_theme.gd` / `res://ui/crooks_theme.tres`).
- **Modular UI Components** (keep `main.gd` focused on orchestration & game state):
  - `TitleScreen` — Hanging sign, left-curtain menu, framed character roster carousel, camera preview hooks
  - `MatchHud` — Top-left ledger, bottom-left chips/cylinder/cards, center-bottom decision dock, bottom-right keycap stack
  - `RevolverCylinderControl` — Dedicated `Control` subclass drawing the 6-chamber cylinder with spin/shot animation
  - `CinemaBanner` — Dedicated animated reveal/event ribbon
  - `GuideOverlay` & `PauseOverlay` & `RentOverlay` & `GameOverOverlay` — Self-contained panels with open/close tweens
- **CanvasLayer Ordering**:
  - `Layer 10`: Tension vignette & film grain subtle post-FX (`MOUSE_FILTER_IGNORE`)
  - `Layer 20`: In-game HUD & cinema banners
  - `Layer 30`: Title screen / Rent bar / Game over
  - `Layer 40`: Pause menu & Guide modal (always topmost)

---

## 6. Visual Verification Checklist (Before Declaring Done)

Before finishing any UI task in `crooks-bar`, verify all 8 points:
1. **Viewport Scaling**: Check layout at both `1600x900` (base) and `1280x720` (`expand` aspect)—zero clipped text, zero overlapping bottom docks.
2. **Zero Emoji / ASCII Hack Check**: `grep` modified UI scripts to ensure zero emojis (`💰💣🎯⚖👁🎭`) and zero `○ ●` cylinder strings.
3. **Font Pairing**: Chinese uses `NotoSerifSC`, currency/numbers/keycaps use `Cinzel`.
4. **Asset Integrity**: Any brass panel/button/logo uses clean alpha PNG (no jagged black halos from JPG thresholding).
5. **Contrast over 3D Scene**: Text stays readable both over dark shadow corners and over bright warm tavern lamp reflections.
6. **Motion Present**: Every overlay toggle, price step, chip delta, and reveal splash uses `create_tween()` (with previous tween killed cleanly to avoid flicker).
7. **Input Focus & Mouse Capture**: Title, Pause, Guide, and Game Over release `MOUSE_MODE_VISIBLE`; active gameplay restores `MOUSE_MODE_CAPTURED`; keyboard shortcuts (`A/D`, `E`, `Q`, `F`, `SPACE`, `TAB`, `F1`, `ESC`) never conflict.
8. **Audio Sync**: Key UI confirms, price ticks, card uses, and reveal banners trigger matching `SfxSynth` cues.
