class_name GameCore
extends RefCounted

## Pure deterministic rules engine + AI for Crook's Bar (Godot 4).
## Rebalanced economy prevents the Night 3 all-zero-chips deadlock!

const INITIAL_CHIPS := 1000
const DEFAULT_BASE_RENT := 1000
const ROUNDS_PER_NIGHT := 3
const MIN_STARTING_CHIPS := 500
const MAX_STARTING_CHIPS := 3000
const MIN_BASE_RENT := 500
const MAX_BASE_RENT := 2500
const MIN_ROUNDS_PER_NIGHT := 2
const MAX_ROUNDS_PER_NIGHT := 5
const MIN_TURN_TIMEOUT_SEC := 10
const MAX_TURN_TIMEOUT_SEC := 120
const DEFAULT_TURN_TIMEOUT_SEC := 60
const MIN_ASKING_PRICE := 150
const MAX_ASKING_PRICE := 1200
const PRICE_STEP := 50
const PASS_DISCOUNT := 50
const MIN_PASSED_PRICE := 50
const MAX_CHEAT_CARDS := 2
const NIGHT_STIPEND := 200
const BAILOUT_THRESHOLD := 150
const BAILOUT_CHIPS := 200
const SURVIVAL_BONUS_CHIPS := 150
const DRINK_COST := 20
const SMOKE_COST := 20

const TURN_TIMEOUT_PRICING := 60.0
const TURN_TIMEOUT_BUYER := 45.0
const TURN_TIMEOUT_SNIPE := 36.0
const TURN_TIMEOUT_ROULETTE := 30.0
const TURN_TIMEOUT_REVEAL := 4.0
const TURN_TIMEOUT_RENT := 6.0

const TURN_TIMEOUT_SEC := {
	"MERCHANT_PEEK_AND_PRICE": TURN_TIMEOUT_PRICING,
	"BUYER_DECISION": TURN_TIMEOUT_BUYER,
	"SNIPE_TARGET": TURN_TIMEOUT_SNIPE,
	"ROULETTE": TURN_TIMEOUT_ROULETTE,
	"BOX_REVEAL": TURN_TIMEOUT_REVEAL,
	"RENT_COLLECTION": TURN_TIMEOUT_RENT,
}

const CHARACTER_ORDER := ["don-porky", "clucky", "madame-foxy", "deadpan-shiba"]

const CHARACTERS := {
	"don-porky": {
		"id": "don-porky",
		"name": "猪老大",
		"title": "“金牙”猪老大",
		"en": "Don Porky",
		"species": "暴发户黑猪",
		"tags": ["贪财豪赌", "重金施压"],
		"tagline": "“哥还能坑你？这价我都亏哭了！”",
		"portrait": "res://assets/characters/don-porky.jpg",
		"model": "res://assets/models/rigged/don-porky.glb",
		"suit_color": Color(0.14, 0.15, 0.18),
		"ai": {"greed": 0.82, "bluff": 0.55, "risk": 0.65, "chaos": 0.35},
		"quips": {
			"pitch_gold": ["哥还能坑你？这价我都亏哭了！", "半条街都是我开的，纯金保真！"],
			"pitch_bomb": ["好货不等人，老猪拿大金牙担保！", "快拿走，别说哥没照顾你！"],
			"pitch_special": ["这玩意儿刺激，敢买才是真爷们！"],
			"buy": ["小钱！老子直接一口吞了！", "这点筹码洒洒水，开盒！"],
			"pass": ["切，拿我当冤大头？滚蛋！", "太贵了，降点价再谈！"],
			"swindle": ["哈哈哈！这届冤大头真好骗！"],
			"bomb_self": ["妈的！进货商坑我！！"],
			"survive": ["呼……老猪命硬，阎王不敢收！"],
			"die": ["我的金牙……别拔我的金牙……"],
			"peek": ["推下墨镜瞧一眼……嘿嘿！"],
			"swap": ["给兄弟加点“惊喜”！"],
			"rent_broke": ["宽限两天行不行啊老猫头鹰？！"],
		},
	},
	"clucky": {
		"id": "clucky",
		"name": "歪嘴鸡",
		"title": "“神算”歪嘴鸡",
		"en": "Clucky",
		"species": "焦虑尖叫公鸡",
		"tags": ["神经质诈唬", "混沌变数"],
		"tagline": "“信我信我信我！绝对不是雷咯咯哒！”",
		"portrait": "res://assets/characters/clucky.jpg",
		"model": "res://assets/models/rigged/clucky.glb",
		"suit_color": Color(0.36, 0.24, 0.14),
		"ai": {"greed": 0.45, "bluff": 0.40, "risk": 0.52, "chaos": 0.90},
		"quips": {
			"pitch_gold": ["真的是金币！我发誓咯咯哒！", "手抖是因为激动，真不是心虚！"],
			"pitch_bomb": ["信我信我信我！绝对不是雷咯咯哒！", "别看我出汗，酒馆太热了！"],
			"pitch_special": ["这玩意儿邪门得很……谁爱要谁拿！"],
			"buy": ["拼了咯咯哒！富贵险中求！", "掐指一算这盒必发财！买了！"],
			"pass": ["不对劲！你眼神飘了！不买！", "眼镜厚照样看穿你！过！"],
			"swindle": ["咯咯咯咯哒！！真有人上当啦！！"],
			"bomb_self": ["我就知道！！今天犯太岁！！"],
			"survive": ["咯咯哈哈哈！！没响！！我还活着！！"],
			"die": ["咕……早说今天不宜出门……"],
			"peek": ["擦擦镜片瞄一眼……哇塞！！"],
			"swap": ["嘻嘻嘻……谁也别想好过！"],
			"rent_broke": ["不要啊房东！眼镜押给你行不行？！"],
		},
	},
	"madame-foxy": {
		"id": "madame-foxy",
		"name": "狐老板",
		"title": "“红桃”狐老板",
		"en": "Madame Foxy",
		"species": "黑心古董红狐",
		"tags": ["老谋深算", "笑里藏刀"],
		"tagline": "“亲爱的，这盒真是亏本让给你的~”",
		"portrait": "res://assets/characters/madame-foxy.jpg",
		"model": "res://assets/models/rigged/madame-foxy.glb",
		"suit_color": Color(0.38, 0.10, 0.16),
		"ai": {"greed": 0.58, "bluff": 0.92, "risk": 0.48, "chaos": 0.20},
		"quips": {
			"pitch_gold": ["亲爱的，这盒真是亏本让给你的~", "古董行内部友情价，错过没了哦。"],
			"pitch_bomb": ["放心，我怎么舍得坑亲爱的呢？", "这价还犹豫？真不可爱~"],
			"pitch_special": ["一点小刺激，能让今晚更有趣呢~"],
			"buy": ["既然这么有诚意，那我收下了~", "优雅的赌徒从不犹豫，开盒。"],
			"pass": ["呵呵，这小伎俩骗骗猪老大还行~", "没诚意，留给下家吧。"],
			"swindle": ["哎呀真遗憾~ 下次多长个心眼哦。"],
			"bomb_self": ["……可恶！今晚的妆全毁了！"],
			"survive": ["呼……幸运女神还是偏爱美人的。"],
			"die": ["居然……失手了……"],
			"peek": ["悄悄看一眼……哦呀，有意思~"],
			"swap": ["嘘……加点小佐料哦~"],
			"rent_broke": ["哎呀，账上刚好差一点呢……"],
		},
	},
	"deadpan-shiba": {
		"id": "deadpan-shiba",
		"name": "柴探长",
		"title": "“冷面”柴探长",
		"en": "Deadpan Shiba",
		"species": "破产侦探柴犬",
		"tags": ["冷面演技", "精准算计"],
		"tagline": "“货真价实。爱买不买。”",
		"portrait": "res://assets/characters/deadpan-shiba.jpg",
		"model": "res://assets/models/rigged/deadpan-shiba.glb",
		"suit_color": Color(0.45, 0.39, 0.29),
		"ai": {"greed": 0.52, "bluff": 0.86, "risk": 0.44, "chaos": 0.15},
		"quips": {
			"pitch_gold": ["货真价实。爱买不买。", "公平价。别浪费时间。"],
			"pitch_bomb": ["货真价实。爱买不买。", "自己判断。我从不强卖。"],
			"pitch_special": ["案情有变。建议慎买。"],
			"buy": ["按概率算，值得出手。买了。", "直觉没问题。开盒。"],
			"pass": ["微表情出卖了你。跳过。", "溢价太高，拒绝交易。"],
			"swindle": ["……轻信他人的代价。"],
			"bomb_self": ["……行吧，正好省得交房租了。"],
			"survive": ["……啧，空枪。还得继续还债。"],
			"die": ["终于……下班了……"],
			"peek": ["……原来如此。线索齐了。"],
			"swap": ["……证物已替换。"],
			"rent_broke": ["口袋比脸还干净。来吧。"],
		},
	},
}

