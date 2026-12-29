class_name GameCore
extends RefCounted

## Pure deterministic rules engine + AI for Crook's Bar (Godot 4).
## Rebalanced economy prevents the Night 3 all-zero-chips deadlock!

const INITIAL_CHIPS := 1000
const ROUNDS_PER_NIGHT := 3
const MIN_ASKING_PRICE := 150
const MAX_ASKING_PRICE := 1200
const PRICE_STEP := 50
const PASS_DISCOUNT := 50
const MIN_PASSED_PRICE := 50
const MAX_CHEAT_CARDS := 3
const NIGHT_STIPEND := 200

const CHARACTER_ORDER := ["don-porky", "clucky", "madame-foxy", "deadpan-shiba"]

const CHARACTERS := {
	"don-porky": {
		"id": "don-porky",
		"name": "猪老大",
		"title": "“金牙”猪老大",
		"en": "Don Porky",
		"species": "暴发户黑猪",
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

static func get_rent_for_night(n: int) -> int:
	if n <= 1:
		return 600
	if n == 2:
		return 900
	if n == 3:
		return 1200
	return 1200 + (n - 3) * 350

static func get_item_label(item: String, gold_val: int = 1000) -> String:
	match item:
		"GOLD":
			return "纯金筹码箱 (+$%d)" % gold_val
		"BOMB":
			return "定时炸弹"
		"SNIPE":
			return "借刀杀人"
		"ROBIN_HOOD":
			return "劫富济贫"
		_:
			return item

static func get_odds_text(p: Dictionary) -> String:
	var rem: int = max(1, int(p["total_chambers"]) - int(p["shots_fired"]))
	return "1/%d" % rem

func start_game(human_character_id: String, seed_val: int = -1) -> void:
	if seed_val >= 0:
		rng.seed = seed_val
	else:
		rng.randomize()

	var order: Array = [human_character_id]
	for cid in CHARACTER_ORDER:
		if cid != human_character_id:
			order.append(cid)

	players.clear()
	for i in range(4):
		var cid: String = order[i]
		var prof: Dictionary = CHARACTERS[cid]
		players.append({
			"id": "p%d" % i,
			"seat": i,
			"character_id": cid,
			"name": ("%s (你)" % prof["name"]) if i == 0 else prof["name"],
			"is_human": i == 0,
			"chips": INITIAL_CHIPS,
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
	rent_amount = get_rent_for_night(1)
	winner_id = ""
	event_log.clear()
	next_event_id = 1
	rent_queue.clear()
	rent_outcomes.clear()

	_deal_night_cards()
	_push_event("GAME_STARTED", "", "欢迎入座《奸商酒馆》——首夜房租 $%d" % rent_amount)
	_start_round("p0")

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

func _quip(pid: String, key: String) -> void:
	var p := get_player(pid)
	if p.is_empty():
		return
	var lines: Array = CHARACTERS[p["character_id"]]["quips"].get(key, [])
	if lines.is_empty():
		return
	var line: String = lines[rng.randi_range(0, lines.size() - 1)]
	_push_event("SPEECH", pid, line)

func _deal_night_cards() -> void:
	for p in players:
		if p["alive"] and p["cheat_cards"].size() < MAX_CHEAT_CARDS:
			p["cheat_cards"].append("PEEK" if rng.randf() < 0.55 else "SWAP")

func _roll_box(m_id: String) -> Dictionary:
	var r := rng.randf()
	var item := "GOLD"
	var gold_val := 0
	if r < 0.46:
		item = "GOLD"
		gold_val = 900 if rng.randf() < 0.5 else 1200
	elif r < 0.78:
		item = "BOMB"
	elif r < 0.90:
		item = "SNIPE"
	else:
		item = "ROBIN_HOOD"
	return {
		"actual_item": item,
		"gold_value": gold_val,
		"swapped_by": "",
		"known_by": [m_id],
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
	_push_event("ROUND_STARTED", m_id, "第 %d 夜 · %d/%d 轮：%s 坐庄" % [night, round_in_night, ROUNDS_PER_NIGHT, m["name"]])

func _check_game_over() -> bool:
	var alive := get_alive_players()
	if alive.size() <= 1:
		phase = "GAME_OVER"
		winner_id = alive[0]["id"] if alive.size() == 1 else ""
		var msg := ("%s 笑到了最后，独霸《奸商酒馆》！" % alive[0]["name"]) if alive.size() == 1 else "酒馆鸦雀无声……"
		_push_event("GAME_OVER", winner_id, msg)
		return true
	return false

func _finish_round_or_rent() -> void:
	if _check_game_over():
		return
	if round_in_night >= ROUNDS_PER_NIGHT:
		rent_outcomes.clear()
		rent_queue.clear()
		var quote: String = OWL_QUOTES[rng.randi_range(0, OWL_QUOTES.size() - 1)]
		_push_event("SPEECH", "landlord-owl", quote)
		for p in players:
			if not p["alive"]:
				continue
			if int(p["chips"]) >= rent_amount:
				p["chips"] = int(p["chips"]) - rent_amount
				rent_outcomes.append({"player_id": p["id"], "paid": true, "amount": rent_amount})
				_push_event("RENT_PAID", p["id"], "%s 结清 $%d 房租" % [p["name"], rent_amount])
			else:
				var seized: int = int(p["chips"])
				p["chips"] = 0
				rent_outcomes.append({"player_id": p["id"], "paid": false, "amount": seized})
				rent_queue.append(p["id"])
				_push_event("RENT_DEFAULTED", p["id"], "%s 交不起房租！余额清零并扣扳机" % p["name"])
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
	rent_amount = get_rent_for_night(night)
	rent_outcomes.clear()
	rent_queue.clear()
	# Nightly stipend keeps chips circulating so the table never deadlocks at $0!
	for p in players:
		if p["alive"]:
			p["chips"] = int(p["chips"]) + NIGHT_STIPEND
	_deal_night_cards()
	_push_event("NIGHT_STARTED", "", "第 %d 夜降临！全员领 $%d 续命底金与 1 张老千牌，本夜房租 $%d" % [night, NIGHT_STIPEND, rent_amount])
	_start_round(_next_alive_merchant(merchant_id))

# --- Public State Machine Actions ---

func act_set_price(pid: String, price: int, use_swap: bool = false) -> bool:
	if phase != "MERCHANT_PEEK_AND_PRICE" or pid != merchant_id:
		return false
	var m := get_player(pid)
	var clamped: int = clampi(int(round(float(price) / PRICE_STEP)) * PRICE_STEP, MIN_ASKING_PRICE, MAX_ASKING_PRICE)

	if use_swap:
		var idx: int = m["cheat_cards"].find("SWAP")
		if idx == -1:
			return false
		m["cheat_cards"].remove_at(idx)
		box["actual_item"] = "BOMB"
		box["gold_value"] = 0
		box["swapped_by"] = pid
		box["known_by"] = [pid]
		_push_event("CHEAT_SWAP", pid, "%s 推盒瞬间悄悄动了手脚……" % m["name"])

	asking_price = clamped
	buyer_queue = _build_buyer_queue(merchant_id)
	current_buyer_id = buyer_queue[0] if not buyer_queue.is_empty() else ""
	phase = "BUYER_DECISION"
	_push_event("MERCHANT_PRICED", pid, "%s 拍桌报价 $%d，推给下家" % [m["name"], clamped], {"price": clamped})
	if box["actual_item"] == "GOLD":
		_quip(pid, "pitch_gold")
	elif box["actual_item"] == "BOMB":
		_quip(pid, "pitch_bomb")
	else:
		_quip(pid, "pitch_special")
	return true

func act_use_peek(pid: String) -> bool:
	if phase != "BUYER_DECISION" or pid != current_buyer_id:
		return false
	var b := get_player(pid)
	var idx: int = b["cheat_cards"].find("PEEK")
	if idx == -1:
		return false
	b["cheat_cards"].remove_at(idx)
	if not box["known_by"].has(pid):
		box["known_by"].append(pid)
	_push_event("CHEAT_PEEK", pid, "%s 发动偷窥镜，瞄了一眼盒内真相" % b["name"])
	_quip(pid, "peek")
	return true

func act_use_swap(pid: String) -> bool:
	var ok_m := phase == "MERCHANT_PEEK_AND_PRICE" and pid == merchant_id
	var ok_b := phase == "BUYER_DECISION" and pid == current_buyer_id
	if not ok_m and not ok_b:
		return false
	var actor := get_player(pid)
	var idx: int = actor["cheat_cards"].find("SWAP")
	if idx == -1:
		return false
	actor["cheat_cards"].remove_at(idx)
	box["actual_item"] = "BOMB"
	box["gold_value"] = 0
	box["swapped_by"] = pid
	box["known_by"] = [pid]
	_push_event("CHEAT_SWAP", pid, "%s 悄悄发动掉包计，盒内已换为定时炸弹！" % actor["name"])
	_quip(pid, "swap")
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
	var headline := ""

	if item == "GOLD":
		b["chips"] = int(b["chips"]) + gval
		var net := gval - asking_price
		headline = "%s 花 $%d 开出纯金筹码 +$%d（净赚 %s$%d）" % [b["name"], asking_price, gval, "+" if net >= 0 else "-", abs(net)]
	elif item == "BOMB":
		m["swindles"] = int(m["swindles"]) + 1
		headline = "%s 花 $%d 买到一颗定时炸弹！" % [b["name"], asking_price]
	elif item == "SNIPE":
		headline = "%s 开出【借刀杀人】，可指定任意一人立刻开枪！" % b["name"]
	elif item == "ROBIN_HOOD":
		var richest := b
		for p in get_alive_players():
			if p["id"] != b["id"] and int(p["chips"]) > int(richest["chips"]):
				richest = p
		if richest["id"] != b["id"]:
			var tmp: int = int(b["chips"])
			b["chips"] = int(richest["chips"])
			richest["chips"] = tmp
			headline = "%s 触发【劫富济贫】，与首富 %s 互换全部筹码！" % [b["name"], richest["name"]]
		else:
			headline = "%s 自己就是首富，劫富济贫换了个寂寞……" % b["name"]

	last_resolution = {
		"kind": "BOUGHT",
		"buyer_id": pid,
		"merchant_id": merchant_id,
		"item": item,
		"gold_value": gval,
		"swapped": box["swapped_by"] != "",
		"headline": headline,
	}
	phase = "BOX_REVEAL"
	_push_event("BOX_BOUGHT", pid, headline, {"item": item})
	if item == "BOMB":
		_quip(merchant_id, "swindle")
	else:
		_quip(pid, "buy")
	return true

func act_pass_box(pid: String) -> bool:
	if phase != "BUYER_DECISION" or pid != current_buyer_id:
		return false
	var b := get_player(pid)
	_quip(pid, "pass")
	buyer_queue.remove_at(0)

	if not buyer_queue.is_empty():
		asking_price = max(MIN_PASSED_PRICE, asking_price - PASS_DISCOUNT)
		current_buyer_id = buyer_queue[0]
		_push_event("BUYER_PASSED", pid, "%s 跳过！黑匣子滑给下家，降至 $%d" % [b["name"], asking_price])
		return true

	current_buyer_id = ""
	var m := get_player(merchant_id)
	var item: String = box["actual_item"]
	var headline := (
		"无人上钩！炸弹退回掌柜 %s 手中，自作自受必须开枪！" % m["name"]
		if item == "BOMB"
		else "全员流拍！盒内 %s 被酒馆没收，%s 颗粒无收" % [get_item_label(item, int(box["gold_value"])), m["name"]]
	)
	last_resolution = {
		"kind": "UNSOLD",
		"buyer_id": "",
		"merchant_id": merchant_id,
		"item": item,
		"gold_value": int(box["gold_value"]),
		"swapped": box["swapped_by"] != "",
		"headline": headline,
	}
	phase = "BOX_REVEAL"
	_push_event("BOX_UNSOLD", merchant_id, headline, {"item": item})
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
	_push_event("SNIPE_CHOSEN", pid, "%s 将枪口指向了 %s！" % [s["name"], t["name"]])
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
		_push_event("ROULETTE_BANG", pid, "砰！！实弹击发——%s 当场倒在牌桌上！" % v["name"])
		_quip(pid, "die")
	else:
		v["bombs_survived"] = int(v["bombs_survived"]) + 1
		_push_event("ROULETTE_CLICK", pid, "咔哒——空枪！%s 捡回一条命（下次 %s）" % [v["name"], get_odds_text(v)])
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
				return {"type": "PASS_BOX", "player_id": current_buyer_id}

			if b["cheat_cards"].has("SWAP") and buyer_queue.size() > 1 and asking_price <= 450 and rng.randf() < 0.22:
				return {"type": "USE_SWAP", "player_id": current_buyer_id}

			if not affordable:
				return {"type": "PASS_BOX", "player_id": current_buyer_id}

			var urgency := 0.30 if int(b["chips"]) < rent_amount and round_in_night >= 3 else (0.14 if int(b["chips"]) < rent_amount else 0.0)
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
