class_name ScreenRouter
extends Node

## Exclusive Layer-30 screen state router for Crook's Bar.
## Guarantees that at most ONE registered full-screen UI view is visible at any time,
## permanently eliminating dual-screen overlap / bleed-through bugs.

enum Screen {
	LOGIN,
	HOME,
	LOBBY_HUB,
	ROOM_STAGE,
	IN_MATCH,
	RENT_SHOWDOWN,
	GAME_OVER,
}

signal screen_changed(prev_screen: int, next_screen: int)

var current_screen: int = -1
var _screens: Dictionary = {}  # int (Screen) -> Control

func register_screen(screen: int, ctrl: Control) -> void:
	if ctrl == null:
		_screens.erase(screen)
		return
	_screens[screen] = ctrl

func unregister_screen(screen: int) -> void:
	_screens.erase(screen)

func get_screen(screen: int) -> Control:
	var ctrl: Variant = _screens.get(screen, null)
	if ctrl is Control and is_instance_valid(ctrl):
		return ctrl as Control
	return null

func go_to(screen: int, animate: bool = true) -> void:
	var prev_screen: int = current_screen
	# Atomically hide ALL other registered screens first so two screens can never overlap.
	for raw_key in _screens.keys():
		var key: int = int(raw_key)
		if key == screen:
			continue
		var other: Variant = _screens[raw_key]
		if other is Control and is_instance_valid(other):
			var ctrl: Control = other as Control
			if ctrl.has_meta("_ui_tween"):
				var prev_tw: Variant = ctrl.get_meta("_ui_tween")
				if prev_tw is Tween and (prev_tw as Tween).is_valid():
					(prev_tw as Tween).kill()
			if ctrl.has_method("hide_screen"):
				ctrl.call("hide_screen", false)
			elif ctrl.has_method("hide_overlay"):
				ctrl.call("hide_overlay", false)
			ctrl.visible = false

	current_screen = screen

	var target: Control = get_screen(screen)
	if target != null:
		if target.has_method("show_screen"):
			target.call("show_screen", animate)
		else:
			target.visible = true
			target.modulate.a = 1.0

	screen_changed.emit(prev_screen, screen)

func get_visible_registered_screens() -> Array[int]:
	var out: Array[int] = []
	var keys: Array = _screens.keys()
	keys.sort()
	for raw_key in keys:
		var ctrl: Variant = _screens[raw_key]
		if ctrl is Control and is_instance_valid(ctrl) and (ctrl as Control).visible:
			out.append(int(raw_key))
	return out