const OWL_QUOTES := [
	"房租时间到——给钱，或者听响。",
	"三轮已过。别想在我眼皮底下赖账。",
	"筹码拍桌上，少一个子儿就自己转弹巢。",
]

var rng := RandomNumberGenerator.new()
var phase: String = "TITLE"
var night: int = 1
var round_in_night: int = 1
var total_round: int = 1
var rent_amount: int = 600
var players: Array = []
var merchant_id: String = "p0"
var box: Dictionary = {}
var asking_price: int = 450
var buyer_queue: Array = []
var current_buyer_id: String = ""
var last_resolution: Dictionary = {}
var roulette_target_id: String = ""
var roulette_reason: String = ""
var snipe_shooter_id: String = ""
var rent_queue: Array = []
var rent_outcomes: Array = []
var winner_id: String = ""
var event_log: Array = []
var next_event_id: int = 1

# Configurable room rules (defaults keep original balance 100% intact)
var starting_chips: int = INITIAL_CHIPS
var base_rent: int = DEFAULT_BASE_RENT
var rounds_per_night: int = ROUNDS_PER_NIGHT
var turn_timeout_sec: int = DEFAULT_TURN_TIMEOUT_SEC
var cheat_cards_enabled: bool = true

static func get_default_rules() -> Dictionary:
	return {
		"starting_chips": INITIAL_CHIPS,
		"base_rent": DEFAULT_BASE_RENT,
		"rounds_per_night": ROUNDS_PER_NIGHT,
		"turn_timeout_sec": DEFAULT_TURN_TIMEOUT_SEC,
		"cheat_cards_enabled": true,
	}

static func sanitize_rules(rules: Dictionary, base: Dictionary = {}) -> Dictionary:
	var out: Dictionary = get_default_rules() if base.is_empty() else base.duplicate(true)
	if rules.has("starting_chips"):
		out["starting_chips"] = clampi(int(rules["starting_chips"]), MIN_STARTING_CHIPS, MAX_STARTING_CHIPS)
	if rules.has("base_rent"):
		out["base_rent"] = clampi(int(rules["base_rent"]), MIN_BASE_RENT, MAX_BASE_RENT)
	if rules.has("rounds_per_night"):
		out["rounds_per_night"] = clampi(int(rules["rounds_per_night"]), MIN_ROUNDS_PER_NIGHT, MAX_ROUNDS_PER_NIGHT)
	if rules.has("turn_timeout_sec"):
		out["turn_timeout_sec"] = clampi(int(round(float(rules["turn_timeout_sec"]))), MIN_TURN_TIMEOUT_SEC, MAX_TURN_TIMEOUT_SEC)
	if rules.has("cheat_cards_enabled"):
		out["cheat_cards_enabled"] = bool(rules["cheat_cards_enabled"])
	return out

static func compute_rent_for_night(n: int, base_rent_val: int) -> int:
	var std_rent: int = get_rent_for_night(n)
	var clamped_base: int = clampi(base_rent_val, MIN_BASE_RENT, MAX_BASE_RENT)
	if clamped_base == DEFAULT_BASE_RENT:
		return std_rent
	var scaled: float = float(std_rent) * (float(clamped_base) / float(DEFAULT_BASE_RENT))
	return maxi(50, int(round(scaled / 50.0)) * 50)

static func get_rent_for_night(n: int) -> int:
	if n <= 1:
		return 600
	if n == 2:
		return 900
	if n == 3:
		return 1200
	return 1200 + (n - 3) * 350

static func get_item_label(item: String, gold_val: int = 1000) -> String:
	return L10n.item_label(item, gold_val)

static func get_odds_text(p: Dictionary) -> String:
	var rem: int = max(1, int(p["total_chambers"]) - int(p["shots_fired"]))
	return "1/%d" % rem

static func get_turn_timeout_for_phase(p: String) -> float:
	return float(TURN_TIMEOUT_SEC.get(p, 0.0))

func get_phase_timeout(p: String) -> float:
	var base_sec: float = float(TURN_TIMEOUT_SEC.get(p, 0.0))
	if base_sec <= 0.0:
		return 0.0
	if turn_timeout_sec == DEFAULT_TURN_TIMEOUT_SEC:
		return base_sec
	if p == "BOX_REVEAL" or p == "RENT_COLLECTION":
		return base_sec
	var scale: float = float(turn_timeout_sec) / TURN_TIMEOUT_PRICING
	return maxf(4.0, snappedf(base_sec * scale, 0.5))

func get_rent_for_current_rules(n: int) -> int:
	return compute_rent_for_night(n, base_rent)

func apply_rules(rules: Dictionary) -> void:
	if rules.is_empty():
		return
	var merged: Dictionary = sanitize_rules(rules, get_active_rules())
	starting_chips = int(merged["starting_chips"])
	base_rent = int(merged["base_rent"])
	rounds_per_night = int(merged["rounds_per_night"])
	turn_timeout_sec = int(merged["turn_timeout_sec"])
	cheat_cards_enabled = bool(merged["cheat_cards_enabled"])
	if phase == "TITLE":
		rent_amount = get_rent_for_current_rules(1)

func get_active_rules() -> Dictionary:
	return {
		"starting_chips": starting_chips,
		"base_rent": base_rent,
		"rounds_per_night": rounds_per_night,
		"turn_timeout_sec": turn_timeout_sec,
		"cheat_cards_enabled": cheat_cards_enabled,
	}

func reset_with_rules(rules: Dictionary, seat_configs: Array = [], seed_val: int = -1) -> void:
	var sanitized: Dictionary = sanitize_rules(rules, get_default_rules())
	starting_chips = int(sanitized["starting_chips"])
	base_rent = int(sanitized["base_rent"])
	rounds_per_night = int(sanitized["rounds_per_night"])
	turn_timeout_sec = int(sanitized["turn_timeout_sec"])
	cheat_cards_enabled = bool(sanitized["cheat_cards_enabled"])

	if not seat_configs.is_empty():
		start_multiplayer_game(seat_configs, seed_val)
		return

	phase = "TITLE"
	night = 1
	round_in_night = 1
	total_round = 1
	rent_amount = get_rent_for_current_rules(1)
	players.clear()
	merchant_id = "p0"
	box = {}
	asking_price = 450
	buyer_queue.clear()
	current_buyer_id = ""
	last_resolution = {}
	roulette_target_id = ""
	roulette_reason = ""
	snipe_shooter_id = ""
	rent_queue.clear()
	rent_outcomes.clear()
	winner_id = ""
	event_log.clear()
	next_event_id = 1

func start_match(seat_configs: Array = [], seed_val: int = -1) -> void:
	if not seat_configs.is_empty():
		start_multiplayer_game(seat_configs, seed_val)
		return
	if players.size() == 4:
		var rebuilt: Array = []
		for p in players:
			rebuilt.append({
				"seat": int(p.get("seat", 0)),
				"pid": str(p.get("id", "p0")),
				"character_id": str(p.get("character_id", CHARACTER_ORDER[0])),
				"name": str(p.get("name", "")),
				"is_human": bool(p.get("is_human", false)),
			})
		start_multiplayer_game(rebuilt, seed_val)
		return
	start_game(CHARACTER_ORDER[0], seed_val)

func get_active_actor_id() -> String:
	match phase:
		"MERCHANT_PEEK_AND_PRICE":
			return merchant_id
		"BUYER_DECISION":
			return current_buyer_id
		"SNIPE_TARGET":
			return snipe_shooter_id
		"ROULETTE":
			return roulette_target_id
		_:
			return ""

