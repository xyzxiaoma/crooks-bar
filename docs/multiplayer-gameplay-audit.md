# Crook's Bar — 4-Player Real-Human Multiplayer Gameplay Audit & Rule Hardening

> Audited engine: `godot/scripts/game_core.gd` (`GameCore`)
> Verification suite: `godot/scripts/test_game_core.gd`
> Scope: Real-human 4-player online room play with live voice chat (preserving 100% single-player AI compatibility).

---

## Executive Summary

Moving *Crook's Bar* from 1-human + 3-AI to **4 real humans on live voice chat** changes the strategic landscape dramatically. AI opponents cannot coordinate verbally, cannot inspect network packets, and never go AFK. Our line-by-line audit of `game_core.gd` uncovered **7 concrete gameplay, anti-cheat, and liveness flaws** that would have created exploits, soft-locks, or stalled rooms in real-human multiplayer. All 7 have been hardened directly in `GameCore` and covered by automated tests in `test_game_core.gd`.

---

## Audit Findings & Fixes

### 1. Buyer `SWAP` Trap & Stealth Failure (High Severity — Gameplay & Fun)
- **Flaw Found**:
  1. In the previous `act_use_swap(pid)`, when a Buyer used `SWAP` during `BUYER_DECISION`, the box turned into `"BOMB"` and `known_by` became `[pid]`, **but the turn stayed on the swapper**! A human buyer pressing `SWAP` was still stuck looking at Buy/Pass (risking accidentally buying their own bomb), and AI needed two separate turns (Swap -> Pass).
  2. `act_use_swap` emitted a public `CHEAT_SWAP` event (`"%s 悄悄发动掉包计，盒内已换为定时炸弹！"`) and a public `"swap"` `SPEECH` quip — immediately telling the entire table the box was now a bomb and ruining the bluff.
  3. Overwriting `box["known_by"] = [pid]` wiped the Merchant out of `known_by`, which in a naive snapshot would cause the Merchant's HUD to flip from `GOLD` to `HIDDEN` mid-round — tipping off the Merchant that a buyer swapped their box!
- **Fix Implemented**:
  - **Auto-Pass on Buyer `SWAP`**: Calling `act_use_swap(pid)` during `BUYER_DECISION` now converts the box to `"BOMB"` AND immediately invokes `_pass_box_internal(pid, true)`:
    - If another buyer remains in `buyer_queue`, the box slides onward with the normal `-$50` pass discount (`MIN_PASSED_PRICE = 50`) and emits a standard public `BUYER_PASSED` event.
    - If the swapper is the **last buyer**, the swapped bomb bounces back to the Merchant (`BOX_REVEAL` -> `UNSOLD` -> Merchant `ROULETTE`), creating a huge counterplay against smug Merchants!
  - **True Stealth via `peeked_snapshots`**: `box` now tracks `peeked_snapshots: Dictionary` (what each player last observed) and `public_peeked_by: Array`. Until `BOX_REVEAL`, the Merchant (or an earlier `PEEK`er) continues seeing what they originally saw (`GOLD`), completely unaware of the sabotage until the box opens!
  - **Dramatic Reveal Attribution**: `last_resolution` now includes `"swapped_by": String`, and `BOX_BOUGHT` / `BOX_UNSOLD` headlines explicitly expose the saboteur on reveal (`"遭 %s 暗中掉包！"`), maximizing voice-chat chaos.
  - **Double-Burn Guards**: `act_use_peek` now rejects if `pid` already knows the box, and `act_use_swap` / `act_set_price(..., use_swap=true)` reject if `box["swapped_by"] == pid`.

---

### 2. Voice-Chat `PEEK`-Bomb Collusion Exploit (Medium–High Severity — Social Meta)
- **Flaw Found**:
  - When a Buyer used `PEEK` on a `BOMB` and passed while shouting *"It's a bomb! Everyone pass!"* on voice chat, downstream buyers had almost zero reason to doubt them (why else would a buyer pass a profitable box?), turning `PEEK` into an uncounterable Merchant execution tool.
  - Worse, initial card draws favored `PEEK` (`55%`) and `BOMB` was `32%` while `SNIPE` (`12%`) and `ROBIN_HOOD` (`10%`) were relatively rare.
