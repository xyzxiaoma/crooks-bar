class_name L10n
extends RefCounted

## Bilingual localization engine (English + Simplified Chinese) for Crook's Bar.
## - Auto-detects OS locale on first launch ("zh" if OS locale starts with "zh", else "en").
## - Persists explicit user choice in UserSettings ("language": "" | "zh" | "en").
## - Supports live hot-switching without restart via L10n.on_change(callable).
## - Supports cross-language multiplayer by rendering structured GameCore events,
##   AI character names, quips, and server error codes in the local client's language.

const LANG_ZH := "zh"
const LANG_EN := "en"

static var _lang: String = ""
static var _initialized: bool = false
static var _listeners: Array[Callable] = []

const CHAR_LOCALES := {
	"don-porky": {
		"zh": {
			"name": "猪老大",
			"title": "“金牙”猪老大",
			"species": "暴发户黑猪",
			"tags": ["贪财豪赌", "重金施压"],
			"tagline": "“哥还能坑你？这价我都亏哭了！”",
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
		"en": {
			"name": "Don Porky",
			"title": "\"Goldtooth\" Don Porky",
			"species": "Nouveau-Riche Boar",
			"tags": ["Greedy High-Roller", "Heavy Pressure"],
			"tagline": "\"Would I ever scam you? I'm bleeding money at this price!\"",
			"quips": {
				"pitch_gold": ["Would I ever scam you? I'm bleeding money at this price!", "I own half this block—solid gold, guaranteed!"],
				"pitch_bomb": ["Good deals don't wait! I swear on my gold tooth!", "Take it quick—don't say the Don never took care of you!"],
				"pitch_special": ["Now this one's spicy—step up if you've got guts!"],
				"buy": ["Pocket change! I'm swallowing this whole!", "Chump change—pop the lid!"],
				"pass": ["Tch, think I'm a sucker? Get lost!", "Way too steep—drop the price first!"],
				"swindle": ["Bahaha! Suckers are born every night!"],
				"bomb_self": ["Damn it! My supplier screwed me!!"],
				"survive": ["Phew… too tough to die, Reaper!"],
				"die": ["My gold tooth… don't touch my gold tooth…"],
				"peek": ["Slide the shades down for a peek… heh!"],
				"swap": ["Adding a little 'surprise' for my pal!"],
				"rent_broke": ["Cut me two days of slack, old Owl?!"],
			},
		},
	},
	"clucky": {
		"zh": {
			"name": "歪嘴鸡",
			"title": "“神算”歪嘴鸡",
			"species": "焦虑尖叫公鸡",
			"tags": ["神经质诈唬", "混沌变数"],
			"tagline": "“信我信我信我！绝对不是雷咯咯哒！”",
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
		"en": {
			"name": "Clucky",
			"title": "\"Oracle\" Clucky",
			"species": "Panicky Rooster",
			"tags": ["Jittery Bluffer", "Chaos Wildcard"],
			"tagline": "\"Trust me, trust me! Definitely NOT a bomb—bawk!\"",
			"quips": {
				"pitch_gold": ["It's real gold! I swear on my feathers—bawk!", "My wings are shaking from excitement, NOT guilt!"],
				"pitch_bomb": ["Trust me, trust me! Definitely NOT a bomb—bawk!", "Ignore the sweat, it's just hot in here!"],
				"pitch_special": ["This box gives me the creeps… whoever wants it can have it!"],
				"buy": ["All in—bawk! Fortune favors the bold!", "My gut says jackpot! I'm buying!"],
				"pass": ["Fishy! Your eyes twitched! No deal!", "Thick glasses still see right through you! Pass!"],
				"swindle": ["Bawk-bawk-BAWK!! Somebody actually fell for it!!"],
				"bomb_self": ["I KNEW IT!! My horoscope warned me today!!"],
				"survive": ["Bawk-HAHAHA!! Empty chamber!! I'm ALIVE!!"],
				"die": ["Gurk… I knew I should've stayed in the coop…"],
				"peek": ["Wipe the lenses for a quick peek… WHOA!!"],
				"swap": ["Hehehe… if I'm going down, someone's coming with me!"],
				"rent_broke": ["Nooo Landlord! Take my glasses as collateral?!"],
			},
		},
	},
	"madame-foxy": {
		"zh": {
			"name": "狐老板",
			"title": "“红桃”狐老板",
			"species": "黑心古董红狐",
			"tags": ["老谋深算", "笑里藏刀"],
			"tagline": "“亲爱的，这盒真是亏本让给你的~”",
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
		"en": {
			"name": "Madame Foxy",
			"title": "\"Queen of Hearts\" Foxy",
			"species": "Shady Antiques Fox",
			"tags": ["Master Schemer", "Velvet Dagger"],
			"tagline": "\"Darling, I'm practically giving this box away at a loss~\"",
			"quips": {
				"pitch_gold": ["Darling, I'm practically giving this box away at a loss~", "Friends-and-family gallery discount—don't miss out."],
				"pitch_bomb": ["Relax, would I ever double-cross my favorite darling?", "Still hesitating at this price? How unflattering~"],
				"pitch_special": ["A dash of danger makes the evening far more entertaining~"],
				"buy": ["Such sincerity—how could I say no~", "An elegant gambler never flinches. Open it."],
				"pass": ["Heh, save that parlor trick for Don Porky~", "Not tempting enough. Pass it along."],
				"swindle": ["Oh dear, what a pity~ Do be sharper next time."],
				"bomb_self": ["…Blast! You've ruined my makeup for the night!"],
				"survive": ["Phew… Lady Luck always favors beauty."],
				"die": ["How could I… miscalculate…"],
				"peek": ["Just one discreet peek… oh my, how intriguing~"],
				"swap": ["Shh… let's add a little seasoning~"],
				"rent_broke": ["Oh my, my ledger's just a whisper short…"],
			},
		},
	},
	"deadpan-shiba": {
		"zh": {
			"name": "柴探长",
			"title": "“冷面”柴探长",
			"species": "破产侦探柴犬",
			"tags": ["冷面演技", "精准算计"],
			"tagline": "“货真价实。爱买不买。”",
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
		"en": {
			"name": "Deadpan Shiba",
			"title": "\"Poker-Face\" Shiba",
			"species": "Broke Detective Shiba",
			"tags": ["Stone-Cold Bluff", "Sharp Odds"],
			"tagline": "\"Genuine goods. Buy it or walk.\"",
			"quips": {
				"pitch_gold": ["Genuine goods. Buy it or walk.", "Fair price. Don't waste my time."],
				"pitch_bomb": ["Genuine goods. Buy it or walk.", "Your call. I don't do hard sells."],
				"pitch_special": ["New lead on the case. Buy at your own risk."],
				"buy": ["Odds check out. I'll take it.", "Gut says green. Crack it open."],
				"pass": ["Your micro-expression gave it away. Pass.", "Overpriced. Declined."],
				"swindle": ["…The price of blind trust."],
				"bomb_self": ["…Fine. Saves me the rent anyway."],
				"survive": ["…Tch. Empty. Back to paying off debt."],
				"die": ["Finally… off the clock…"],
				"peek": ["…I see. All clues accounted for."],
				"swap": ["…Evidence tampered with."],
				"rent_broke": ["Pockets are cleaner than my badge. Bring it."],
			},
		},
	},
	"landlord-owl": {
		"zh": {
			"name": "房东猫头鹰",
			"title": "“铁面”猫头鹰",
			"species": "酒馆收租房东",
			"tags": ["铁血收租"],
			"tagline": "“交不出房租？那就拿命抵。”",
		},
		"en": {
			"name": "Landlord Owl",
			"title": "\"Iron-Beak\" Owl",
			"species": "Tavern Landlord",
			"tags": ["Rent Collector"],
			"tagline": "\"Short on rent? Pay with your life.\"",
		},
	},
}

const OWL_QUOTES_LOCALE := {
	"zh": [
		"房租时间到——给钱，或者听响。",
		"三轮已过。别想在我眼皮底下赖账。",
		"筹码拍桌上，少一个子儿就自己转弹巢。",
	],
	"en": [
		"Rent's due—pay up, or hear the click.",
		"Rounds are up. Nobody skips tab under my roof.",
		"Chips on the table. One dollar short, and you spin the cylinder.",
	],
}

const STRINGS := {
	"app.window_title": {
		"zh": "奸商酒馆 · Crook's Bar",
		"en": "Crook's Bar",
	},
	"brand.title_main": {
		"zh": "奸商酒馆",
		"en": "CROOK'S BAR",
	},
	"brand.title_sub": {
		"zh": "CROOK'S BAR",
		"en": "MIDNIGHT TAVERN",
	},
	"lang.toggle_btn": {
		"zh": "EN",
		"en": "中文",
	},
	"lang.toggle_tooltip": {
		"zh": "Switch to English",
		"en": "切换为简体中文",
	},
	"common.ok": {"zh": "确认", "en": "Confirm"},
	"common.cancel": {"zh": "取消", "en": "Cancel"},
	"common.close": {"zh": "关闭", "en": "Close"},
	"common.back": {"zh": "返回", "en": "Back"},
	"common.you": {"zh": "你", "en": "You"},
	"common.guest": {"zh": "酒馆贵客", "en": "Tavern Guest"},
	"common.unknown": {"zh": "未知", "en": "Unknown"},
	"common.on": {"zh": "开启", "en": "On"},
	"common.off": {"zh": "关闭", "en": "Off"},
	"common.muted": {"zh": "静音", "en": "Muted"},
}


static func ensure_init() -> void:
	if _initialized:
		return
	_initialized = true
	var saved: String = str(UserSettings.get_value("language", "")).strip_edges().to_lower()
	if saved == LANG_EN or saved == LANG_ZH:
		_lang = saved
	else:
		_lang = detect_os_lang()
	_apply_engine_locale()


static func detect_os_lang() -> String:
	var lang: String = OS.get_locale_language().to_lower()
	if lang.begins_with("zh"):
		return LANG_ZH
	var full: String = OS.get_locale().to_lower()
	if full.begins_with("zh"):
		return LANG_ZH
	return LANG_EN


static func get_lang() -> String:
	ensure_init()
	return _lang


static func is_en() -> bool:
	ensure_init()
	return _lang == LANG_EN


static func is_zh() -> bool:
	ensure_init()
	return _lang == LANG_ZH


static func set_lang(lang: String, save: bool = true) -> void:
	ensure_init()
	var norm: String = lang.strip_edges().to_lower()
	if norm.begins_with("en"):
		norm = LANG_EN
	elif norm.begins_with("zh"):
		norm = LANG_ZH
	elif norm == "auto" or norm.is_empty():
		norm = detect_os_lang()
	else:
		norm = LANG_EN

	var changed: bool = (_lang != norm)
	_lang = norm
	if save:
		UserSettings.set_value("language", _lang, true)
	_apply_engine_locale()
	if changed:
		_emit_changed()


static func toggle_lang() -> String:
	var next_lang: String = LANG_ZH if is_en() else LANG_EN
	set_lang(next_lang, true)
	return next_lang


static func on_change(cb: Callable) -> void:
	if not cb.is_valid():
		return
	var alive: Array[Callable] = []
	for existing in _listeners:
		if existing.is_valid():
			if existing == cb:
				_listeners = alive
				_listeners.append(existing)
				return
			alive.append(existing)
	alive.append(cb)
	_listeners = alive


static func off_change(cb: Callable) -> void:
	var alive: Array[Callable] = []
	for existing in _listeners:
		if existing.is_valid() and existing != cb:
			alive.append(existing)
	_listeners = alive


static func clear_listeners() -> void:
	_listeners.clear()


static func _emit_changed() -> void:
	var alive: Array[Callable] = []
	for cb in _listeners:
		if cb.is_valid():
			alive.append(cb)
	_listeners = alive
	for cb in alive:
		if cb.is_valid():
			cb.call()


static func _apply_engine_locale() -> void:
	TranslationServer.set_locale("en" if _lang == LANG_EN else "zh_CN")
	if not UserSettings._is_headless():
		DisplayServer.window_set_title(t("app.window_title"))


static func pick(zh_text: String, en_text: String, args: Array = []) -> String:
	var raw: String = en_text if is_en() else zh_text
	if args.is_empty():
		return raw
	return raw % args


static func t(key: String, args: Array = []) -> String:
	ensure_init()
	var entry: Variant = STRINGS.get(key, null)
	var raw: String = key
	if entry is Dictionary:
		raw = str((entry as Dictionary).get(_lang, (entry as Dictionary).get(LANG_ZH, key)))
	if args.is_empty():
		return raw
	return raw % args


# --- Character Localization ---

static func _char_entry(cid: String) -> Dictionary:
	var c: Dictionary = CHAR_LOCALES.get(cid, {})
	if c.is_empty():
		return {}
	return c.get(get_lang(), c.get(LANG_ZH, {}))


static func char_name(cid: String) -> String:
	var e := _char_entry(cid)
	return str(e.get("name", cid))


static func char_title(cid: String) -> String:
	var e := _char_entry(cid)
	return str(e.get("title", char_name(cid)))


static func char_species(cid: String) -> String:
	var e := _char_entry(cid)
	return str(e.get("species", ""))


static func char_tags(cid: String) -> Array:
	var e := _char_entry(cid)
	return e.get("tags", [])


static func char_tagline(cid: String) -> String:
	var e := _char_entry(cid)
	return str(e.get("tagline", ""))


static func char_quip(cid: String, key: String, idx: int = 0) -> String:
	var e := _char_entry(cid)
	var quips: Dictionary = e.get("quips", {})
	var lines: Array = quips.get(key, [])
	if lines.is_empty():
		return ""
	return str(lines[posmod(idx, lines.size())])


static func owl_quote(idx: int = 0) -> String:
	var lines: Array = OWL_QUOTES_LOCALE.get(get_lang(), OWL_QUOTES_LOCALE[LANG_ZH])
	if lines.is_empty():
		return ""
	return str(lines[posmod(idx, lines.size())])


static func player_name(p: Dictionary) -> String:
	if p.is_empty():
		return ""
	var cid: String = str(p.get("character_id", p.get("char_id", "")))
	var raw_name: String = str(p.get("name", "")).strip_edges()
	var is_hum: bool = bool(p.get("is_human", false))
	if not is_hum and not cid.is_empty() and CHAR_LOCALES.has(cid):
		return char_name(cid)
	if is_hum and not cid.is_empty() and CHAR_LOCALES.has(cid):
		var zh_solo := "%s (你)" % str(CHAR_LOCALES[cid]["zh"]["name"])
		var en_solo := "%s (You)" % str(CHAR_LOCALES[cid]["en"]["name"])
		if raw_name == zh_solo or raw_name == en_solo or raw_name.is_empty():
			return pick("%s (你)", "%s (You)", [char_name(cid)])
	if raw_name.is_empty() and not cid.is_empty():
		return char_name(cid)
	return raw_name


# --- Items & Structured GameCore Event Formatting ---

static func item_label(item: String, gold_val: int = 1000) -> String:
	match item:
		"GOLD":
			return pick("纯金筹码箱 (+$%d)", "Solid Gold Crate (+$%d)", [gold_val])
		"BOMB":
			return pick("定时炸弹", "Time Bomb")
		"SNIPE":
			return pick("借刀杀人", "Hired Gun")
		"ROBIN_HOOD":
			return pick("劫富济贫", "Robin Hood")
		_:
			return item


static func item_short(item: String) -> String:
	match item:
		"GOLD":
			return pick("纯金", "Gold")
		"BOMB":
			return pick("炸弹", "Bomb")
		"SNIPE":
			return pick("借刀", "Snipe")
		"ROBIN_HOOD":
			return pick("劫富", "Swap Wealth")
		_:
			return item


static func cheat_card_name(card_type: String) -> String:
	match card_type:
		"PEEK":
			return pick("偷窥镜", "Peek Glass")
		"SWAP":
			return pick("掉包计", "Sleight Swap")
		_:
			return card_type


static func _resolve_pid_name(core, pid: String, fallback: String = "") -> String:
	if core != null and not pid.is_empty():
		var p: Dictionary = core.get_player(pid)
		if not p.is_empty():
			return player_name(p)
	return fallback if not fallback.is_empty() else pid


static func format_event(ev: Dictionary, core = null) -> String:
	if ev.is_empty():
		return ""
	var ev_type: String = str(ev.get("type", ""))
	var actor_id: String = str(ev.get("actor_id", ""))
	var actor_name := _resolve_pid_name(core, actor_id, str(ev.get("actor_name", "")))

	if ev_type == "SPEECH":
		if ev.has("owl_idx"):
			return owl_quote(int(ev["owl_idx"]))
		if ev.has("quip_key"):
			var cid: String = str(ev.get("char_id", ""))
			if cid.is_empty() and core != null:
				cid = str(core.get_player(actor_id).get("character_id", ""))
			var q := char_quip(cid, str(ev["quip_key"]), int(ev.get("quip_idx", 0)))
			if not q.is_empty():
				return q
		return str(ev.get("text", ""))

	var ikey: String = str(ev.get("i18n_key", ""))
	if ikey.is_empty():
		return str(ev.get("text", ""))

	match ikey:
		"game_started":
			return pick("欢迎入座《奸商酒馆》——首夜房租 $%d", "Welcome to Crook's Bar — Night I Rent: $%d", [int(ev.get("rent", 600))])
		"round_started":
			return pick("第 %d 夜 · %d/%d 轮：%s 坐庄", "Night %d · Round %d/%d: %s deals", [
				int(ev.get("night", 1)), int(ev.get("round", 1)), int(ev.get("rounds_per_night", 3)), actor_name
			])
		"game_over_win":
			return pick("%s 笑到了最后，独霸《奸商酒馆》！", "%s is the last crook standing!", [actor_name])
		"game_over_none":
			return pick("酒馆鸦雀无声……", "Dead silence falls over the tavern…")
		"rent_paid":
			return pick("%s 结清 $%d 房租", "%s paid $%d rent", [actor_name, int(ev.get("amount", 0))])
		"rent_defaulted":
			return pick("%s 交不起房租！余额清零并扣扳机", "%s defaulted on rent! Wiped clean & forced to pull the trigger", [actor_name])
		"bailout":
			return pick("%s 濒临破产，黑市暗中垫付 $%d 救济筹码", "%s is nearly broke — black market fronts $%d bailout", [actor_name, int(ev.get("amount", 200))])
		"night_started_cards":
			return pick("第 %d 夜降临！全员领 $%d 续命底金与 1 张老千牌，本夜房租 $%d", "Night %d begins! +$%d stipend & 1 cheat card each. Rent: $%d", [
				int(ev.get("night", 2)), int(ev.get("stipend", 200)), int(ev.get("rent", 900))
			])
		"night_started_nocards":
			return pick("第 %d 夜降临！全员领 $%d 续命底金，本夜房租 $%d", "Night %d begins! +$%d stipend each. Rent: $%d", [
				int(ev.get("night", 2)), int(ev.get("stipend", 200)), int(ev.get("rent", 900))
			])
		"cards_dealt":
			return pick("新夜发牌", "Nightly cheat cards dealt")
		"cards_dealt_survive":
			return pick("空枪奖励千术牌", "Survival bonus cheat card")
		"cheat_swap_silent":
			return pick("%s 推盒瞬间悄悄动了手脚……", "%s tampered with the box before sliding it…", [actor_name])
		"cheat_swap":
			return pick("%s 悄悄发动掉包计，盒内已换为定时炸弹！", "%s played Sleight Swap — the box is now a Time Bomb!", [actor_name])
		"cheat_peek":
			return pick("%s 发动偷窥镜，瞄了一眼盒内真相", "%s used Peek Glass to glimpse inside the box", [actor_name])
		"merchant_priced":
			return pick("%s 拍桌报价 $%d，推给下家", "%s slams the table at $%d and slides the box", [actor_name, int(ev.get("price", 0))])
		"buyer_passed":
			return pick("%s 跳过！黑匣子滑给下家，降至 $%d", "%s passed! Box slides on, now $%d", [actor_name, int(ev.get("price", 0))])
		"box_bought_gold":
			var gval: int = int(ev.get("gold_value", 0))
			var net: int = int(ev.get("net", 0))
			var sign_s := "+" if net >= 0 else "-"
			return pick("%s 开出 $%d 金条（%s$%d）", "%s scored $%d gold (%s$%d)", [actor_name, gval, sign_s, abs(net)])
		"box_bought_bomb_swapped_other":
			var swp_name := _resolve_pid_name(core, str(ev.get("swapped_by", "")))
			return pick("%s 踩雷！（%s 暗换）", "%s hit a BOMB! (Swapped by %s)", [actor_name, swp_name])
		"box_bought_bomb_swapped_merchant":
			return pick("%s 踩雷！（掌柜暗换）", "%s hit a BOMB! (Dealer swapped)", [actor_name])
		"box_bought_bomb":
			return pick("%s 花 $%d 踩雷！", "%s paid $%d for a BOMB!", [actor_name, int(ev.get("price", 0))])
		"box_bought_snipe":
			return pick("%s 开出借刀 · 选人开枪", "%s drew Hired Gun — pick a target!", [actor_name])
		"box_bought_robin_swap":
			var rich_name := _resolve_pid_name(core, str(ev.get("richest_id", "")))
			return pick("劫富济贫！%s ↔ %s 互换筹码", "Robin Hood! %s ↔ %s swapped chips", [actor_name, rich_name])
		"box_bought_robin_already":
			return pick("%s 已是首富 · 劫富落空", "%s is already richest — Robin Hood fizzled", [actor_name])
		"box_unsold_bomb_swapped":
			var swp_name := _resolve_pid_name(core, str(ev.get("swapped_by", "")))
			return pick("流拍退回！%s 暗换炸弹反噬 %s", "Unsold! %s's swapped bomb backfires on %s", [swp_name, actor_name])
		"box_unsold_bomb":
			return pick("全员过牌！炸弹退回 %s 手中", "Everyone passed! Bomb returns to %s", [actor_name])
		"box_unsold_other":
			return pick("全员流拍 · %s 没收", "Unsold — %s confiscated by the house", [item_label(str(ev.get("item", "")), int(ev.get("gold_value", 0)))])
		"snipe_chosen":
			var tgt_name := _resolve_pid_name(core, str(ev.get("target_id", "")))
			return pick("%s 将枪口指向了 %s！", "%s aims the barrel at %s!", [actor_name, tgt_name])
		"roulette_bang":
			return pick("砰！！实弹击发——%s 当场倒在牌桌上！", "BANG!! Live round — %s hits the floor!", [actor_name])
		"roulette_click":
			var bonus_card: String = str(ev.get("bonus_card", ""))
			var bonus_chips: int = int(ev.get("bonus_chips", 0))
			var bailout_chips: int = int(ev.get("bailout_chips", 0))
			var odds: String = str(ev.get("odds", "1/5"))
			var reward_zh := ""
			var reward_en := ""
			if bonus_card == "PEEK":
				reward_zh = "，大难不死获赠【偷窥镜】"
				reward_en = " — earned [Peek Glass]"
			elif bonus_card == "SWAP":
				reward_zh = "，大难不死获赠【掉包计】"
				reward_en = " — earned [Sleight Swap]"
			elif bonus_chips > 0:
				reward_zh = "，改赠 $%d 压惊金" % bonus_chips
				reward_en = " — earned +$%d nerve bonus" % bonus_chips
			if bailout_chips > 0:
				reward_zh += " + $%d 压惊救急金" % bailout_chips
				reward_en += " + $%d bailout" % bailout_chips
			return pick("咔哒——空枪！%s 捡回一条命%s（下次 %s）", "CLICK — Empty! %s lives%s (next: %s)", [
				actor_name, reward_en if is_en() else reward_zh, odds
			])
		"player_drank":
			return pick("%s 举杯喝了一口威士忌 (-$%d)", "%s downed a whiskey (-$%d)", [actor_name, int(ev.get("cost", 20))])
		"player_smoked":
			return pick("%s 慢悠悠抽了一口雪茄 (-$%d)", "%s took a slow drag of a cigar (-$%d)", [actor_name, int(ev.get("cost", 20))])
		"timeout_price":
			return pick("%s 思考超时，自动拍桌报价 $%d", "%s timed out — auto-priced at $%d", [actor_name, int(ev.get("price", 450))])
		"timeout_pass":
			return pick("%s 思考超时，自动跳过黑匣子", "%s timed out — auto-passed", [actor_name])
		"timeout_snipe":
			var tgt_name := _resolve_pid_name(core, str(ev.get("target_id", "")))
			return pick("%s 瞄准超时，枪口自动锁定 %s", "%s timed out — auto-locked onto %s", [actor_name, tgt_name])
		"timeout_roulette":
			return pick("%s 犹豫超时，被迫扣动扳机！", "%s hesitated too long — forced to pull the trigger!", [actor_name])
		_:
			return str(ev.get("text", ""))


# --- Server & Network Error Translation ---

static func server_error(code: String, raw_msg: String = "", status: int = 0) -> String:
	var c := code.strip_edges().to_upper()
	if not is_en():
		if not raw_msg.is_empty():
			return raw_msg
		match c:
			"NETWORK_UNREACHABLE":
				return "无法连接至酒馆服务器，请检查网络连接后重试"
			"NETWORK_TIMEOUT":
				return "无法连接至酒馆服务器（请求超时），请检查网络连接后重试"
			"UNAUTHORIZED":
				return "登录状态已失效，请重新登录"
			"RATE_LIMITED":
				return "操作过于频繁，请稍后再试"
			"ROOM_NOT_FOUND":
				return "未找到该房间，请检查房间码"
			"WRONG_PASSWORD":
				return "房间密码错误"
			"ROOM_FULL":
				return "该牌桌已满员 (4/4)"
			"ROOM_IN_GAME":
				return "该牌局已经开始，无法中途加入"
			"VERSION_MISMATCH":
				return "客户端版本与房主不一致，请更新客户端"
			"SERVER_FULL":
				return "当前酒馆已满座，请稍后再试"
			"HOST_ROOM_LIMIT":
				return "你创建的房间已达上限，请先关闭旧房间"
			"USERNAME_TAKEN":
				return "该账号已被注册"
			"INVALID_CREDENTIALS":
				return "账号或密码错误"
			_:
				return _http_fallback_zh(status)

	# English translation: map specific validation messages first, then error codes
	var exact_map := {
		"请输入账号": "Please enter a username.",
		"账号长度需为 3~24 个字符": "Username must be 3–24 characters.",
		"账号仅支持英文字母、数字和下划线": "Username can only use letters, numbers, and underscores.",
		"密码长度至少为 6 位": "Password must be at least 6 characters.",
		"密码长度不能超过 128 位": "Password cannot exceed 128 characters.",
		"昵称格式无效": "Invalid nickname format.",
		"昵称长度需为 1~16 个字符": "Nickname must be 1–16 characters.",
		"角色 ID 格式无效": "Invalid character ID.",
		"房间名称格式无效": "Invalid room name.",
		"公开选项格式无效": "Invalid visibility setting.",
		"房间密码格式无效": "Invalid room password.",
		"房间密码不能超过 32 位": "Room password cannot exceed 32 characters.",
		"不支持的玩法模式预设": "Unsupported game mode preset.",
		"只有房主可以解散房间": "Only the host can disband this room.",
		"请求体格式无效": "Invalid request body.",
		"当前服务器未启用更新分发目录": "Server update distribution is not enabled.",
		"无效的更新文件名": "Invalid update filename.",
		"未找到对应的更新文件": "Update file not found.",
	}
	if exact_map.has(raw_msg):
		return str(exact_map[raw_msg])

	match c:
		"NETWORK_UNREACHABLE":
			return "Cannot reach the tavern server. Check your connection and try again."
		"NETWORK_TIMEOUT":
			return "Tavern server timed out. Check your connection and try again."
		"UNAUTHORIZED":
			return "Session expired. Please sign in again."
		"RATE_LIMITED":
			return "Too many requests. Please try again in a moment."
		"USERNAME_TAKEN":
			return "That username is already taken."
		"INVALID_CREDENTIALS":
			return "Incorrect username or password."
		"ROOM_NOT_FOUND":
			return "Room not found. Double-check the 6-character code."
		"WRONG_PASSWORD":
			return "Incorrect room password."
		"ROOM_FULL":
			return "This table is already full (4/4)."
		"ROOM_IN_GAME":
			return "This match has already started."
		"VERSION_MISMATCH":
			return "Client version doesn't match the host. Please update."
		"SERVER_FULL":
			return "The tavern is at full capacity. Try again shortly."
		"HOST_ROOM_LIMIT":
			return "You've reached the max active rooms limit. Close an old room first."
		"FORBIDDEN":
			return "Access denied or wrong password."
		"NOT_FOUND":
			return "Room or resource not found."
		"CONFLICT":
			return "Action conflict. Please refresh and try again."
		"INVALID_INPUT":
			return "Invalid input. Please check your entries."
		"INTERNAL_ERROR":
			return "Tavern server hit a snag. Please try again shortly."
		_:
			if not raw_msg.is_empty() and _is_ascii_like(raw_msg):
				return raw_msg
			return _http_fallback_en(status)


static func translate_room_reason(reason: String) -> String:
	var r := reason.strip_edges()
	if r.is_empty() or not is_en():
		return r
	var map := {
		"房主已解散房间": "The host disbanded the room.",
		"房主已离开房间": "The host left the room.",
		"房主已关闭房间或连接断开": "Host closed the room or connection lost.",
		"与房间服务器的连接已断开": "Disconnected from the room server.",
		"服务器正在维护重启，请稍后重新进入": "Server is restarting for maintenance. Please rejoin shortly.",
		"你已被房主移出房间": "You were removed from the room by the host.",
		"牌局已开始": "The match has already started.",
		"牌局已开始，暂不支持中途加入": "Match in progress — mid-game joining is not supported.",
		"房间已满 (4/4)": "Room is full (4/4).",
		"无法加入房间": "Unable to join the room.",
		"该角色已被其他玩家占用": "That character is already taken.",
		"操作被拒绝": "Action rejected.",
		"当前没有进行中的牌局": "No active match in progress.",
		"未找到你的座位身份": "Could not verify your seat.",
		"非法操作或未轮到你的回合": "Invalid action or not your turn.",
		"现在不是你的坐庄报价阶段": "Not your dealer pricing turn.",
		"筹码不足，无法接盘": "Not enough chips to buy.",
		"现在不是你的买家决策回合": "Not your buyer decision turn.",
		"当前无法使用该老千牌": "Cannot play that cheat card right now.",
		"无法使用偷窥镜": "Cannot use Peek Glass right now.",
		"无法使用掉包计": "Cannot use Sleight Swap right now.",
		"无效的借刀杀人目标": "Invalid Hired Gun target.",
		"现在不是你的指枪回合": "Not your snipe target turn.",
		"现在不是你的轮盘扣扳机回合": "Not your roulette turn.",
		"筹码不足或已出局，无法豪饮": "Not enough chips or eliminated — cannot drink.",
		"筹码不足或已出局，无法抽雪茄": "Not enough chips or eliminated — cannot smoke.",
		"仅房主可在房租结算阶段推进下一夜": "Only the host can advance past rent collection.",
		"仅房主可推进开箱结算": "Only the host can advance past box reveal.",
	}
	if map.has(r):
		return str(map[r])
	return r


static func _http_fallback_zh(status: int) -> String:
	match status:
		400:
			return "请求参数有误，请检查输入内容"
		401:
			return "登录状态已失效，请重新登录"
		403:
			return "无权执行此操作或密码错误"
		404:
			return "未找到对应房间或资源"
		409:
			return "操作冲突，请刷新状态后重试"
		429:
			return "操作过于频繁，请稍后再试"
		_:
			if status >= 500:
				return "酒馆服务器暂时开小差，请稍后重试"
			if status > 0:
				return "请求失败 (HTTP %d)" % status
			return "网络请求失败，请重试"


static func _http_fallback_en(status: int) -> String:
	match status:
		400:
			return "Invalid request parameters. Please check your input."
		401:
			return "Session expired. Please sign in again."
		403:
			return "Permission denied or wrong password."
		404:
			return "Room or resource not found."
		409:
			return "Action conflict. Please refresh and retry."
		429:
			return "Too many requests. Please try again shortly."
		_:
			if status >= 500:
				return "Tavern server hit a snag. Please try again shortly."
			if status > 0:
				return "Request failed (HTTP %d)" % status
			return "Network request failed. Please try again."


static func _is_ascii_like(s: String) -> bool:
	for i in range(s.length()):
		if s.unicode_at(i) > 0x2E7F:
			return false
	return true