func start_game(human_character_id: String, seed_val: int = -1) -> void:
	var valid_char := human_character_id if CHARACTERS.has(human_character_id) else CHARACTER_ORDER[0]
	var order: Array = [valid_char]
	for cid in CHARACTER_ORDER:
		if cid != valid_char:
			order.append(cid)

	var seat_configs: Array = []
	for i in range(4):
		var cid: String = order[i]
		var cname := L10n.char_name(cid)
		seat_configs.append({
			"seat": i,
			"pid": "p%d" % i,
			"character_id": cid,
			"name": L10n.pick("%s (你)", "%s (You)", [cname]) if i == 0 else cname,
			"is_human": i == 0,
		})
	start_multiplayer_game(seat_configs, seed_val)

## Initializes a 1-4 human (plus AI fill) match from lobby seat descriptors.
## Accepts NetManager.get_lobby_seats() entries directly (supports both "char_id" and "character_id").
func start_multiplayer_game(seat_configs: Array, seed_val: int = -1) -> void:
	if seed_val >= 0:
		rng.seed = seed_val
	else:
		rng.randomize()

	var by_seat: Dictionary = {}
	var used_chars: Array = []
	for idx in range(seat_configs.size()):
		var raw: Dictionary = seat_configs[idx]
		var seat_i: int = clampi(int(raw.get("seat", idx)), 0, 3)
		var cid: String = str(raw.get("character_id", raw.get("char_id", "")))
		if not CHARACTERS.has(cid):
			cid = ""
		elif not used_chars.has(cid):
			used_chars.append(cid)
		by_seat[seat_i] = {
			"seat": seat_i,
			"pid": str(raw.get("pid", "p%d" % seat_i)),
			"character_id": cid,
			"name": str(raw.get("name", "")),
			"is_human": bool(raw.get("is_human", false)),
		}

	var fallback_chars: Array = []
	for cid in CHARACTER_ORDER:
		if not used_chars.has(cid):
			fallback_chars.append(cid)
	for cid in CHARACTER_ORDER:
		fallback_chars.append(cid)

	players.clear()
	var fb_cursor := 0
	for i in range(4):
		var cfg: Dictionary = by_seat.get(i, {})
		var cid: String = str(cfg.get("character_id", ""))
		if not CHARACTERS.has(cid):
			cid = str(fallback_chars[fb_cursor % fallback_chars.size()])
			fb_cursor += 1
		var pname: String = str(cfg.get("name", "")).strip_edges()
		if pname.is_empty():
			pname = L10n.char_name(cid)
		players.append({
			"id": "p%d" % i,
			"seat": i,
			"character_id": cid,
			"name": pname,
			"is_human": bool(cfg.get("is_human", false)),
			"chips": starting_chips,
			"alive": true,
			"shots_fired": 0,
			"total_chambers": 6,
			"bullet_slot": rng.randi_range(0, 5),
			"cheat_cards": [],
			"boxes_bought": 0,
			"bombs_survived": 0,
			"swindles": 0,
		})

	night = 1
	round_in_night = 1
	total_round = 1
	rent_amount = get_rent_for_current_rules(1)
	winner_id = ""
	event_log.clear()
	next_event_id = 1
	rent_queue.clear()
	rent_outcomes.clear()

	_deal_night_cards()
	_push_event("GAME_STARTED", "", L10n.pick("欢迎入座《奸商酒馆》——首夜房租 $%d", "Welcome to Crook's Bar — Night I Rent: $%d", [rent_amount]), {"i18n_key": "game_started", "rent": rent_amount})
	_start_round("p0")

## Allows Host to convert a disconnected human seat to AI (or restore human control) mid-match.
func set_player_human(pid: String, is_human_flag: bool) -> bool:
	var p := get_player(pid)
	if p.is_empty():
		return false
	p["is_human"] = is_human_flag
	return true

func get_player(pid: String) -> Dictionary:
	for p in players:
		if p["id"] == pid:
			return p
	return {}

func get_alive_players() -> Array:
	var out: Array = []
	for p in players:
		if p["alive"]:
			out.append(p)
	return out

func can_afford(pid: String) -> bool:
	var p := get_player(pid)
	return not p.is_empty() and p["alive"] and int(p["chips"]) >= asking_price

func _push_event(ev_type: String, actor_id: String, text: String, extra: Dictionary = {}) -> void:
	var ev := {
		"id": next_event_id,
		"type": ev_type,
		"actor_id": actor_id,
		"text": text,
	}
	for k in extra.keys():
		ev[k] = extra[k]
	next_event_id += 1
	event_log.append(ev)
	if event_log.size() > 60:
		event_log = event_log.slice(event_log.size() - 60)

func _quip(pid: String, key: String, extra: Dictionary = {}) -> void:
	var p := get_player(pid)
	if p.is_empty():
		return
	var cid: String = str(p["character_id"])
	var lines: Array = CHARACTERS[cid]["quips"].get(key, [])
	if lines.is_empty():
		return
	var qidx: int = rng.randi_range(0, lines.size() - 1)
	var line: String = L10n.char_quip(cid, key, qidx)
	if line.is_empty():
		line = str(lines[qidx])
	var merged: Dictionary = extra.duplicate(true)
	merged["char_id"] = cid
	merged["quip_key"] = key
	merged["quip_idx"] = qidx
	_push_event("SPEECH", pid, line, merged)

func _grant_smart_card(p: Dictionary) -> String:
	if not cheat_cards_enabled:
		return ""
	var cards: Array = p["cheat_cards"]
	if cards.size() >= MAX_CHEAT_CARDS:
		return ""
	var has_peek := cards.has("PEEK")
	var has_swap := cards.has("SWAP")
	var drawn := ""
	if has_peek and not has_swap:
		drawn = "SWAP"
	elif has_swap and not has_peek:
		drawn = "PEEK"
	else:
		# Slightly favor SWAP (55%) over PEEK (45%) to enrich voice-chat deception & counterplay
		drawn = "PEEK" if rng.randf() < 0.45 else "SWAP"
	cards.append(drawn)
	return drawn

func _deal_night_cards() -> void:
	if not cheat_cards_enabled:
		return
	var deals: Array = []
	for p in players:
		if p["alive"]:
			var drawn := _grant_smart_card(p)
			if not drawn.is_empty():
				deals.append({
					"pid": str(p["id"]),
					"seat": int(p["seat"]),
					"card_type": drawn,
				})
	if not deals.is_empty():
		_push_event("CARDS_DEALT", "", L10n.pick("新夜发牌", "Nightly cheat cards dealt"), {"i18n_key": "cards_dealt", "deals": deals})

func _roll_box(m_id: String) -> Dictionary:
	var r := rng.randf()
	var item := "GOLD"
	var gold_val := 0
	# Tuned for 4-human voice-chat drama: higher SNIPE (15%) & ROBIN_HOOD (13%) give rich peekers
	# strong incentives to bluff "it's a bomb!" on mic, breaking pure PEEK-bomb collusion.
	if r < 0.44:
		item = "GOLD"
		gold_val = 900 if rng.randf() < 0.5 else 1200
	elif r < 0.72:
		item = "BOMB"
	elif r < 0.87:
		item = "SNIPE"
	else:
		item = "ROBIN_HOOD"
	return {
		"actual_item": item,
		"gold_value": gold_val,
		"initial_item": item,
		"initial_gold_value": gold_val,
		"swapped_by": "",
		"known_by": [m_id],
		"public_peeked_by": [],
		"peeked_snapshots": {
			m_id: {"item": item, "gold_value": gold_val},
		},
	}

func _build_buyer_queue(m_id: String) -> Array:
	var m := get_player(m_id)
	var seat: int = m["seat"]
	var q: Array = []
	for offset in range(1, 4):
		var c: Dictionary = players[(seat + offset) % 4]
		if c["alive"] and c["id"] != m_id:
			q.append(c["id"])
	return q

func _next_alive_merchant(prev_id: String) -> String:
	var m := get_player(prev_id)
	var seat: int = m["seat"]
	for offset in range(1, 5):
		var c: Dictionary = players[(seat + offset) % 4]
		if c["alive"]:
			return c["id"]
	return prev_id

