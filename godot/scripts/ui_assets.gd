class_name UiAssets
extends RefCounted

## Compatibility facade delegating typography and style helpers to CrooksTheme.
## Runtime JPEG pixel-BFS cutout has been removed in favor of offline alpha PNGs.

static func get_game_font() -> Font:
	return CrooksTheme.zh_bold()

static func get_num_font() -> Font:
	return CrooksTheme.display_num()

static func make_keycap_style(accent: Color = CrooksTheme.BRASS_GOLD, highlight := false) -> StyleBoxFlat:
	return CrooksTheme.make_keycap_style(accent, highlight)