- **Fix Implemented**:
  - **Rich-Peeker Bluff Incentive**: Rebalanced `_roll_box` weights to `GOLD 44%` (`$900`/`$1200`), `BOMB 28%`, `SNIPE 15%`, `ROBIN_HOOD 13%`. When a wealthy player peeks `ROBIN_HOOD` or `SNIPE`, they now have a strong incentive to **lie on voice chat** (*"It's a bomb, everyone pass!"*) to stop poorer downstream buyers from stealing their stack or sniping them.
  - **Peek-then-Swap Bait**: Because Buyer `SWAP` is stealthy and auto-passes, a Buyer can visibly `PEEK`, secretly `SWAP` Gold into a Bomb, and tell the next player on mic *"I peeked, it's $1200 Gold, take it!"* — completely breaking blind trust in peekers!
  - **Card Draw Tuning**: Initial random draw now favors `SWAP` (`55%`) over `PEEK` (`45%`), while preserving anti-duplicate smart draws up to `MAX_CHEAT_CARDS = 2`.
  - **AI Parity**: Updated `decide_ai_action()` so AI buyers who peek `ROBIN_HOOD` actually buy it when profitable (`richest_opp > chips - asking_price + 200`), and chaotic/broke last-seat AI can bounce `SWAP` bombs back to Merchants.

---

### 3. Bankruptcy / `$0` Soft-Lock Recovery (High Severity — Pacing & Agency)
- **Flaw Found**:
  - A player who defaulted on Night 1 Rent (`chips -> $0`) and survived Russian Roulette previously entered Night 2 with only `NIGHT_STIPEND ($200)` — too poor to buy most Night 2 boxes (`$350–$650`), trapping them in a passive spectatorship loop until Night 2 Rent executed them.
  - A player who spent their last chips on a Bomb mid-night (`$0`) and survived Roulette with `< 2` cheat cards received a card and `$0` chips, locking them out for the rest of that Night.
- **Fix Implemented**:
  - **Nightly Black-Market Bailout (`BAILOUT_THRESHOLD := 150`, `BAILOUT_CHIPS := 200`)**: At `_advance_to_next_night()`, any alive player entering the new Night with `< $150` receives `+$200` **黑市救济筹码** (emitting `BLACK_MARKET_BAILOUT`) *in addition* to the standard `+$200` `NIGHT_STIPEND`. A `$0` Rent survivor starts Night 2 with `$400` — immediately back in the bluffing action, yet still `$500` short of Night 2 Rent (`$900`), preserving full Rent pressure.
  - **Mid-Night Survival Recovery**: On a non-rent blank Roulette shot, if a broke survivor (`chips < $150`) received a cheat card, they ALSO receive `+$150` (`SURVIVAL_BONUS_CHIPS`) so they are never locked out mid-night.

---