func _start_round(m_id: String) -> void:
	merchant_id = m_id
	box = _roll_box(m_id)
	asking_price = 450
	buyer_queue = _build_buyer_queue(m_id)
	current_buyer_id = ""
	last_resolution = {}
	roulette_target_id = ""
	roulette_reason = ""
	snipe_shooter_id = ""
	phase = "MERCHANT_PEEK_AND_PRICE"
	var m := get_player(m_id)
	_push_event("ROUND_STARTED", m_id, L10n.pick("第 %d 夜 · %d/%d 轮：%s 坐庄", "Night %d · Round %d/%d: %s deals", [night, round_in_night, rounds_per_night, L10n.player_name(m)]), {
		"i18n_key": "round_started",
		"night": night,
		"round": round_in_night,
		"rounds_per_night": rounds_per_night,
	})

func _check_game_over() -> bool:
	var alive := get_alive_players()
	if alive.size() <= 1:
		phase = "GAME_OVER"
		winner_id = alive[0]["id"] if alive.size() == 1 else ""
		var msg := L10n.pick("%s 笑到了最后，独霸《奸商酒馆》！", "%s is the last crook standing!", [L10n.player_name(alive[0])]) if alive.size() == 1 else L10n.pick("酒馆鸦雀无声……", "Dead silence falls over the tavern…")
		_push_event("GAME_OVER", winner_id, msg, {"i18n_key": "game_over_win" if alive.size() == 1 else "game_over_none"})
		return true
	return false

func _finish_round_or_rent() -> void:
	if _check_game_over():
		return
	if round_in_night >= rounds_per_night:
		rent_outcomes.clear()
		rent_queue.clear()
		var owl_idx: int = rng.randi_range(0, OWL_QUOTES.size() - 1)
		var quote: String = L10n.owl_quote(owl_idx)
		_push_event("SPEECH", "landlord-owl", quote, {"owl_idx": owl_idx})
		for p in players:
			if not p["alive"]:
				continue
			if int(p["chips"]) >= rent_amount:
				p["chips"] = int(p["chips"]) - rent_amount
				rent_outcomes.append({"player_id": p["id"], "paid": true, "amount": rent_amount})
				_push_event("RENT_PAID", p["id"], L10n.pick("%s 结清 $%d 房租", "%s paid $%d rent", [L10n.player_name(p), rent_amount]), {"i18n_key": "rent_paid", "amount": rent_amount})
			else:
				var seized: int = int(p["chips"])
				p["chips"] = 0
				rent_outcomes.append({"player_id": p["id"], "paid": false, "amount": seized})
				rent_queue.append(p["id"])
				_push_event("RENT_DEFAULTED", p["id"], L10n.pick("%s 交不起房租！余额清零并扣扳机", "%s defaulted on rent! Wiped clean & forced to pull the trigger", [L10n.player_name(p)]), {"i18n_key": "rent_defaulted"})
		phase = "RENT_COLLECTION"
		return

	round_in_night += 1
	total_round += 1
	_start_round(_next_alive_merchant(merchant_id))

func _advance_to_next_night() -> void:
	if _check_game_over():
		return
	night += 1
	round_in_night = 1
	total_round += 1
	rent_amount = get_rent_for_current_rules(night)
	rent_outcomes.clear()
	rent_queue.clear()
	# Anti-soft-lock Black-Market Bailout (< $150 -> +$200) + Nightly Stipend (+$200)
	# ensures broke Rent survivors re-enter the bluffing action ($400) while still needing wins to pay Rent!
	for p in players:
		if p["alive"]:
			if int(p["chips"]) < BAILOUT_THRESHOLD:
				p["chips"] = int(p["chips"]) + BAILOUT_CHIPS
				_push_event(
					"BLACK_MARKET_BAILOUT",
					str(p["id"]),
					L10n.pick("%s 濒临破产，黑市暗中垫付 $%d 救济筹码", "%s is nearly broke — black market fronts $%d bailout", [L10n.player_name(p), BAILOUT_CHIPS]),
					{"i18n_key": "bailout", "amount": BAILOUT_CHIPS}
				)
			p["chips"] = int(p["chips"]) + NIGHT_STIPEND
	_deal_night_cards()
	if cheat_cards_enabled:
		_push_event("NIGHT_STARTED", "", L10n.pick("第 %d 夜降临！全员领 $%d 续命底金与 1 张老千牌，本夜房租 $%d", "Night %d begins! +$%d stipend & 1 cheat card each. Rent: $%d", [night, NIGHT_STIPEND, rent_amount]), {
			"i18n_key": "night_started_cards", "night": night, "stipend": NIGHT_STIPEND, "rent": rent_amount
		})
	else:
		_push_event("NIGHT_STARTED", "", L10n.pick("第 %d 夜降临！全员领 $%d 续命底金，本夜房租 $%d", "Night %d begins! +$%d stipend each. Rent: $%d", [night, NIGHT_STIPEND, rent_amount]), {
			"i18n_key": "night_started_nocards", "night": night, "stipend": NIGHT_STIPEND, "rent": rent_amount
		})
	_start_round(_next_alive_merchant(merchant_id))

# --- Public State Machine Actions ---

func act_set_price(pid: String, price: int, use_swap: bool = false) -> bool:
	if phase != "MERCHANT_PEEK_AND_PRICE" or pid != merchant_id:
		return false
	var m := get_player(pid)
	if m.is_empty() or not bool(m["alive"]):
		return false
	var clamped: int = clampi(int(round(float(price) / PRICE_STEP)) * PRICE_STEP, MIN_ASKING_PRICE, MAX_ASKING_PRICE)

	if use_swap:
		if str(box.get("swapped_by", "")) == pid:
			return false
		var idx: int = m["cheat_cards"].find("SWAP")
		if idx == -1:
			return false
		m["cheat_cards"].remove_at(idx)
		box["actual_item"] = "BOMB"
		box["gold_value"] = 0
		box["swapped_by"] = pid
		box["known_by"] = [pid]
		var snaps: Dictionary = box.get("peeked_snapshots", {})
		snaps[pid] = {"item": "BOMB", "gold_value": 0}
		box["peeked_snapshots"] = snaps
		_push_event("CHEAT_SWAP", pid, L10n.pick("%s 推盒瞬间悄悄动了手脚……", "%s tampered with the box before sliding it…", [L10n.player_name(m)]), {"i18n_key": "cheat_swap_silent", "private_to": pid})
	else:
		var snaps_m: Dictionary = box.get("peeked_snapshots", {})
		snaps_m[pid] = {"item": str(box["actual_item"]), "gold_value": int(box["gold_value"])}
		box["peeked_snapshots"] = snaps_m

	asking_price = clamped
	buyer_queue = _build_buyer_queue(merchant_id)
	if buyer_queue.is_empty():
		_check_game_over()
		return true
	current_buyer_id = buyer_queue[0]
	phase = "BUYER_DECISION"
	_push_event("MERCHANT_PRICED", pid, L10n.pick("%s 拍桌报价 $%d，推给下家", "%s slams the table at $%d and slides the box", [L10n.player_name(m), clamped]), {"i18n_key": "merchant_priced", "price": clamped})
	# Pitch quips vary by actual_item, so mark private_to merchant to prevent event-log side-channel leaks in MP
	if box["actual_item"] == "GOLD":
		_quip(pid, "pitch_gold", {"private_to": pid})
	elif box["actual_item"] == "BOMB":
		_quip(pid, "pitch_bomb", {"private_to": pid})
	else:
		_quip(pid, "pitch_special", {"private_to": pid})
	return true

