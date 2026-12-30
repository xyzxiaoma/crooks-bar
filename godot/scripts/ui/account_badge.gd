class_name AccountBadge
extends PanelContainer

## Compact top-right brass-trimmed player account card shared by HOME & LOBBY_HUB.
## Displays framed character portrait, live online indicator dot, Chinese nickname,
## muted Cinzel #tag, and a compact [切换账号] button.

signal logout_requested
signal settings_requested
signal ui_sfx(key: String)

## Custom-drawn glowing status dot (zero emojis!)
class _OnlineDot extends Control:
	var online := true:
		set(v):
			if online != v:
				online = v
				queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(10, 10)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var col := CrooksTheme.FELT_SAFE if online else CrooksTheme.ASH_MUTED
		draw_circle(c, 4.6, Color(col.r, col.g, col.b, 0.28))
		draw_circle(c, 2.6, col)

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
	add_theme_stylebox_override("panel", CrooksTheme.make_noir_panel_style(12.0, 7.0, CrooksTheme.BRASS_GOLD, 0.84))
	_build_ui()
	set_user(_user, _online)

func _build_ui() -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)

	_portrait_frame = CrooksTheme.make_portrait_frame("deadpan-shiba", Vector2(38, 40), true)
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

	_nick_lbl = CrooksTheme.make_label("酒馆贵客", 14, CrooksTheme.BRASS_HOT, false, true)
	_nick_lbl.custom_minimum_size = Vector2(72, 0)
	_nick_lbl.clip_text = true
	_nick_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_row.add_child(_nick_lbl)

	_tag_lbl = CrooksTheme.make_label("#0000 · ONLINE", 11, CrooksTheme.ASH_MUTED, true, true)
	_tag_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	info.add_child(_tag_lbl)

	var vsep := CrooksTheme.make_vertical_fading_rule(CrooksTheme.BRASS_DIM, 0.45)
	vsep.custom_minimum_size = Vector2(1, 28)
	vsep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(vsep)

	_switch_btn = CrooksTheme.make_noir_button("切换账号", 12, Vector2(78, 28), CrooksTheme.BRASS_DIM)
	_switch_btn.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("normal", CrooksTheme.BRASS_DIM, 9.0, 3.0))
	_switch_btn.add_theme_stylebox_override("hover", CrooksTheme.make_noir_button_style("hover", CrooksTheme.BRASS_GOLD, 9.0, 3.0))
	_switch_btn.add_theme_stylebox_override("focus", CrooksTheme.make_noir_button_style("focus", CrooksTheme.BRASS_GOLD, 9.0, 3.0))
	_switch_btn.add_theme_stylebox_override("pressed", CrooksTheme.make_noir_button_style("pressed", CrooksTheme.BRASS_GOLD, 9.0, 3.0))
	_switch_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_switch_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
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
		nick = "酒馆贵客"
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
	_tag_lbl.add_theme_color_override("font_color", CrooksTheme.ASH_MUTED if online else CrooksTheme.BLOOD_DANGER)
	_online_dot.online = online
	CrooksTheme.update_portrait_frame(_portrait_frame, char_id, online)
