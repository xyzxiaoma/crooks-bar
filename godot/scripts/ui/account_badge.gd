class_name AccountBadge
extends PanelContainer

## Compact top-right Style C riveted player account badge shared by HOME & LOBBY_HUB.
## Displays thick-bordered mini portrait, comic-outlined live online dot, bold nickname + #tag,
## and a chunky beveled [换号] game button.

signal logout_requested
signal settings_requested
signal ui_sfx(key: String)

## Custom-drawn comic-outlined status beacon dot (zero emojis!)
class _OnlineDot extends Control:
	var online := true:
		set(v):
			if online != v:
				online = v
				queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(11, 11)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var col := CrooksTheme.FELT_SAFE if online else CrooksTheme.ASH_MUTED
		draw_circle(c, 5.0, Color(0.05, 0.03, 0.035, 0.96))
		draw_circle(c, 3.4, col)
		draw_circle(c + Vector2(-1.0, -1.0), 1.1, Color(1.0, 0.98, 0.92, 0.78))

var _portrait_frame: Control
var _online_dot: _OnlineDot
var _nick_lbl: Label
var _tag_lbl: Label
var _switch_btn: Button

var _user: Dictionary = {}
var _online := true

func _ready() -> void:
	theme = CrooksTheme.get_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", _make_pill_style())
	CrooksTheme.attach_poker_frame(self, CrooksTheme.BRASS_GOLD)
	_build_ui()
	L10n.on_change(Callable(self, "refresh_locale"))
	set_user(_user, _online)

func _make_pill_style() -> StyleBoxFlat:
	var sb := CrooksTheme.make_poker_velvet_style(14.0, 8.0, false)
	sb.border_width_bottom = 4
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 4)
	return sb

func _build_ui() -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)

	_portrait_frame = CrooksTheme.make_portrait_frame("deadpan-shiba", Vector2(36, 38), true)
	row.add_child(_portrait_frame)

	var info := VBoxContainer.new()
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 1)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(info)

	var name_row := HBoxContainer.new()
	name_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	name_row.add_theme_constant_override("separation", 6)
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(name_row)

	_online_dot = _OnlineDot.new()
	name_row.add_child(_online_dot)

	_nick_lbl = CrooksTheme.make_label(L10n.t("common.guest"), 14, Color(0.988, 0.910, 0.690), false, true)
	_nick_lbl.custom_minimum_size = Vector2(68, 0)
	_nick_lbl.clip_text = true
	_nick_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_row.add_child(_nick_lbl)

	_tag_lbl = CrooksTheme.make_label("#0000", 11, CrooksTheme.ASH_MUTED, true, true)
	_tag_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	info.add_child(_tag_lbl)

	var vsep := ColorRect.new()
	vsep.custom_minimum_size = Vector2(2, 26)
	vsep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vsep.color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.34)
	vsep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(vsep)

	_switch_btn = CrooksTheme.make_ghost_button(L10n.pick("换号", "Switch"), 12, Vector2(64, 30), CrooksTheme.BRASS_GOLD)
	_switch_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_switch_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		logout_requested.emit()
	)
	row.add_child(_switch_btn)

func set_user(user: Dictionary, online: bool = true) -> void:
	_user = user.duplicate(true)
	_online = online
	if _nick_lbl == null:
		return
	var nick: String = str(_user.get("nickname", _user.get("username", ""))).strip_edges()
	if nick.is_empty():
		nick = L10n.t("common.guest")
	var tag: String = str(_user.get("tag", "0000")).strip_edges()
	if tag.begins_with("#"):
		tag = tag.substr(1)
	if tag.is_empty():
		tag = "0000"
	var char_id: String = str(_user.get("preferred_char_id", "deadpan-shiba")).strip_edges()
	if char_id.is_empty():
		char_id = "deadpan-shiba"

	_nick_lbl.text = nick
	_tag_lbl.text = "#%s" % tag
	_tag_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_GOLD if online else CrooksTheme.BLOOD_DANGER)
	_online_dot.online = online
	CrooksTheme.update_portrait_frame(_portrait_frame, char_id, online)

func refresh_locale() -> void:
	if _switch_btn != null:
		_switch_btn.text = L10n.pick("换号", "Switch")
	set_user(_user, _online)
