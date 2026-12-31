extends Node

## Pre-boot Autoload that mounts any verified `.pck` hot-patch BEFORE Main.tscn loads,
## so future patches can override GDScript UI, rules, and 3D assets cleanly.
func _init() -> void:
	AutoUpdater.load_pending_patch()