### 4. Client Information Security & Side-Channel Leaks (Critical Severity — Anti-Cheat)
- **Flaw Found**:
  - Previously `GameCore` had no per-viewer state masking. Sending raw state over the network would leak:
    1. `box["actual_item"]` and `box["gold_value"]` to buyers who never peeked.
    2. Other players' exact `cheat_cards` (`"PEEK"` vs `"SWAP"`).
    3. Every player's `bullet_slot` (allowing a modified client to predict with 100% certainty whether their next Roulette pull is blank or lethal!).
    4. `CARDS_DEALT` `deals[*]["card_type"]` in `event_log` (revealing every opponent's newly drawn card!).
    5. `SPEECH` pitch quips (`pitch_gold` vs `pitch_bomb` vs `pitch_special`) and `CHEAT_SWAP` events in `event_log` (acting as a side-channel oracle for the box content!).
- **Fix Implemented**:
  - Added `get_state_for_player(viewer_pid: String, spectator_spoilers: bool = false) -> Dictionary`:
    - `box_content` & `box["actual_item"]` are `"HIDDEN"` (`gold_value = 0`) unless `phase in ["BOX_REVEAL", "GAME_OVER"]`, or `viewer_pid` is authorized (Merchant / Peeker / Swapper via `peeked_snapshots`), or `viewer_pid` is dead AND `spectator_spoilers == true` (default `false` to prevent voice-chat ghosting!).
    - Every player's `bullet_slot` is ALWAYS masked to `-1` (even for `viewer_pid`!).
    - Other players' `cheat_cards` are masked to `["HIDDEN", ...]` preserving exact card count (`cheat_card_count`), while `viewer_pid` receives their own real hand.
    - `event_log` strips any event with `private_to != ""` and `private_to != viewer_pid` (covering `CHEAT_SWAP`, swap quips, and item-dependent pitch quips), and masks `CARDS_DEALT` `card_type` to `"HIDDEN"` for all other players.
  - Added `apply_network_snapshot(snap: Dictionary) -> bool` so remote clients hydrate their local `GameCore` mirror cleanly from Host snapshots.

---

### 5. Multiplayer Turn Timers, AFK Auto-Action & Disconnect Takeover (High Severity — Room Liveness)
- **Flaw Found**:
  - No turn timeout definitions or AFK resolver existed; a single AFK or crashed human could stall a 4-player room forever (especially on `ROULETTE` or `MERCHANT_PEEK_AND_PRICE`).
  - `start_game` hardcoded `p0` as the only human seat.
- **Fix Implemented**:
  - Added `TURN_TIMEOUT_SEC` constants (`MERCHANT_PEEK_AND_PRICE: 20.0`, `BUYER_DECISION: 15.0`, `SNIPE_TARGET: 12.0`, `ROULETTE: 10.0`, `BOX_REVEAL: 4.0`, `RENT_COLLECTION: 6.0`) and `get_turn_timeout_for_phase(p: String) -> float` + `get_active_actor_id() -> String`.
  - Added `auto_act_timeout() -> Dictionary` so Host resolves any stalled phase deterministically:
    - `MERCHANT_PEEK_AND_PRICE` -> auto-prices `$450` (`use_swap = false`).
    - `BUYER_DECISION` -> auto-passes (never auto-buys/explodes an AFK player).
    - `SNIPE_TARGET` -> auto-targets richest alive opponent.
    - `ROULETTE` -> auto-pulls trigger (cannot dodge death by going AFK).
    - `BOX_REVEAL` / `RENT_COLLECTION` -> auto-advances.
  - Added `start_multiplayer_game(seat_configs: Array, seed_val: int = -1) -> void` (accepting `NetManager.get_lobby_seats()` directly) and `set_player_human(pid: String, is_human_flag: bool) -> bool` for seamless mid-match AI takeover if a peer disconnects.

---

### 6. Price Bounds, Pass Math & 2-Player Endgame Verification (Verified)
- `MIN_ASKING_PRICE = 150`, `MAX_ASKING_PRICE = 1200`, `PRICE_STEP = 50`, `PASS_DISCOUNT = 50`, `MIN_PASSED_PRICE = 50`: verified clamping and pass floor (`150 -> 100 -> 50`).
- `act_set_price` now guards against an empty `buyer_queue` (calling `_check_game_over()` cleanly).
- 2-player endgame (`buyer_queue.size() == 1`): Merchant prices directly for the lone opponent; pass immediately resolves `UNSOLD` (preventing endless ping-pong); `ROBIN_HOOD` transfers asking price first then swaps stacks; `SNIPE` forces a shot on the sole opponent; simultaneous Rent default stops immediately upon the 1st lethal shot so the last survivor wins without a 0-survivor draw.

---

## Stable Public API Contract for Multiplayer Integration

```gdscript
# Turn Timers & Economy Constants
GameCore.BAILOUT_THRESHOLD := 150
GameCore.BAILOUT_CHIPS := 200
GameCore.TURN_TIMEOUT_SEC := {
    "MERCHANT_PEEK_AND_PRICE": 20.0,
    "BUYER_DECISION": 15.0,
    "SNIPE_TARGET": 12.0,
    "ROULETTE": 10.0,
    "BOX_REVEAL": 4.0,
    "RENT_COLLECTION": 6.0,
}

# Multiplayer Lifecycle & Queries
GameCore.get_turn_timeout_for_phase(phase: String) -> float
core.get_active_actor_id() -> String
core.start_multiplayer_game(seat_configs: Array, seed_val: int = -1) -> void
core.set_player_human(pid: String, is_human_flag: bool) -> bool

# Anti-Cheat State Sync
core.get_state_for_player(viewer_pid: String, spectator_spoilers: bool = false) -> Dictionary
core.apply_network_snapshot(snap: Dictionary) -> bool

# Host AFK Timeout Auto-Resolver
core.auto_act_timeout() -> Dictionary
# -> {"handled": bool, "action": String, "actor_id": String, ...}
```
