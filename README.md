<div align="center">

<img src="./assets/branding/logo-bilingual-sign.jpg" alt="Crook's Bar · 奸商酒馆" width="760" />

# Crook's Bar · 奸商酒馆

**4-Player First-Person 3D Tavern Bluffing × Russian Roulette × Real-Time 3D Spatial Voice Chat**

**English** · [简体中文](./README.zh-CN.md)

[![Release v0.3.0](https://img.shields.io/badge/Release-v0.3.0-E0B45A?style=for-the-badge)](https://github.com/xyzxiaoma/crooks-bar/releases/latest)
[![Windows](https://img.shields.io/badge/Windows-x86__64-46B87A?style=for-the-badge&logo=windows)](https://github.com/xyzxiaoma/crooks-bar/releases/latest/download/CrooksBar-Windows.zip)
[![macOS](https://img.shields.io/badge/macOS-Universal-E0B45A?style=for-the-badge&logo=apple)](https://github.com/xyzxiaoma/crooks-bar/releases/latest/download/CrooksBar-macOS.zip)
[![Godot 4](https://img.shields.io/badge/Godot-4.x_Forward+-478CBF?style=for-the-badge&logo=godotengine&logoColor=white)](https://godotengine.org/)
[![Languages](https://img.shields.io/badge/UI-English_%7C_%E4%B8%AD%E6%96%87-C23024?style=for-the-badge)](#bilingual-support-english--%E4%B8%AD%E6%96%87)
[![Afdian](https://img.shields.io/badge/Afdian-Support_Us-946CE6?style=for-the-badge)](https://afdian.com/a/crooksbar)

[**Free Download (Windows)**](https://github.com/xyzxiaoma/crooks-bar/releases/latest/download/CrooksBar-Windows.zip) · [**Free Download (macOS)**](https://github.com/xyzxiaoma/crooks-bar/releases/latest/download/CrooksBar-macOS.zip) · [**All Releases**](https://github.com/xyzxiaoma/crooks-bar/releases) · [**Support on Afdian**](https://afdian.com/a/crooksbar)

</div>

---

## What is Crook's Bar?

Step into a candlelit midnight black-market speakeasy—**Crook's Bar**.

Four suited animal crooks sit around a mahogany table under a swaying brass lamp. Everyone holds a **6-chamber revolver loaded with 1 live round**. Each round, one crook becomes the **Dealer**, secretly peeks inside a mysterious black box, names a "totally fair" asking price, and slides it clockwise—inside could be **solid gold** to help you survive rent night, or a **time bomb** that forces the buyer to pull the trigger.

All smiles on the mic, pure betrayal under the table. Bluff your friends, lowball the table, swap the box behind their backs, and outlast the Landlord Owl's escalating rent nights. **Last crook breathing takes the bar.**

### Key Highlights

- **30-Second Rules, High-Stakes Mind Games**: Peek inside the box → name your price → buyers either buy & open or pass (dropping the price by `$50` each time) → if everyone passes, the Dealer eats the box (and any bomb inside!).
- **Real-Time 3D Spatial Voice Chat + Live Lip-Sync**: Built-in Open Mic (VAD) and Push-to-Talk (`[V]`). Voices pan in 3D around the table while characters' jaws animate and heads track where players are looking in real time.
- **1–4 Players Seamless Multiplayer**: 6-character room codes, public tables browser, password rooms, Streamer Mode (masks codes & IPs), LAN direct fallback, reconnect handling, and personality-driven AI bots that auto-fill empty seats.
- **Bilingual English & Chinese Support**: Automatically matches your OS language on launch and supports instant 1-click hot-switching (`EN / 中文`) on Login, Home, or Settings—even in cross-language multiplayer matches.
- **Tabletop Emotes & Chaos (`[1]`–`[5]`)**: Down whiskey, blow cigar smoke rings, slam the table & point, cackle, and flip chips—with full animal voice barks and reactive facial expressions.
- **Built-In One-Click Hot-Patcher**: Automatically checks for new versions and downloads lightweight `.pck` updates with SHA256 verification.

---

## Meet the Crooks

> For human players, all characters are 100% fair (cosmetic + unique animations, voice barks, and quips). When controlled by AI, each crook has a distinct bluffing personality.

| <img src="./assets/characters/don-porky.jpg" width="130" /> | <img src="./assets/characters/clucky.jpg" width="130" /> | <img src="./assets/characters/madame-foxy.jpg" width="130" /> | <img src="./assets/characters/deadpan-shiba.jpg" width="130" /> | <img src="./assets/characters/landlord-owl.jpg" width="130" /> |
| :---: | :---: | :---: | :---: | :---: |
| **"Goldtooth" Don Porky**<br>`猪老大` | **"Oracle" Clucky**<br>`歪嘴鸡` | **"Queen of Hearts" Foxy**<br>`狐老板` | **"Poker-Face" Shiba**<br>`柴探长` | **"Iron-Beak" Owl**<br>`房东猫头鹰` |
| Nouveau-Riche Boar<br>Greedy High-Roller · Heavy Pressure | Panicky Rooster<br>Jittery Bluffer · Chaos Wildcard | Shady Antiques Fox<br>Master Schemer · Velvet Dagger | Broke Detective Shiba<br>Stone-Cold Bluff · Sharp Odds | Tavern Landlord (NPC)<br>Collects rent every 3 rounds |
| *"Would I ever scam you? I'm bleeding money at this price!"* | *"Trust me, trust me! Definitely NOT a bomb—bawk!"* | *"Darling, I'm practically giving this box away at a loss~"* | *"Genuine goods. Buy it or walk."* | *"Short on rent? Pay with your life."* |

---

## Learn the Rules in 30 Seconds

### 1. The 4-Beat Loop
1. **Peek & Price**: The Dealer rotates clockwise each round. Only the Dealer peeks inside the black box, then sets an asking price and slides it to the next seat.
2. **Buy or Pass**: The active buyer chooses **Buy & Open** (instant reveal) or **Pass**—dropping the asking price by `$50` and passing the temptation along.
3. **Unsold Backfire**: If nobody buys and the box bounces back to the Dealer, good items are confiscated by the house—and a **Time Bomb forces the Dealer to pull their own trigger!**
4. **Rent Night**: Every 3 rounds, Landlord Owl collects escalating rent. Anyone short on chips is wiped clean and forced to play Russian Roulette (`1/6 → 1/5 → … → 1/1`).

### 2. Four Box Items & Two Black-Market Cheat Cards

| Type | Name | Effect & Mind-Game Hook |
| :--- | :--- | :--- |
| **Box Item** | **Solid Gold** | Buyer scores big chips and Dealer pockets the asking price—win-win, unless greed makes everyone pass. |
| **Box Item** | **Time Bomb** | Buyer loses the asking price and immediately pulls their own trigger. Dealer has to sell the lie. |
| **Box Item** | **Hired Gun** | Buyer forces **any living rival (including the Dealer!)** to pull the trigger. Dealers price high to scare buyers off. |
| **Box Item** | **Robin Hood** | Buyer swaps their entire chip stack with the richest player at the table. Instant comeback or nightmare. |
| **Cheat Card** | **Peek Glass (`PEEK`)** | Secretly look inside the box on your buyer turn before deciding to buy or pass. |
| **Cheat Card** | **Sleight Swap (`SWAP`)** | Silently replace whatever is inside the box with a Time Bomb—ultimate backstab. |

---

## Free Download & Installation

Grab the latest free archive from [GitHub Releases](https://github.com/xyzxiaoma/crooks-bar/releases/latest), extract, and play right away (official multiplayer relay is built in—no server setup required):

| Platform | Download | System Requirements |
| :--- | :--- | :--- |
| **Windows** | [CrooksBar-Windows.zip](https://github.com/xyzxiaoma/crooks-bar/releases/latest/download/CrooksBar-Windows.zip) | Windows 10 / 11 (64-bit x86_64) |
| **macOS** | [CrooksBar-macOS.zip](https://github.com/xyzxiaoma/crooks-bar/releases/latest/download/CrooksBar-macOS.zip) | macOS 11+ (Apple Silicon M1–M4) / macOS 10.15+ (Intel) |

<details>
<summary><b>Windows / macOS First-Launch Tips (Read Me)</b></summary>

- **Windows**: Extract the **entire zip** before launching `CrooksBar.exe` (keep `CrooksBar.pck` in the same folder). If Windows Defender SmartScreen pops up, click **More info → Run anyway**.
- **macOS**: Because this free indie build isn't Apple-notarized yet, if macOS blocks the first launch, go to **System Settings → Privacy & Security → Open Anyway**, or run once in Terminal:
  ```bash
  xattr -cr "奸商酒馆 · Crook's Bar.app"
  ```
  Grant Microphone permission when prompted to use 3D spatial voice chat.

</details>

### Bilingual Support (English | 中文)
- On first launch, Crook's Bar automatically selects **English** on non-Chinese systems and **Simplified Chinese** on Chinese systems.
- Click the **`EN / 中文`** button on the **Login** screen, **Home** screen (bottom-left), or **Settings → Display & Lang** to switch languages instantaneously without restarting.

### Controls

| Key | Action |
| :--- | :--- |
| `Mouse / Left Click` | Look around the tavern; click the 3D Black Box, cheat cards, or revolver directly |
| `A` / `D` | Adjust asking price / cycle Hired Gun target |
| `E` / `Q` / `F` / `G` | Confirm or Buy / Pass (`-$50`) / Play Cheat Card (`Peek` / `Swap`) |
| `M` / `V` | Toggle Microphone Mute / Push-to-Talk (`V`, configurable in Settings) |
| `1` – `5` | Tabletop Emotes (Drink / Cigar / Slam & Point / Laugh / Flip Coin) |
| `TAB` / `F1` / `ESC` | Live Ledger / House Rules / Pause & Settings |

---

## Architecture & Repository Layout

```text
crooks-bar/
├── godot/                 # Native 3D Client in Godot 4 (Forward+)
│   ├── scenes/            # Main scene (Main.tscn)
│   ├── scripts/
│   │   ├── i18n.gd        # Live bilingual localization engine (EN / ZH)
│   │   ├── game_core.gd   # Deterministic rules engine & personality AI
│   │   ├── tavern_world.gd# 3D tavern, rigged animal animations, head-look IK & camera
│   │   ├── net/           # Multiplayer manager, WS relay, 3D spatial voice, auto-updater
│   │   └── ui/            # Modular HUD, Online Lounge, 3D Room Stage, Settings & overlays
│   └── tests/             # Headless test suite (rules, i18n, UI layout, voice, updater)
├── apps/server/           # Node 22 + Fastify + WebSocket + SQLite multiplayer & update server
│   ├── src/               # Async scrypt auth, room manager, rate limits, binary voice/look relay
│   ├── Dockerfile         # Production container image
│   ├── docker-compose.yml # One-command Docker + Caddy automatic HTTPS/WSS stack
│   └── Caddyfile          # Reverse proxy & zero-CDN /updates/* patch hosting
├── scripts/               # Automated Windows / macOS release builder & manifest generator
└── docs/                  # Game design & multiplayer audit docs
```

---

## Running from Source & Self-Hosting

### 1. Run the Godot Client
1. Install [Godot 4.x](https://godotengine.org/download) (release exports currently use Godot 4.7.2).
2. Import and open `godot/project.godot`, then press `F5`.
3. To point the client at a local server: `CROOKS_SERVER_URL=http://127.0.0.1:8080`.

### 2. Run / Self-Host the Multiplayer Server (Node >= 22)
```bash
cd apps/server
npm install
npm run dev      # Local dev server (default :8080)
npm test         # Full unit & integration test suite
npm run stress   # High-concurrency benchmark (25 tables / 100 WS peers + voice/look/auth storm)
```

One-command production deployment with automatic HTTPS/WSS via Caddy + `/updates/*` hot-patch hosting:
```bash
cd apps/server
DOMAIN=your-domain.com docker compose --profile tls up -d --build
```
See [apps/server/README.md](./apps/server/README.md) for full environment variables and API endpoints.

### 3. Build Windows & macOS Releases
```bash
GODOT_BIN=/path/to/godot VERSION=0.2.4 ./scripts/build_release.sh
```
Archives and SHA256-verified `manifest.json` are written to `release/`.

---

## Support & Feedback

- Crook's Bar is **100% free & open-source**! If you and your friends had a blast lying to each other in the tavern, drop a **Star ⭐** on GitHub.
- Enjoying the free multiplayer servers? You can also buy the developer a coffee on **[Afdian (afdian.com/a/crooksbar)](https://afdian.com/a/crooksbar)** to help cover server/voice hosting and future updates.
- Found a bug, have a balance idea, or want a chaotic new cheat card? Open a [GitHub Issue](https://github.com/xyzxiaoma/crooks-bar/issues)!