func act_use_peek(pid: String) -> bool:
	if phase != "BUYER_DECISION" or pid != current_buyer_id:
		return false
	if box.get("known_by", []).has(pid):
		return false
	var b := get_player(pid)
	if b.is_empty() or not bool(b["alive"]):
		return false
	var idx: int = b["cheat_cards"].find("PEEK")
	if idx == -1:
		return false
	b["cheat_cards"].remove_at(idx)
	box["known_by"].append(pid)
	var pub_peeks: Array = box.get("public_peeked_by", [])
	if not pub_peeks.has(pid):
		pub_peeks.append(pid)
	box["public_peeked_by"] = pub_peeks
	var snaps: Dictionary = box.get("peeked_snapshots", {})
	snaps[pid] = {"item": str(box["actual_item"]), "gold_value": int(box["gold_value"])}
	box["peeked_snapshots"] = snaps
	_push_event("CHEAT_PEEK", pid, L10n.pick("%s 发动偷窥镜，瞄了一眼盒内真相", "%s used Peek Glass to glimpse inside the box", [L10n.player_name(b)]), {"i18n_key": "cheat_peek", "private_to": pid})
	_quip(pid, "peek")
	return true

func act_use_swap(pid: String) -> bool:
	var ok_m := phase == "MERCHANT_PEEK_AND_PRICE" and pid == merchant_id
	var ok_b := phase == "BUYER_DECISION" and pid == current_buyer_id
	if not ok_m and not ok_b:
		return false
	if str(box.get("swapped_by", "")) == pid:
		return false
	var actor := get_player(pid)
	if actor.is_empty() or not bool(actor["alive"]):
		return false
	var idx: int = actor["cheat_cards"].find("SWAP")
	if idx == -1:
		return false
	actor["cheat_cards"].remove_at(idx)
	box["actual_item"] = "BOMB"
	box["gold_value"] = 0
	box["swapped_by"] = pid
	box["known_by"] = [pid]
	var snaps: Dictionary = box.get("peeked_snapshots", {})
	snaps[pid] = {"item": "BOMB", "gold_value": 0}
	box["peeked_snapshots"] = snaps
	_push_event("CHEAT_SWAP", pid, L10n.pick("%s 悄悄发动掉包计，盒内已换为定时炸弹！", "%s played Sleight Swap — the box is now a Time Bomb!", [L10n.player_name(actor)]), {"i18n_key": "cheat_swap", "private_to": pid})
	_quip(pid, "swap", {"private_to": pid})
	# Buyer SWAP turns the box into a Bomb AND stealth-passes it onward (never forcing swapper to eat their own bomb!)
	if ok_b:
		_pass_box_internal(pid, true)
	return true

func act_buy_box(pid: String) -> bool:
	if phase != "BUYER_DECISION" or pid != current_buyer_id or not can_afford(pid):
		return false
	var b := get_player(pid)
	var m := get_player(merchant_id)
	b["chips"] = int(b["chips"]) - asking_price
	m["chips"] = int(m["chips"]) + asking_price
	b["boxes_bought"] = int(b["boxes_bought"]) + 1

	var item: String = box["actual_item"]
	var gval: int = int(box["gold_value"])
	var swapped_by: String = str(box.get("swapped_by", ""))
	var headline := ""
	var ev_extra: Dictionary = {"item": item, "swapped": swapped_by != "", "swapped_by": swapped_by}
	var bname := L10n.player_name(b)

	if item == "GOLD":
		b["chips"] = int(b["chips"]) + gval
		var net := gval - asking_price
		headline = L10n.pick("%s 开出 $%d 金条（%s$%d）", "%s scored $%d gold (%s$%d)", [bname, gval, "+" if net >= 0 else "-", abs(net)])
		ev_extra["i18n_key"] = "box_bought_gold"
		ev_extra["gold_value"] = gval
		ev_extra["net"] = net
	elif item == "BOMB":
		m["swindles"] = int(m["swindles"]) + 1
		if swapped_by != "" and swapped_by != merchant_id:
			var swp := get_player(swapped_by)
			var swp_name: String = L10n.player_name(swp) if not swp.is_empty() else swapped_by
			headline = L10n.pick("%s 踩雷！（%s 暗换）", "%s hit a BOMB! (Swapped by %s)", [bname, swp_name])
			ev_extra["i18n_key"] = "box_bought_bomb_swapped_other"
		elif swapped_by == merchant_id:
			headline = L10n.pick("%s 踩雷！（掌柜暗换）", "%s hit a BOMB! (Dealer swapped)", [bname])
			ev_extra["i18n_key"] = "box_bought_bomb_swapped_merchant"
		else:
			headline = L10n.pick("%s 花 $%d 踩雷！", "%s paid $%d for a BOMB!", [bname, asking_price])
			ev_extra["i18n_key"] = "box_bought_bomb"
			ev_extra["price"] = asking_price
	elif item == "SNIPE":
		headline = L10n.pick("%s 开出借刀 · 选人开枪", "%s drew Hired Gun — pick a target!", [bname])
		ev_extra["i18n_key"] = "box_bought_snipe"
	elif item == "ROBIN_HOOD":
		var richest := b
		for p in get_alive_players():
			if p["id"] != b["id"] and int(p["chips"]) > int(richest["chips"]):
				richest = p
		if richest["id"] != b["id"]:
			var tmp: int = int(b["chips"])
			b["chips"] = int(richest["chips"])
			richest["chips"] = tmp
			headline = L10n.pick("劫富济贫！%s ↔ %s 互换筹码", "Robin Hood! %s ↔ %s swapped chips", [bname, L10n.player_name(richest)])
			ev_extra["i18n_key"] = "box_bought_robin_swap"
			ev_extra["richest_id"] = str(richest["id"])
		else:
			headline = L10n.pick("%s 已是首富 · 劫富落空", "%s is already richest — Robin Hood fizzled", [bname])
			ev_extra["i18n_key"] = "box_bought_robin_already"

	last_resolution = {
		"kind": "BOUGHT",
		"buyer_id": pid,
		"merchant_id": merchant_id,
		"item": item,
		"gold_value": gval,
		"swapped": swapped_by != "",
		"swapped_by": swapped_by,
		"headline": headline,
	}
	phase = "BOX_REVEAL"
	_push_event("BOX_BOUGHT", pid, headline, ev_extra)
	if item == "BOMB":
		_quip(merchant_id, "swindle")
	else:
		_quip(pid, "buy")
	return true

func act_pass_box(pid: String) -> bool:
	if phase != "BUYER_DECISION" or pid != current_buyer_id:
		return false
	return _pass_box_internal(pid, false)

func _pass_box_internal(pid: String, from_swap: bool) -> bool:
	var b := get_player(pid)
	if not from_swap:
		_quip(pid, "pass")
	buyer_queue.remove_at(0)

	if not buyer_queue.is_empty():
		asking_price = max(MIN_PASSED_PRICE, asking_price - PASS_DISCOUNT)
		current_buyer_id = buyer_queue[0]
		_push_event("BUYER_PASSED", pid, L10n.pick("%s 跳过！黑匣子滑给下家，降至 $%d", "%s passed! Box slides on, now $%d", [L10n.player_name(b), asking_price]), {"i18n_key": "buyer_passed", "price": asking_price})
		return true

	current_buyer_id = ""
	var m := get_player(merchant_id)
	var mname := L10n.player_name(m)
	var item: String = box["actual_item"]
	var swapped_by: String = str(box.get("swapped_by", ""))
	var headline := ""
	var unsold_extra: Dictionary = {"item": item, "gold_value": int(box["gold_value"]), "swapped": swapped_by != "", "swapped_by": swapped_by}
	if item == "BOMB":
		if swapped_by != "" and swapped_by != merchant_id:
			var swp := get_player(swapped_by)
			var swp_name: String = L10n.player_name(swp) if not swp.is_empty() else swapped_by
			headline = L10n.pick("流拍退回！%s 暗换炸弹反噬 %s", "Unsold! %s's swapped bomb backfires on %s", [swp_name, mname])
			unsold_extra["i18n_key"] = "box_unsold_bomb_swapped"
		else:
			headline = L10n.pick("全员过牌！炸弹退回 %s 手中", "Everyone passed! Bomb returns to %s", [mname])
			unsold_extra["i18n_key"] = "box_unsold_bomb"
	else:
		headline = L10n.pick("全员流拍 · %s 没收", "Unsold — %s confiscated by the house", [get_item_label(item, int(box["gold_value"]))])
		unsold_extra["i18n_key"] = "box_unsold_other"

	last_resolution = {
		"kind": "UNSOLD",
		"buyer_id": "",
		"merchant_id": merchant_id,
		"item": item,
		"gold_value": int(box["gold_value"]),
		"swapped": swapped_by != "",
		"swapped_by": swapped_by,
		"headline": headline,
	}
	phase = "BOX_REVEAL"
	_push_event("BOX_UNSOLD", merchant_id, headline, unsold_extra)
	if item == "BOMB":
		_quip(merchant_id, "bomb_self")
	return true

func act_continue_reveal() -> bool:
	if phase != "BOX_REVEAL" or last_resolution.is_empty():
		return false
	var item: String = last_resolution["item"]
	if last_resolution["kind"] == "BOUGHT":
		if item == "BOMB":
			phase = "ROULETTE"
			roulette_target_id = last_resolution["buyer_id"]
			roulette_reason = "BOMB"
			return true
		if item == "SNIPE":
			phase = "SNIPE_TARGET"
			snipe_shooter_id = last_resolution["buyer_id"]
			return true
		_finish_round_or_rent()
		return true

	if item == "BOMB":
		phase = "ROULETTE"
		roulette_target_id = merchant_id
		roulette_reason = "UNSOLD_BOMB"
		return true
	_finish_round_or_rent()
	return true

func act_choose_snipe(pid: String, target_id: String) -> bool:
	if phase != "SNIPE_TARGET" or pid != snipe_shooter_id:
		return false
	var t := get_player(target_id)
	if t.is_empty() or not t["alive"] or target_id == pid:
		return false
	var s := get_player(pid)
	_push_event("SNIPE_CHOSEN", pid, L10n.pick("%s 将枪口指向了 %s！", "%s aims the barrel at %s!", [L10n.player_name(s), L10n.player_name(t)]), {"i18n_key": "snipe_chosen", "target_id": target_id})
	phase = "ROULETTE"
	roulette_target_id = target_id
	roulette_reason = "SNIPE"
	snipe_shooter_id = ""
	return true

func act_pull_trigger(pid: String) -> Dictionary:
	if phase != "ROULETTE" or pid != roulette_target_id:
		return {}
	var v := get_player(pid)
	var live: bool = int(v["shots_fired"]) == int(v["bullet_slot"])
	var reason := roulette_reason
	v["shots_fired"] = int(v["shots_fired"]) + 1

	if live:
		v["alive"] = false
		_push_event("ROULETTE_BANG", pid, L10n.pick("砰！！实弹击发——%s 当场倒在牌桌上！", "BANG!! Live round — %s hits the floor!", [L10n.player_name(v)]), {"i18n_key": "roulette_bang"})
		_quip(pid, "die")
	else:
		v["bombs_survived"] = int(v["bombs_survived"]) + 1
		var bonus_card := _grant_smart_card(v)
		var bonus_chips := 0
		var bailout_chips := 0
		if bonus_card.is_empty():
			v["chips"] = int(v["chips"]) + SURVIVAL_BONUS_CHIPS
			bonus_chips = SURVIVAL_BONUS_CHIPS
		# Mid-night anti-soft-lock: if a non-rent Roulette survivor is broke (< $150) and got a card,
		# also top them up with SURVIVAL_BONUS_CHIPS so they can immediately keep buying boxes this night.
		if reason != "RENT" and not bonus_card.is_empty() and int(v["chips"]) < BAILOUT_THRESHOLD:
			v["chips"] = int(v["chips"]) + SURVIVAL_BONUS_CHIPS
			bailout_chips = SURVIVAL_BONUS_CHIPS
		var click_extra := {
			"i18n_key": "roulette_click",
			"bonus_card": bonus_card,
			"bonus_chips": bonus_chips,
			"bailout_chips": bailout_chips,
			"odds": get_odds_text(v),
		}
		var click_ev_preview := click_extra.duplicate()
		click_ev_preview["type"] = "ROULETTE_CLICK"
		click_ev_preview["actor_id"] = pid
		_push_event("ROULETTE_CLICK", pid, L10n.format_event(click_ev_preview, self), click_extra)
		if not bonus_card.is_empty():
			_push_event("CARDS_DEALT", pid, L10n.pick("空枪奖励千术牌", "Survival bonus cheat card"), {
				"i18n_key": "cards_dealt_survive",
				"deals": [{
					"pid": str(v["id"]),
					"seat": int(v["seat"]),
					"card_type": bonus_card,
				}],
			})
		_quip(pid, "survive")

	roulette_target_id = ""
	roulette_reason = ""
	if _check_game_over():
		return {"live": live}

	if reason == "RENT":
		if not rent_queue.is_empty():
			phase = "RENT_COLLECTION"
		else:
			_advance_to_next_night()
		return {"live": live}

	_finish_round_or_rent()
	return {"live": live}

func act_advance_rent() -> bool:
	if phase != "RENT_COLLECTION":
		return false
	while not rent_queue.is_empty():
		var next_id: String = rent_queue.pop_front()
		var p := get_player(next_id)
		if p["alive"]:
			_quip(next_id, "rent_broke")
			phase = "ROULETTE"
			roulette_target_id = next_id
			roulette_reason = "RENT"
			return true
	_advance_to_next_night()
	return true

func act_drink(pid: String) -> bool:
	if phase == "GAME_OVER" or phase == "TITLE":
		return false
	var p := get_player(pid)
	if p.is_empty() or not bool(p["alive"]) or int(p["chips"]) < DRINK_COST:
		return false
	p["chips"] = int(p["chips"]) - DRINK_COST
	_push_event("PLAYER_DRANK", pid, L10n.pick("%s 举杯喝了一口威士忌 (-$%d)", "%s downed a whiskey (-$%d)", [L10n.player_name(p), DRINK_COST]), {"i18n_key": "player_drank", "cost": DRINK_COST})
	return true

func act_smoke(pid: String) -> bool:
	if phase == "GAME_OVER" or phase == "TITLE":
		return false
	var p := get_player(pid)
	if p.is_empty() or not bool(p["alive"]) or int(p["chips"]) < SMOKE_COST:
		return false
	p["chips"] = int(p["chips"]) - SMOKE_COST
	_push_event("PLAYER_SMOKED", pid, L10n.pick("%s 慢悠悠抽了一口雪茄 (-$%d)", "%s took a slow drag of a cigar (-$%d)", [L10n.player_name(p), SMOKE_COST]), {"i18n_key": "player_smoked", "cost": SMOKE_COST})
	return true

# --- Multiplayer Anti-Cheat State Masking & AFK Timeout Resolution ---

## Returns an information-safe state snapshot tailored strictly for `viewer_pid`.
## - Never leaks `bullet_slot` to ANY client (not even `viewer_pid`).
## - Never leaks other players' private cheat card types (masked as ["HIDDEN", ...]).
## - Never leaks unrevealed `box_content` / `actual_item` to unauthorized buyers, and preserves
##   stealth SWAP deception by showing each peeker only what they last saw until BOX_REVEAL.
## - Filters private events and masks other players' card types in CARDS_DEALT events.
func get_state_for_player(viewer_pid: String, spectator_spoilers: bool = false) -> Dictionary:
	var viewer := get_player(viewer_pid)
	var viewer_dead := (not viewer.is_empty()) and (not bool(viewer.get("alive", true)))
	var public_reveal := phase == "BOX_REVEAL" or phase == "GAME_OVER"

	var masked_item := "HIDDEN"
	var masked_gold_val := 0
	var masked_swapped_by := ""
	var snaps: Dictionary = box.get("peeked_snapshots", {})
	var true_swapped_by: String = str(box.get("swapped_by", ""))

	if public_reveal or (viewer_dead and spectator_spoilers):
		masked_item = str(box.get("actual_item", "HIDDEN"))
		masked_gold_val = int(box.get("gold_value", 0))
		masked_swapped_by = true_swapped_by
	elif viewer_pid == merchant_id and phase == "MERCHANT_PEEK_AND_PRICE":
		masked_item = str(box.get("actual_item", "HIDDEN"))
		masked_gold_val = int(box.get("gold_value", 0))
		if true_swapped_by == viewer_pid:
			masked_swapped_by = viewer_pid
	elif true_swapped_by == viewer_pid and viewer_pid != "":
		masked_item = str(box.get("actual_item", "HIDDEN"))
		masked_gold_val = int(box.get("gold_value", 0))
		masked_swapped_by = viewer_pid
	elif true_swapped_by == "" and (box.get("known_by", []).has(viewer_pid) or snaps.has(viewer_pid)):
		masked_item = str(box.get("actual_item", "HIDDEN"))
		masked_gold_val = int(box.get("gold_value", 0))
	elif snaps.has(viewer_pid):
		# Stealth SWAP active by someone else: show viewer only what they previously saw!
		var seen: Dictionary = snaps[viewer_pid]
		masked_item = str(seen.get("item", "HIDDEN"))
		masked_gold_val = int(seen.get("gold_value", 0))

	var masked_known_by: Array = []
	if public_reveal:
		masked_known_by = box.get("known_by", []).duplicate()
	else:
		if merchant_id != "":
			masked_known_by.append(merchant_id)
		for pk in box.get("public_peeked_by", []):
			if not masked_known_by.has(pk):
				masked_known_by.append(pk)
		if (snaps.has(viewer_pid) or masked_item != "HIDDEN") and viewer_pid != "" and not masked_known_by.has(viewer_pid):
			masked_known_by.append(viewer_pid)

	var masked_players: Array = []
	for p in players:
		var pid: String = str(p["id"])
		var raw_cards: Array = p.get("cheat_cards", [])
		var masked_cards: Array = []
		if pid == viewer_pid:
			masked_cards = raw_cards.duplicate()
		else:
			for _i in range(raw_cards.size()):
				masked_cards.append("HIDDEN")
		masked_players.append({
			"id": pid,
			"seat": int(p["seat"]),
			"character_id": str(p["character_id"]),
			"name": str(p["name"]),
			"is_human": bool(p["is_human"]),
			"chips": int(p["chips"]),
			"alive": bool(p["alive"]),
			"shots_fired": int(p["shots_fired"]),
			"total_chambers": int(p["total_chambers"]),
			"bullet_slot": -1,
			"cheat_cards": masked_cards,
			"cheat_card_count": raw_cards.size(),
			"boxes_bought": int(p.get("boxes_bought", 0)),
			"bombs_survived": int(p.get("bombs_survived", 0)),
			"swindles": int(p.get("swindles", 0)),
		})

	var masked_events: Array = []
	for ev in event_log:
		var priv_to: String = str(ev.get("private_to", ""))
		if not priv_to.is_empty() and priv_to != viewer_pid:
			continue
		var ev_copy: Dictionary = ev.duplicate(true)
		if str(ev_copy.get("type", "")) == "CARDS_DEALT" and ev_copy.has("deals"):
			var safe_deals: Array = []
			for d in ev_copy["deals"]:
				var d_copy: Dictionary = d.duplicate()
				if str(d_copy.get("pid", "")) != viewer_pid:
					d_copy["card_type"] = "HIDDEN"
				safe_deals.append(d_copy)
			ev_copy["deals"] = safe_deals
		masked_events.append(ev_copy)

	return {
		"viewer_pid": viewer_pid,
		"phase": phase,
		"night": night,
		"round_in_night": round_in_night,
		"rounds_per_night": rounds_per_night,
		"total_round": total_round,
		"rent_amount": rent_amount,
		"rules": get_active_rules(),
		"merchant_id": merchant_id,
		"asking_price": asking_price,
		"buyer_queue": buyer_queue.duplicate(),
		"current_buyer_id": current_buyer_id,
		"box_content": masked_item,
		"box": {
			"actual_item": masked_item,
			"gold_value": masked_gold_val,
			"swapped_by": masked_swapped_by,
			"known_by": masked_known_by,
		},
		"last_resolution": last_resolution.duplicate(true),
		"roulette_target_id": roulette_target_id,
		"roulette_reason": roulette_reason,
		"snipe_shooter_id": snipe_shooter_id,
		"rent_queue": rent_queue.duplicate(),
		"rent_outcomes": rent_outcomes.duplicate(true),
		"winner_id": winner_id,
		"players": masked_players,
		"event_log": masked_events,
		"next_event_id": next_event_id,
		"turn_timeout_sec": get_phase_timeout(phase),
		"active_actor_id": get_active_actor_id(),
	}

## Hydrates a remote client's local GameCore mirror from a Host-sent masked snapshot.
func apply_network_snapshot(snap: Dictionary) -> bool:
	if snap.is_empty() or not snap.has("phase") or not snap.has("players"):
		return false
	if snap.has("rules") and snap["rules"] is Dictionary:
		apply_rules(snap["rules"] as Dictionary)
	elif snap.has("rounds_per_night"):
		rounds_per_night = clampi(int(snap["rounds_per_night"]), MIN_ROUNDS_PER_NIGHT, MAX_ROUNDS_PER_NIGHT)
	phase = str(snap.get("phase", "TITLE"))
	night = int(snap.get("night", 1))
	round_in_night = int(snap.get("round_in_night", 1))
	total_round = int(snap.get("total_round", 1))
	rent_amount = int(snap.get("rent_amount", get_rent_for_current_rules(night)))
	merchant_id = str(snap.get("merchant_id", "p0"))
	asking_price = int(snap.get("asking_price", 450))
	buyer_queue = snap.get("buyer_queue", []).duplicate()
	current_buyer_id = str(snap.get("current_buyer_id", ""))
	box = snap.get("box", {}).duplicate(true)
	if not box.has("actual_item"):
		box["actual_item"] = str(snap.get("box_content", "HIDDEN"))
	last_resolution = snap.get("last_resolution", {}).duplicate(true)
	roulette_target_id = str(snap.get("roulette_target_id", ""))
	roulette_reason = str(snap.get("roulette_reason", ""))
	snipe_shooter_id = str(snap.get("snipe_shooter_id", ""))
	rent_queue = snap.get("rent_queue", []).duplicate()
	rent_outcomes = snap.get("rent_outcomes", []).duplicate(true)
	winner_id = str(snap.get("winner_id", ""))
	players = snap.get("players", []).duplicate(true)
	event_log = snap.get("event_log", []).duplicate(true)
	next_event_id = int(snap.get("next_event_id", next_event_id))
	return true

## Auto-resolves an AFK / timed-out turn on the Host so an online room can never stall.
## Returns {"handled": bool, "action": String, "actor_id": String, ...}.
func auto_act_timeout() -> Dictionary:
	match phase:
		"MERCHANT_PEEK_AND_PRICE":
			var pid := merchant_id
			var m := get_player(pid)
			if m.is_empty():
				return {"handled": false, "action": "", "actor_id": ""}
			var fallback_price := clampi(450, MIN_ASKING_PRICE, MAX_ASKING_PRICE)
			_push_event("TURN_TIMEOUT", pid, L10n.pick("%s 思考超时，自动拍桌报价 $%d", "%s timed out — auto-priced at $%d", [L10n.player_name(m), fallback_price]), {"i18n_key": "timeout_price", "action": "SET_PRICE", "price": fallback_price})
			var ok := act_set_price(pid, fallback_price, false)
			return {"handled": ok, "action": "SET_PRICE", "actor_id": pid, "price": fallback_price}

		"BUYER_DECISION":
			var pid := current_buyer_id
			var b := get_player(pid)
			if b.is_empty():
				return {"handled": false, "action": "", "actor_id": ""}
			_push_event("TURN_TIMEOUT", pid, L10n.pick("%s 思考超时，自动跳过黑匣子", "%s timed out — auto-passed", [L10n.player_name(b)]), {"i18n_key": "timeout_pass", "action": "PASS_BOX"})
			var ok := act_pass_box(pid)
			return {"handled": ok, "action": "PASS_BOX", "actor_id": pid}

		"SNIPE_TARGET":
			var pid := snipe_shooter_id
			var s := get_player(pid)
			if s.is_empty():
				return {"handled": false, "action": "", "actor_id": ""}
			var best_id := ""
			var best_chips := -1
			for p in get_alive_players():
				if str(p["id"]) == pid:
					continue
				if int(p["chips"]) > best_chips:
					best_chips = int(p["chips"])
					best_id = str(p["id"])
			if best_id.is_empty():
				_check_game_over()
				return {"handled": false, "action": "", "actor_id": pid}
			var t := get_player(best_id)
			_push_event("TURN_TIMEOUT", pid, L10n.pick("%s 瞄准超时，枪口自动锁定 %s", "%s timed out — auto-locked onto %s", [L10n.player_name(s), L10n.player_name(t)]), {"i18n_key": "timeout_snipe", "action": "CHOOSE_SNIPE", "target_id": best_id})
			var ok := act_choose_snipe(pid, best_id)
			return {"handled": ok, "action": "CHOOSE_SNIPE", "actor_id": pid, "target_id": best_id}

		"ROULETTE":
			var pid := roulette_target_id
			var v := get_player(pid)
			if v.is_empty():
				return {"handled": false, "action": "", "actor_id": ""}
			_push_event("TURN_TIMEOUT", pid, L10n.pick("%s 犹豫超时，被迫扣动扳机！", "%s hesitated too long — forced to pull the trigger!", [L10n.player_name(v)]), {"i18n_key": "timeout_roulette", "action": "PULL_TRIGGER"})
			var res := act_pull_trigger(pid)
			return {"handled": not res.is_empty(), "action": "PULL_TRIGGER", "actor_id": pid, "live": bool(res.get("live", false))}

		"BOX_REVEAL":
			var ok := act_continue_reveal()
			return {"handled": ok, "action": "CONTINUE_REVEAL", "actor_id": ""}

		"RENT_COLLECTION":
			var ok := act_advance_rent()
			return {"handled": ok, "action": "ADVANCE_RENT", "actor_id": ""}

		_:
			return {"handled": false, "action": "", "actor_id": ""}

## Fast-forwards remaining AI-only turns to GAME_OVER (used when human exits Spectator Mode).
func fast_forward_to_game_over(max_steps: int = 400) -> bool:
	if phase == "GAME_OVER":
		return true
	var human := get_player("p0")
	if not human.is_empty() and bool(human.get("alive", false)):
		return false
	var steps := 0
	while phase != "GAME_OVER" and steps < max_steps:
		steps += 1
		if phase == "BOX_REVEAL":
			act_continue_reveal()
		elif phase == "RENT_COLLECTION":
			act_advance_rent()
		else:
			var act := decide_ai_action()
			if act.is_empty():
				break
			match act["type"]:
				"SET_PRICE":
					act_set_price(act["player_id"], int(act["price"]), bool(act["use_swap"]))
				"USE_PEEK":
					act_use_peek(act["player_id"])
				"USE_SWAP":
					act_use_swap(act["player_id"])
				"BUY_BOX":
					act_buy_box(act["player_id"])
				"PASS_BOX":
					act_pass_box(act["player_id"])
				"CHOOSE_SNIPE":
					act_choose_snipe(act["player_id"], act["target_id"])
				"PULL_TRIGGER":
					act_pull_trigger(act["player_id"])
	return phase == "GAME_OVER"

# --- Personality-Driven AI Decision ---

func decide_ai_action() -> Dictionary:
	match phase:
		"MERCHANT_PEEK_AND_PRICE":
			var m := get_player(merchant_id)
			if m["is_human"]:
				return {}
			var st: Dictionary = CHARACTERS[m["character_id"]]["ai"]
			var item: String = box["actual_item"]
			var max_buyer := 150
			for p in get_alive_players():
				if p["id"] != merchant_id:
					max_buyer = max(max_buyer, int(p["chips"]))

			var use_swap := false
			if m["cheat_cards"].has("SWAP") and item != "BOMB":
				if item == "SNIPE" and rng.randf() < 0.7:
					use_swap = true
				elif item == "ROBIN_HOOD" and int(m["chips"]) >= max_buyer and rng.randf() < 0.78:
					use_swap = true

			var eff := "BOMB" if use_swap else item
			var target := 450.0
			if eff == "GOLD":
				var gv: float = float(box["gold_value"])
				target = gv * (0.42 + float(st["greed"]) * 0.22) + rng.randf_range(-120.0, 120.0) * (0.4 + float(st["chaos"]))
				target = min(target, max(float(MIN_ASKING_PRICE), float(max_buyer)))
			elif eff == "BOMB":
				target = (450.0 + rng.randf_range(-100.0, 120.0)) if float(st["bluff"]) > 0.75 else (300.0 + float(st["greed"]) * 260.0 + rng.randf_range(-150.0, 150.0))
				target = min(target, max(float(MIN_ASKING_PRICE), float(max_buyer)))
			elif eff == "SNIPE":
				target = 900.0 + float(st["greed"]) * 250.0
			else:
				target = 1000.0 if int(m["chips"]) >= max_buyer else 300.0
			var stepped: int = clampi(int(round(target / PRICE_STEP)) * PRICE_STEP, MIN_ASKING_PRICE, MAX_ASKING_PRICE)
			return {"type": "SET_PRICE", "player_id": merchant_id, "price": stepped, "use_swap": use_swap}

		"BUYER_DECISION":
			if current_buyer_id == "":
				return {}
			var b := get_player(current_buyer_id)
			if b["is_human"]:
				return {}
			var st: Dictionary = CHARACTERS[b["character_id"]]["ai"]
			var affordable := can_afford(current_buyer_id)
			var knows: bool = box["known_by"].has(current_buyer_id)

			if not knows and b["cheat_cards"].has("PEEK") and affordable and rng.randf() < 0.4:
				return {"type": "USE_PEEK", "player_id": current_buyer_id}

			if knows:
				var it: String = box["actual_item"]
				if it == "GOLD" and affordable and asking_price < int(box["gold_value"]) - 50:
					return {"type": "BUY_BOX", "player_id": current_buyer_id}
				if it == "BOMB":
					return {"type": "PASS_BOX", "player_id": current_buyer_id}
				if it == "SNIPE" and affordable and asking_price <= 650:
					return {"type": "BUY_BOX", "player_id": current_buyer_id}
				if it == "ROBIN_HOOD" and affordable:
					var richest_opp := 0
					for p in get_alive_players():
						if str(p["id"]) != current_buyer_id:
							richest_opp = maxi(richest_opp, int(p["chips"]))
					if richest_opp > int(b["chips"]) - asking_price + 200:
						return {"type": "BUY_BOX", "player_id": current_buyer_id}
				return {"type": "PASS_BOX", "player_id": current_buyer_id}

			if b["cheat_cards"].has("SWAP") and str(box.get("swapped_by", "")) != current_buyer_id:
				if buyer_queue.size() > 1 and asking_price <= 450 and rng.randf() < 0.24:
					return {"type": "USE_SWAP", "player_id": current_buyer_id}
				if buyer_queue.size() == 1 and (not affordable or rng.randf() < 0.16 * float(st["chaos"])):
					return {"type": "USE_SWAP", "player_id": current_buyer_id}

			if not affordable:
				return {"type": "PASS_BOX", "player_id": current_buyer_id}

			var urgency := 0.30 if int(b["chips"]) < rent_amount and round_in_night >= rounds_per_night else (0.14 if int(b["chips"]) < rent_amount else 0.0)
			var attract := maxf(0.0, (800.0 - float(asking_price)) / 700.0)
			var prob := 0.14 + attract * 0.44 + float(st["risk"]) * 0.22 + urgency + rng.randf_range(-0.15, 0.15) * float(st["chaos"])
			if rng.randf() < prob:
				return {"type": "BUY_BOX", "player_id": current_buyer_id}
			return {"type": "PASS_BOX", "player_id": current_buyer_id}

		"SNIPE_TARGET":
			if snipe_shooter_id == "":
				return {}
			var s := get_player(snipe_shooter_id)
			if s["is_human"]:
				return {}
			var best_id := ""
			var best_score := -9999
			for p in get_alive_players():
				if p["id"] == snipe_shooter_id:
					continue
				var sc: int = int(p["chips"]) + (400 if p["id"] == merchant_id else 0) + int(p["shots_fired"]) * 150
				if sc > best_score:
					best_score = sc
					best_id = p["id"]
			return {"type": "CHOOSE_SNIPE", "player_id": snipe_shooter_id, "target_id": best_id}

		"ROULETTE":
			if roulette_target_id == "":
				return {}
			var t := get_player(roulette_target_id)
			if t["is_human"]:
				return {}
			return {"type": "PULL_TRIGGER", "player_id": roulette_target_id}

	return {}
